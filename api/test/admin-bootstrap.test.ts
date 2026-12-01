import argon2 from "argon2";
import { randomBytes } from "node:crypto";
import { MongoMemoryReplSet } from "mongodb-memory-server";
import mongoose from "mongoose";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import {
  AdminProvisioningError,
  createFirstAdmin,
  describeAtlasTarget,
  isAtlasConfirmation,
  mapAdminProvisioningError,
  parseAdminTargetArgs,
  validateAdminBootstrapEnvironment,
  validateAdminCredentials,
} from "../src/scripts/create-admin.js";
import { User } from "../src/modules/auth/models/user.js";

describe("first admin bootstrap", () => {
  let replicaSet: MongoMemoryReplSet | undefined;

  beforeAll(async () => {
    const runningReplicaSet = new MongoMemoryReplSet({
      instanceOpts: [{ launchTimeout: 60_000 }],
      replSet: { count: 1 },
    });
    replicaSet = runningReplicaSet;
    await runningReplicaSet.start();
    await mongoose.connect(runningReplicaSet.getUri());
    await User.init();
  }, 120_000);

  beforeEach(async () => {
    await User.deleteMany({});
  });

  afterAll(async () => {
    await mongoose.disconnect();
    if (replicaSet) await replicaSet.stop();
  });

  it("accepts only a confirmed Atlas target and displays no URI credentials", () => {
    const uri = "mongodb+srv://operator:private@cluster0.example.mongodb.net/studybuddy?retryWrites=true";
    expect(describeAtlasTarget(uri)).toEqual({
      host: "cluster0.example.mongodb.net",
      database: "studybuddy",
    });
    expect(JSON.stringify(describeAtlasTarget(uri))).not.toContain("private");

    expect(isAtlasConfirmation("CREATE ADMIN IN ATLAS")).toBe(true);
    expect(isAtlasConfirmation("create admin in atlas")).toBe(false);
    expect(() => parseAdminTargetArgs(["--target", "local"])).toThrow(
      "Usage: npm run admin:create -- --target atlas",
    );
    expect(() =>
      describeAtlasTarget("mongodb://127.0.0.1:27017/studybuddy"),
    ).toThrow("could not be verified as an Atlas SRV target");
    expect(() =>
      describeAtlasTarget(
        "mongodb+srv://operator:private@db.example.com/studybuddy",
      ),
    ).toThrow("could not be verified as an Atlas SRV target");
    expect(() =>
      describeAtlasTarget(
        "mongodb+srv://cluster.mongodb.net/studybuddy%0AInjected",
      ),
    ).toThrow("could not be verified as an Atlas SRV target");
  });

  it("validates the configured API environment without exposing its URI", () => {
    const validated = validateAdminBootstrapEnvironment({
      NODE_ENV: "production",
      MONGODB_URI:
        "mongodb+srv://operator:private@cluster0.example.mongodb.net/studybuddy",
      ACCESS_TOKEN_SECRET: "bootstrap-test-secret-at-least-32-characters",
    });
    expect(validated.target.database).toBe("studybuddy");
    expect(JSON.stringify(validated.target)).not.toContain("operator");
    expect(() =>
      validateAdminBootstrapEnvironment({
        NODE_ENV: "production",
        MONGODB_URI: "mongodb://127.0.0.1/studybuddy",
        ACCESS_TOKEN_SECRET: "bootstrap-test-secret-at-least-32-characters",
      }),
    ).toThrow("could not be verified as an Atlas SRV target");
  });

  it("rejects invalid input without including the password in the error", () => {
    const password = "short";
    expect(() => validateAdminCredentials("not-an-email", password)).toThrow(
      "Enter a valid email address",
    );
    try {
      validateAdminCredentials("not-an-email", password);
    } catch (error) {
      expect((error as Error).message).not.toContain(password);
    }
  });

  it("maps MongoDB failures to safe, cause-specific diagnostics", () => {
    const privateValues = [
      "mongodb+srv://private-user:private-password@cluster.mongodb.net/private-db",
      "entered-admin-password",
      "private-access-token",
    ];
    const failures: Array<{ error: unknown; expected: string }> = [
      {
        error: Object.assign(new Error("EAI_AGAIN lookup"), {
          name: "MongoServerSelectionError",
          reason: {
            servers: new Map([
              [
                "cluster.mongodb.net",
                Object.assign(new Error(privateValues[0]), {
                  code: "EAI_AGAIN",
                }),
              ],
            ]),
          },
        }),
        expected: "Could not reach the Atlas cluster",
      },
      {
        error: Object.assign(new Error(privateValues[0]), {
          code: 18,
          codeName: "AuthenticationFailed",
        }),
        expected: "MongoDB authentication failed",
      },
      {
        error: Object.assign(new Error("not authorized on private-db"), {
          code: 13,
          codeName: "Unauthorized",
        }),
        expected: "lacks permission",
      },
      {
        error: Object.assign(new Error(`E11000 ${privateValues[0]}`), {
          code: 11000,
        }),
        expected: "An account with this email already exists",
      },
      {
        error: new AdminProvisioningError(
          "An administrator already exists. This command only provisions the first administrator.",
        ),
        expected: "An administrator already exists",
      },
    ];

    for (const { error, expected } of failures) {
      const diagnostic = mapAdminProvisioningError(error);
      expect(diagnostic).toContain(expected);
      for (const privateValue of privateValues) {
        expect(diagnostic).not.toContain(privateValue);
      }
    }

    const timeout = mapAdminProvisioningError(
      Object.assign(new Error("server selection timed out"), {
        name: "MongoServerSelectionError",
      }),
    );
    expect(timeout).toContain("DNS resolution");
    expect(timeout).toContain("network connectivity or timeout");
  });

  it("creates an ADMIN with the login-compatible Argon2id hash", async () => {
    const password = testPassword();
    const credentials = validateAdminCredentials(
      " First.Admin@Example.Test ",
      password,
    );

    await createFirstAdmin(credentials);

    const user = await User.findOne({ email: "first.admin@example.test" }).select(
      "+passwordHash",
    );
    expect(user?.role).toBe("ADMIN");
    expect(user?.universityId).toBeNull();
    expect(user?.passwordHash).not.toBe(credentials.password);
    expect(user?.passwordHash).toContain("$argon2id$");
    expect(await argon2.verify(user?.passwordHash ?? "", password)).toBe(
      true,
    );
  });

  it("refuses an existing email and never promotes it", async () => {
    await User.create({
      email: "existing@example.test",
      passwordHash: "existing-test-hash",
      role: "USER",
    });

    await expect(
      createFirstAdmin(
        validateAdminCredentials("existing@example.test", testPassword()),
      ),
    ).rejects.toThrow("Provisioning never promotes existing accounts");
    expect((await User.findOne({ email: "existing@example.test" }))?.role).toBe(
      "USER",
    );
  });

  it("refuses to create a second administrator", async () => {
    await User.create({
      email: "first@example.test",
      passwordHash: "existing-test-hash",
      role: "ADMIN",
    });

    await expect(
      createFirstAdmin(
        validateAdminCredentials("second@example.test", testPassword()),
      ),
    ).rejects.toBeInstanceOf(AdminProvisioningError);
    expect(await User.countDocuments({ role: "ADMIN" })).toBe(1);
  });
});

function testPassword(): string {
  return randomBytes(32).toString("base64url");
}
