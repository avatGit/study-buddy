import mongoose, { Types } from 'mongoose';
import { ApiError } from '../../common/api-error.js';
import { paginatedList, paginationOffset } from '../../common/pagination.js';
import type { AuthClaims } from '../auth/auth.types.js';
import { Dispute } from '../disputes/models/dispute.js';
import { Session } from '../session-requests/models/session.js';
import { TutorProfile } from '../tutors/models/tutor-profile.js';
import { User } from '../auth/models/user.js';
import { Subject } from '../subjects/models/subject.js';
import {
  dispatchNotificationsAfterCommit,
  recordNotificationEvent,
  type NotificationPushDispatcher,
} from '../notifications/notification.service.js';
import type {
  CancelSessionInput,
  CompleteSessionInput,
  ListSessionsQuery,
  OpenDisputeInput,
} from './session.schemas.js';

const INVALID_TRANSITION_CODE = 'INVALID_STATE_TRANSITION';
const DISPUTE_WINDOW_EXPIRED_CODE = 'DISPUTE_WINDOW_EXPIRED';
const DISPUTE_ALREADY_OPEN_CODE = 'DISPUTE_ALREADY_OPEN';
const CONTEST_HELD_WINDOW_MS = 48 * 60 * 60 * 1000;

function notFound(message = 'Session not found.'): ApiError {
  return new ApiError(404, 'NOT_FOUND', message);
}

function forbidden(message = 'You are not authorized to perform this action.'): ApiError {
  return new ApiError(403, 'FORBIDDEN', message);
}

function invalidTransition(message: string): ApiError {
  return new ApiError(409, INVALID_TRANSITION_CODE, message);
}

function isDuplicateKeyError(error: unknown): boolean {
  return typeof error === 'object' && error !== null && 'code' in error && error.code === 11000;
}

export function serializeSession(doc: {
  _id: Types.ObjectId;
  requestId: Types.ObjectId;
  learnerId: Types.ObjectId;
  tutorProfileId: Types.ObjectId;
  subjectId: Types.ObjectId;
  startAt: Date;
  endAt: Date;
  timeZone: string;
  status: string;
  completedAt?: Date | undefined;
  cancelledBy?: Types.ObjectId | undefined;
  cancelledAt?: Date | undefined;
  cancellationReason?: string | undefined;
  createdAt?: Date;
  updatedAt?: Date;
  tutorFullName?: string | null | undefined;
  learnerFullName?: string | null | undefined;
  subjectName?: string | null | undefined;
}): Record<string, unknown> {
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
    ...(doc.tutorFullName ? { tutorFullName: doc.tutorFullName } : {}),
    ...(doc.learnerFullName ? { learnerFullName: doc.learnerFullName } : {}),
    ...(doc.subjectName ? { subjectName: doc.subjectName } : {}),
    ...(doc.completedAt ? { completedAt: doc.completedAt.toISOString() } : {}),
    ...(doc.cancelledBy ? { cancelledBy: doc.cancelledBy.toString() } : {}),
    ...(doc.cancelledAt ? { cancelledAt: doc.cancelledAt.toISOString() } : {}),
    ...(doc.cancellationReason ? { cancellationReason: doc.cancellationReason } : {}),
    ...(doc.createdAt ? { createdAt: doc.createdAt.toISOString() } : {}),
    ...(doc.updatedAt ? { updatedAt: doc.updatedAt.toISOString() } : {}),
  };
}

export function serializeDispute(doc: {
  _id: Types.ObjectId;
  sessionId: Types.ObjectId;
  openedBy: Types.ObjectId;
  type: string;
  reason: string;
  status: string;
  priorSessionStatus: string;
  priorCompletedAt?: Date | undefined;
  resolution?:
    | {
        outcome: string;
        rationale: string;
        resolvedBy: Types.ObjectId;
        resolvedAt: Date;
      }
    | undefined;
  createdAt?: Date;
  updatedAt?: Date;
}): Record<string, unknown> {
  return {
    id: doc._id.toString(),
    sessionId: doc.sessionId.toString(),
    openedBy: doc.openedBy.toString(),
    type: doc.type,
    reason: doc.reason,
    status: doc.status,
    priorSessionStatus: doc.priorSessionStatus,
    ...(doc.priorCompletedAt ? { priorCompletedAt: doc.priorCompletedAt.toISOString() } : {}),
    ...(doc.resolution
      ? {
          resolution: {
            outcome: doc.resolution.outcome,
            rationale: doc.resolution.rationale,
            resolvedBy: doc.resolution.resolvedBy.toString(),
            resolvedAt: doc.resolution.resolvedAt.toISOString(),
          },
        }
      : {}),
    ...(doc.createdAt ? { createdAt: doc.createdAt.toISOString() } : {}),
    ...(doc.updatedAt ? { updatedAt: doc.updatedAt.toISOString() } : {}),
  };
}

export async function resolveParticipantSession(
  sessionId: string,
  userId: string,
  mongoSession?: mongoose.ClientSession,
) {
  if (!Types.ObjectId.isValid(sessionId)) throw notFound();

  const query = Session.findById(sessionId);
  if (mongoSession) query.session(mongoSession);
  const doc = await query;
  if (!doc) throw notFound();

  const profileQuery = TutorProfile.findById(doc.tutorProfileId).select('userId');
  if (mongoSession) profileQuery.session(mongoSession);
  const tutorProfile = await profileQuery.lean();

  const isLearner = doc.learnerId.toString() === userId;
  const isTutor = tutorProfile?.userId.toString() === userId;
  if (!isLearner && !isTutor) throw notFound();

  return { doc, isLearner, isTutor };
}

export async function listSessions(
  claims: AuthClaims,
  query: ListSessionsQuery,
): Promise<Record<string, unknown>> {
  const userId = new Types.ObjectId(claims.sub);
  const ownProfile = await TutorProfile.findOne({ userId }).select('_id').lean();

  const filter: Record<string, unknown> = {};
  if (query.role === 'learner') {
    filter.learnerId = userId;
  } else if (query.role === 'tutor') {
    if (!ownProfile) {
      return paginatedList([], { page: query.page, limit: query.limit }, 0);
    }
    filter.tutorProfileId = ownProfile._id;
  } else {
    filter.$or = ownProfile
      ? [{ learnerId: userId }, { tutorProfileId: ownProfile._id }]
      : [{ learnerId: userId }];
  }

  if (query.status) {
    filter.status = query.status;
  }

  if (query.from || query.to) {
    const range: Record<string, Date> = {};
    if (query.from) range.$gte = query.from;
    if (query.to) range.$lte = query.to;
    filter.startAt = range;
  }

  const skip = paginationOffset({ page: query.page, limit: query.limit });
  const [items, total] = await Promise.all([
    Session.find(filter)
      .sort({ startAt: -1, _id: -1 })
      .skip(skip)
      .limit(query.limit)
      .lean(),
    Session.countDocuments(filter),
  ]);

  const profileIds = [...new Set(items.map((item) => item.tutorProfileId.toString()))];
  const learnerIds = [...new Set(items.map((item) => item.learnerId.toString()))];
  const subjectIds = [...new Set(items.map((item) => item.subjectId.toString()))];
  const [profiles, learners, subjects] = await Promise.all([
    TutorProfile.find({ _id: { $in: profileIds } }).select('_id userId').lean(),
    User.find({ _id: { $in: learnerIds } }).select('_id fullName').lean(),
    Subject.find({ _id: { $in: subjectIds } }).select('_id name').lean(),
  ]);
  const tutorUserIds = profiles.map((profile) => profile.userId);
  const tutors = await User.find({ _id: { $in: tutorUserIds } }).select('_id fullName').lean();
  const tutorNames = new Map(tutors.map((user) => [user._id.toString(), user.fullName]));
  const tutorByProfile = new Map(
    profiles.map((profile) => [profile._id.toString(), tutorNames.get(profile.userId.toString())]),
  );
  const learnerNames = new Map(learners.map((user) => [user._id.toString(), user.fullName]));
  const subjectNames = new Map(subjects.map((subject) => [subject._id.toString(), subject.name]));

  return paginatedList(
    items.map((item) => serializeSession({
      ...(item as Parameters<typeof serializeSession>[0]),
      tutorFullName: tutorByProfile.get(item.tutorProfileId.toString()),
      learnerFullName: learnerNames.get(item.learnerId.toString()),
      subjectName: subjectNames.get(item.subjectId.toString()),
    })),
    { page: query.page, limit: query.limit },
    total,
  );
}

export async function getSessionById(
  claims: AuthClaims,
  sessionId: string,
): Promise<Record<string, unknown>> {
  if (!Types.ObjectId.isValid(sessionId)) throw notFound();

  if (claims.role === 'ADMIN') {
    const doc = await Session.findById(sessionId).lean();
    if (!doc) throw notFound();
    return serializeSession(doc as Parameters<typeof serializeSession>[0]);
  }

  const { doc } = await resolveParticipantSession(sessionId, claims.sub);
  return serializeSession(doc.toObject() as Parameters<typeof serializeSession>[0]);
}

export async function cancelSession(
  claims: AuthClaims,
  sessionId: string,
  input: CancelSessionInput,
  pushDispatcher?: NotificationPushDispatcher,
): Promise<Record<string, unknown>> {
  let response: Record<string, unknown> | undefined;
  let notificationIds: Types.ObjectId[] = [];
  const mongoSession = await mongoose.startSession();
  try {
    await mongoSession.withTransaction(async () => {
      notificationIds = [];
      const { doc } = await resolveParticipantSession(sessionId, claims.sub, mongoSession);
      if (doc.status !== 'UPCOMING') {
        throw invalidTransition(`Only UPCOMING sessions can be cancelled (current status: ${doc.status}).`);
      }
      const now = new Date();
      if (now >= doc.endAt) throw invalidTransition('Cannot cancel a session after its scheduled end.');

      doc.status = 'CANCELLED';
      doc.cancelledBy = new Types.ObjectId(claims.sub);
      doc.cancelledAt = now;
      doc.cancellationReason = input.reason;
      await doc.save({ session: mongoSession });
      const profile = await TutorProfile.findById(doc.tutorProfileId).select('userId').session(mongoSession).lean();
      if (!profile) throw notFound();
      const otherParticipant = doc.learnerId.toString() === claims.sub ? profile.userId : doc.learnerId;
      notificationIds = await recordNotificationEvent(
        [otherParticipant],
        'SESSION_CANCELLED',
        'SESSION',
        doc._id,
        doc._id,
        mongoSession,
      );
      response = serializeSession(doc.toObject() as Parameters<typeof serializeSession>[0]);
    });
  } finally {
    await mongoSession.endSession();
  }
  if (!response) throw new Error('Session cancellation completed without a result.');
  await dispatchNotificationsAfterCommit(notificationIds, pushDispatcher);
  return response;
}

export async function completeSession(
  claims: AuthClaims,
  sessionId: string,
  input: CompleteSessionInput,
): Promise<Record<string, unknown>> {
  const { doc, isTutor } = await resolveParticipantSession(sessionId, claims.sub);
  if (!isTutor) {
    throw forbidden('Only the assigned tutor can record a session outcome.');
  }

  if (doc.status !== 'UPCOMING') {
    throw invalidTransition(`Only UPCOMING sessions can be completed (current status: ${doc.status}).`);
  }

  const now = new Date();
  if (now < doc.endAt) {
    throw invalidTransition('Cannot record a session outcome before its scheduled end.');
  }

  doc.status = input.outcome;
  if (input.outcome === 'HELD') {
    doc.completedAt = now;
  } else {
    doc.set('completedAt', undefined);
  }
  await doc.save();

  return serializeSession(doc.toObject() as Parameters<typeof serializeSession>[0]);
}

export async function openSessionDispute(
  claims: AuthClaims,
  sessionId: string,
  input: OpenDisputeInput,
  pushDispatcher?: NotificationPushDispatcher,
): Promise<Record<string, unknown>> {
  if (!Types.ObjectId.isValid(sessionId)) throw notFound();

  let createdDispute: InstanceType<typeof Dispute> | null = null;
  let notificationIds: Types.ObjectId[] = [];
  const mongoSession = await mongoose.startSession();

  try {
    await mongoSession.withTransaction(async () => {
      notificationIds = [];
      const { doc, isLearner } = await resolveParticipantSession(sessionId, claims.sub, mongoSession);
      if (!isLearner) {
        throw forbidden('Only the assigned learner can open a dispute.');
      }

      const now = new Date();

      if (doc.status === 'UPCOMING') {
        if (input.type !== 'NO_SHOW_TUTOR') {
          throw invalidTransition(
            `An UPCOMING session can only be disputed with NO_SHOW_TUTOR (received: ${input.type}).`,
          );
        }
        if (now < doc.endAt) {
          throw invalidTransition('Cannot report tutor absence before the scheduled session end.');
        }
      } else if (doc.status === 'HELD') {
        if (input.type !== 'CONTEST_HELD') {
          throw invalidTransition(
            `A HELD session can only be disputed with CONTEST_HELD (received: ${input.type}).`,
          );
        }
        if (!doc.completedAt || now.getTime() > doc.completedAt.getTime() + CONTEST_HELD_WINDOW_MS) {
          throw new ApiError(
            409,
            DISPUTE_WINDOW_EXPIRED_CODE,
            'The 48-hour window to contest a HELD outcome has expired.',
          );
        }
      } else if (doc.status === 'NO_SHOW_LEARNER') {
        if (input.type !== 'CONTEST_NO_SHOW_LEARNER') {
          throw invalidTransition(
            `A NO_SHOW_LEARNER session can only be disputed with CONTEST_NO_SHOW_LEARNER (received: ${input.type}).`,
          );
        }
      } else if (doc.status === 'DISPUTED') {
        throw new ApiError(
          409,
          DISPUTE_ALREADY_OPEN_CODE,
          'An open dispute already exists for this session.',
        );
      } else {
        throw invalidTransition(`Sessions in status ${doc.status} cannot be disputed.`);
      }

      const priorSessionStatus = doc.status;
      const priorCompletedAt = doc.completedAt;

      const [dispute] = await Dispute.create(
        [
          {
            sessionId: doc._id,
            openedBy: new Types.ObjectId(claims.sub),
            type: input.type,
            reason: input.reason,
            status: 'OPEN',
            priorSessionStatus,
            ...(priorCompletedAt ? { priorCompletedAt } : {}),
          },
        ],
        { session: mongoSession },
      );
      if (!dispute) throw new Error('Dispute creation completed without a document.');
      createdDispute = dispute;

      doc.status = 'DISPUTED';
      await doc.save({ session: mongoSession });
      const profile = await TutorProfile.findById(doc.tutorProfileId).select('userId').session(mongoSession).lean();
      if (!profile) throw notFound();
      const admins = await User.find({ role: 'ADMIN' }).select('_id').session(mongoSession).lean();
      notificationIds = await recordNotificationEvent(
        [profile.userId, ...admins.map((admin) => admin._id)],
        'DISPUTE_OPENED',
        'DISPUTE',
        dispute._id,
        dispute._id,
        mongoSession,
      );
    });
  } catch (error) {
    if (isDuplicateKeyError(error)) {
      throw new ApiError(
        409,
        DISPUTE_ALREADY_OPEN_CODE,
        'An open dispute already exists for this session.',
      );
    }
    throw error;
  } finally {
    await mongoSession.endSession();
  }

  if (!createdDispute) throw new Error('Dispute creation completed without a result.');
  await dispatchNotificationsAfterCommit(notificationIds, pushDispatcher);
  return serializeDispute(
    (createdDispute as InstanceType<typeof Dispute>).toObject() as Parameters<
      typeof serializeDispute
    >[0],
  );
}
