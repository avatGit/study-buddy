import { MongoMemoryReplSet } from "mongodb-memory-server";
import mongoose, { Types } from "mongoose";
import request from "supertest";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { createApp } from "../src/app.js";
import { loadEnvironment, type Environment } from "../src/config/env.js";
import { AuthSession } from "../src/modules/auth/models/auth-session.js";
import { User } from "../src/modules/auth/models/user.js";
import { Dispute } from "../src/modules/disputes/models/dispute.js";
import { Review } from "../src/modules/reviews/models/review.js";
import { recomputeTutorRatingAggregates } from "../src/modules/reviews/review.service.js";
import { Session } from "../src/modules/session-requests/models/session.js";
import { Subject } from "../src/modules/subjects/models/subject.js";
import { TutorProfile } from "../src/modules/tutors/models/tutor-profile.js";
import { University } from "../src/modules/universities/models/university.js";

const password = "correct horse battery staple";

type TestAccount = { userId: string; email: string; token: string };
type TestTutor = {
  account: TestAccount;
  profile: InstanceType<typeof TutorProfile>;
  subjectId: Types.ObjectId;
};

describe("session reviews and tutor rating aggregates API", () => {
  let replicaSet: MongoMemoryReplSet | undefined;
  let config: Environment;
  let app: ReturnType<typeof createApp>;
  let accountNumber = 0;
  let subjectNumber = 0;

  beforeAll(async () => {
    const rs = new MongoMemoryReplSet({
      instanceOpts: [{ launchTimeout: 60_000 }],
      replSet: { count: 1 },
    });
    replicaSet = rs;
    await rs.start();
    config = loadEnvironment({
      NODE_ENV: "test",
      MONGODB_URI: rs.getUri(),
      ACCESS_TOKEN_SECRET: "reviews-integration-test-secret-at-least-32-chars",
    });
    await mongoose.connect(config.MONGODB_URI);
    await Promise.all([
      AuthSession.init(),
      User.init(),
      University.init(),
      Subject.init(),
      TutorProfile.init(),
      Session.init(),
      Dispute.init(),
      Review.init(),
    ]);
  }, 120_000);

  beforeEach(async () => {
    await Promise.all([
      AuthSession.deleteMany({}),
      User.deleteMany({}),
      University.deleteMany({}),
      Subject.deleteMany({}),
      TutorProfile.deleteMany({}),
      Session.deleteMany({}),
      Dispute.deleteMany({}),
      Review.deleteMany({}),
    ]);
    app = createApp(config);
  });

  afterAll(async () => {
    await mongoose.disconnect();
    if (replicaSet) await replicaSet.stop();
  });

  async function createAccount(label: string): Promise<TestAccount> {
    accountNumber += 1;
    const email = `review${accountNumber}@example.test`;
    const response = await request(app)
      .post("/api/auth/register")
      .send({ fullName: `${label} ${accountNumber}`, email, password });
    expect(response.status).toBe(201);
    return {
      userId: response.body.user.id as string,
      email,
      token: response.body.accessToken as string,
    };
  }

  async function createTutor(label = "Tutor"): Promise<TestTutor> {
    const account = await createAccount(label);
    subjectNumber += 1;
    const subject = await Subject.create({
      name: `Review Subject ${subjectNumber}`,
      code: `RVW${subjectNumber}`,
      isActive: true,
    });
    const profile = await TutorProfile.create({
      userId: new Types.ObjectId(account.userId),
      displayName: `${label} Display`,
      bio: "A public review test tutor.",
      subjectIds: [subject._id],
      status: "ACTIVE",
    });
    return { account, profile, subjectId: subject._id };
  }

  async function createSessionFixture(
    options: {
      learner?: TestAccount;
      tutor?: TestTutor;
      status?:
        | "UPCOMING"
        | "CANCELLED"
        | "HELD"
        | "NO_SHOW_LEARNER"
        | "NO_SHOW_TUTOR"
        | "DISPUTED";
      openDispute?: boolean;
    } = {},
  ) {
    const learner = options.learner ?? (await createAccount("Learner"));
    const tutor = options.tutor ?? (await createTutor());
    const status = options.status ?? "HELD";
    const startAt = new Date(Date.now() - 2 * 60 * 60 * 1000);
    const endAt = new Date(Date.now() - 60 * 60 * 1000);
    const completedAt = new Date(Date.now() - 30 * 60 * 1000);
    const session = await Session.create({
      requestId: new Types.ObjectId(),
      learnerId: new Types.ObjectId(learner.userId),
      tutorProfileId: tutor.profile._id,
      subjectId: tutor.subjectId,
      startAt,
      endAt,
      timeZone: "Europe/Paris",
      status,
      ...(status === "HELD" || status === "DISPUTED" ? { completedAt } : {}),
    });

    if (options.openDispute) {
      await Dispute.create({
        sessionId: session._id,
        openedBy: new Types.ObjectId(learner.userId),
        type: "CONTEST_HELD",
        reason: "Review eligibility test dispute",
        status: "OPEN",
        priorSessionStatus: "HELD",
        priorCompletedAt: completedAt,
      });
    }

    return { learner, tutor, session };
  }

  function postReview(sessionId: string, token: string, body: unknown) {
    return request(app)
      .post(`/api/sessions/${sessionId}/reviews`)
      .set("Authorization", `Bearer ${token}`)
      .send(body);
  }

  function getTutorReviews(tutorId: string, token: string, query = "") {
    return request(app)
      .get(`/api/tutors/${tutorId}/reviews${query}`)
      .set("Authorization", `Bearer ${token}`);
  }

  it("creates a rating-only review and derives its participant identifiers from the session", async () => {
    const fixture = await createSessionFixture();
    const response = await postReview(
      fixture.session._id.toString(),
      fixture.learner.token,
      {
        rating: 5,
      },
    );

    expect(response.status).toBe(201);
    expect(response.body).toMatchObject({
      rating: 5,
      id: expect.any(String),
      createdAt: expect.any(String),
    });
    expect(Object.keys(response.body).sort()).toEqual([
      "createdAt",
      "id",
      "rating",
    ]);

    const stored = await Review.findById(response.body.id).lean();
    expect(stored).toMatchObject({
      sessionId: fixture.session._id,
      learnerId: new Types.ObjectId(fixture.learner.userId),
      tutorProfileId: fixture.tutor.profile._id,
      rating: 5,
      isHidden: false,
    });
    const profile = await TutorProfile.findById(
      fixture.tutor.profile._id,
    ).lean();
    expect(profile).toMatchObject({ averageRating: 5, reviewCount: 1 });
  });

  it("validates integer ratings and rejects client-supplied ownership fields", async () => {
    const fixture = await createSessionFixture();
    const sessionId = fixture.session._id.toString();
    const invalidBodies = [
      { rating: 0 },
      { rating: 6 },
      { rating: 3.5 },
      { rating: "5" },
      { rating: 4, learnerId: fixture.learner.userId },
      { rating: 4, tutorProfileId: fixture.tutor.profile._id.toString() },
      { rating: 4, sessionId },
      { rating: 4, isHidden: true },
    ];

    for (const body of invalidBodies) {
      const response = await postReview(sessionId, fixture.learner.token, body);
      expect(response.status).toBe(422);
      expect(response.body.error.code).toBe("VALIDATION_ERROR");
    }

    expect(await Review.countDocuments({})).toBe(0);
    expect(
      (await TutorProfile.findById(fixture.tutor.profile._id).lean())
        ?.reviewCount,
    ).toBe(0);
  });

  it("requires an authenticated assigned learner and hides sessions from non-participants", async () => {
    const fixture = await createSessionFixture();
    const stranger = await createAccount("Stranger");

    expect(
      (
        await request(app)
          .post(`/api/sessions/${fixture.session.id}/reviews`)
          .send({ rating: 4 })
      ).status,
    ).toBe(401);
    expect(
      (
        await postReview(fixture.session.id, fixture.tutor.account.token, {
          rating: 4,
        })
      ).status,
    ).toBe(403);
    const strangerResponse = await postReview(
      fixture.session.id,
      stranger.token,
      { rating: 4 },
    );
    expect(strangerResponse.status).toBe(404);
    expect(strangerResponse.body.error.code).toBe("NOT_FOUND");

    const missingResponse = await postReview(
      new Types.ObjectId().toString(),
      fixture.learner.token,
      { rating: 4 },
    );
    expect(missingResponse.status).toBe(404);
    expect(await Review.countDocuments({})).toBe(0);
  }, 15_000);

  it("rejects non-HELD, cancelled, disputed, and independently open-dispute sessions", async () => {
    const tutor = await createTutor();
    const learner = await createAccount("Learner");
    const ineligibleStatuses = [
      "UPCOMING",
      "CANCELLED",
      "NO_SHOW_LEARNER",
      "NO_SHOW_TUTOR",
      "DISPUTED",
    ] as const;

    for (const status of ineligibleStatuses) {
      const fixture = await createSessionFixture({
        learner,
        tutor,
        status,
        openDispute: status === "DISPUTED",
      });
      const response = await postReview(
        fixture.session.id,
        fixture.learner.token,
        { rating: 4 },
      );
      expect(response.status).toBe(409);
      expect(response.body.error.code).toBe("INVALID_STATE_TRANSITION");
    }

    const heldWithOpenDispute = await createSessionFixture({
      learner,
      tutor,
      status: "HELD",
      openDispute: true,
    });
    const response = await postReview(
      heldWithOpenDispute.session.id,
      heldWithOpenDispute.learner.token,
      {
        rating: 4,
      },
    );
    expect(response.status).toBe(409);
    expect(response.body.error.code).toBe("DISPUTE_ALREADY_OPEN");
    expect(await Review.countDocuments({})).toBe(0);
  }, 15_000);

  it("allows one review per session and maps concurrent duplicate submissions to conflict", async () => {
    const fixture = await createSessionFixture();
    const first = await postReview(fixture.session.id, fixture.learner.token, {
      rating: 3,
    });
    expect(first.status).toBe(201);

    const duplicate = await postReview(
      fixture.session.id,
      fixture.learner.token,
      { rating: 5 },
    );
    expect(duplicate.status).toBe(409);
    expect(duplicate.body.error.code).toBe("REVIEW_ALREADY_EXISTS");
    expect(
      await Review.countDocuments({ sessionId: fixture.session._id }),
    ).toBe(1);

    const concurrentFixture = await createSessionFixture({
      tutor: fixture.tutor,
    });
    const responses = await Promise.all([
      postReview(
        concurrentFixture.session.id,
        concurrentFixture.learner.token,
        { rating: 2 },
      ),
      postReview(
        concurrentFixture.session.id,
        concurrentFixture.learner.token,
        { rating: 4 },
      ),
    ]);
    expect(responses.map((response) => response.status).sort()).toEqual([
      201, 409,
    ]);
    expect(
      responses.find((response) => response.status === 409)?.body.error.code,
    ).toBe("REVIEW_ALREADY_EXISTS");
    expect(
      await Review.countDocuments({ sessionId: concurrentFixture.session._id }),
    ).toBe(1);
  });

  it("serializes concurrent reviews for one tutor and recomputes aggregates without hidden reviews", async () => {
    const tutor = await createTutor();
    const first = await createSessionFixture({ tutor });
    const second = await createSessionFixture({ tutor });
    const responses = await Promise.all([
      postReview(first.session.id, first.learner.token, { rating: 1 }),
      postReview(second.session.id, second.learner.token, { rating: 5 }),
    ]);

    expect(responses.map((response) => response.status)).toEqual([201, 201]);
    expect(await TutorProfile.findById(tutor.profile._id).lean()).toMatchObject(
      {
        averageRating: 3,
        reviewCount: 2,
      },
    );

    const hiddenReview = await Review.findOne({
      sessionId: second.session._id,
    }).lean();
    if (!hiddenReview)
      throw new Error("Expected the review to exist before moderation.");
    const mongoSession = await mongoose.startSession();
    try {
      await mongoSession.withTransaction(async () => {
        await Review.updateOne(
          { _id: hiddenReview._id },
          { $set: { isHidden: true } },
          { session: mongoSession },
        );
        await recomputeTutorRatingAggregates(tutor.profile._id, mongoSession);
      });
    } finally {
      await mongoSession.endSession();
    }

    expect(await TutorProfile.findById(tutor.profile._id).lean()).toMatchObject(
      {
        averageRating: 1,
        reviewCount: 1,
      },
    );
    const visible = await getTutorReviews(
      tutor.profile._id.toString(),
      first.learner.token,
    );
    expect(visible.status).toBe(200);
    expect(visible.body.total).toBe(1);
    expect(visible.body.items).toMatchObject([{ rating: 1 }]);
    expect(visible.body.items[0].id).toBe(
      (await Review.findOne({ sessionId: first.session._id }))?._id.toString(),
    );
    expect(visible.body.items[0]).not.toHaveProperty("learnerId");
    expect(visible.body.items[0]).not.toHaveProperty("email");
  });

  it("paginates public reviews and applies active tutor university/global scope", async () => {
    const viewer = await createAccount("Viewer");
    const globalTutor = await createTutor("Global Tutor");
    const universityOne = await University.create({
      name: "North University",
      isActive: true,
    });
    const universityTwo = await University.create({
      name: "South University",
      isActive: true,
    });
    const localTutor = await createTutor("Local Tutor");
    const otherTutor = await createTutor("Other Tutor");
    await Promise.all([
      User.updateOne(
        { _id: localTutor.account.userId },
        { $set: { universityId: universityOne._id } },
      ),
      User.updateOne(
        { _id: otherTutor.account.userId },
        { $set: { universityId: universityTwo._id } },
      ),
    ]);

    const firstReview = await createSessionFixture({ tutor: globalTutor });
    const secondReview = await createSessionFixture({ tutor: globalTutor });
    expect(
      (
        await postReview(firstReview.session.id, firstReview.learner.token, {
          rating: 2,
        })
      ).status,
    ).toBe(201);
    expect(
      (
        await postReview(secondReview.session.id, secondReview.learner.token, {
          rating: 4,
        })
      ).status,
    ).toBe(201);

    const globalVisible = await getTutorReviews(
      globalTutor.profile._id.toString(),
      viewer.token,
    );
    expect(globalVisible.status).toBe(200);
    expect(globalVisible.body).toMatchObject({ page: 1, limit: 20, total: 2 });
    expect(globalVisible.body.items).toHaveLength(2);
    expect(Object.keys(globalVisible.body.items[0]).sort()).toEqual([
      "createdAt",
      "id",
      "rating",
    ]);

    expect(
      (await getTutorReviews(localTutor.profile._id.toString(), viewer.token))
        .status,
    ).toBe(404);
    await User.updateOne(
      { _id: viewer.userId },
      { $set: { universityId: universityOne._id } },
    );
    expect(
      (await getTutorReviews(localTutor.profile._id.toString(), viewer.token))
        .status,
    ).toBe(200);
    expect(
      (await getTutorReviews(otherTutor.profile._id.toString(), viewer.token))
        .status,
    ).toBe(404);
    expect(
      (
        await getTutorReviews(
          globalTutor.profile._id.toString(),
          viewer.token,
          "?page=0",
        )
      ).status,
    ).toBe(422);
    expect(
      (
        await getTutorReviews(
          globalTutor.profile._id.toString(),
          viewer.token,
          "?limit=101",
        )
      ).status,
    ).toBe(422);
    expect(
      (await request(app).get(`/api/tutors/${globalTutor.profile.id}/reviews`))
        .status,
    ).toBe(401);
  });

  it("returns deterministic pages containing visible public fields only", async () => {
    const tutor = await createTutor();
    const first = await createSessionFixture({ tutor });
    const second = await createSessionFixture({ tutor });
    const third = await createSessionFixture({ tutor });
    await postReview(first.session.id, first.learner.token, { rating: 1 });
    await postReview(second.session.id, second.learner.token, { rating: 3 });
    const hidden = await postReview(third.session.id, third.learner.token, {
      rating: 5,
    });
    expect(hidden.status).toBe(201);

    const hiddenId = (
      await Review.findOne({ sessionId: third.session._id }).lean()
    )?._id;
    if (!hiddenId)
      throw new Error("Expected the review selected for hiding to exist.");
    const mongoSession = await mongoose.startSession();
    try {
      await mongoSession.withTransaction(async () => {
        await Review.updateOne(
          { _id: hiddenId },
          { $set: { isHidden: true } },
          { session: mongoSession },
        );
        await recomputeTutorRatingAggregates(tutor.profile._id, mongoSession);
      });
    } finally {
      await mongoSession.endSession();
    }

    const pageOne = await getTutorReviews(
      tutor.profile._id.toString(),
      first.learner.token,
      "?page=1&limit=1",
    );
    const pageTwo = await getTutorReviews(
      tutor.profile._id.toString(),
      first.learner.token,
      "?page=2&limit=1",
    );
    expect(pageOne.body).toMatchObject({ page: 1, limit: 1, total: 2 });
    expect(pageTwo.body).toMatchObject({ page: 2, limit: 1, total: 2 });
    expect(pageOne.body.items).toHaveLength(1);
    expect(pageTwo.body.items).toHaveLength(1);
    const visibleIds = [...pageOne.body.items, ...pageTwo.body.items].map(
      (item: { id: string }) => item.id,
    );
    expect(visibleIds).toHaveLength(2);
    expect(visibleIds).not.toContain(hiddenId.toString());
    for (const item of [...pageOne.body.items, ...pageTwo.body.items]) {
      expect(Object.keys(item).sort()).toEqual(["createdAt", "id", "rating"]);
    }
    expect(await TutorProfile.findById(tutor.profile._id).lean()).toMatchObject(
      {
        averageRating: 2,
        reviewCount: 2,
      },
    );
  });
});
