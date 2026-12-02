import { describe, expect, it } from "vitest";
import { loadEnvironment } from "../src/config/env.js";

describe("environment configuration", () => {
  it("loads defaults when required settings are valid", () => {
    const config = loadEnvironment({
      MONGODB_URI: "mongodb://127.0.0.1:27017/studybuddy",
      ACCESS_TOKEN_SECRET: "a".repeat(32),
    });

    expect(config).toMatchObject({
      NODE_ENV: "development",
      PORT: 3000,
      CLIENT_ORIGIN: "http://localhost:3000",
    });
  });

  it("rejects an invalid access token secret", () => {
    expect(() =>
      loadEnvironment({
        MONGODB_URI: "mongodb://127.0.0.1:27017/studybuddy",
        ACCESS_TOKEN_SECRET: "too-short",
      }),
    ).toThrow();
  });

  it("accepts all optional Cloudinary values or none, but rejects partial configuration", () => {
    const base = {
      MONGODB_URI: "mongodb://127.0.0.1:27017/studybuddy",
      ACCESS_TOKEN_SECRET: "a".repeat(32),
    };
    expect(loadEnvironment(base).CLOUDINARY_API_SECRET).toBeUndefined();
    expect(() =>
      loadEnvironment({ ...base, CLOUDINARY_CLOUD_NAME: "cloud" }),
    ).toThrow();
    expect(
      loadEnvironment({
        ...base,
        CLOUDINARY_CLOUD_NAME: "cloud",
        CLOUDINARY_API_KEY: "key",
        CLOUDINARY_API_SECRET: "secret",
      }).CLOUDINARY_CLOUD_NAME,
    ).toBe("cloud");
  });

  it("allows Firebase Admin push to remain unconfigured in tests and local development", () => {
    const base = {
      MONGODB_URI: "mongodb://127.0.0.1:27017/studybuddy",
      ACCESS_TOKEN_SECRET: "a".repeat(32),
    };

    expect(loadEnvironment(base).FIREBASE_SERVICE_ACCOUNT_PATH).toBeUndefined();
    expect(
      loadEnvironment({
        ...base,
        FIREBASE_SERVICE_ACCOUNT_PATH: "C:\\secrets\\firebase-admin.json",
      }).FIREBASE_SERVICE_ACCOUNT_PATH,
    ).toBe("C:\\secrets\\firebase-admin.json");
  });
});
