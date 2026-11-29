import { MongoMemoryReplSet } from 'mongodb-memory-server';
import mongoose, { Types } from 'mongoose';
import request from 'supertest';
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../src/app.js';
import { loadEnvironment, type Environment } from '../src/config/env.js';
import { AuthSession } from '../src/modules/auth/models/auth-session.js';
import { User } from '../src/modules/auth/models/user.js';
import { Notification } from '../src/modules/notifications/models/notification.js';
import { Dispute } from '../src/modules/disputes/models/dispute.js';
import { SessionRequest } from '../src/modules/session-requests/models/session-request.js';
import { isSessionEligibleForReview, Session } from '../src/modules/session-requests/models/session.js';
import { Subject } from '../src/modules/subjects/models/subject.js';
import { TutorProfile } from '../src/modules/tutors/models/tutor-profile.js';
import { University } from '../src/modules/universities/models/university.js';

const tokenSecret = 'session-disputes-integration-test-secret-32';
const password = 'correct horse battery staple';

type TestAccount = { userId: string; email: string; token: string };

describe('session lifecycle and admin disputes API', () => {
  let replicaSet: MongoMemoryReplSet | undefined;
  let config: Environment;
  let app: ReturnType<typeof createApp>;
  let accountNumber = 0;

  beforeAll(async () => {
    const rs = new MongoMemoryReplSet({
      instanceOpts: [{ launchTimeout: 60_000 }],
      replSet: { count: 1 },
    });
    replicaSet = rs;
    await rs.start();
    config = loadEnvironment({
      NODE_ENV: 'test',
      MONGODB_URI: rs.getUri(),
      ACCESS_TOKEN_SECRET: tokenSecret,
    });
    await mongoose.connect(config.MONGODB_URI);
    await Promise.all([
      AuthSession.init(),
      User.init(),
      University.init(),
      Subject.init(),
      TutorProfile.init(),
      SessionRequest.init(),
      Session.init(),
      Dispute.init(),
      Notification.init(),
    ]);
  }, 120_000);

  beforeEach(async () => {
    await Promise.all([
      AuthSession.deleteMany({}),
      User.deleteMany({}),
      University.deleteMany({}),
      Subject.deleteMany({}),
      TutorProfile.deleteMany({}),
      SessionRequest.deleteMany({}),
      Session.deleteMany({}),
      Dispute.deleteMany({}),
      Notification.deleteMany({}),
    ]);
    app = createApp(config);
  });

  afterAll(async () => {
    await mongoose.disconnect();
    if (replicaSet) await replicaSet.stop();
  });

  async function createAccount(label = 'User'): Promise<TestAccount> {
    accountNumber += 1;
    const email = `sd${accountNumber}@example.test`;
    const res = await request(app)
      .post('/api/auth/register')
      .send({ fullName: `${label} ${accountNumber}`, email, password });
    expect(res.status).toBe(201);
    return { userId: res.body.user.id as string, email, token: res.body.accessToken as string };
  }

  async function createAdminAccount(): Promise<TestAccount> {
    const acc = await createAccount('Admin');
    await User.updateOne({ _id: acc.userId }, { $set: { role: 'ADMIN' } });
    const login = await request(app)
      .post('/api/auth/login')
      .send({ email: acc.email, password });
    expect(login.status).toBe(200);
    return { userId: acc.userId, email: acc.email, token: login.body.accessToken as string };
  }

  async function createSessionFixture(options: {
    startOffsetMs?: number;
    durationMs?: number;
    status?: 'UPCOMING' | 'HELD' | 'NO_SHOW_LEARNER' | 'CANCELLED';
    completedAt?: Date;
    learner?: TestAccount;
  } = {}) {
    const learner = options.learner ?? (await createAccount('Learner'));
    const tutor = await createAccount('Tutor');
    const subject = await Subject.create({ name: `Subject ${accountNumber}`, code: `SUB${accountNumber}`, isActive: true });
    const tutorProfile = await TutorProfile.create({
      userId: new Types.ObjectId(tutor.userId),
      displayName: 'Dr. Tutor',
      bio: 'Experienced tutor',
      subjectIds: [subject._id],
      status: 'ACTIVE',
    });

    const startAt = new Date(Date.now() + (options.startOffsetMs ?? 2 * 60 * 60 * 1000));
    const endAt = new Date(startAt.getTime() + (options.durationMs ?? 60 * 60 * 1000));
    const reqDoc = await SessionRequest.create({
      learnerId: new Types.ObjectId(learner.userId),
      tutorProfileId: tutorProfile._id,
      subjectId: subject._id,
      startAt,
      endAt,
      timeZone: 'Europe/Paris',
      status: 'ACCEPTED',
      expiresAt: new Date(Date.now() + 48 * 60 * 60 * 1000),
    });

    const session = await Session.create({
      requestId: reqDoc._id,
      learnerId: new Types.ObjectId(learner.userId),
      tutorProfileId: tutorProfile._id,
      subjectId: subject._id,
      startAt,
      endAt,
      timeZone: 'Europe/Paris',
      status: options.status ?? 'UPCOMING',
      ...(options.completedAt ? { completedAt: options.completedAt } : {}),
    });

    return { learner, tutor, tutorProfile, subject, session };
  }

  // ---------------------------------------------------------------------------
  // Authentication & Listing / Detail Privacy
  // ---------------------------------------------------------------------------

  it('requires authentication on all session and admin dispute endpoints', async () => {
    const id = new Types.ObjectId().toString();
    const endpoints: [string, string][] = [
      ['GET', '/api/sessions'],
      ['GET', `/api/sessions/${id}`],
      ['POST', `/api/sessions/${id}/cancel`],
      ['POST', `/api/sessions/${id}/complete`],
      ['POST', `/api/sessions/${id}/disputes`],
      ['GET', '/api/admin/disputes'],
      ['GET', `/api/admin/disputes/${id}`],
      ['POST', `/api/admin/disputes/${id}/resolve`],
    ];
    for (const [method, path] of endpoints) {
      const res = await (request(app) as unknown as Record<string, (p: string) => request.Test>)[
        method.toLowerCase()
      ](path);
      expect(res.status, `${method} ${path} should require auth`).toBe(401);
    }
  });

  it('lists only participant sessions with role, status, and date filters and hides details from strangers', async () => {
    const f1 = await createSessionFixture({ startOffsetMs: 60 * 60 * 1000 });
    const f2 = await createSessionFixture({ startOffsetMs: 5 * 60 * 60 * 1000, status: 'CANCELLED' });
    const stranger = await createAccount('Stranger');
    const admin = await createAdminAccount();

    // f1.learner sees only f1
    const learnerList = await request(app)
      .get('/api/sessions?role=learner')
      .set('Authorization', `Bearer ${f1.learner.token}`);
    expect(learnerList.status).toBe(200);
    expect(learnerList.body.items).toHaveLength(1);
    expect(learnerList.body.items[0].id).toBe(f1.session._id.toString());

    // f1.tutor sees f1 with role=tutor, 0 with role=learner
    const tutorList = await request(app)
      .get('/api/sessions?role=tutor&status=UPCOMING')
      .set('Authorization', `Bearer ${f1.tutor.token}`);
    expect(tutorList.status).toBe(200);
    expect(tutorList.body.items).toHaveLength(1);

    const tutorAsLearner = await request(app)
      .get('/api/sessions?role=learner')
      .set('Authorization', `Bearer ${f1.tutor.token}`);
    expect(tutorAsLearner.status).toBe(200);
    expect(tutorAsLearner.body.items).toHaveLength(0);

    // Date range filter
    const futureFrom = new Date(Date.now() + 3 * 60 * 60 * 1000).toISOString();
    const filtered = await request(app)
      .get(`/api/sessions?from=${encodeURIComponent(futureFrom)}`)
      .set('Authorization', `Bearer ${f2.learner.token}`);
    expect(filtered.status).toBe(200);
    expect(filtered.body.items).toHaveLength(1);

    // Detail: participants and ADMIN can read; stranger gets 404
    const strangerRead = await request(app)
      .get(`/api/sessions/${f1.session._id.toString()}`)
      .set('Authorization', `Bearer ${stranger.token}`);
    expect(strangerRead.status).toBe(404);

    const adminRead = await request(app)
      .get(`/api/sessions/${f1.session._id.toString()}`)
      .set('Authorization', `Bearer ${admin.token}`);
    expect(adminRead.status).toBe(200);
    expect(adminRead.body.id).toBe(f1.session._id.toString());
  }, 20_000);

  // ---------------------------------------------------------------------------
  // Cancellation
  // ---------------------------------------------------------------------------

  it('allows either participant to cancel an UPCOMING session before scheduledEnd with a reason', async () => {
    const f1 = await createSessionFixture();
    const f2 = await createSessionFixture();

    const byLearner = await request(app)
      .post(`/api/sessions/${f1.session._id.toString()}/cancel`)
      .set('Authorization', `Bearer ${f1.learner.token}`)
      .send({ reason: 'Schedule conflict' });
    expect(byLearner.status).toBe(200);
    expect(byLearner.body).toMatchObject({
      status: 'CANCELLED',
      cancelledBy: f1.learner.userId,
      cancellationReason: 'Schedule conflict',
      cancelledAt: expect.any(String),
    });
    expect(await Notification.countDocuments({ recipientId: f1.tutor.userId, type: 'SESSION_CANCELLED' })).toBe(1);

    const byTutor = await request(app)
      .post(`/api/sessions/${f2.session._id.toString()}/cancel`)
      .set('Authorization', `Bearer ${f2.tutor.token}`)
      .send({ reason: 'Illness' });
    expect(byTutor.status).toBe(200);
    expect(byTutor.body.cancelledBy).toBe(f2.tutor.userId);
    expect(await Notification.countDocuments({ recipientId: f2.learner.userId, resourceId: f2.session._id, type: 'SESSION_CANCELLED' })).toBe(1);

    // Cancellation creates no dispute
    expect(await Dispute.countDocuments({})).toBe(0);

    // Repeated cancellation returns 409 INVALID_STATE_TRANSITION
    const repeat = await request(app)
      .post(`/api/sessions/${f1.session._id.toString()}/cancel`)
      .set('Authorization', `Bearer ${f1.learner.token}`)
      .send({ reason: 'Again' });
    expect(repeat.status).toBe(409);
    expect(repeat.body.error.code).toBe('INVALID_STATE_TRANSITION');
  });

  it('rejects cancellation with missing reason, by non-participant, or after scheduledEnd', async () => {
    const future = await createSessionFixture();
    const ended = await createSessionFixture({
      startOffsetMs: -2 * 60 * 60 * 1000,
      durationMs: 60 * 60 * 1000,
    });
    const stranger = await createAccount('Stranger');

    const blankReason = await request(app)
      .post(`/api/sessions/${future.session._id.toString()}/cancel`)
      .set('Authorization', `Bearer ${future.learner.token}`)
      .send({ reason: '   ' });
    expect(blankReason.status).toBe(422);

    const strangerCancel = await request(app)
      .post(`/api/sessions/${future.session._id.toString()}/cancel`)
      .set('Authorization', `Bearer ${stranger.token}`)
      .send({ reason: 'Not mine' });
    expect(strangerCancel.status).toBe(404);

    const afterEnd = await request(app)
      .post(`/api/sessions/${ended.session._id.toString()}/cancel`)
      .set('Authorization', `Bearer ${ended.learner.token}`)
      .send({ reason: 'Too late' });
    expect(afterEnd.status).toBe(409);
    expect(afterEnd.body.error.code).toBe('INVALID_STATE_TRANSITION');
  });

  it('blocks completing or disputing a CANCELLED session', async () => {
    const f = await createSessionFixture({
      startOffsetMs: -2 * 60 * 60 * 1000,
      durationMs: 60 * 60 * 1000,
      status: 'CANCELLED',
    });

    const complete = await request(app)
      .post(`/api/sessions/${f.session._id.toString()}/complete`)
      .set('Authorization', `Bearer ${f.tutor.token}`)
      .send({ outcome: 'HELD' });
    expect(complete.status).toBe(409);

    const dispute = await request(app)
      .post(`/api/sessions/${f.session._id.toString()}/disputes`)
      .set('Authorization', `Bearer ${f.learner.token}`)
      .send({ type: 'NO_SHOW_TUTOR', reason: 'Cancelled already' });
    expect(dispute.status).toBe(409);
  });

  // ---------------------------------------------------------------------------
  // Tutor Completion
  // ---------------------------------------------------------------------------

  it('allows only the assigned tutor to complete after scheduledEnd with HELD or NO_SHOW_LEARNER', async () => {
    const upcomingBeforeEnd = await createSessionFixture({ startOffsetMs: 60 * 60 * 1000 });
    const endedForHeld = await createSessionFixture({ startOffsetMs: -2 * 60 * 60 * 1000 });
    const endedForNoShow = await createSessionFixture({ startOffsetMs: -2 * 60 * 60 * 1000 });

    // Before scheduledEnd -> 409
    const early = await request(app)
      .post(`/api/sessions/${upcomingBeforeEnd.session._id.toString()}/complete`)
      .set('Authorization', `Bearer ${upcomingBeforeEnd.tutor.token}`)
      .send({ outcome: 'HELD' });
    expect(early.status).toBe(409);

    // Learner cannot complete -> 403
    const learnerAttempt = await request(app)
      .post(`/api/sessions/${endedForHeld.session._id.toString()}/complete`)
      .set('Authorization', `Bearer ${endedForHeld.learner.token}`)
      .send({ outcome: 'HELD' });
    expect(learnerAttempt.status).toBe(403);

    // HELD sets completedAt
    const held = await request(app)
      .post(`/api/sessions/${endedForHeld.session._id.toString()}/complete`)
      .set('Authorization', `Bearer ${endedForHeld.tutor.token}`)
      .send({ outcome: 'HELD' });
    expect(held.status).toBe(200);
    expect(held.body.status).toBe('HELD');
    expect(held.body.completedAt).toEqual(expect.any(String));

    // NO_SHOW_LEARNER omits completedAt
    const noShow = await request(app)
      .post(`/api/sessions/${endedForNoShow.session._id.toString()}/complete`)
      .set('Authorization', `Bearer ${endedForNoShow.tutor.token}`)
      .send({ outcome: 'NO_SHOW_LEARNER' });
    expect(noShow.status).toBe(200);
    expect(noShow.body.status).toBe('NO_SHOW_LEARNER');
    expect(noShow.body.completedAt).toBeUndefined();
  });

  // ---------------------------------------------------------------------------
  // Learner Disputes & Duplicate Prevention
  // ---------------------------------------------------------------------------

  it('supports NO_SHOW_TUTOR after scheduledEnd, CONTEST_HELD within 48h, and CONTEST_NO_SHOW_LEARNER', async () => {
    const noShowTutor = await createSessionFixture({ startOffsetMs: -2 * 60 * 60 * 1000 });
    const heldRecent = await createSessionFixture({
      startOffsetMs: -3 * 60 * 60 * 1000,
      status: 'HELD',
      completedAt: new Date(Date.now() - 2 * 60 * 60 * 1000),
    });
    const heldExpired = await createSessionFixture({
      startOffsetMs: -72 * 60 * 60 * 1000,
      status: 'HELD',
      completedAt: new Date(Date.now() - 49 * 60 * 60 * 1000),
    });
    const noShowLearner = await createSessionFixture({
      startOffsetMs: -3 * 60 * 60 * 1000,
      status: 'NO_SHOW_LEARNER',
    });

    // Tutor cannot open a dispute -> 403
    const tutorDispute = await request(app)
      .post(`/api/sessions/${noShowTutor.session._id.toString()}/disputes`)
      .set('Authorization', `Bearer ${noShowTutor.tutor.token}`)
      .send({ type: 'NO_SHOW_TUTOR', reason: 'Tutor attempt' });
    expect(tutorDispute.status).toBe(403);

    // NO_SHOW_TUTOR opens dispute and sets session DISPUTED
    const d1 = await request(app)
      .post(`/api/sessions/${noShowTutor.session._id.toString()}/disputes`)
      .set('Authorization', `Bearer ${noShowTutor.learner.token}`)
      .send({ type: 'NO_SHOW_TUTOR', reason: 'Tutor did not join' });
    expect(d1.status).toBe(201);
    expect(d1.body).toMatchObject({
      status: 'OPEN',
      type: 'NO_SHOW_TUTOR',
      priorSessionStatus: 'UPCOMING',
    });
    expect((await Session.findById(noShowTutor.session._id).lean())?.status).toBe('DISPUTED');

    // Duplicate OPEN dispute is blocked
    const dup = await request(app)
      .post(`/api/sessions/${noShowTutor.session._id.toString()}/disputes`)
      .set('Authorization', `Bearer ${noShowTutor.learner.token}`)
      .send({ type: 'NO_SHOW_TUTOR', reason: 'Duplicate' });
    expect(dup.status).toBe(409);
    expect(dup.body.error.code).toBe('DISPUTE_ALREADY_OPEN');

    // CONTEST_HELD within 48h succeeds and preserves priorCompletedAt
    const d2 = await request(app)
      .post(`/api/sessions/${heldRecent.session._id.toString()}/disputes`)
      .set('Authorization', `Bearer ${heldRecent.learner.token}`)
      .send({ type: 'CONTEST_HELD', reason: 'Session lasted 5 mins' });
    expect(d2.status).toBe(201);
    expect(d2.body.priorSessionStatus).toBe('HELD');
    expect(d2.body.priorCompletedAt).toEqual(expect.any(String));

    // CONTEST_HELD after 48h fails with 409 DISPUTE_WINDOW_EXPIRED
    const lateContest = await request(app)
      .post(`/api/sessions/${heldExpired.session._id.toString()}/disputes`)
      .set('Authorization', `Bearer ${heldExpired.learner.token}`)
      .send({ type: 'CONTEST_HELD', reason: 'Too late' });
    expect(lateContest.status).toBe(409);
    expect(lateContest.body.error.code).toBe('DISPUTE_WINDOW_EXPIRED');

    // CONTEST_NO_SHOW_LEARNER succeeds
    const d3 = await request(app)
      .post(`/api/sessions/${noShowLearner.session._id.toString()}/disputes`)
      .set('Authorization', `Bearer ${noShowLearner.learner.token}`)
      .send({ type: 'CONTEST_NO_SHOW_LEARNER', reason: 'I was present' });
    expect(d3.status).toBe(201);
    expect(d3.body.priorSessionStatus).toBe('NO_SHOW_LEARNER');
  });

  it('exposes a minimal dispute detail only to the session participants', async () => {
    const f = await createSessionFixture({
      startOffsetMs: -3 * 60 * 60 * 1000,
      status: 'HELD',
      completedAt: new Date(Date.now() - 60 * 60 * 1000),
    });
    const outsider = await createAccount('Outsider');
    const opened = await request(app)
      .post(`/api/sessions/${f.session._id.toString()}/disputes`)
      .set('Authorization', `Bearer ${f.learner.token}`)
      .send({ type: 'CONTEST_HELD', reason: 'private dispute details' });
    expect(opened.status).toBe(201);

    const learnerDetail = await request(app)
      .get(`/api/disputes/${opened.body.id}`)
      .set('Authorization', `Bearer ${f.learner.token}`);
    expect(learnerDetail.status).toBe(200);
    expect(learnerDetail.body).toMatchObject({
      id: opened.body.id,
      sessionId: f.session._id.toString(),
      type: 'CONTEST_HELD',
      status: 'OPEN',
    });
    expect(learnerDetail.body).not.toHaveProperty('reason');
    expect(learnerDetail.body).not.toHaveProperty('resolution.rationale');

    const tutorDetail = await request(app)
      .get(`/api/disputes/${opened.body.id}`)
      .set('Authorization', `Bearer ${f.tutor.token}`);
    expect(tutorDetail.status).toBe(200);

    const outsiderDetail = await request(app)
      .get(`/api/disputes/${opened.body.id}`)
      .set('Authorization', `Bearer ${outsider.token}`);
    expect(outsiderDetail.status).toBe(404);
    const missingDetail = await request(app)
      .get(`/api/disputes/${new Types.ObjectId().toString()}`)
      .set('Authorization', `Bearer ${outsider.token}`);
    expect(missingDetail.status).toBe(404);
  });

  it('enforces partial unique index on OPEN disputes while preserving resolved dispute history', async () => {
    const f = await createSessionFixture({
      startOffsetMs: -3 * 60 * 60 * 1000,
      status: 'HELD',
      completedAt: new Date(Date.now() - 60 * 60 * 1000),
    });
    const admin = await createAdminAccount();

    const d1 = await request(app)
      .post(`/api/sessions/${f.session._id.toString()}/disputes`)
      .set('Authorization', `Bearer ${f.learner.token}`)
      .send({ type: 'CONTEST_HELD', reason: 'First dispute' });
    expect(d1.status).toBe(201);

    // Partial unique index rejects a second OPEN dispute at the DB layer
    await expect(
      Dispute.create({
        sessionId: f.session._id,
        openedBy: new Types.ObjectId(f.learner.userId),
        type: 'CONTEST_HELD',
        reason: 'Direct DB duplicate',
        status: 'OPEN',
        priorSessionStatus: 'HELD',
      }),
    ).rejects.toMatchObject({ code: 11000 });

    // Resolve first dispute back to HELD
    const resolved = await request(app)
      .post(`/api/admin/disputes/${d1.body.id as string}/resolve`)
      .set('Authorization', `Bearer ${admin.token}`)
      .send({ outcome: 'HELD', rationale: 'Logs confirm session held' });
    expect(resolved.status).toBe(200);

    // A new dispute can still be created once the prior one is RESOLVED, preserving history
    const d2 = await request(app)
      .post(`/api/sessions/${f.session._id.toString()}/disputes`)
      .set('Authorization', `Bearer ${f.learner.token}`)
      .send({ type: 'CONTEST_HELD', reason: 'Follow-up evidence' });
    expect(d2.status).toBe(201);
    expect(await Dispute.countDocuments({ sessionId: f.session._id })).toBe(2);
  });

  // ---------------------------------------------------------------------------
  // Admin Disputes: Authorization, Investigation Context, Outcomes, Concurrency
  // ---------------------------------------------------------------------------

  it('denies non-admin users on admin dispute routes and resolves all 4 outcomes atomically', async () => {
    const regularUser = await createAccount('Regular');
    const admin = await createAdminAccount();
    const learner = await createAccount('Learner');

    // Non-admin receives 403
    expect(
      (await request(app).get('/api/admin/disputes').set('Authorization', `Bearer ${regularUser.token}`)).status,
    ).toBe(403);
    expect(
      (
        await request(app)
          .get(`/api/admin/disputes/${new Types.ObjectId().toString()}`)
          .set('Authorization', `Bearer ${regularUser.token}`)
      ).status,
    ).toBe(403);
    expect(
      (
        await request(app)
          .post(`/api/admin/disputes/${new Types.ObjectId().toString()}/resolve`)
          .set('Authorization', `Bearer ${regularUser.token}`)
          .send({ outcome: 'HELD', rationale: 'Not allowed' })
      ).status,
    ).toBe(403);

    const outcomes: ('HELD' | 'NO_SHOW_LEARNER' | 'NO_SHOW_TUTOR' | 'RESOLVED_NO_FAULT')[] = [
      'HELD',
      'NO_SHOW_LEARNER',
      'NO_SHOW_TUTOR',
      'RESOLVED_NO_FAULT',
    ];

    for (const outcome of outcomes) {
      const f = await createSessionFixture({
        startOffsetMs: -3 * 60 * 60 * 1000,
        status: 'HELD',
        completedAt: new Date(Date.now() - 60 * 60 * 1000),
        learner,
      });
      const opened = await request(app)
        .post(`/api/sessions/${f.session._id.toString()}/disputes`)
        .set('Authorization', `Bearer ${f.learner.token}`)
        .send({ type: 'CONTEST_HELD', reason: `Contest for ${outcome}` });
      expect(opened.status).toBe(201);
      const disputeId = opened.body.id as string;
      expect(await Notification.countDocuments({ resourceId: disputeId, type: 'DISPUTE_OPENED' })).toBe(2);
      expect(await Notification.countDocuments({ recipientId: f.tutor.userId, type: 'DISPUTE_OPENED' })).toBe(1);
      expect(await Notification.countDocuments({ resourceId: disputeId, recipientId: admin.userId, type: 'DISPUTE_OPENED' })).toBe(1);

      // Admin detail includes investigation context
      const detail = await request(app)
        .get(`/api/admin/disputes/${disputeId}`)
        .set('Authorization', `Bearer ${admin.token}`);
      expect(detail.status).toBe(200);
      expect(detail.body.context.learner.id).toBe(f.learner.userId);
      expect(detail.body.context.tutor.profileId).toBe(f.tutorProfile._id.toString());
      expect(detail.body.context.subject.id).toBe(f.subject._id.toString());

      // Missing rationale -> 422
      const missingRationale = await request(app)
        .post(`/api/admin/disputes/${disputeId}/resolve`)
        .set('Authorization', `Bearer ${admin.token}`)
        .send({ outcome, rationale: '   ' });
      expect(missingRationale.status).toBe(422);

      // Resolve
      const res = await request(app)
        .post(`/api/admin/disputes/${disputeId}/resolve`)
        .set('Authorization', `Bearer ${admin.token}`)
        .send({ outcome, rationale: `Verified ${outcome}` });
      expect(res.status).toBe(200);
      expect(await Notification.countDocuments({ resourceId: disputeId, type: 'DISPUTE_RESOLVED' })).toBe(2);
      expect(await Notification.countDocuments({ resourceId: disputeId, recipientId: f.learner.userId, type: 'DISPUTE_RESOLVED' })).toBe(1);
      expect(await Notification.countDocuments({ resourceId: disputeId, recipientId: f.tutor.userId, type: 'DISPUTE_RESOLVED' })).toBe(1);
      expect(res.body).toMatchObject({
        status: 'RESOLVED',
        priorSessionStatus: 'HELD',
        priorCompletedAt: expect.any(String),
        resolution: {
          outcome,
          rationale: `Verified ${outcome}`,
          resolvedBy: admin.userId,
          resolvedAt: expect.any(String),
        },
      });

      const updatedSession = await Session.findById(f.session._id).lean();
      expect(updatedSession?.status).toBe(outcome);
      if (outcome === 'HELD') {
        expect(updatedSession?.completedAt).toBeInstanceOf(Date);
      } else {
        expect(updatedSession?.completedAt).toBeUndefined();
      }
    }

    // Admin list filters by OPEN / RESOLVED
    const resolvedList = await request(app)
      .get('/api/admin/disputes?status=RESOLVED&limit=2')
      .set('Authorization', `Bearer ${admin.token}`);
    expect(resolvedList.status).toBe(200);
    expect(resolvedList.body.items).toHaveLength(2);
    expect(resolvedList.body.total).toBe(4);

    const openList = await request(app)
      .get('/api/admin/disputes?status=OPEN')
      .set('Authorization', `Bearer ${admin.token}`);
    expect(openList.status).toBe(200);
    expect(openList.body.total).toBe(0);
  }, 30_000);

  it('prevents two concurrent admin resolutions from both succeeding using a barrier', async () => {
    const f = await createSessionFixture({ startOffsetMs: -2 * 60 * 60 * 1000 });
    const admin1 = await createAdminAccount();
    const admin2 = await createAdminAccount();

    const opened = await request(app)
      .post(`/api/sessions/${f.session._id.toString()}/disputes`)
      .set('Authorization', `Bearer ${f.learner.token}`)
      .send({ type: 'NO_SHOW_TUTOR', reason: 'Tutor absent' });
    expect(opened.status).toBe(201);
    const disputeId = opened.body.id as string;

    let arrived = 0;
    let releaseBarrier!: () => void;
    const barrier = new Promise<void>((resolve) => {
      releaseBarrier = resolve;
    });
    const originalFindOneAndUpdate = Dispute.findOneAndUpdate.bind(Dispute);
    const spy = vi.spyOn(Dispute, 'findOneAndUpdate').mockImplementation(((
      ...args: Parameters<typeof Dispute.findOneAndUpdate>
    ) => {
      arrived += 1;
      if (arrived === 2) releaseBarrier();
      if (arrived <= 2) {
        return {
          then: (onFulfilled: (v: unknown) => unknown, onRejected?: (e: unknown) => unknown) =>
            barrier.then(() => originalFindOneAndUpdate(...args)).then(onFulfilled, onRejected),
        } as ReturnType<typeof Dispute.findOneAndUpdate>;
      }
      return originalFindOneAndUpdate(...args);
    }) as typeof Dispute.findOneAndUpdate);

    try {
      const [r1, r2] = await Promise.all([
        request(app)
          .post(`/api/admin/disputes/${disputeId}/resolve`)
          .set('Authorization', `Bearer ${admin1.token}`)
          .send({ outcome: 'NO_SHOW_TUTOR', rationale: 'Admin 1' }),
        request(app)
          .post(`/api/admin/disputes/${disputeId}/resolve`)
          .set('Authorization', `Bearer ${admin2.token}`)
          .send({ outcome: 'RESOLVED_NO_FAULT', rationale: 'Admin 2' }),
      ]);

      const responses = [r1, r2];
      expect(responses.filter((r) => r.status === 200)).toHaveLength(1);
      const losers = responses.filter((r) => r.status !== 200);
      expect(losers).toHaveLength(1);
      expect(losers[0]!.status).toBe(409);
      expect(losers[0]!.body.error.code).toBe('INVALID_STATE_TRANSITION');
    } finally {
      spy.mockRestore();
    }
  }, 20_000);

  // ---------------------------------------------------------------------------
  // Review Eligibility Invariant & Transaction Rollback
  // ---------------------------------------------------------------------------

  it('allows standard review eligibility only for HELD sessions with no OPEN dispute', () => {
    expect(isSessionEligibleForReview({ status: 'HELD' }, false)).toBe(true);
    expect(isSessionEligibleForReview({ status: 'HELD' }, true)).toBe(false);
    expect(isSessionEligibleForReview({ status: 'DISPUTED' }, true)).toBe(false);
    expect(isSessionEligibleForReview({ status: 'DISPUTED' }, false)).toBe(false);
    expect(isSessionEligibleForReview({ status: 'CANCELLED' }, false)).toBe(false);
    expect(isSessionEligibleForReview({ status: 'NO_SHOW_TUTOR' }, false)).toBe(false);
    expect(isSessionEligibleForReview({ status: 'NO_SHOW_LEARNER' }, false)).toBe(false);
    expect(isSessionEligibleForReview({ status: 'RESOLVED_NO_FAULT' }, false)).toBe(false);
    expect(isSessionEligibleForReview({ status: 'UPCOMING' }, false)).toBe(false);
  });

  it('rolls back transactions cleanly when opening or resolving a dispute fails mid-transaction', async () => {
    const f = await createSessionFixture({ startOffsetMs: -2 * 60 * 60 * 1000 });
    const admin = await createAdminAccount();

    // 1. Rollback on openSessionDispute
    const saveSpy = vi
      .spyOn(Session.prototype, 'save')
      .mockRejectedValueOnce(new Error('Simulated session save failure'));

    try {
      const openFail = await request(app)
        .post(`/api/sessions/${f.session._id.toString()}/disputes`)
        .set('Authorization', `Bearer ${f.learner.token}`)
        .send({ type: 'NO_SHOW_TUTOR', reason: 'Should roll back' });
      expect(openFail.status).toBe(500);
      expect(await Dispute.countDocuments({ sessionId: f.session._id })).toBe(0);
      expect((await Session.findById(f.session._id).lean())?.status).toBe('UPCOMING');
      expect(await Notification.countDocuments({ type: 'DISPUTE_OPENED' })).toBe(0);
    } finally {
      saveSpy.mockRestore();
    }

    // Open validly
    const opened = await request(app)
      .post(`/api/sessions/${f.session._id.toString()}/disputes`)
      .set('Authorization', `Bearer ${f.learner.token}`)
      .send({ type: 'NO_SHOW_TUTOR', reason: 'Valid open' });
    expect(opened.status).toBe(201);
    expect(await Notification.countDocuments({ resourceId: opened.body.id, type: 'DISPUTE_OPENED' })).toBe(2);

    // 2. Rollback on resolveAdminDispute
    const resolveSaveSpy = vi
      .spyOn(Session.prototype, 'save')
      .mockRejectedValueOnce(new Error('Simulated resolve save failure'));

    try {
      const resolveFail = await request(app)
        .post(`/api/admin/disputes/${opened.body.id as string}/resolve`)
        .set('Authorization', `Bearer ${admin.token}`)
        .send({ outcome: 'NO_SHOW_TUTOR', rationale: 'Should roll back' });
      expect(resolveFail.status).toBe(500);

      const disputeAfter = await Dispute.findById(opened.body.id).lean();
      expect(disputeAfter?.status).toBe('OPEN');
      expect(disputeAfter?.resolution).toBeUndefined();
      expect((await Session.findById(f.session._id).lean())?.status).toBe('DISPUTED');
      expect(await Notification.countDocuments({ resourceId: opened.body.id, type: 'DISPUTE_RESOLVED' })).toBe(0);
    } finally {
      resolveSaveSpy.mockRestore();
    }
  });
});
