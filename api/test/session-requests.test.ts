/**
 * Integration tests for the session-request lifecycle (issue #14).
 *
 * Uses MongoMemoryReplSet (replica set) so transactions work correctly.
 * All actor identity is derived from verified tokens.
 */
import { MongoMemoryReplSet } from 'mongodb-memory-server';
import mongoose, { Types } from 'mongoose';
import request from 'supertest';
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../src/app.js';
import { loadEnvironment, type Environment } from '../src/config/env.js';
import { AvailabilityException } from '../src/modules/availability/models/availability-exception.js';
import { RecurringAvailability } from '../src/modules/availability/models/recurring-availability.js';
import { AuthSession } from '../src/modules/auth/models/auth-session.js';
import { User } from '../src/modules/auth/models/user.js';
import { Notification } from '../src/modules/notifications/models/notification.js';
import { PushInstallation } from '../src/modules/notifications/models/push-installation.js';
import type { PushMessagePayload } from '../src/modules/notifications/push-sender.js';
import { SessionRequest } from '../src/modules/session-requests/models/session-request.js';
import { Session } from '../src/modules/session-requests/models/session.js';
import { Subject } from '../src/modules/subjects/models/subject.js';
import { TutorProfile } from '../src/modules/tutors/models/tutor-profile.js';
import { University } from '../src/modules/universities/models/university.js';
import { runExpiryWorker } from '../src/modules/session-requests/session-request.service.js';

const tokenSecret = 'session-request-integration-test-secret-32ch';
const password = 'correct horse battery staple';

// A fixed recurring availability: every Tuesday 10:00–12:00 Europe/Paris
const tuesdayWindow = {
  dayOfWeek: 2, // Tuesday
  startTime: '10:00',
  endTime: '12:00',
  timeZone: 'Europe/Paris',
};

/** Returns the next occurrence of the given weekday (0=Sun) at least 1 day from now, UTC. */
function nextWeekdayUtc(dayOfWeek: number, hour = 10, minute = 30, timeZone = 'Europe/Paris'): Date {
  // Start from tomorrow
  const base = new Date(Date.now() + 24 * 60 * 60 * 1000);
  while (true) {
    const wd = new Intl.DateTimeFormat('en-US', { timeZone, weekday: 'long' }).format(base).toLowerCase();
    const weekdayNames = ['sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday'];
    if (weekdayNames.indexOf(wd) === dayOfWeek) break;
    base.setUTCDate(base.getUTCDate() + 1);
  }
  // Set to the given local time then convert to UTC using Intl tricks
  // We'll build an ISO string in the target timezone
  const dateParts = new Intl.DateTimeFormat('en-CA', {
    timeZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(base);
  // dateParts: "YYYY-MM-DD"
  // Build a Date from "YYYY-MM-DDTHH:mm:00" interpreted as that local time
  // by using the offset from Intl.DateTimeFormat
  const localStr = `${dateParts}T${String(hour).padStart(2, '0')}:${String(minute).padStart(2, '0')}:00`;
  // Get the UTC offset for this local time
  const tzDate = new Date(`${dateParts}T12:00:00Z`); // noon UTC, same date
  const offset = getUtcOffsetMinutes(tzDate, timeZone);
  const utcMs = new Date(localStr + 'Z').getTime() - offset * 60 * 1000;
  return new Date(utcMs);
}

function getUtcOffsetMinutes(date: Date, timeZone: string): number {
  // Use Intl to find local time for this UTC date, then compute offset
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone,
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hour12: false,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(date);
  const p = new Map(parts.map(({ type, value }) => [type, value]));
  const localDate = new Date(
    `${p.get('year')}-${p.get('month')}-${p.get('day')}T${p.get('hour')}:${p.get('minute')}:${p.get('second')}Z`,
  );
  return (localDate.getTime() - date.getTime()) / 60000;
}

describe('session-request lifecycle API', () => {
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
      RecurringAvailability.init(),
      AvailabilityException.init(),
      SessionRequest.init(),
      Session.init(),
      Notification.init(),
      PushInstallation.init(),
    ]);
  }, 120_000);

  beforeEach(async () => {
    await Promise.all([
      AuthSession.deleteMany({}),
      User.deleteMany({}),
      University.deleteMany({}),
      Subject.deleteMany({}),
      TutorProfile.deleteMany({}),
      RecurringAvailability.deleteMany({}),
      AvailabilityException.deleteMany({}),
      SessionRequest.deleteMany({}),
      Session.deleteMany({}),
      Notification.deleteMany({}),
      PushInstallation.deleteMany({}),
    ]);
    app = createApp(config);
  });

  afterAll(async () => {
    await mongoose.disconnect();
    if (replicaSet) await replicaSet.stop();
  });

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  async function createAccount(label = 'User'): Promise<{ userId: string; email: string; token: string }> {
    accountNumber += 1;
    const email = `user${accountNumber}@example.test`;
    const res = await request(app)
      .post('/api/auth/register')
      .send({ fullName: `${label} ${accountNumber}`, email, password });
    expect(res.status).toBe(201);
    return { userId: res.body.user.id as string, email, token: res.body.accessToken as string };
  }

  async function createSubject(name: string): Promise<string> {
    const doc = await Subject.create({ name, universityId: null, isActive: true });
    return doc._id.toString();
  }

  async function setupTutor(token: string, subjectId: string, window = tuesdayWindow): Promise<string> {
    // Create profile
    const profile = await request(app)
      .put('/api/tutors/me/profile')
      .set('Authorization', `Bearer ${token}`)
      .send({ displayName: 'Tutor Name', bio: 'An expert tutor.' });
    expect(profile.status).toBe(201);
    // Add subject
    const sub = await request(app)
      .put('/api/tutors/me/subjects')
      .set('Authorization', `Bearer ${token}`)
      .send({ subjectIds: [subjectId] });
    expect(sub.status).toBe(200);
    // Add availability
    const avail = await request(app)
      .post('/api/tutors/me/availabilities')
      .set('Authorization', `Bearer ${token}`)
      .send(window);
    expect(avail.status).toBe(201);
    // Publish
    const pub = await request(app)
      .post('/api/tutors/me/publish')
      .set('Authorization', `Bearer ${token}`);
    expect(pub.status).toBe(200);
    return profile.body.id as string;
  }

  /**
   * Returns UTC startAt/endAt within the tuesdayWindow for the next available Tuesday.
   * Interval: 10:30–11:30 Europe/Paris
   */
  function validInterval(): { startAt: string; endAt: string; timeZone: string } {
    const start = nextWeekdayUtc(2, 10, 30, 'Europe/Paris');
    const end = new Date(start.getTime() + 60 * 60 * 1000);
    return {
      startAt: start.toISOString(),
      endAt: end.toISOString(),
      timeZone: 'Europe/Paris',
    };
  }

  async function createValidRequest(
    learnerToken: string,
    tutorProfileId: string,
    subjectId: string,
    interval?: ReturnType<typeof validInterval>,
  ) {
    const iv = interval ?? validInterval();
    return request(app)
      .post('/api/session-requests')
      .set('Authorization', `Bearer ${learnerToken}`)
      .send({ tutorProfileId, subjectId, ...iv });
  }

  // ---------------------------------------------------------------------------
  // Authentication
  // ---------------------------------------------------------------------------

  it('requires authentication on all session-request endpoints', async () => {
    const id = new Types.ObjectId().toString();
    const endpoints: [string, string][] = [
      ['GET', '/api/session-requests'],
      ['POST', '/api/session-requests'],
      ['GET', `/api/session-requests/${id}`],
      ['POST', `/api/session-requests/${id}/accept`],
      ['POST', `/api/session-requests/${id}/reject`],
      ['POST', `/api/session-requests/${id}/counter-proposals`],
      ['POST', `/api/session-requests/${id}/accept-counter-proposal`],
      ['POST', `/api/session-requests/${id}/cancel`],
    ];
    for (const [method, path] of endpoints) {
      const res = await (request(app) as unknown as Record<string, (p: string) => request.Test>)[
        method.toLowerCase()
      ](path);
      expect(res.status, `${method} ${path} should require auth`).toBe(401);
    }
  });

  // ---------------------------------------------------------------------------
  // CREATE validation
  // ---------------------------------------------------------------------------

  it('creates a PENDING request and validates required fields', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Mathematics');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    // Success
    const res = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(res.status).toBe(201);
    expect(res.body).toMatchObject({
      id: expect.any(String),
      learnerId: learner.userId,
      tutorProfileId,
      subjectId,
      status: 'PENDING',
      expiresAt: expect.any(String),
      startAt: iv.startAt,
      endAt: iv.endAt,
      timeZone: 'Europe/Paris',
    });
    expect(new Date(res.body.expiresAt as string).getTime()).toBeGreaterThan(Date.now() + 47 * 3600 * 1000);
    const createdNotifications = await Notification.find({}).lean();
    expect(createdNotifications).toHaveLength(1);
    expect(createdNotifications[0]?.recipientId.toString()).toBe(
      (await TutorProfile.findById(tutorProfileId).lean())?.userId.toString(),
    );
    expect(createdNotifications[0]?.type).toBe('SESSION_REQUEST_CREATED');

    // Missing fields
    const missingTutor = await request(app)
      .post('/api/session-requests')
      .set('Authorization', `Bearer ${learner.token}`)
      .send({ subjectId, ...iv });
    expect(missingTutor.status).toBe(422);

    // Invalid ObjectId
    const badTutor = await request(app)
      .post('/api/session-requests')
      .set('Authorization', `Bearer ${learner.token}`)
      .send({ tutorProfileId: 'not-valid', subjectId, ...iv });
    expect(badTutor.status).toBe(422);

    // endAt before startAt
    const badInterval = await request(app)
      .post('/api/session-requests')
      .set('Authorization', `Bearer ${learner.token}`)
      .send({ tutorProfileId, subjectId, startAt: iv.endAt, endAt: iv.startAt, timeZone: iv.timeZone });
    expect(badInterval.status).toBe(422);
    expect(badInterval.body.error.code).toBe('VALIDATION_ERROR');

    // startAt in the past
    const pastStart = new Date(Date.now() - 60_000).toISOString();
    const pastEnd = new Date(Date.now() + 60_000).toISOString();
    const pastInterval = await request(app)
      .post('/api/session-requests')
      .set('Authorization', `Bearer ${learner.token}`)
      .send({ tutorProfileId, subjectId, startAt: pastStart, endAt: pastEnd, timeZone: iv.timeZone });
    expect(pastInterval.status).toBe(422);

    // Invalid timezone
    const badTz = await request(app)
      .post('/api/session-requests')
      .set('Authorization', `Bearer ${learner.token}`)
      .send({ tutorProfileId, subjectId, ...iv, timeZone: 'Not/A_Zone' });
    expect(badTz.status).toBe(422);

    // Unknown extra field
    const extraField = await request(app)
      .post('/api/session-requests')
      .set('Authorization', `Bearer ${learner.token}`)
      .send({ tutorProfileId, subjectId, ...iv, unknownField: 'x' });
    expect(extraField.status).toBe(422);
  });

  it('dispatches push only after commit and keeps committed records when sending fails', async () => {
    const learner = await createAccount('Learner');
    const tutor = await createAccount('Tutor');
    const subjectId = await createSubject('Biology');
    const tutorProfileId = await setupTutor(tutor.token, subjectId);
    const fid = 'c12345678901234567890A';

    const registration = await request(app)
      .post('/api/push-installations')
      .set('Authorization', `Bearer ${tutor.token}`)
      .send({ fid });
    expect(registration.status).toBe(204);

    let observedCommittedRecords = false;
    app = createApp(config, {
      pushSender: {
        async send(targetFid: string, payload: PushMessagePayload) {
          expect(targetFid).toBe(fid);
          const [notification, sessionRequest] = await Promise.all([
            Notification.findById(payload.data.notificationId).lean(),
            SessionRequest.findById(payload.data.resourceId).lean(),
          ]);
          observedCommittedRecords =
            notification !== null &&
            sessionRequest?.status === 'PENDING' &&
            payload.data.resourceType === 'SESSION_REQUEST';
          const failure = new Error('test delivery failure');
          Object.assign(failure, { code: 'messaging/server-unavailable' });
          throw failure;
        },
      },
    });

    const response = await createValidRequest(
      learner.token,
      tutorProfileId,
      subjectId,
    );

    expect(response.status).toBe(201);
    expect(observedCommittedRecords).toBe(true);
    expect(await SessionRequest.countDocuments({ learnerId: learner.userId })).toBe(1);
    expect(await Notification.countDocuments({})).toBe(1);
  });

  it('rejects self-requests', async () => {
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Physics');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const res = await createValidRequest(tutorAcc.token, tutorProfileId, subjectId, iv);
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
  });

  it('rejects requests targeting non-existent or draft/suspended tutor profiles', async () => {
    const learner = await createAccount('Learner');
    const subjectId = await createSubject('Chemistry');
    const iv = validInterval();

    // Non-existent profile ID
    const noProfile = await request(app)
      .post('/api/session-requests')
      .set('Authorization', `Bearer ${learner.token}`)
      .send({ tutorProfileId: new Types.ObjectId().toString(), subjectId, ...iv });
    expect(noProfile.status).toBe(404);

    // Draft profile (not published)
    const draftAcc = await createAccount('DraftTutor');
    const profile = await request(app)
      .put('/api/tutors/me/profile')
      .set('Authorization', `Bearer ${draftAcc.token}`)
      .send({ displayName: 'Draft', bio: 'bio' });
    expect(profile.status).toBe(201);
    const draftProfileId = profile.body.id as string;

    const draftRequest = await request(app)
      .post('/api/session-requests')
      .set('Authorization', `Bearer ${learner.token}`)
      .send({ tutorProfileId: draftProfileId, subjectId, ...iv });
    expect(draftRequest.status).toBe(404);
  });

  it('allows learners to request tutors across university scopes', async () => {
    const univA = await University.create({ name: 'University A' });
    const univB = await University.create({ name: 'University B' });
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    await User.updateOne({ _id: learner.userId }, { $set: { universityId: univA._id } });
    await User.updateOne({ _id: tutorAcc.userId }, { $set: { universityId: univB._id } });

    const subjectId = await createSubject('Scoped Subject');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const crossUniversityRequest = await createValidRequest(
      learner.token,
      tutorProfileId,
      subjectId,
      iv,
    );
    expect(crossUniversityRequest.status).toBe(201);
  });

  it('rejects requests when the interval is outside the tutor\'s availability', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Biology');
    await setupTutor(tutorAcc.token, subjectId); // only Tuesdays 10:00-12:00

    const tutorProfile = await TutorProfile.findOne({ userId: tutorAcc.userId }).lean();
    expect(tutorProfile).not.toBeNull();
    const tutorProfileId = tutorProfile!._id.toString();

    // Monday (wrong day)
    const mondayStart = nextWeekdayUtc(1, 10, 30, 'Europe/Paris');
    const mondayEnd = new Date(mondayStart.getTime() + 60 * 60 * 1000);
    const wrongDay = await request(app)
      .post('/api/session-requests')
      .set('Authorization', `Bearer ${learner.token}`)
      .send({ tutorProfileId, subjectId, startAt: mondayStart.toISOString(), endAt: mondayEnd.toISOString(), timeZone: 'Europe/Paris' });
    expect(wrongDay.status).toBe(422);

    // Tuesday but outside window hours (13:00-14:00)
    const lateStart = nextWeekdayUtc(2, 13, 0, 'Europe/Paris');
    const lateEnd = new Date(lateStart.getTime() + 60 * 60 * 1000);
    const wrongHour = await request(app)
      .post('/api/session-requests')
      .set('Authorization', `Bearer ${learner.token}`)
      .send({ tutorProfileId, subjectId, startAt: lateStart.toISOString(), endAt: lateEnd.toISOString(), timeZone: 'Europe/Paris' });
    expect(wrongHour.status).toBe(422);
  });

  it('rejects requests when a BLOCK_DAY exception exists on the proposed date', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('History');
    await setupTutor(tutorAcc.token, subjectId);

    const tutorProfile = await TutorProfile.findOne({ userId: tutorAcc.userId }).lean();
    const tutorProfileId = tutorProfile!._id.toString();

    const start = nextWeekdayUtc(2, 10, 30, 'Europe/Paris');
    // Get the local date string
    const localDate = new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/Paris', year: 'numeric', month: '2-digit', day: '2-digit' }).format(start);

    // Add BLOCK_DAY exception
    await AvailabilityException.create({
      tutorProfileId: tutorProfile!._id,
      date: localDate,
      kind: 'BLOCK_DAY',
      timeZone: 'Europe/Paris',
    });

    const end = new Date(start.getTime() + 60 * 60 * 1000);
    const res = await request(app)
      .post('/api/session-requests')
      .set('Authorization', `Bearer ${learner.token}`)
      .send({ tutorProfileId, subjectId, startAt: start.toISOString(), endAt: end.toISOString(), timeZone: 'Europe/Paris' });
    expect(res.status).toBe(422);
  });

  it('rejects requests when a BLOCK_TIME exception overlaps the proposed interval', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Art');
    await setupTutor(tutorAcc.token, subjectId);

    const tutorProfile = await TutorProfile.findOne({ userId: tutorAcc.userId }).lean();
    const tutorProfileId = tutorProfile!._id.toString();

    const start = nextWeekdayUtc(2, 10, 30, 'Europe/Paris');
    const localDate = new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/Paris', year: 'numeric', month: '2-digit', day: '2-digit' }).format(start);

    // Block 10:00–11:00 — overlaps 10:30–11:30
    await AvailabilityException.create({
      tutorProfileId: tutorProfile!._id,
      date: localDate,
      kind: 'BLOCK_TIME',
      timeZone: 'Europe/Paris',
      startTime: '10:00',
      endTime: '11:00',
    });

    const end = new Date(start.getTime() + 60 * 60 * 1000);
    const res = await request(app)
      .post('/api/session-requests')
      .set('Authorization', `Bearer ${learner.token}`)
      .send({ tutorProfileId, subjectId, startAt: start.toISOString(), endAt: end.toISOString(), timeZone: 'Europe/Paris' });
    expect(res.status).toBe(422);
  });

  it('allows multiple overlapping PENDING requests targeting the same tutor slot', async () => {
    const learner1 = await createAccount('Learner');
    const learner2 = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Music');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const res1 = await createValidRequest(learner1.token, tutorProfileId, subjectId, iv);
    const res2 = await createValidRequest(learner2.token, tutorProfileId, subjectId, iv);
    expect(res1.status).toBe(201);
    expect(res2.status).toBe(201);

    const count = await SessionRequest.countDocuments({ tutorProfileId, status: 'PENDING' });
    expect(count).toBe(2);
  });

  // ---------------------------------------------------------------------------
  // LIST / GET
  // ---------------------------------------------------------------------------

  it('lists only requests where the caller is a participant', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const otherLearner = await createAccount('OtherLearner');
    const subjectId = await createSubject('Science');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const req1 = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(req1.status).toBe(201);

    // other learner creates a separate request to the same tutor
    const shiftedStart = new Date(new Date(iv.startAt).getTime() + 2 * 60 * 60 * 1000);
    const shiftedEnd = new Date(new Date(iv.endAt).getTime() + 2 * 60 * 60 * 1000);
    // Note: may be outside tutor's hours; we just test isolation
    await SessionRequest.create({
      learnerId: new Types.ObjectId(otherLearner.userId),
      tutorProfileId: new Types.ObjectId(tutorProfileId),
      subjectId: new Types.ObjectId(subjectId),
      startAt: shiftedStart,
      endAt: shiftedEnd,
      timeZone: iv.timeZone,
      status: 'PENDING',
      expiresAt: new Date(Date.now() + 48 * 3600 * 1000),
    });

    // Learner sees only their own request
    const learnerList = await request(app)
      .get('/api/session-requests')
      .set('Authorization', `Bearer ${learner.token}`);
    expect(learnerList.status).toBe(200);
    expect(learnerList.body.items).toHaveLength(1);
    expect(learnerList.body.items[0].id).toBe(req1.body.id as string);

    // Tutor sees both (they are the tutor participant)
    const tutorList = await request(app)
      .get('/api/session-requests')
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(tutorList.status).toBe(200);
    expect(tutorList.body.items).toHaveLength(2);

    // Other learner sees only their own
    const otherList = await request(app)
      .get('/api/session-requests')
      .set('Authorization', `Bearer ${otherLearner.token}`);
    expect(otherList.status).toBe(200);
    expect(otherList.body.items).toHaveLength(1);
  });

  it('filters by role in list endpoint', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Geography');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    await createValidRequest(learner.token, tutorProfileId, subjectId, iv);

    // tutorAcc acts as learner too — but has no outgoing requests
    const asLearner = await request(app)
      .get('/api/session-requests?role=learner')
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(asLearner.status).toBe(200);
    expect(asLearner.body.items).toHaveLength(0);

    const asTutor = await request(app)
      .get('/api/session-requests?role=tutor')
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(asTutor.status).toBe(200);
    expect(asTutor.body.items).toHaveLength(1);
  });

  it('returns 404 for non-participants reading a request by ID', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const stranger = await createAccount('Stranger');
    const subjectId = await createSubject('Literature');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);
    const reqId = created.body.id as string;

    // Tutor can read it
    const tutorRead = await request(app)
      .get(`/api/session-requests/${reqId}`)
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(tutorRead.status).toBe(200);

    // Learner can read it
    const learnerRead = await request(app)
      .get(`/api/session-requests/${reqId}`)
      .set('Authorization', `Bearer ${learner.token}`);
    expect(learnerRead.status).toBe(200);

    // Stranger gets 404
    const strangerRead = await request(app)
      .get(`/api/session-requests/${reqId}`)
      .set('Authorization', `Bearer ${stranger.token}`);
    expect(strangerRead.status).toBe(404);
  });

  it('validates pagination and query parameters', async () => {
    const learner = await createAccount('Learner');

    const badPage = await request(app)
      .get('/api/session-requests?page=0')
      .set('Authorization', `Bearer ${learner.token}`);
    expect(badPage.status).toBe(422);

    const badLimit = await request(app)
      .get('/api/session-requests?limit=200')
      .set('Authorization', `Bearer ${learner.token}`);
    expect(badLimit.status).toBe(422);

    const unknownParam = await request(app)
      .get('/api/session-requests?unknown=x')
      .set('Authorization', `Bearer ${learner.token}`);
    expect(unknownParam.status).toBe(422);
  });

  // ---------------------------------------------------------------------------
  // ACCEPT (PENDING → ACCEPTED + session created)
  // ---------------------------------------------------------------------------

  it('allows the tutor to accept a PENDING request and creates one UPCOMING session', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Algebra');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);

    const accepted = await request(app)
      .post(`/api/session-requests/${created.body.id as string}/accept`)
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(accepted.status).toBe(201);
    expect(accepted.body).toMatchObject({
      id: expect.any(String),
      requestId: created.body.id,
      learnerId: learner.userId,
      tutorProfileId,
      subjectId,
      status: 'UPCOMING',
      startAt: iv.startAt,
      endAt: iv.endAt,
    });

    // Session request is now ACCEPTED
    const updatedReq = await SessionRequest.findById(created.body.id).lean();
    expect(updatedReq?.status).toBe('ACCEPTED');
    expect(updatedReq?.sessionId?.toString()).toBe(accepted.body.id as string);

    // Only one session created
    const sessionCount = await Session.countDocuments({ requestId: created.body.id });
    expect(sessionCount).toBe(1);
    expect(await Notification.countDocuments({ recipientId: learner.userId, type: 'SESSION_REQUEST_ACCEPTED' })).toBe(1);
  });

  it('rejects overlapping PENDING requests when one is accepted', async () => {
    const learner1 = await createAccount('Learner');
    const learner2 = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Trigonometry');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const req1 = await createValidRequest(learner1.token, tutorProfileId, subjectId, iv);
    expect(req1.status).toBe(201);

    // Directly insert a second overlapping request (bypassing availability checks)
    const req2Doc = await SessionRequest.create({
      learnerId: new Types.ObjectId(learner2.userId),
      tutorProfileId: new Types.ObjectId(tutorProfileId),
      subjectId: new Types.ObjectId(subjectId),
      startAt: new Date(iv.startAt),
      endAt: new Date(iv.endAt),
      timeZone: iv.timeZone,
      status: 'PENDING',
      expiresAt: new Date(Date.now() + 48 * 3600 * 1000),
    });

    const accepted = await request(app)
      .post(`/api/session-requests/${req1.body.id as string}/accept`)
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(accepted.status).toBe(201);

    const req2After = await SessionRequest.findById(req2Doc._id).lean();
    expect(req2After?.status).toBe('REJECTED');
    expect(req2After?.rejectionReason).toBe('SLOT_BOOKED');
    expect(await SessionRequest.countDocuments({ tutorProfileId })).toBe(2);
  });

  it('allows adjacent UPCOMING sessions without slot conflict', async () => {
    const learner1 = await createAccount('Learner');
    const learner2 = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Geometry');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);

    const slot1Start = nextWeekdayUtc(2, 10, 0, 'Europe/Paris');
    const slot1End = new Date(slot1Start.getTime() + 60 * 60 * 1000); // 10:00-11:00
    const slot2Start = slot1End;
    const slot2End = new Date(slot2Start.getTime() + 60 * 60 * 1000); // 11:00-12:00

    const req1 = await createValidRequest(learner1.token, tutorProfileId, subjectId, {
      startAt: slot1Start.toISOString(),
      endAt: slot1End.toISOString(),
      timeZone: 'Europe/Paris',
    });
    const req2 = await createValidRequest(learner2.token, tutorProfileId, subjectId, {
      startAt: slot2Start.toISOString(),
      endAt: slot2End.toISOString(),
      timeZone: 'Europe/Paris',
    });
    expect(req1.status).toBe(201);
    expect(req2.status).toBe(201);

    const acc1 = await request(app)
      .post(`/api/session-requests/${req1.body.id as string}/accept`)
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    const acc2 = await request(app)
      .post(`/api/session-requests/${req2.body.id as string}/accept`)
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(acc1.status).toBe(201);
    expect(acc2.status).toBe(201);
    expect(await Session.countDocuments({ tutorProfileId, status: 'UPCOMING' })).toBe(2);
  });

  it('forbids the learner from accepting, and returns 403', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Calculus');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);

    const learnerAccept = await request(app)
      .post(`/api/session-requests/${created.body.id as string}/accept`)
      .set('Authorization', `Bearer ${learner.token}`);
    expect(learnerAccept.status).toBe(403);
    expect(learnerAccept.body.error.code).toBe('FORBIDDEN');
  });

  it('returns 409 SLOT_CONFLICT when a second tutor acceptance would create an overlapping session', async () => {
    const learner1 = await createAccount('Learner');
    const learner2 = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Statistics');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    // Both learners have PENDING requests for the same slot
    const req1 = await createValidRequest(learner1.token, tutorProfileId, subjectId, iv);
    expect(req1.status).toBe(201);

    // Insert second request directly
    const req2Doc = await SessionRequest.create({
      learnerId: new Types.ObjectId(learner2.userId),
      tutorProfileId: new Types.ObjectId(tutorProfileId),
      subjectId: new Types.ObjectId(subjectId),
      startAt: new Date(iv.startAt),
      endAt: new Date(iv.endAt),
      timeZone: iv.timeZone,
      status: 'PENDING',
      expiresAt: new Date(Date.now() + 48 * 3600 * 1000),
    });

    // Accept first request
    const acc1 = await request(app)
      .post(`/api/session-requests/${req1.body.id as string}/accept`)
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(acc1.status).toBe(201);

    // Try to accept second request — it was auto-cancelled but let's reset it to PENDING
    await SessionRequest.updateOne({ _id: req2Doc._id }, { $set: { status: 'PENDING' } });

    const acc2 = await request(app)
      .post(`/api/session-requests/${req2Doc._id.toString()}/accept`)
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(acc2.status).toBe(409);
    expect(acc2.body.error.code).toBe('SLOT_CONFLICT');

    // Still only one session for this tutor
    const sessionCount = await Session.countDocuments({ tutorProfileId });
    expect(sessionCount).toBe(1);
  }, 15_000);

  it('rejects invalid state transitions on accept', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Logic');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);

    // Cancel it first
    await request(app)
      .post(`/api/session-requests/${created.body.id as string}/cancel`)
      .set('Authorization', `Bearer ${learner.token}`);

    const accept = await request(app)
      .post(`/api/session-requests/${created.body.id as string}/accept`)
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(accept.status).toBe(409);
    expect(accept.body.error.code).toBe('INVALID_STATE_TRANSITION');
  });

  // ---------------------------------------------------------------------------
  // REJECT
  // ---------------------------------------------------------------------------

  it('allows the tutor to reject a PENDING request', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Rhetoric');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);

    const rejected = await request(app)
      .post(`/api/session-requests/${created.body.id as string}/reject`)
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(rejected.status).toBe(200);
    expect(rejected.body.status).toBe('REJECTED');
    expect(await Notification.countDocuments({ recipientId: learner.userId, type: 'SESSION_REQUEST_REJECTED' })).toBe(1);

    // Learner cannot reject
    const created2 = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    const learnerReject = await request(app)
      .post(`/api/session-requests/${created2.body.id as string}/reject`)
      .set('Authorization', `Bearer ${learner.token}`);
    expect(learnerReject.status).toBe(403);
  });

  // ---------------------------------------------------------------------------
  // COUNTER-PROPOSAL
  // ---------------------------------------------------------------------------

  it('allows the tutor to counter-propose a PENDING request', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Poetry');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);

    // Counter with a different valid time (10:00–11:00 same day, still within window)
    const cpStart = nextWeekdayUtc(2, 10, 0, 'Europe/Paris');
    const cpEnd = new Date(cpStart.getTime() + 60 * 60 * 1000);

    const counter = await request(app)
      .post(`/api/session-requests/${created.body.id as string}/counter-proposals`)
      .set('Authorization', `Bearer ${tutorAcc.token}`)
      .send({ startAt: cpStart.toISOString(), endAt: cpEnd.toISOString(), timeZone: 'Europe/Paris' });
    expect(counter.status).toBe(200);
    expect(counter.body.status).toBe('COUNTER_PROPOSED');
    expect(await Notification.countDocuments({ recipientId: learner.userId, type: 'SESSION_REQUEST_COUNTER_PROPOSED' })).toBe(1);
    expect(counter.body.counterProposal).toMatchObject({
      startAt: cpStart.toISOString(),
      endAt: cpEnd.toISOString(),
      timeZone: 'Europe/Paris',
    });

    // expiresAt should not have changed from creation time
    const originalExpiresAt = new Date(created.body.expiresAt as string);
    const updatedExpiresAt = new Date(counter.body.expiresAt as string);
    expect(updatedExpiresAt.getTime()).toBeCloseTo(originalExpiresAt.getTime(), -1);
  });

  it('forbids the learner from counter-proposing', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Drama');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);

    const cpStart = nextWeekdayUtc(2, 10, 0, 'Europe/Paris');
    const cpEnd = new Date(cpStart.getTime() + 60 * 60 * 1000);

    const learnerCounter = await request(app)
      .post(`/api/session-requests/${created.body.id as string}/counter-proposals`)
      .set('Authorization', `Bearer ${learner.token}`)
      .send({ startAt: cpStart.toISOString(), endAt: cpEnd.toISOString(), timeZone: 'Europe/Paris' });
    expect(learnerCounter.status).toBe(403);
  });

  it('validates counter-proposal interval against tutor availability', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Film');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);

    // Monday — not in tutor's schedule
    const mondayStart = nextWeekdayUtc(1, 10, 0, 'Europe/Paris');
    const mondayEnd = new Date(mondayStart.getTime() + 60 * 60 * 1000);
    const badCounter = await request(app)
      .post(`/api/session-requests/${created.body.id as string}/counter-proposals`)
      .set('Authorization', `Bearer ${tutorAcc.token}`)
      .send({ startAt: mondayStart.toISOString(), endAt: mondayEnd.toISOString(), timeZone: 'Europe/Paris' });
    expect(badCounter.status).toBe(422);
  });

  // ---------------------------------------------------------------------------
  // ACCEPT-COUNTER-PROPOSAL
  // ---------------------------------------------------------------------------

  it('allows the learner to accept a counter-proposal and creates one UPCOMING session', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Dance');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);

    const cpStart = nextWeekdayUtc(2, 10, 0, 'Europe/Paris');
    const cpEnd = new Date(cpStart.getTime() + 60 * 60 * 1000);

    const counter = await request(app)
      .post(`/api/session-requests/${created.body.id as string}/counter-proposals`)
      .set('Authorization', `Bearer ${tutorAcc.token}`)
      .send({ startAt: cpStart.toISOString(), endAt: cpEnd.toISOString(), timeZone: 'Europe/Paris' });
    expect(counter.status).toBe(200);

    const accepted = await request(app)
      .post(`/api/session-requests/${created.body.id as string}/accept-counter-proposal`)
      .set('Authorization', `Bearer ${learner.token}`);
    expect(accepted.status).toBe(201);
    expect(accepted.body.status).toBe('UPCOMING');
    expect(accepted.body.startAt).toBe(cpStart.toISOString());
    expect(await Notification.countDocuments({ recipientId: tutorAcc.userId, type: 'SESSION_COUNTER_PROPOSAL_ACCEPTED' })).toBe(1);

    const sessionCount = await Session.countDocuments({ requestId: created.body.id });
    expect(sessionCount).toBe(1);
  });

  it('forbids the tutor from accepting a counter-proposal', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Sculpture');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);

    const cpStart = nextWeekdayUtc(2, 10, 0, 'Europe/Paris');
    const cpEnd = new Date(cpStart.getTime() + 60 * 60 * 1000);
    await request(app)
      .post(`/api/session-requests/${created.body.id as string}/counter-proposals`)
      .set('Authorization', `Bearer ${tutorAcc.token}`)
      .send({ startAt: cpStart.toISOString(), endAt: cpEnd.toISOString(), timeZone: 'Europe/Paris' });

    const tutorAccept = await request(app)
      .post(`/api/session-requests/${created.body.id as string}/accept-counter-proposal`)
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(tutorAccept.status).toBe(403);
  });

  // ---------------------------------------------------------------------------
  // CANCEL
  // ---------------------------------------------------------------------------

  it('allows the learner to cancel PENDING or COUNTER_PROPOSED requests', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Ceramics');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    // Cancel PENDING
    const req1 = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(req1.status).toBe(201);
    const cancel1 = await request(app)
      .post(`/api/session-requests/${req1.body.id as string}/cancel`)
      .set('Authorization', `Bearer ${learner.token}`);
    expect(cancel1.status).toBe(200);
    expect(cancel1.body.status).toBe('CANCELLED');

    // Cancel COUNTER_PROPOSED
    const req2 = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(req2.status).toBe(201);
    const cpStart = nextWeekdayUtc(2, 10, 0, 'Europe/Paris');
    const cpEnd = new Date(cpStart.getTime() + 60 * 60 * 1000);
    await request(app)
      .post(`/api/session-requests/${req2.body.id as string}/counter-proposals`)
      .set('Authorization', `Bearer ${tutorAcc.token}`)
      .send({ startAt: cpStart.toISOString(), endAt: cpEnd.toISOString(), timeZone: 'Europe/Paris' });

    const cancel2 = await request(app)
      .post(`/api/session-requests/${req2.body.id as string}/cancel`)
      .set('Authorization', `Bearer ${learner.token}`);
    expect(cancel2.status).toBe(200);
    expect(cancel2.body.status).toBe('CANCELLED');
  });

  it('forbids the tutor from cancelling a request', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Pottery');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);

    const tutorCancel = await request(app)
      .post(`/api/session-requests/${created.body.id as string}/cancel`)
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(tutorCancel.status).toBe(403);
  });

  // ---------------------------------------------------------------------------
  // EXPIRY
  // ---------------------------------------------------------------------------

  it('the expiry worker marks PENDING requests EXPIRED after 48h deadline', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Astronomy');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);

    // Fast-forward expiresAt to the past
    await SessionRequest.updateOne({ _id: created.body.id }, { $set: { expiresAt: new Date(Date.now() - 1000) } });

    const result = await runExpiryWorker();
    expect(result.expired).toBeGreaterThanOrEqual(1);

    const expired = await SessionRequest.findById(created.body.id).lean();
    expect(expired?.status).toBe('EXPIRED');
  });

  it('the expiry worker marks requests EXPIRED when proposed start has passed', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Oceanography');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);

    // Move startAt to the past (but keep expiresAt in the future)
    await SessionRequest.updateOne(
      { _id: created.body.id },
      { $set: { startAt: new Date(Date.now() - 1000) } },
    );

    const result = await runExpiryWorker();
    expect(result.expired).toBeGreaterThanOrEqual(1);

    const expired = await SessionRequest.findById(created.body.id).lean();
    expect(expired?.status).toBe('EXPIRED');
  });

  it('worker is idempotent: running it twice does not change already-EXPIRED records', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Geology');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);
    await SessionRequest.updateOne({ _id: created.body.id }, { $set: { expiresAt: new Date(Date.now() - 1000) } });

    await runExpiryWorker();
    const result2 = await runExpiryWorker();
    expect(result2.expired).toBe(0);
  });

  it('a late action is rejected with REQUEST_EXPIRED even if the worker has not run', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Paleontology');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const created = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(created.status).toBe(201);

    // Simulate expiry without running the worker
    await SessionRequest.updateOne({ _id: created.body.id }, { $set: { expiresAt: new Date(Date.now() - 1000) } });

    // Accept should fail with REQUEST_EXPIRED and persist EXPIRED
    const accept = await request(app)
      .post(`/api/session-requests/${created.body.id as string}/accept`)
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(accept.status).toBe(409);
    expect(accept.body.error.code).toBe('REQUEST_EXPIRED');

    const afterAccept = await SessionRequest.findById(created.body.id).lean();
    expect(afterAccept?.status).toBe('EXPIRED');
  });

  // ---------------------------------------------------------------------------
  // CONCURRENCY & DOUBLE-BOOKING PROTECTION (deterministic barrier tests)
  // ---------------------------------------------------------------------------

  it('prevents two concurrent acceptances from both creating UPCOMING sessions using a barrier', async () => {
    const learner1 = await createAccount('Learner');
    const learner2 = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Robotics');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const req1 = await createValidRequest(learner1.token, tutorProfileId, subjectId, iv);
    const req2 = await createValidRequest(learner2.token, tutorProfileId, subjectId, iv);
    expect(req1.status).toBe(201);
    expect(req2.status).toBe(201);

    // Synchronize both real transactions right before acquiring the TutorProfile write lock.
    let arrived = 0;
    let releaseBarrier!: () => void;
    const barrier = new Promise<void>((resolve) => {
      releaseBarrier = resolve;
    });
    const originalUpdateOne = TutorProfile.updateOne.bind(TutorProfile);
    const spy = vi.spyOn(TutorProfile, 'updateOne').mockImplementation(((...args: Parameters<typeof TutorProfile.updateOne>) => {
      arrived += 1;
      if (arrived === 2) {
        releaseBarrier();
      }
      if (arrived <= 2) {
        return {
          then: (onFulfilled: (v: unknown) => unknown, onRejected?: (e: unknown) => unknown) =>
            barrier.then(() => originalUpdateOne(...args)).then(onFulfilled, onRejected),
        } as ReturnType<typeof TutorProfile.updateOne>;
      }
      return originalUpdateOne(...args);
    }) as typeof TutorProfile.updateOne);

    try {
      const [result1, result2] = await Promise.all([
        request(app)
          .post(`/api/session-requests/${req1.body.id as string}/accept`)
          .set('Authorization', `Bearer ${tutorAcc.token}`),
        request(app)
          .post(`/api/session-requests/${req2.body.id as string}/accept`)
          .set('Authorization', `Bearer ${tutorAcc.token}`),
      ]);

      const responses = [result1, result2];
      const winners = responses.filter((r) => r.status === 201);
      const losers = responses.filter((r) => r.status !== 201);
      expect(winners).toHaveLength(1);
      expect(losers).toHaveLength(1);
      expect(losers[0]!.status).toBe(409);
      expect(['SLOT_CONFLICT', 'INVALID_STATE_TRANSITION']).toContain(losers[0]!.body.error.code);

      // Exactly one UPCOMING session exists, and the losing request is preserved as REJECTED with SLOT_BOOKED.
      expect(await Session.countDocuments({ tutorProfileId, status: 'UPCOMING' })).toBe(1);
      const requests = await SessionRequest.find({ tutorProfileId }).lean();
      expect(requests).toHaveLength(2);
      const accepted = requests.filter((r) => r.status === 'ACCEPTED');
      const rejected = requests.filter((r) => r.status === 'REJECTED');
      expect(accepted).toHaveLength(1);
      expect(rejected).toHaveLength(1);
      expect(rejected[0]!.rejectionReason).toBe('SLOT_BOOKED');
    } finally {
      spy.mockRestore();
    }
  });

  it('prevents concurrent accept and accept-counter-proposal from double-booking with 409 SLOT_CONFLICT', async () => {
    const learner1 = await createAccount('Learner');
    const learner2 = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Compilers');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);

    const slotStart = nextWeekdayUtc(2, 10, 0, 'Europe/Paris');
    const slotEnd = new Date(slotStart.getTime() + 60 * 60 * 1000);
    const cpStart = nextWeekdayUtc(2, 10, 30, 'Europe/Paris'); // overlaps 10:00-11:00
    const cpEnd = new Date(cpStart.getTime() + 60 * 60 * 1000);

    const req1 = await createValidRequest(learner1.token, tutorProfileId, subjectId, {
      startAt: slotStart.toISOString(),
      endAt: slotEnd.toISOString(),
      timeZone: 'Europe/Paris',
    });
    const req2 = await createValidRequest(learner2.token, tutorProfileId, subjectId, {
      startAt: slotStart.toISOString(),
      endAt: slotEnd.toISOString(),
      timeZone: 'Europe/Paris',
    });
    expect(req1.status).toBe(201);
    expect(req2.status).toBe(201);

    // Tutor counter-proposes req2 to 10:30-11:30 (still overlaps req1's 10:00-11:00)
    const cpRes = await request(app)
      .post(`/api/session-requests/${req2.body.id as string}/counter-proposals`)
      .set('Authorization', `Bearer ${tutorAcc.token}`)
      .send({ startAt: cpStart.toISOString(), endAt: cpEnd.toISOString(), timeZone: 'Europe/Paris' });
    expect(cpRes.status).toBe(200);

    // Barrier right before TutorProfile write lock
    let arrived = 0;
    let releaseBarrier!: () => void;
    const barrier = new Promise<void>((resolve) => {
      releaseBarrier = resolve;
    });
    const originalUpdateOne = TutorProfile.updateOne.bind(TutorProfile);
    const spy = vi.spyOn(TutorProfile, 'updateOne').mockImplementation(((...args: Parameters<typeof TutorProfile.updateOne>) => {
      arrived += 1;
      if (arrived === 2) {
        releaseBarrier();
      }
      if (arrived <= 2) {
        return {
          then: (onFulfilled: (v: unknown) => unknown, onRejected?: (e: unknown) => unknown) =>
            barrier.then(() => originalUpdateOne(...args)).then(onFulfilled, onRejected),
        } as ReturnType<typeof TutorProfile.updateOne>;
      }
      return originalUpdateOne(...args);
    }) as typeof TutorProfile.updateOne);

    try {
      const [acceptPending, acceptCounter] = await Promise.all([
        request(app)
          .post(`/api/session-requests/${req1.body.id as string}/accept`)
          .set('Authorization', `Bearer ${tutorAcc.token}`),
        request(app)
          .post(`/api/session-requests/${req2.body.id as string}/accept-counter-proposal`)
          .set('Authorization', `Bearer ${learner2.token}`),
      ]);

      const responses = [acceptPending, acceptCounter];
      const winners = responses.filter((r) => r.status === 201);
      const losers = responses.filter((r) => r.status !== 201);
      expect(winners).toHaveLength(1);
      expect(losers).toHaveLength(1);
      expect(losers[0]!.status).toBe(409);
      expect(['SLOT_CONFLICT', 'INVALID_STATE_TRANSITION']).toContain(losers[0]!.body.error.code);

      expect(await Session.countDocuments({ tutorProfileId, status: 'UPCOMING' })).toBe(1);
    } finally {
      spy.mockRestore();
    }
  });

  it('blocks acceptance with 409 SLOT_CONFLICT when an overlapping UPCOMING session already exists', async () => {
    const learner1 = await createAccount('Learner');
    const learner2 = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Databases');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);

    const baseStart = nextWeekdayUtc(2, 10, 0, 'Europe/Paris');
    const baseEnd = new Date(baseStart.getTime() + 60 * 60 * 1000);
    const partialOverlapStart = nextWeekdayUtc(2, 10, 30, 'Europe/Paris');
    const partialOverlapEnd = new Date(partialOverlapStart.getTime() + 60 * 60 * 1000);

    // Create req2 first while both are PENDING (pending requests do not reserve a slot)
    const req1 = await createValidRequest(learner1.token, tutorProfileId, subjectId, {
      startAt: baseStart.toISOString(),
      endAt: baseEnd.toISOString(),
      timeZone: 'Europe/Paris',
    });
    const req2 = await createValidRequest(learner2.token, tutorProfileId, subjectId, {
      startAt: partialOverlapStart.toISOString(),
      endAt: partialOverlapEnd.toISOString(),
      timeZone: 'Europe/Paris',
    });
    expect(req1.status).toBe(201);
    expect(req2.status).toBe(201);

    // Tutor counter-proposes req2 so it stays COUNTER_PROPOSED when req1 is accepted
    await request(app)
      .post(`/api/session-requests/${req2.body.id as string}/counter-proposals`)
      .set('Authorization', `Bearer ${tutorAcc.token}`)
      .send({
        startAt: partialOverlapStart.toISOString(),
        endAt: partialOverlapEnd.toISOString(),
        timeZone: 'Europe/Paris',
      });

    // Accept req1 -> creates UPCOMING session 10:00-11:00
    const acc1 = await request(app)
      .post(`/api/session-requests/${req1.body.id as string}/accept`)
      .set('Authorization', `Bearer ${tutorAcc.token}`);
    expect(acc1.status).toBe(201);

    // Learner2 tries to accept counter-proposal 10:30-11:30 -> blocked by pre-existing UPCOMING session
    const acc2 = await request(app)
      .post(`/api/session-requests/${req2.body.id as string}/accept-counter-proposal`)
      .set('Authorization', `Bearer ${learner2.token}`);
    expect(acc2.status).toBe(409);
    expect(acc2.body.error.code).toBe('SLOT_CONFLICT');
    expect(await Session.countDocuments({ tutorProfileId })).toBe(1);
  });

  it('rolls back the transaction cleanly with no orphan session or partially accepted request on failure', async () => {
    const learner = await createAccount('Learner');
    const tutorAcc = await createAccount('Tutor');
    const subjectId = await createSubject('Operating Systems');
    const tutorProfileId = await setupTutor(tutorAcc.token, subjectId);
    const iv = validInterval();

    const req1 = await createValidRequest(learner.token, tutorProfileId, subjectId, iv);
    expect(req1.status).toBe(201);

    // Force an unexpected failure after Session.create inside the transaction (during updateMany).
    const spy = vi
      .spyOn(SessionRequest, 'updateMany')
      .mockRejectedValueOnce(new Error('Simulated mid-transaction failure'));

    try {
      const res = await request(app)
        .post(`/api/session-requests/${req1.body.id as string}/accept`)
        .set('Authorization', `Bearer ${tutorAcc.token}`);
      expect(res.status).toBe(500);

      // Transaction must have rolled back: zero sessions created, request still PENDING with no sessionId.
      expect(await Session.countDocuments({ tutorProfileId })).toBe(0);
      const reqAfter = await SessionRequest.findById(req1.body.id).lean();
      expect(reqAfter?.status).toBe('PENDING');
      expect(reqAfter?.sessionId).toBeUndefined();
      expect(await Notification.countDocuments({ type: 'SESSION_REQUEST_ACCEPTED' })).toBe(0);
    } finally {
      spy.mockRestore();
    }
  });

  // ---------------------------------------------------------------------------
  // Error codes are stable and do not leak internal fields
  // ---------------------------------------------------------------------------

  it('error responses do not contain private user fields', async () => {
    const learner = await createAccount('Learner');
    const badReq = await request(app)
      .post('/api/session-requests')
      .set('Authorization', `Bearer ${learner.token}`)
      .send({ tutorProfileId: new Types.ObjectId().toString(), subjectId: new Types.ObjectId().toString(), startAt: 'bad', endAt: 'bad', timeZone: 'UTC' });
    const body = JSON.stringify(badReq.body);
    expect(body).not.toContain('passwordHash');
    expect(body).not.toContain('refreshToken');
    expect(body).not.toContain('accessToken');
  });
});
