import mongoose, { Types } from 'mongoose';
import { ApiError } from '../../common/api-error.js';
import { logger } from '../../common/logger.js';
import { paginatedList, paginationOffset } from '../../common/pagination.js';
import type { AuthClaims } from '../auth/auth.types.js';
import { Notification, type NotificationResourceType, type NotificationType } from './models/notification.js';
import { PushInstallation } from './models/push-installation.js';
import type { PushMessagePayload, PushMessageSender } from './push-sender.js';
import type { ListNotificationsQuery } from './notification.schemas.js';

export type NotificationPushDispatcher = (
  notificationIds: Types.ObjectId[],
) => Promise<void>;

export async function recordNotificationEvent(
  recipientIds: Types.ObjectId[],
  type: NotificationType,
  resourceType: NotificationResourceType,
  resourceId: Types.ObjectId,
  eventId: Types.ObjectId,
  session: mongoose.ClientSession,
): Promise<Types.ObjectId[]> {
  const createdIds: Types.ObjectId[] = [];
  for (const recipientId of recipientIds) {
    const eventKey = `${type}:${eventId.toString()}:${recipientId.toString()}`;
    const notificationId = new Types.ObjectId();
    const result = await Notification.updateOne(
      { eventKey, recipientId },
      {
        $setOnInsert: {
          _id: notificationId,
          recipientId,
          type,
          resourceType,
          resourceId,
          eventKey,
          readAt: null,
        },
      },
      { upsert: true, session },
    );
    if (result.upsertedCount === 1) createdIds.push(notificationId);
  }
  return createdIds;
}

const invalidInstallationErrorCodes = new Set([
  'messaging/invalid-registration-token',
  'messaging/registration-token-not-registered',
]);

function errorCodeOf(error: unknown): string {
  if (
    typeof error === 'object' &&
    error !== null &&
    'code' in error &&
    typeof error.code === 'string' &&
    /^messaging\/[a-z-]+$/.test(error.code)
  ) {
    return error.code;
  }
  return 'UNKNOWN';
}

function pushPayload(
  notification: {
    _id: Types.ObjectId;
    type: NotificationType;
    resourceType: NotificationResourceType;
    resourceId: Types.ObjectId;
  },
): PushMessagePayload {
  const body = {
    SESSION_REQUEST_CREATED: 'You have a new session request.',
    SESSION_REQUEST_ACCEPTED: 'Your session request was accepted.',
    SESSION_REQUEST_REJECTED: 'Your session request was declined.',
    SESSION_REQUEST_COUNTER_PROPOSED: 'You have a new proposed session time.',
    SESSION_COUNTER_PROPOSAL_ACCEPTED: 'A proposed session time was accepted.',
    SESSION_CANCELLED: 'A session was cancelled.',
    DISPUTE_OPENED: 'A dispute needs your attention.',
    DISPUTE_RESOLVED: 'A dispute has been resolved.',
  }[notification.type];

  return {
    notification: { title: 'StudyBuddy', body },
    data: {
      notificationId: notification._id.toString(),
      resourceType: notification.resourceType,
      resourceId: notification.resourceId.toString(),
    },
  };
}

function sendWithTimeout(
  sender: PushMessageSender,
  fid: string,
  payload: PushMessagePayload,
): Promise<void> {
  return new Promise((resolve, reject) => {
    const timeout = setTimeout(
      () => reject(new Error('Push delivery timed out.')),
      5_000,
    );
    sender.send(fid, payload).then(
      () => {
        clearTimeout(timeout);
        resolve();
      },
      (error: unknown) => {
        clearTimeout(timeout);
        reject(error);
      },
    );
  });
}

export function createNotificationPushDispatcher(
  sender: PushMessageSender,
): NotificationPushDispatcher {
  return async (notificationIds) => {
    const notifications = await Notification.find({
      _id: { $in: notificationIds },
    })
      .select('_id recipientId type resourceType resourceId')
      .lean();

    for (const notification of notifications) {
      const installations = await PushInstallation.find({
        userId: notification.recipientId,
      })
        .select('_id fid')
        .lean();
      const payload = pushPayload(notification);

      await Promise.all(
        installations.map(async (installation) => {
          try {
            await sendWithTimeout(sender, installation.fid, payload);
          } catch (error) {
            const code = errorCodeOf(error);
            if (invalidInstallationErrorCodes.has(code)) {
              try {
                await PushInstallation.deleteOne({
                  _id: installation._id,
                  fid: installation.fid,
                  userId: notification.recipientId,
                });
              } catch {
                logger.warn(
                  { code },
                  'Could not remove an invalid push installation.',
                );
              }
              return;
            }
            logger.warn({ code }, 'Push notification delivery failed.');
          }
        }),
      );
    }
  };
}

export async function dispatchNotificationsAfterCommit(
  notificationIds: Types.ObjectId[],
  dispatcher?: NotificationPushDispatcher,
): Promise<void> {
  if (!dispatcher || notificationIds.length === 0) return;
  try {
    await dispatcher(notificationIds);
  } catch (error) {
    logger.warn(
      { code: errorCodeOf(error) },
      'Post-commit push notification dispatch failed.',
    );
  }
}

function serializeNotification(doc: {
  _id: Types.ObjectId;
  type: NotificationType;
  resourceType: NotificationResourceType;
  resourceId: Types.ObjectId;
  readAt: Date | null;
  createdAt?: Date;
}) {
  if (!doc.createdAt) throw new Error('Notification timestamp is missing.');
  return {
    id: doc._id.toString(),
    type: doc.type,
    resourceType: doc.resourceType,
    resourceId: doc.resourceId.toString(),
    readAt: doc.readAt?.toISOString() ?? null,
    createdAt: doc.createdAt.toISOString(),
  };
}

export async function listNotifications(
  claims: AuthClaims,
  query: ListNotificationsQuery,
): Promise<Record<string, unknown>> {
  const recipientId = new Types.ObjectId(claims.sub);
  const filter: Record<string, unknown> = { recipientId };
  if (query.read !== undefined) filter.readAt = query.read ? { $ne: null } : null;
  const skip = paginationOffset({ page: query.page, limit: query.limit });
  const [items, total] = await Promise.all([
    Notification.find(filter).sort({ createdAt: -1, _id: -1 }).skip(skip).limit(query.limit).lean(),
    Notification.countDocuments(filter),
  ]);
  return paginatedList(
    items.map((item) => serializeNotification(item as unknown as Parameters<typeof serializeNotification>[0])),
    { page: query.page, limit: query.limit },
    total,
  );
}

export async function markNotificationRead(claims: AuthClaims, id: string) {
  if (!Types.ObjectId.isValid(id)) {
    throw new ApiError(404, 'NOT_FOUND', 'Notification not found.');
  }
  const filter = { _id: id, recipientId: new Types.ObjectId(claims.sub) };
  let doc = await Notification.findOneAndUpdate(
    { ...filter, readAt: null },
    { $set: { readAt: new Date() } },
    { new: true },
  ).lean();
  if (!doc) doc = await Notification.findOne(filter).lean();
  if (!doc) throw new ApiError(404, 'NOT_FOUND', 'Notification not found.');
  return serializeNotification(doc as unknown as Parameters<typeof serializeNotification>[0]);
}

