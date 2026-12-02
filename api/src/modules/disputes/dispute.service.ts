import mongoose, { Types } from 'mongoose';
import { ApiError } from '../../common/api-error.js';
import { paginatedList, paginationOffset } from '../../common/pagination.js';
import type { AuthClaims } from '../auth/auth.types.js';
import { User } from '../auth/models/user.js';
import { Session } from '../session-requests/models/session.js';
import { TutorProfile } from '../tutors/models/tutor-profile.js';
import {
  dispatchNotificationsAfterCommit,
  recordNotificationEvent,
  type NotificationPushDispatcher,
} from '../notifications/notification.service.js';
import { serializeDispute, serializeSession } from '../sessions/session.service.js';
import { Subject } from '../subjects/models/subject.js';
import type { ListAdminDisputesQuery, ResolveDisputeInput } from './dispute.schemas.js';
import { Dispute } from './models/dispute.js';

function assertAdmin(claims: AuthClaims): void {
  if (claims.role !== 'ADMIN') {
    throw new ApiError(403, 'FORBIDDEN', 'Administrator access is required.');
  }
}

function notFound(message = 'Dispute not found.'): ApiError {
  return new ApiError(404, 'NOT_FOUND', message);
}

export async function listAdminDisputes(
  claims: AuthClaims,
  query: ListAdminDisputesQuery,
): Promise<Record<string, unknown>> {
  assertAdmin(claims);

  const filter: Record<string, unknown> = {};
  if (query.status) {
    filter.status = query.status;
  }

  const skip = paginationOffset({ page: query.page, limit: query.limit });
  const [items, total] = await Promise.all([
    Dispute.find(filter)
      .sort({ createdAt: -1, _id: -1 })
      .skip(skip)
      .limit(query.limit)
      .lean(),
    Dispute.countDocuments(filter),
  ]);

  return paginatedList(
    items.map((doc) => serializeDispute(doc as Parameters<typeof serializeDispute>[0])),
    { page: query.page, limit: query.limit },
    total,
  );
}

export async function getAdminDisputeDetail(
  claims: AuthClaims,
  disputeId: string,
): Promise<Record<string, unknown>> {
  assertAdmin(claims);
  if (!Types.ObjectId.isValid(disputeId)) throw notFound();

  const dispute = await Dispute.findById(disputeId).lean();
  if (!dispute) throw notFound();

  const session = await Session.findById(dispute.sessionId).lean();
  if (!session) throw notFound('Associated session not found.');

  const [learner, tutorProfile, subject] = await Promise.all([
    User.findById(session.learnerId).select('fullName email').lean(),
    TutorProfile.findById(session.tutorProfileId).select('userId displayName').lean(),
    Subject.findById(session.subjectId).select('name code').lean(),
  ]);

  const tutorUser = tutorProfile
    ? await User.findById(tutorProfile.userId).select('fullName email').lean()
    : null;

  return {
    ...serializeDispute(dispute as Parameters<typeof serializeDispute>[0]),
    session: serializeSession(session as Parameters<typeof serializeSession>[0]),
    context: {
      learner: learner
        ? {
            id: learner._id.toString(),
            fullName: learner.fullName ?? null,
            email: learner.email,
          }
        : null,
      tutor: tutorProfile
        ? {
            profileId: tutorProfile._id.toString(),
            displayName: tutorProfile.displayName,
            userId: tutorProfile.userId.toString(),
            fullName: tutorUser?.fullName ?? null,
            email: tutorUser?.email ?? null,
          }
        : null,
      subject: subject
        ? {
            id: subject._id.toString(),
            name: subject.name,
            ...(subject.code ? { code: subject.code } : {}),
          }
        : null,
    },
  };
}

/** Participant view deliberately excludes the submitted reason and administrator rationale. */
export async function getParticipantDisputeDetail(
  claims: AuthClaims,
  disputeId: string,
): Promise<Record<string, unknown>> {
  if (!Types.ObjectId.isValid(disputeId)) throw notFound();
  const dispute = await Dispute.findById(disputeId).lean();
  if (!dispute) throw notFound();
  const session = await Session.findById(dispute.sessionId).select('learnerId tutorProfileId').lean();
  if (!session) throw notFound();
  const profile = await TutorProfile.findById(session.tutorProfileId).select('userId').lean();
  const isParticipant = session.learnerId.toString() === claims.sub || profile?.userId.toString() === claims.sub;
  if (!isParticipant) throw notFound();
  const timestamps = dispute as typeof dispute & { createdAt: Date };
  return {
    id: dispute._id.toString(),
    sessionId: dispute.sessionId.toString(),
    type: dispute.type,
    status: dispute.status,
    createdAt: timestamps.createdAt.toISOString(),
    ...(dispute.resolution
      ? { outcome: dispute.resolution.outcome, resolvedAt: dispute.resolution.resolvedAt.toISOString() }
      : {}),
  };
}

export async function resolveAdminDispute(
  claims: AuthClaims,
  disputeId: string,
  input: ResolveDisputeInput,
  pushDispatcher?: NotificationPushDispatcher,
): Promise<Record<string, unknown>> {
  assertAdmin(claims);
  if (!Types.ObjectId.isValid(disputeId)) throw notFound();

  let resolvedDispute: InstanceType<typeof Dispute> | null = null;
  let notificationIds: Types.ObjectId[] = [];
  const mongoSession = await mongoose.startSession();

  try {
    await mongoSession.withTransaction(async () => {
      notificationIds = [];
      const now = new Date();
      // Conditional atomic transition: only an OPEN dispute can be resolved.
      const updated = await Dispute.findOneAndUpdate(
        { _id: disputeId, status: 'OPEN' },
        {
          $set: {
            status: 'RESOLVED',
            resolution: {
              outcome: input.outcome,
              rationale: input.rationale,
              resolvedBy: new Types.ObjectId(claims.sub),
              resolvedAt: now,
            },
          },
        },
        { new: true, session: mongoSession },
      );

      if (!updated) {
        const existing = await Dispute.findById(disputeId).select('status').session(mongoSession).lean();
        if (!existing) throw notFound();
        throw new ApiError(
          409,
          'INVALID_STATE_TRANSITION',
          `Only OPEN disputes can be resolved (current status: ${existing.status}).`,
        );
      }

      const session = await Session.findById(updated.sessionId).session(mongoSession);
      if (!session) {
        throw notFound('Associated session not found.');
      }
      if (session.status !== 'DISPUTED') {
        throw new ApiError(
          409,
          'INVALID_STATE_TRANSITION',
          `Associated session is not in DISPUTED status (current status: ${session.status}).`,
        );
      }

      session.status = input.outcome;
      if (input.outcome === 'HELD') {
        session.completedAt = session.completedAt ?? updated.priorCompletedAt ?? now;
      } else {
        session.set('completedAt', undefined);
      }
      await session.save({ session: mongoSession });

      const tutorProfile = await TutorProfile.findById(session.tutorProfileId)
        .select('userId')
        .session(mongoSession)
        .lean();
      if (!tutorProfile) throw notFound('Associated tutor profile not found.');
      notificationIds = await recordNotificationEvent(
        [session.learnerId, tutorProfile.userId],
        'DISPUTE_RESOLVED',
        'DISPUTE',
        updated._id,
        updated._id,
        mongoSession,
      );

      resolvedDispute = updated;
    });
  } finally {
    await mongoSession.endSession();
  }

  if (!resolvedDispute) throw new Error('Dispute resolution completed without a document.');
  await dispatchNotificationsAfterCommit(notificationIds, pushDispatcher);
  return serializeDispute(
    (resolvedDispute as InstanceType<typeof Dispute>).toObject() as Parameters<
      typeof serializeDispute
    >[0],
  );
}
