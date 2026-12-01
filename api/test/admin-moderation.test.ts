import { MongoMemoryReplSet } from "mongodb-memory-server";
import mongoose, { Types } from "mongoose";
import request from "supertest";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { createApp } from "../src/app.js";
import { loadEnvironment, type Environment } from "../src/config/env.js";
import { AuthSession } from "../src/modules/auth/models/auth-session.js";
import { User } from "../src/modules/auth/models/user.js";
import { Review } from "../src/modules/reviews/models/review.js";
import { Session } from "../src/modules/session-requests/models/session.js";
import { RecurringAvailability } from "../src/modules/availability/models/recurring-availability.js";
import { Subject } from "../src/modules/subjects/models/subject.js";
import { TutorProfile } from "../src/modules/tutors/models/tutor-profile.js";

const password = "correct horse battery staple";
const secret = "admin-moderation-integration-secret-at-least-32-chars";
const monday = {
  dayOfWeek: 1,
  startTime: "09:00",
  endTime: "11:00",
  timeZone: "Europe/Paris",
};

describe("administrator moderation API", () => {
  let replicaSet: MongoMemoryReplSet | undefined;
  let config: Environment;
  let app: ReturnType<typeof createApp>;
  let accountNumber = 0;

  beforeAll(async () => {
    const replSet = new MongoMemoryReplSet({
      instanceOpts: [{ launchTimeout: 60_000 }],
      replSet: { count: 1 },
    });
    replicaSet = replSet;
    await replSet.start();
    config = loadEnvironment({
      NODE_ENV: "test",
      MONGODB_URI: replSet.getUri(),
      ACCESS_TOKEN_SECRET: secret,
    });
    await mongoose.connect(config.MONGODB_URI);
    await Promise.all([
      AuthSession.init(),
      User.init(),
      Subject.init(),
      TutorProfile.init(),
      RecurringAvailability.init(),
      Session.init(),
      Review.init(),
    ]);
  }, 120_000);

  beforeEach(async () => {
    await Promise.all([
      AuthSession.deleteMany({}),
      User.deleteMany({}),
      Subject.deleteMany({}),
      TutorProfile.deleteMany({}),
      RecurringAvailability.deleteMany({}),
      Session.deleteMany({}),
      Review.deleteMany({}),
    ]);
    app = createApp(config);
  });

  afterAll(async () => {
    await mongoose.disconnect();
    if (replicaSet) await replicaSet.stop();
  });

  async function createAccount(role: "USER" | "ADMIN" = "USER") {
    accountNumber += 1;
    const email = `administrator-test-${accountNumber}@example.test`;
    const registered = await request(app)
      .post("/api/auth/register")
      .send({
        fullName: "Admin Test",
        email,
        password,
        ...(role === "ADMIN" ? { role: "ADMIN" } : {}),
      });
    expect(registered.status).toBe(201);
    const userId = registered.body.user.id as string;

    if (role === "USER") {
      expect(registered.body.user.role).toBe("USER");
      return { userId, token: registered.body.accessToken as string };
    }

    await User.updateOne({ _id: userId }, { $set: { role: "ADMIN" } });
    const loggedIn = await request(app)
      .post("/api/auth/login")
      .send({ email, password });
    expect(loggedIn.status).toBe(200);
    expect(loggedIn.body.user.role).toBe("ADMIN");
    return { userId, token: loggedIn.body.accessToken as string };
  }

  async function createTutorProfile(status: "ACTIVE" | "DRAFT" = "ACTIVE") {
    const account = await createAccount();
    const profile = await TutorProfile.create({
      userId: new Types.ObjectId(account.userId),
      displayName: "Tutor Example",
      bio: "A public tutor profile",
      subjectIds: [],
      customSubjects: [],
      status,
    });
    const subject = await Subject.create({
      name: `Mathematics ${accountNumber}`,
      isActive: true,
    });
    profile.subjectIds = [subject._id];
    await profile.save();
    const availability = await RecurringAvailability.create({
      tutorProfileId: profile._id,
      ...monday,
    });
    return { ...account, profile, subject, availability };
  }

  it("protects tutor moderation, rejects spoofed identity fields and invalid transitions", async () => {
    const admin = await createAccount("ADMIN");
    const user = await createAccount();
    const active = await createTutorProfile();
    const draft = await createTutorProfile("DRAFT");

    expect(
      (
        await request(app)
          .post(`/api/admin/tutors/${active.profile.id}/suspend`)
          .send({ reason: "policy" })
      ).status,
    ).toBe(401);
    expect(
      (
        await request(app)
          .post(`/api/admin/tutors/${active.profile.id}/suspend`)
          .set("Authorization", `Bearer ${user.token}`)
          .send({ reason: "policy", role: "ADMIN" })
      ).status,
    ).toBe(403);
    expect(
      (
        await request(app)
          .post(`/api/admin/tutors/${active.profile.id}/suspend`)
          .set("Authorization", `Bearer ${admin.token}`)
          .send({ reason: "   " })
      ).status,
    ).toBe(422);
    expect(
      (
        await request(app)
          .post(`/api/admin/tutors/${active.profile.id}/suspend`)
          .set("Authorization", `Bearer ${admin.token}`)
          .send({ reason: "policy", userId: active.userId })
      ).status,
    ).toBe(422);
    expect(
      (
        await request(app)
          .post(`/api/admin/tutors/not-an-id/suspend`)
          .set("Authorization", `Bearer ${admin.token}`)
          .send({ reason: "policy" })
      ).status,
    ).toBe(422);
    expect(
      (
        await request(app)
          .post(`/api/admin/tutors/${new Types.ObjectId()}/suspend`)
          .set("Authorization", `Bearer ${admin.token}`)
          .send({ reason: "policy" })
      ).status,
    ).toBe(404);
    expect(
      (
        await request(app)
          .post(`/api/admin/tutors/${draft.profile.id}/suspend`)
          .set("Authorization", `Bearer ${admin.token}`)
          .send({ reason: "policy" })
      ).status,
    ).toBe(409);
    expect((await TutorProfile.findById(active.profile._id))?.status).toBe(
      "ACTIVE",
    );
  });

  it("suspends an active tutor, records the administrator, and restores only a publishable profile", async () => {
    const admin = await createAccount("ADMIN");
    const tutor = await createTutorProfile();
    const suspend = await request(app)
      .post(`/api/admin/tutors/${tutor.profile.id}/suspend`)
      .set("Authorization", `Bearer ${admin.token}`)
      .send({ reason: "Repeated policy violations" });
    expect(suspend.status).toBe(200);
    expect(suspend.body).toMatchObject({
      id: tutor.profile.id,
      status: "SUSPENDED",
      moderationHistory: [
        {
          action: "SUSPENDED",
          administratorId: admin.userId,
          reason: "Repeated policy violations",
          occurredAt: expect.any(String),
        },
      ],
    });
    expect(
      (
        await request(app)
          .get(`/api/tutors/${tutor.profile.id}`)
          .set("Authorization", `Bearer ${tutor.token}`)
      ).status,
    ).toBe(404);
    expect(
      (
        await request(app)
          .post(`/api/admin/tutors/${tutor.profile.id}/suspend`)
          .set("Authorization", `Bearer ${admin.token}`)
          .send({ reason: "Again" })
      ).status,
    ).toBe(409);

    await RecurringAvailability.deleteMany({
      tutorProfileId: tutor.profile._id,
    });
    const incompleteRestore = await request(app)
      .post(`/api/admin/tutors/${tutor.profile.id}/restore`)
      .set("Authorization", `Bearer ${admin.token}`);
    expect(incompleteRestore.status).toBe(422);
    expect((await TutorProfile.findById(tutor.profile._id))?.status).toBe(
      "SUSPENDED",
    );
    expect(
      (
        await request(app)
          .post(`/api/admin/tutors/${tutor.profile.id}/restore`)
          .set("Authorization", `Bearer ${admin.token}`)
          .send({ administratorId: tutor.userId })
      ).status,
    ).toBe(422);

    await RecurringAvailability.create({
      tutorProfileId: tutor.profile._id,
      ...monday,
    });
    const restore = await request(app)
      .post(`/api/admin/tutors/${tutor.profile.id}/restore`)
      .set("Authorization", `Bearer ${admin.token}`);
    expect(restore.status).toBe(200);
    expect(restore.body.status).toBe("ACTIVE");
    expect(restore.body.moderationHistory).toHaveLength(2);
    expect(restore.body.moderationHistory[1]).toMatchObject({
      action: "RESTORED",
      administratorId: admin.userId,
      occurredAt: expect.any(String),
    });
    expect(
      (
        await request(app)
          .post(`/api/admin/tutors/${tutor.profile.id}/restore`)
          .set("Authorization", `Bearer ${admin.token}`)
      ).status,
    ).toBe(409);
    expect(
      (
        await request(app)
          .get(`/api/tutors/${tutor.profile.id}`)
          .set("Authorization", `Bearer ${tutor.token}`)
      ).status,
    ).toBe(200);
  });

  it("allows only admins to hide and restore reviews and atomically maintains public rating aggregates", async () => {
    const admin = await createAccount("ADMIN");
    const user = await createAccount();
    const learner = await createAccount();
    const tutor = await createTutorProfile();
    const session = await Session.create({
      requestId: new Types.ObjectId(),
      learnerId: new Types.ObjectId(learner.userId),
      tutorProfileId: tutor.profile._id,
      subjectId: tutor.subject._id,
      startAt: new Date("2025-01-01T10:00:00Z"),
      endAt: new Date("2025-01-01T11:00:00Z"),
      timeZone: "Europe/Paris",
      status: "HELD",
      completedAt: new Date("2025-01-01T11:00:00Z"),
    });
    const created = await request(app)
      .post(`/api/sessions/${session.id}/reviews`)
      .set("Authorization", `Bearer ${learner.token}`)
      .send({ rating: 5 });
    expect(created.status).toBe(201);

    expect(
      (
        await request(app)
          .post(`/api/admin/reviews/${created.body.id}/hide`)
          .set("Authorization", `Bearer ${user.token}`)
          .send({ reason: "Reported content" })
      ).status,
    ).toBe(403);
    expect(
      (
        await request(app)
          .post(`/api/admin/reviews/${created.body.id}/hide`)
          .set("Authorization", `Bearer ${admin.token}`)
          .send({ reason: "   " })
      ).status,
    ).toBe(422);

    const hidden = await request(app)
      .post(`/api/admin/reviews/${created.body.id}/hide`)
      .set("Authorization", `Bearer ${admin.token}`)
      .send({ reason: "Personal information in review" });
    expect(hidden.status).toBe(200);
    expect(hidden.body).toMatchObject({
      id: created.body.id,
      rating: 5,
      isHidden: true,
      moderationReason: "Personal information in review",
      moderatedBy: admin.userId,
      moderationHistory: [
        {
          action: "HIDDEN",
          administratorId: admin.userId,
          reason: "Personal information in review",
          occurredAt: expect.any(String),
        },
      ],
    });
    expect(hidden.body.learnerId).toBeUndefined();
    expect((await TutorProfile.findById(tutor.profile._id))?.reviewCount).toBe(
      0,
    );
    const publicHidden = await request(app)
      .get(`/api/tutors/${tutor.profile.id}/reviews`)
      .set("Authorization", `Bearer ${learner.token}`);
    expect(publicHidden.status).toBe(200);
    expect(publicHidden.body).toMatchObject({ items: [], total: 0 });
    expect(
      (
        await request(app)
          .post(`/api/admin/reviews/${created.body.id}/hide`)
          .set("Authorization", `Bearer ${admin.token}`)
          .send({ reason: "Again" })
      ).status,
    ).toBe(409);
    expect(
      (
        await request(app)
          .post(`/api/admin/reviews/${created.body.id}/restore`)
          .set("Authorization", `Bearer ${admin.token}`)
          .send({ role: "ADMIN" })
      ).status,
    ).toBe(422);

    const restored = await request(app)
      .post(`/api/admin/reviews/${created.body.id}/restore`)
      .set("Authorization", `Bearer ${admin.token}`);
    expect(restored.status).toBe(200);
    expect(restored.body).toMatchObject({
      isHidden: false,
      moderationHistory: [
        expect.objectContaining({ action: "HIDDEN" }),
        expect.objectContaining({
          action: "RESTORED",
          administratorId: admin.userId,
        }),
      ],
    });
    expect((await TutorProfile.findById(tutor.profile._id))?.reviewCount).toBe(
      1,
    );
    expect(
      (await TutorProfile.findById(tutor.profile._id))?.averageRating,
    ).toBe(5);
    expect(
      (
        await request(app)
          .post(`/api/admin/reviews/${created.body.id}/restore`)
          .set("Authorization", `Bearer ${admin.token}`)
      ).status,
    ).toBe(409);
    expect(
      (
        await request(app)
          .get(`/api/tutors/${tutor.profile.id}/reviews`)
          .set("Authorization", `Bearer ${learner.token}`)
      ).body.items,
    ).toHaveLength(1);
    expect(
      (
        await request(app)
          .post(`/api/admin/reviews/${new Types.ObjectId()}/hide`)
          .set("Authorization", `Bearer ${admin.token}`)
          .send({ reason: "Missing review" })
      ).status,
    ).toBe(404);
  });
});
