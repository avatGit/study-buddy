/**
 * session-request.service.ts
 *
 * Business rules for the session-request lifecycle.
 * All actor identity is derived from the verified AuthClaims; never from client-supplied IDs.
 */
import mongoose, { Types } from 'mongoose';
import { ApiError } from '../../common/api-error.js';
import { paginatedList, paginationOffset } from '../../common/pagination.js';
import type { AuthClaims } from '../auth/auth.types.js';
import { User } from '../auth/models/user.js';
import { AvailabilityException } from '../availability/models/availability-exception.js';
import { RecurringAvailability } from '../availability/models/recurring-availability.js';
import { Subject } from '../subjects/models/subject.js';
import { TutorProfile } from '../tutors/models/tutor-profile.js';
import type {
  CounterProposalInput,
  CreateSessionRequestInput,
  ListSessionRequestsQuery,
} from './session-request.schemas.js';
import { SessionRequest, type SessionRequestStatus } from './models/session-request.js';
import { Session } from './models/session.js';
import {
  dispatchNotificationsAfterCommit,
  recordNotificationEvent,
  type NotificationPushDispatcher,
} from '../notifications/notification.service.js';

// ---------------------------------------------------------------------------
// Public error codes (stable, documented)
// ---------------------------------------------------------------------------
const EXPIRY_CODE = 'REQUEST_EXPIRED';
const INVALID_TRANSITION_CODE = 'INVALID_STATE_TRANSITION';
const SLOT_CONFLICT_CODE = 'SLOT_CONFLICT';
export const SYSTEM_REJECTION_REASON_SLOT_BOOKED = 'SLOT_BOOKED';

const WEEKDAY_NAMES = [
  'sunday',
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
] as const;

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

function unauthorized(): ApiError {
  return new ApiError(401, 'UNAUTHENTICATED', 'Authentication is required.');
}

function notFound(message = 'Session request not found.'): ApiError {
  return new ApiError(404, 'NOT_FOUND', message);
}

function forbidden(message = 'You are not authorized to perform this action.'): ApiError {
  return new ApiError(403, 'FORBIDDEN', message);
}

function validationError(path: string, message: string): ApiError {
  return new ApiError(422, 'VALIDATION_ERROR', 'Request validation failed.', [{ path, message }]);
}

function invalidTransition(message: string): ApiError {
  return new ApiError(409, INVALID_TRANSITION_CODE, message);
}

function requestExpired(): ApiError {
  return new ApiError(409, EXPIRY_CODE, 'The session request has expired.');
}

function slotConflict(): ApiError {
  return new ApiError(409, SLOT_CONFLICT_CODE, 'The selected time overlaps a confirmed session.');
}

function isDuplicateKeyError(error: unknown): boolean {
  return typeof error === 'object' && error !== null && 'code' in error && error.code === 11000;
}

function scopedUniversityIds(
  universityId: Types.ObjectId | null | undefined,
): (Types.ObjectId | null)[] {
  return universityId ? [null, universityId] : [null];
}

function proposedStartOf(doc: {
  status: SessionRequestStatus;
  startAt: Date;
  counterProposal?: { startAt: Date } | undefined;
}): Date {
  if (doc.status === 'COUNTER_PROPOSED' && doc.counterProposal) {
    return doc.counterProposal.startAt;
  }
  return doc.startAt;
}

/** Returns true if the request has expired by wall-clock rules (not necessarily persisted yet). */
function isExpiredByTime(
  status: SessionRequestStatus,
  expiresAt: Date,
  proposedStartAt: Date,
): boolean {
  if (status !== 'PENDING' && status !== 'COUNTER_PROPOSED') return false;
  const now = new Date();
  return now >= expiresAt || now >= proposedStartAt;
}

/** Serializes a SessionRequest document to a public response shape. */
function requestResponse(doc: InstanceType<typeof SessionRequest>): Record<string, unknown> {
  const base: Record<string, unknown> = {
    id: doc._id.toString(),
    learnerId: doc.learnerId.toString(),
    tutorProfileId: doc.tutorProfileId.toString(),
    subjectId: doc.subjectId.toString(),
    startAt: doc.startAt.toISOString(),
    endAt: doc.endAt.toISOString(),
    timeZone: doc.timeZone,
    status: doc.status,
    expiresAt: doc.expiresAt.toISOString(),
    createdAt: (doc as unknown as { createdAt: Date }).createdAt.toISOString(),
    updatedAt: (doc as unknown as { updatedAt: Date }).updatedAt.toISOString(),
  };
  if (doc.counterProposal) {
    base.counterProposal = {
      startAt: doc.counterProposal.startAt.toISOString(),
      endAt: doc.counterProposal.endAt.toISOString(),
      timeZone: doc.counterProposal.timeZone,
    };
  }
  if (doc.sessionId) {
    base.sessionId = doc.sessionId.toString();
  }
  if (doc.rejectionReason) {
    base.rejectionReason = doc.rejectionReason;
  }
  return base;
}

/** Serializes a Session document to a public response shape. */
function sessionResponse(doc: InstanceType<typeof Session>): Record<string, unknown> {
  return {
    id: doc._id.toString(),
    requestId: doc.requestId.toString(),
    learnerId: doc.learnerId.toString(),
    tutorProfileId: doc.tutorProfileId.toString(),
    subjectId: doc.subjectId.toString(),
    startAt: doc.startAt.toISOString(),
    endAt: doc.endAt.toISOString(),
    timeZone: doc.timeZone,
    status: doc.status,
    createdAt: (doc as unknown as { createdAt: Date }).createdAt.toISOString(),
    updatedAt: (doc as unknown as { updatedAt: Date }).updatedAt.toISOString(),
  };
}

// ---------------------------------------------------------------------------
// Timezone & availability helpers
// ---------------------------------------------------------------------------

function getLocalParts(
  date: Date,
  timeZone: string,
): { date: string; time: string; dayOfWeek: number } {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    weekday: 'long',
    hour12: false,
  }).formatToParts(date);

  const map = new Map(parts.map(({ type, value }) => [type, value]));
  const rawHour = map.get('hour') ?? '00';
  const hour = rawHour === '24' ? '00' : rawHour.padStart(2, '0');
  const minute = (map.get('minute') ?? '00').padStart(2, '0');
  const weekdayName = (map.get('weekday') ?? '').toLowerCase();
  const dayOfWeek = WEEKDAY_NAMES.indexOf(weekdayName as (typeof WEEKDAY_NAMES)[number]);

  return {
    date: `${map.get('year')}-${map.get('month')}-${map.get('day')}`,
    time: `${hour}:${minute}`,
    dayOfWeek,
  };
}

/**
 * Converts a local calendar date (`YYYY-MM-DD`) and local time (`HH:mm`) in the
 * given IANA timeZone into a UTC Date.
 */
function localDateTimeToUtc(dateStr: string, timeStr: string, timeZone: string): Date {
  const targetUtcMs = Date.parse(`${dateStr}T${timeStr}:00Z`);
  // Initial guess: treat local as UTC, then adjust by the timezone offset at that instant.
  let guess = new Date(targetUtcMs);
  for (let i = 0; i < 2; i += 1) {
    const parts = new Intl.DateTimeFormat('en-CA', {
      timeZone,
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
      second: '2-digit',
      hour12: false,
    }).formatToParts(guess);
    const map = new Map(parts.map(({ type, value }) => [type, value]));
    const rawHour = map.get('hour') ?? '00';
    const hour = rawHour === '24' ? '00' : rawHour.padStart(2, '0');
    const actualLocalMs = Date.parse(
      `${map.get('year')}-${map.get('month')}-${map.get('day')}T${hour}:${map.get('minute')}:${map.get('second')}Z`,
    );
    const diff = targetUtcMs - actualLocalMs;
    if (diff === 0) break;
    guess = new Date(guess.getTime() + diff);
  }
  return guess;
}

/**
 * Returns true if the proposed UTC interval [startAt, endAt) falls within at least
 * one recurring availability window (evaluated in that window's local timeZone) and
 * does not overlap any dated availability exception (evaluated in the exception's
 * local timeZone).
 */
async function isTutorAvailableForInterval(
  tutorProfileId: Types.ObjectId,
  startAt: Date,
  endAt: Date,
  session?: mongoose.ClientSession,
): Promise<boolean> {
  const availQuery = RecurringAvailability.find({ tutorProfileId });
  if (session) availQuery.session(session);
  const windows = await availQuery.lean();
  if (windows.length === 0) return false;

  // Check if at least one recurring window covers [startAt, endAt) in the window's timeZone.
  const endInclusive = new Date(endAt.getTime() - 1);
  let coveredByWindow = false;
  for (const w of windows) {
    const localStart = getLocalParts(startAt, w.timeZone);
    const localEndInclusive = getLocalParts(endInclusive, w.timeZone);
    if (localStart.date !== localEndInclusive.date) continue;
    if (localStart.dayOfWeek !== w.dayOfWeek) continue;

    // For exact endAt at 00:00 of next day, endTime would be '24:00'; otherwise use getLocalParts(endAt).
    const localEnd = getLocalParts(endAt, w.timeZone);
    const endTimeStr = localEnd.date !== localStart.date && localEnd.time === '00:00' ? '24:00' : localEnd.time;
    if (w.startTime <= localStart.time && endTimeStr <= w.endTime) {
      coveredByWindow = true;
      break;
    }
  }
  if (!coveredByWindow) return false;

  // Subtract dated exceptions in each exception's local timeZone.
  const exceptionsQuery = AvailabilityException.find({ tutorProfileId });
  if (session) exceptionsQuery.session(session);
  const exceptions = await exceptionsQuery.lean();

  for (const ex of exceptions) {
    if (ex.kind === 'BLOCK_DAY') {
      const startLocal = getLocalParts(startAt, ex.timeZone).date;
      const endLocal = getLocalParts(endInclusive, ex.timeZone).date;
      if (ex.date >= startLocal && ex.date <= endLocal) {
        return false;
      }
    } else if (ex.kind === 'BLOCK_TIME' && ex.startTime && ex.endTime) {
      const blockStart = localDateTimeToUtc(ex.date, ex.startTime, ex.timeZone);
      const blockEnd = localDateTimeToUtc(ex.date, ex.endTime, ex.timeZone);
      if (blockStart < endAt && startAt < blockEnd) {
        return false;
      }
    }
  }

  return true;
}

/**
 * Checks whether there is a conflicting UPCOMING session for the tutor.
 * Overlap rule: A.start < B.end && B.start < A.end (adjacent sessions do not conflict).
 */
async function hasUpcomingConflict(
  tutorProfileId: Types.ObjectId,
  startAt: Date,
  endAt: Date,
  session: mongoose.ClientSession,
): Promise<boolean> {
  const conflict = await Session.exists({
    tutorProfileId,
    status: 'UPCOMING',
    startAt: { $lt: endAt },
    endAt: { $gt: startAt },
  }).session(session);
  return Boolean(conflict);
}

// ---------------------------------------------------------------------------
// Tutor eligibility
// ---------------------------------------------------------------------------

async function isTutorEligibleWithSubject(
  tutorProfileId: Types.ObjectId,
  subjectId: Types.ObjectId,
  session?: mongoose.ClientSession,
): Promise<{ profile: NonNullable<Awaited<ReturnType<typeof TutorProfile.findOne>>>; ownerUniversityId: Types.ObjectId | null } | null> {
  const profileQuery = TutorProfile.findOne({ _id: tutorProfileId, status: 'ACTIVE' });
  if (session) profileQuery.session(session);
  const profile = await profileQuery.lean();
  if (!profile || profile.bio.trim().length === 0) return null;

  const ownerQuery = User.findById(profile.userId).select('universityId');
  if (session) ownerQuery.session(session);
  const owner = await ownerQuery.lean();
  if (!owner) return null;

  if (!profile.subjectIds.some((id) => id.equals(subjectId))) return null;

  const subjectQuery = Subject.exists({
    _id: subjectId,
    isActive: true,
    universityId: { $in: scopedUniversityIds(owner.universityId) },
  });
  if (session) subjectQuery.session(session);
  if (!(await subjectQuery)) return null;

  const availQuery = RecurringAvailability.exists({ tutorProfileId });
  if (session) availQuery.session(session);
  if (!(await availQuery)) return null;

  return {
    profile: profile as unknown as NonNullable<Awaited<ReturnType<typeof TutorProfile.findOne>>>,
    ownerUniversityId: owner.universityId ?? null,
  };
}

// ---------------------------------------------------------------------------
// Expiry persistence helper
// ---------------------------------------------------------------------------

async function expireIfNeeded(
  doc: InstanceType<typeof SessionRequest>,
  session?: mongoose.ClientSession,
): Promise<boolean> {
  if (!isExpiredByTime(doc.status, doc.expiresAt, proposedStartOf(doc))) return false;
  doc.status = 'EXPIRED';
  await doc.save({ session: session ?? null });
  return true;
}

// ---------------------------------------------------------------------------
// Participant check
// ---------------------------------------------------------------------------

async function findRequestAsParticipant(
  requestId: string,
  userId: string,
): Promise<InstanceType<typeof SessionRequest>> {
  if (!Types.ObjectId.isValid(requestId)) throw notFound();
  const doc = await SessionRequest.findById(requestId);
  if (!doc) throw notFound();

  const tutorProfile = await TutorProfile.findById(doc.tutorProfileId).select('userId').lean();
  const isTutor = tutorProfile?.userId.toString() === userId;
  const isLearner = doc.learnerId.toString() === userId;

  if (!isLearner && !isTutor) throw notFound();
  return doc;
}

// ---------------------------------------------------------------------------
// CREATE
// ---------------------------------------------------------------------------

export async function createSessionRequest(
  claims: AuthClaims,
  input: CreateSessionRequestInput,
  pushDispatcher?: NotificationPushDispatcher,
): Promise<Record<string, unknown>> {
  const learnerId = new Types.ObjectId(claims.sub);
  const tutorProfileId = new Types.ObjectId(input.tutorProfileId);
  const subjectId = new Types.ObjectId(input.subjectId);

  const learner = await User.findById(learnerId).select('_id').lean();
  if (!learner) throw unauthorized();

  // Only published ACTIVE profiles are visible to learners across universities.
  const profile = await TutorProfile.findOne({ _id: tutorProfileId, status: 'ACTIVE' }).lean();
  if (!profile) throw notFound('Tutor profile not found.');

  const tutorOwner = await User.findById(profile.userId).select('universityId').lean();
  if (!tutorOwner) throw notFound('Tutor profile not found.');

  // Reject self-requests
  if (profile.userId.toString() === claims.sub) {
    throw validationError('tutorProfileId', 'You cannot request a session with yourself.');
  }

  // Validate tutor eligibility (non-empty bio, active in-scope subject, recurring availability)
  if (profile.bio.trim().length === 0) {
    throw validationError('tutorProfileId', 'The tutor is not eligible for new session requests.');
  }

  if (!profile.subjectIds.some((id) => id.equals(subjectId))) {
    throw validationError('subjectId', 'The subject is not associated with this tutor profile.');
  }

  const subjectValid = await Subject.exists({
    _id: subjectId,
    isActive: true,
    universityId: { $in: scopedUniversityIds(tutorOwner.universityId) },
  });
  if (!subjectValid) {
    throw validationError('subjectId', 'The subject must be active and within the tutor scope.');
  }

  // Validate proposed interval against tutor availability and exceptions
  const available = await isTutorAvailableForInterval(tutorProfileId, input.startAt, input.endAt);
  if (!available) {
    throw validationError(
      'startAt',
      "The proposed interval does not fall within the tutor's available schedule.",
    );
  }

  const expiresAt = new Date(Date.now() + 48 * 60 * 60 * 1000);

  let doc: InstanceType<typeof SessionRequest> | undefined;
  let notificationIds: Types.ObjectId[] = [];
  const mongoSession = await mongoose.startSession();
  try {
    await mongoSession.withTransaction(async () => {
      notificationIds = [];
      const [created] = await SessionRequest.create([{
        learnerId,
        tutorProfileId,
        subjectId,
        startAt: input.startAt,
        endAt: input.endAt,
        timeZone: input.timeZone,
        status: 'PENDING',
        expiresAt,
      }], { session: mongoSession });
      if (!created) throw new Error('Session request creation completed without a document.');
      doc = created;
      notificationIds = await recordNotificationEvent(
        [profile.userId],
        'SESSION_REQUEST_CREATED',
        'SESSION_REQUEST',
        created._id,
        created._id,
        mongoSession,
      );
    });
  } finally {
    await mongoSession.endSession();
  }
  if (!doc) throw new Error('Session request creation completed without a result.');
  await dispatchNotificationsAfterCommit(notificationIds, pushDispatcher);
  return requestResponse(doc);
}

// ---------------------------------------------------------------------------
// LIST
// ---------------------------------------------------------------------------

export async function listSessionRequests(
  claims: AuthClaims,
  query: ListSessionRequestsQuery,
): Promise<Record<string, unknown>> {
  const userId = new Types.ObjectId(claims.sub);
  const ownProfile = await TutorProfile.findOne({ userId }).select('_id').lean();

  const participantOr: object[] = [{ learnerId: userId }];
  if (ownProfile) {
    participantOr.push({ tutorProfileId: ownProfile._id });
  }

  const baseFilter: Record<string, unknown> = { $or: participantOr };

  if (query.role === 'learner') {
    delete baseFilter.$or;
    Object.assign(baseFilter, { learnerId: userId });
  } else if (query.role === 'tutor') {
    if (!ownProfile) {
      return paginatedList([], { page: query.page, limit: query.limit }, 0);
    }
    delete baseFilter.$or;
    Object.assign(baseFilter, { tutorProfileId: ownProfile._id });
  }

  if (query.status) {
    baseFilter.status = query.status;
  }

  const skip = paginationOffset({ page: query.page, limit: query.limit });
  const [items, total] = await Promise.all([
    SessionRequest.find(baseFilter)
      .sort({ createdAt: -1, _id: -1 })
      .skip(skip)
      .limit(query.limit)
      .lean(),
    SessionRequest.countDocuments(baseFilter),
  ]);

  return paginatedList(
    items.map((doc) => requestResponse(doc as unknown as InstanceType<typeof SessionRequest>)),
    { page: query.page, limit: query.limit },
    total,
  );
}

// ---------------------------------------------------------------------------
// GET BY ID
// ---------------------------------------------------------------------------

export async function getSessionRequestById(
  claims: AuthClaims,
  requestId: string,
): Promise<Record<string, unknown>> {
  const doc = await findRequestAsParticipant(requestId, claims.sub);
  return requestResponse(doc);
}

// ---------------------------------------------------------------------------
// ACCEPT (tutor accepts PENDING request)
// ---------------------------------------------------------------------------

export async function acceptSessionRequest(
  claims: AuthClaims,
  requestId: string,
  pushDispatcher?: NotificationPushDispatcher,
): Promise<Record<string, unknown>> {
  if (!Types.ObjectId.isValid(requestId)) throw notFound();

  // Pre-flight lookup to identify tutorProfileId for serializing lock.
  const preDoc = await SessionRequest.findById(requestId).select('tutorProfileId').lean();
  if (!preDoc) throw notFound();

  let sessionDoc: InstanceType<typeof Session> | null = null;
  let notificationIds: Types.ObjectId[] = [];

  const mongoSession = await mongoose.startSession();
  try {
    await mongoSession.withTransaction(async () => {
      notificationIds = [];
      // Serialize competing acceptances for the same tutor via TutorProfile write lock.
      const lock = await TutorProfile.updateOne(
        { _id: preDoc.tutorProfileId },
        { $inc: { __v: 1 }, $set: { updatedAt: new Date() } },
        { session: mongoSession },
      );
      if (lock.matchedCount !== 1) {
        throw invalidTransition('Tutor is no longer eligible for new sessions.');
      }

      const doc = await SessionRequest.findById(requestId).session(mongoSession);
      if (!doc) throw notFound();

      const tutorProfile = await TutorProfile.findById(doc.tutorProfileId)
        .select('userId')
        .session(mongoSession)
        .lean();
      const isTutor = tutorProfile?.userId.toString() === claims.sub;
      const isLearner = doc.learnerId.toString() === claims.sub;
      if (!isLearner && !isTutor) throw notFound();
      if (!isTutor) throw forbidden('Only the targeted tutor can accept this request.');

      // Check expiry (transaction aborts on throw, so persist EXPIRED in catch below)
      if (isExpiredByTime(doc.status, doc.expiresAt, doc.startAt)) {
        throw requestExpired();
      }

      if (doc.status !== 'PENDING') {
        throw invalidTransition(`Only PENDING requests can be accepted (current status: ${doc.status}).`);
      }

      // Recheck tutor eligibility & availability inside transaction
      const eligible = await isTutorEligibleWithSubject(doc.tutorProfileId, doc.subjectId, mongoSession);
      if (!eligible) {
        throw new ApiError(409, INVALID_TRANSITION_CODE, 'Tutor is no longer eligible for new sessions.');
      }

      const intervalStart = doc.startAt;
      const intervalEnd = doc.endAt;

      const available = await isTutorAvailableForInterval(
        doc.tutorProfileId,
        intervalStart,
        intervalEnd,
        mongoSession,
      );
      if (!available) {
        throw new ApiError(
          409,
          INVALID_TRANSITION_CODE,
          'The tutor is no longer available at the proposed time.',
        );
      }

      // Check for conflicting UPCOMING sessions (A.start < B.end && B.start < A.end)
      if (await hasUpcomingConflict(doc.tutorProfileId, intervalStart, intervalEnd, mongoSession)) {
        throw slotConflict();
      }

      const [created] = await Session.create(
        [
          {
            requestId: doc._id,
            learnerId: doc.learnerId,
            tutorProfileId: doc.tutorProfileId,
            subjectId: doc.subjectId,
            startAt: intervalStart,
            endAt: intervalEnd,
            timeZone: doc.timeZone,
            status: 'UPCOMING',
          },
        ],
        { session: mongoSession },
      );
      if (!created) throw new Error('Session creation completed without a document.');
      sessionDoc = created;

      doc.status = 'ACCEPTED';
      doc.sessionId = created._id;
      await doc.save({ session: mongoSession });
      notificationIds.push(
        ...await recordNotificationEvent(
          [doc.learnerId],
          'SESSION_REQUEST_ACCEPTED',
          'SESSION_REQUEST',
          doc._id,
          doc._id,
          mongoSession,
        ),
      );

      // Atomically reject conflicting PENDING requests for the same tutor
      const conflictingRequests = await SessionRequest.find({
        _id: { $ne: doc._id },
        tutorProfileId: doc.tutorProfileId,
        status: 'PENDING',
        startAt: { $lt: intervalEnd },
        endAt: { $gt: intervalStart },
      }).select('_id learnerId').session(mongoSession).lean();
      await SessionRequest.updateMany(
        {
          _id: { $ne: doc._id },
          tutorProfileId: doc.tutorProfileId,
          status: 'PENDING',
          startAt: { $lt: intervalEnd },
          endAt: { $gt: intervalStart },
        },
        { $set: { status: 'REJECTED', rejectionReason: SYSTEM_REJECTION_REASON_SLOT_BOOKED } },
        { session: mongoSession },
      );
      for (const conflicting of conflictingRequests) {
        notificationIds.push(
          ...await recordNotificationEvent(
            [conflicting.learnerId],
            'SESSION_REQUEST_REJECTED',
            'SESSION_REQUEST',
            conflicting._id,
            conflicting._id,
            mongoSession,
          ),
        );
      }
    });
  } catch (error) {
    if (error instanceof ApiError && error.code === EXPIRY_CODE) {
      await SessionRequest.updateOne(
        { _id: requestId, status: { $in: ['PENDING', 'COUNTER_PROPOSED'] } },
        { $set: { status: 'EXPIRED' } },
      );
    }
    if (isDuplicateKeyError(error)) {
      throw invalidTransition('This session request has already been accepted.');
    }
    throw error;
  } finally {
    await mongoSession.endSession();
  }

  if (!sessionDoc) throw new Error('Acceptance completed without a session.');
  await dispatchNotificationsAfterCommit(notificationIds, pushDispatcher);
  return sessionResponse(sessionDoc);
}

// ---------------------------------------------------------------------------
// REJECT (tutor rejects PENDING request)
// ---------------------------------------------------------------------------

export async function rejectSessionRequest(
  claims: AuthClaims,
  requestId: string,
  pushDispatcher?: NotificationPushDispatcher,
): Promise<Record<string, unknown>> {
  const doc = await findRequestAsParticipant(requestId, claims.sub);

  const tutorProfile = await TutorProfile.findById(doc.tutorProfileId).select('userId').lean();
  if (tutorProfile?.userId.toString() !== claims.sub) {
    throw forbidden('Only the targeted tutor can reject this request.');
  }

  if (await expireIfNeeded(doc)) throw requestExpired();
  if (doc.status !== 'PENDING') {
    throw invalidTransition(`Only PENDING requests can be rejected (current status: ${doc.status}).`);
  }

  const mongoSession = await mongoose.startSession();
  let notificationIds: Types.ObjectId[] = [];
  try {
    await mongoSession.withTransaction(async () => {
      notificationIds = [];
      const current = await SessionRequest.findById(requestId).session(mongoSession);
      if (!current || current.status !== 'PENDING') throw invalidTransition('Only PENDING requests can be rejected.');
      current.status = 'REJECTED';
      await current.save({ session: mongoSession });
      notificationIds = await recordNotificationEvent(
        [current.learnerId],
        'SESSION_REQUEST_REJECTED',
        'SESSION_REQUEST',
        current._id,
        current._id,
        mongoSession,
      );
      doc.set(current.toObject());
    });
  } finally {
    await mongoSession.endSession();
  }
  await dispatchNotificationsAfterCommit(notificationIds, pushDispatcher);
  return requestResponse(doc);
}

// ---------------------------------------------------------------------------
// COUNTER-PROPOSE (tutor proposes a different time)
// ---------------------------------------------------------------------------

export async function counterProposeSessionRequest(
  claims: AuthClaims,
  requestId: string,
  input: CounterProposalInput,
  pushDispatcher?: NotificationPushDispatcher,
): Promise<Record<string, unknown>> {
  const doc = await findRequestAsParticipant(requestId, claims.sub);

  const tutorProfile = await TutorProfile.findById(doc.tutorProfileId).select('userId').lean();
  if (tutorProfile?.userId.toString() !== claims.sub) {
    throw forbidden('Only the targeted tutor can counter-propose.');
  }

  if (await expireIfNeeded(doc)) throw requestExpired();
  if (doc.status !== 'PENDING') {
    throw invalidTransition(
      `Only PENDING requests can receive a counter-proposal (current status: ${doc.status}).`,
    );
  }

  const available = await isTutorAvailableForInterval(
    doc.tutorProfileId,
    input.startAt,
    input.endAt,
  );
  if (!available) {
    throw validationError(
      'startAt',
      "The counter-proposed interval does not fall within the tutor's available schedule.",
    );
  }

  // Do NOT extend expiresAt — keep the original 48 h deadline
  const mongoSession = await mongoose.startSession();
  let notificationIds: Types.ObjectId[] = [];
  try {
    await mongoSession.withTransaction(async () => {
      notificationIds = [];
      const current = await SessionRequest.findById(requestId).session(mongoSession);
      if (!current || current.status !== 'PENDING') throw invalidTransition('Only PENDING requests can receive a counter-proposal.');
      current.status = 'COUNTER_PROPOSED';
      current.counterProposal = { startAt: input.startAt, endAt: input.endAt, timeZone: input.timeZone };
      await current.save({ session: mongoSession });
      notificationIds = await recordNotificationEvent(
        [current.learnerId],
        'SESSION_REQUEST_COUNTER_PROPOSED',
        'SESSION_REQUEST',
        current._id,
        current._id,
        mongoSession,
      );
      doc.set(current.toObject());
    });
  } finally {
    await mongoSession.endSession();
  }
  await dispatchNotificationsAfterCommit(notificationIds, pushDispatcher);
  return requestResponse(doc);
}

// ---------------------------------------------------------------------------
// ACCEPT-COUNTER-PROPOSAL (learner accepts the tutor's counter-proposal)
// ---------------------------------------------------------------------------

export async function acceptCounterProposal(
  claims: AuthClaims,
  requestId: string,
  pushDispatcher?: NotificationPushDispatcher,
): Promise<Record<string, unknown>> {
  if (!Types.ObjectId.isValid(requestId)) throw notFound();

  const preDoc = await SessionRequest.findById(requestId).select('tutorProfileId').lean();
  if (!preDoc) throw notFound();

  let sessionDoc: InstanceType<typeof Session> | null = null;
  let notificationIds: Types.ObjectId[] = [];

  const mongoSession = await mongoose.startSession();
  try {
    await mongoSession.withTransaction(async () => {
      notificationIds = [];
      // Serialize competing acceptances for the same tutor via TutorProfile write lock.
      const lock = await TutorProfile.updateOne(
        { _id: preDoc.tutorProfileId },
        { $inc: { __v: 1 }, $set: { updatedAt: new Date() } },
        { session: mongoSession },
      );
      if (lock.matchedCount !== 1) {
        throw invalidTransition('Tutor is no longer eligible for new sessions.');
      }

      const doc = await SessionRequest.findById(requestId).session(mongoSession);
      if (!doc) throw notFound();

      const tutorProfile = await TutorProfile.findById(doc.tutorProfileId)
        .select('userId')
        .session(mongoSession)
        .lean();
      const isTutor = tutorProfile?.userId.toString() === claims.sub;
      const isLearner = doc.learnerId.toString() === claims.sub;
      if (!isLearner && !isTutor) throw notFound();
      if (!isLearner) throw forbidden('Only the original learner can accept a counter-proposal.');

      const counterStart = doc.counterProposal?.startAt ?? doc.startAt;
      if (isExpiredByTime(doc.status, doc.expiresAt, counterStart)) {
        throw requestExpired();
      }

      if (doc.status !== 'COUNTER_PROPOSED') {
        throw invalidTransition(
          `Only COUNTER_PROPOSED requests can be accepted by the learner (current status: ${doc.status}).`,
        );
      }

      if (!doc.counterProposal) {
        throw new ApiError(500, 'INTERNAL_SERVER_ERROR', 'Counter-proposal data is missing.');
      }

      const intervalStart = doc.counterProposal.startAt;
      const intervalEnd = doc.counterProposal.endAt;
      const tz = doc.counterProposal.timeZone;

      const eligible = await isTutorEligibleWithSubject(doc.tutorProfileId, doc.subjectId, mongoSession);
      if (!eligible) {
        throw new ApiError(409, INVALID_TRANSITION_CODE, 'Tutor is no longer eligible for new sessions.');
      }

      const available = await isTutorAvailableForInterval(
        doc.tutorProfileId,
        intervalStart,
        intervalEnd,
        mongoSession,
      );
      if (!available) {
        throw new ApiError(
          409,
          INVALID_TRANSITION_CODE,
          'The tutor is no longer available at the counter-proposed time.',
        );
      }

      if (await hasUpcomingConflict(doc.tutorProfileId, intervalStart, intervalEnd, mongoSession)) {
        throw slotConflict();
      }

      const [created] = await Session.create(
        [
          {
            requestId: doc._id,
            learnerId: doc.learnerId,
            tutorProfileId: doc.tutorProfileId,
            subjectId: doc.subjectId,
            startAt: intervalStart,
            endAt: intervalEnd,
            timeZone: tz,
            status: 'UPCOMING',
          },
        ],
        { session: mongoSession },
      );
      if (!created) throw new Error('Session creation completed without a document.');
      sessionDoc = created;

      doc.status = 'ACCEPTED';
      doc.sessionId = created._id;
      await doc.save({ session: mongoSession });
      notificationIds.push(
        ...await recordNotificationEvent(
          [tutorProfile!.userId],
          'SESSION_COUNTER_PROPOSAL_ACCEPTED',
          'SESSION',
          created._id,
          doc._id,
          mongoSession,
        ),
      );

      // Atomically reject conflicting PENDING requests for the same tutor
      const conflictingRequests = await SessionRequest.find({
        _id: { $ne: doc._id },
        tutorProfileId: doc.tutorProfileId,
        status: 'PENDING',
        startAt: { $lt: intervalEnd },
        endAt: { $gt: intervalStart },
      }).select('_id learnerId').session(mongoSession).lean();
      await SessionRequest.updateMany(
        {
          _id: { $ne: doc._id },
          tutorProfileId: doc.tutorProfileId,
          status: 'PENDING',
          startAt: { $lt: intervalEnd },
          endAt: { $gt: intervalStart },
        },
        { $set: { status: 'REJECTED', rejectionReason: SYSTEM_REJECTION_REASON_SLOT_BOOKED } },
        { session: mongoSession },
      );
      for (const conflicting of conflictingRequests) {
        notificationIds.push(
          ...await recordNotificationEvent(
            [conflicting.learnerId],
            'SESSION_REQUEST_REJECTED',
            'SESSION_REQUEST',
            conflicting._id,
            conflicting._id,
            mongoSession,
          ),
        );
      }
    });
  } catch (error) {
    if (error instanceof ApiError && error.code === EXPIRY_CODE) {
      await SessionRequest.updateOne(
        { _id: requestId, status: { $in: ['PENDING', 'COUNTER_PROPOSED'] } },
        { $set: { status: 'EXPIRED' } },
      );
    }
    if (isDuplicateKeyError(error)) {
      throw invalidTransition('This session request has already been accepted.');
    }
    throw error;
  } finally {
    await mongoSession.endSession();
  }

  if (!sessionDoc) throw new Error('Counter-proposal acceptance completed without a session.');
  await dispatchNotificationsAfterCommit(notificationIds, pushDispatcher);
  return sessionResponse(sessionDoc);
}

// ---------------------------------------------------------------------------
// CANCEL (learner cancels PENDING or COUNTER_PROPOSED)
// ---------------------------------------------------------------------------

export async function cancelSessionRequest(
  claims: AuthClaims,
  requestId: string,
): Promise<Record<string, unknown>> {
  const doc = await findRequestAsParticipant(requestId, claims.sub);

  if (doc.learnerId.toString() !== claims.sub) {
    throw forbidden('Only the original learner can cancel this request.');
  }

  if (await expireIfNeeded(doc)) throw requestExpired();
  if (doc.status !== 'PENDING' && doc.status !== 'COUNTER_PROPOSED') {
    throw invalidTransition(
      `Only PENDING or COUNTER_PROPOSED requests can be cancelled (current status: ${doc.status}).`,
    );
  }

  const mongoSession = await mongoose.startSession();
  try {
    await mongoSession.withTransaction(async () => {
      const current = await SessionRequest.findById(requestId).session(mongoSession);
      if (!current || (current.status !== 'PENDING' && current.status !== 'COUNTER_PROPOSED')) {
        throw invalidTransition('Only PENDING or COUNTER_PROPOSED requests can be cancelled.');
      }
      current.status = 'CANCELLED';
      await current.save({ session: mongoSession });
      doc.set(current.toObject());
    });
  } finally {
    await mongoSession.endSession();
  }
  return requestResponse(doc);
}

// ---------------------------------------------------------------------------
// EXPIRY WORKER
// ---------------------------------------------------------------------------

/**
 * Marks all eligible PENDING and COUNTER_PROPOSED requests as EXPIRED.
 * Safe to run repeatedly (idempotent) and preserves request history.
 */
export async function runExpiryWorker(): Promise<{ expired: number }> {
  const now = new Date();

  const result = await SessionRequest.updateMany(
    {
      status: { $in: ['PENDING', 'COUNTER_PROPOSED'] },
      $or: [
        { expiresAt: { $lte: now } },
        { status: 'PENDING', startAt: { $lte: now } },
        { status: 'COUNTER_PROPOSED', 'counterProposal.startAt': { $lte: now } },
      ],
    },
    { $set: { status: 'EXPIRED' } },
  );

  return { expired: result.modifiedCount };
}
