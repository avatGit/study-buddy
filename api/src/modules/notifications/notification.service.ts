import mongoose, { Types } from 'mongoose';
import { ApiError } from '../../common/api-error.js';
import { paginatedList, paginationOffset } from '../../common/pagination.js';
import type { AuthClaims } from '../auth/auth.types.js';
import { Notification, type NotificationResourceType, type NotificationType } from './models/notification.js';
import type { ListNotificationsQuery } from './notification.schemas.js';

export async function recordNotificationEvent(
  recipientIds: Types.ObjectId[],
  type: NotificationType,
  resourceType: NotificationResourceType,
  resourceId: Types.ObjectId,
  eventId: Types.ObjectId,
  session: mongoose.ClientSession,
): Promise<void> {
  for (const recipientId of recipientIds) {
    const eventKey = `${type}:${eventId.toString()}:${recipientId.toString()}`;
    await Notification.updateOne(
      { eventKey, recipientId },
      { $setOnInsert: { recipientId, type, resourceType, resourceId, eventKey, readAt: null } },
      { upsert: true, session },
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

