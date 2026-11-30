import { MongoMemoryReplSet } from "mongodb-memory-server";
import mongoose from "mongoose";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import request from "supertest";
import sharp from "sharp";
import type { Express } from "express";
import { createApp } from "../src/app.js";
import { loadEnvironment, type Environment } from "../src/config/env.js";
import { User } from "../src/modules/auth/models/user.js";
import { AuthSession } from "../src/modules/auth/models/auth-session.js";
import { TutorProfile } from "../src/modules/tutors/models/tutor-profile.js";
import { Subject } from "../src/modules/subjects/models/subject.js";
import type {
  AvatarAsset,
  AvatarStorage,
} from "../src/modules/users/avatar-storage.js";

describe("profile avatar API", () => {
  let replSet: MongoMemoryReplSet | undefined;
  let config: Environment;
  let app: Express;
  let storage: FakeAvatarStorage;

  beforeAll(async () => {
    replSet = await MongoMemoryReplSet.create({ replSet: { count: 1 } });
    config = loadEnvironment({
      NODE_ENV: "test",
      MONGODB_URI: replSet.getUri(),
      ACCESS_TOKEN_SECRET: "avatar-integration-test-secret-long-enough",
      CLOUDINARY_CLOUD_NAME: "studybuddy-test",
      CLOUDINARY_API_KEY: "test-key",
      CLOUDINARY_API_SECRET: "test-secret-not-real",
    });
    await mongoose.connect(config.MONGODB_URI);
    await Promise.all([
      User.init(),
      AuthSession.init(),
      TutorProfile.init(),
      Subject.init(),
    ]);
  }, 120_000);

  beforeEach(async () => {
    await Promise.all([
      User.deleteMany({}),
      AuthSession.deleteMany({}),
      TutorProfile.deleteMany({}),
      Subject.deleteMany({}),
    ]);
    storage = new FakeAvatarStorage();
    app = createApp(config, { avatarStorage: storage });
  });

  afterAll(async () => {
    await mongoose.disconnect();
    await replSet?.stop();
  });

  it("validates, normalizes and stores provider metadata without image bytes", async () => {
    const account = await register("avatar-owner@example.test");
    const image = await imageBytes("png");
    const response = await request(app)
      .put("/api/users/me/avatar")
      .set(auth(account.token))
      .attach("avatar", image, {
        filename: "photo.png",
        contentType: "image/png",
      });
    expect(response.status).toBe(200);
    expect(response.body.user.avatarUrl).toContain(
      "res.cloudinary.com/studybuddy-test/image/upload/v7/studybuddy/avatars/asset-1.webp",
    );
    expect(JSON.stringify(response.body)).not.toContain("avatarPublicId");
    expect(JSON.stringify(response.body)).not.toContain("test-secret");
    const saved = await User.findById(account.id).select(
      "+avatarPublicId +avatarVersion",
    );
    expect(saved?.avatarPublicId).toBe("studybuddy/avatars/asset-1");
    expect(saved?.avatarVersion).toBe(7);
    expect(storage.uploaded[0]?.bytes).not.toEqual(image);
    expect(storage.uploaded[0]?.bytes.subarray(0, 4).toString()).toBe("RIFF");
  });

  it("rejects invalid, mismatched and oversized files without calling storage", async () => {
    const account = await register("invalid-avatar@example.test");
    const malformed = await request(app)
      .put("/api/users/me/avatar")
      .set(auth(account.token))
      .attach("avatar", Buffer.from("not an image"), {
        filename: "x.png",
        contentType: "image/png",
      });
    expect(malformed.status).toBe(422);
    const mismatch = await request(app)
      .put("/api/users/me/avatar")
      .set(auth(account.token))
      .attach("avatar", await imageBytes("png"), {
        filename: "x.jpg",
        contentType: "image/jpeg",
      });
    expect(mismatch.status).toBe(422);
    const oversized = await request(app)
      .put("/api/users/me/avatar")
      .set(auth(account.token))
      .attach("avatar", Buffer.alloc(5 * 1024 * 1024 + 1), {
        filename: "big.png",
        contentType: "image/png",
      });
    expect(oversized.status).toBe(422);
    expect(storage.uploaded).toHaveLength(0);
  });

  it("associates every upload only with the authenticated user and deletes idempotently", async () => {
    const first = await register("avatar-first@example.test");
    const second = await register("avatar-second@example.test");
    await request(app)
      .put("/api/users/me/avatar")
      .set(auth(first.token))
      .attach("avatar", await imageBytes("jpeg"), {
        filename: "mine.jpg",
        contentType: "image/jpeg",
      })
      .expect(200);
    await request(app)
      .put("/api/users/me/avatar")
      .set(auth(second.token))
      .attach("avatar", await imageBytes("webp"), {
        filename: "theirs.webp",
        contentType: "image/webp",
      })
      .expect(200);
    const firstStored = await User.findById(first.id).select("+avatarPublicId");
    const secondStored = await User.findById(second.id).select(
      "+avatarPublicId",
    );
    expect(firstStored?.avatarPublicId).not.toBe(secondStored?.avatarPublicId);
    await request(app)
      .delete("/api/users/me/avatar?publicId=studybuddy%2Favatars%2Fasset-2")
      .set(auth(first.token))
      .expect(204);
    await request(app)
      .delete("/api/users/me/avatar")
      .set(auth(first.token))
      .expect(204);
    expect(
      (await User.findById(first.id).select("+avatarPublicId"))?.avatarPublicId,
    ).toBeNull();
    expect(
      (await User.findById(second.id).select("+avatarPublicId"))
        ?.avatarPublicId,
    ).toBe("studybuddy/avatars/asset-2");
    expect(storage.removed).toEqual(["studybuddy/avatars/asset-1"]);
  });

  it("keeps the current avatar when provider upload fails and replaces assets safely", async () => {
    const account = await register("avatar-replace@example.test");
    await request(app)
      .put("/api/users/me/avatar")
      .set(auth(account.token))
      .attach("avatar", await imageBytes("png"), {
        filename: "first.png",
        contentType: "image/png",
      })
      .expect(200);
    storage.failUpload = true;
    await request(app)
      .put("/api/users/me/avatar")
      .set(auth(account.token))
      .attach("avatar", await imageBytes("png"), {
        filename: "next.png",
        contentType: "image/png",
      })
      .expect(502);
    expect(
      (await User.findById(account.id).select("+avatarPublicId"))
        ?.avatarPublicId,
    ).toBe("studybuddy/avatars/asset-1");
    expect(storage.removed).toEqual([]);
    storage.failUpload = false;
    await request(app)
      .put("/api/users/me/avatar")
      .set(auth(account.token))
      .attach("avatar", await imageBytes("webp"), {
        filename: "next.webp",
        contentType: "image/webp",
      })
      .expect(200);
    expect(
      (await User.findById(account.id).select("+avatarPublicId"))
        ?.avatarPublicId,
    ).toBe("studybuddy/avatars/asset-2");
    expect(storage.removed).toEqual(["studybuddy/avatars/asset-1"]);
  });

  it("returns unavailable when Cloudinary is not configured but keeps API startup available", async () => {
    const noStorageConfig = loadEnvironment({
      NODE_ENV: "test",
      MONGODB_URI: config.MONGODB_URI,
      ACCESS_TOKEN_SECRET: config.ACCESS_TOKEN_SECRET,
    });
    const unavailableApp = createApp(noStorageConfig);
    const account = await register(
      "avatar-unavailable@example.test",
      unavailableApp,
    );
    await request(unavailableApp)
      .put("/api/users/me/avatar")
      .set(auth(account.token))
      .attach("avatar", await imageBytes("png"), {
        filename: "photo.png",
        contentType: "image/png",
      })
      .expect(503);
    await request(unavailableApp).get("/health").expect(200);
  });

  it("exposes avatars on active in-scope tutor profiles only, never on draft profiles", async () => {
    const owner = await register("avatar-tutor@example.test");
    const viewer = await register("avatar-viewer@example.test");
    await request(app)
      .put("/api/users/me/avatar")
      .set(auth(owner.token))
      .attach("avatar", await imageBytes("png"), {
        filename: "photo.png",
        contentType: "image/png",
      })
      .expect(200);
    const subject = await Subject.create({
      name: "Math",
      normalizedName: "math",
      universityId: null,
      isActive: true,
    });
    const active = await TutorProfile.create({
      userId: owner.id,
      displayName: "Tutor",
      bio: "Bio",
      subjectIds: [subject._id],
      status: "ACTIVE",
    });
    const search = await request(app)
      .get("/api/tutors")
      .set(auth(viewer.token))
      .expect(200);
    expect(
      search.body.items.find((item: { id: string }) => item.id === active.id)
        ?.avatarUrl,
    ).toContain("studybuddy-test");
    const publicProfile = await request(app)
      .get(`/api/tutors/${active.id}`)
      .set(auth(viewer.token))
      .expect(200);
    expect(publicProfile.body.avatarUrl).toContain("studybuddy-test");
    const draft = await TutorProfile.create({
      userId: viewer.id,
      displayName: "Draft",
      bio: "Private",
      status: "DRAFT",
    });
    await request(app)
      .get(`/api/tutors/${draft.id}`)
      .set(auth(owner.token))
      .expect(404);
    expect(JSON.stringify(search.body)).not.toContain("avatarPublicId");
  });

  async function register(
    email: string,
    target = app,
  ): Promise<{ id: string; token: string }> {
    const response = await request(target)
      .post("/api/auth/register")
      .send({
        fullName: "Avatar User",
        email,
        password: "correct horse battery staple",
      })
      .expect(201);
    return {
      id: response.body.user.id as string,
      token: response.body.accessToken as string,
    };
  }
});

class FakeAvatarStorage implements AvatarStorage {
  uploaded: { bytes: Buffer; asset: AvatarAsset }[] = [];
  removed: string[] = [];
  failUpload = false;

  async upload(bytes: Buffer): Promise<AvatarAsset> {
    if (this.failUpload) throw new Error("mock provider failure");
    const asset = {
      publicId: `studybuddy/avatars/asset-${this.uploaded.length + 1}`,
      version: 7,
    };
    this.uploaded.push({ bytes, asset });
    return asset;
  }

  async remove(publicId: string): Promise<void> {
    this.removed.push(publicId);
  }
}

function auth(token: string) {
  return { Authorization: `Bearer ${token}` };
}

async function imageBytes(format: "png" | "jpeg" | "webp"): Promise<Buffer> {
  const image = sharp({
    create: { width: 24, height: 16, channels: 3, background: "#3366cc" },
  });
  if (format === "png") return image.png({ compressionLevel: 9 }).toBuffer();
  if (format === "jpeg") return image.jpeg({ quality: 80 }).toBuffer();
  return image.webp({ quality: 80 }).toBuffer();
}
