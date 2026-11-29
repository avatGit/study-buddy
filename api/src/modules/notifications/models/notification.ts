import mongoose, { Schema, Types, type Model } from 'mongoose';

export const NOTIFICATION_TYPES = [
  'SESSION_REQUEST_CREATED',
  'SESSION_REQUEST_ACCEPTED',
  'SESSION_REQUEST_REJECTED',
  'SESSION_REQUEST_COUNTER_PROPOSED',
  'SESSION_COUNTER_PROPOSAL_ACCEPTED',
  'SESSION_CANCELLED',
  'DISPUTE_OPENED',
  'DISPUTE_RESOLVED',
] as const;

export type NotificationType = (typeof NOTIFICATION_TYPES)[number];
export type NotificationResourceType = 'SESSION_REQUEST' | 'SESSION' | 'DISPUTE';

export interface NotificationFields {
  recipientId: Types.ObjectId;
  type: NotificationType;
  resourceType: NotificationResourceType;
  resourceId: Types.ObjectId;
  eventKey: string;
  readAt: Date | null;
}

const notificationSchema = new Schema<NotificationFields>(
  {
    recipientId: { type: Schema.Types.ObjectId, ref: 'User', required: true },
    type: { type: String, enum: NOTIFICATION_TYPES, required: true },
    resourceType: { type: String, enum: ['SESSION_REQUEST', 'SESSION', 'DISPUTE'], required: true },
    resourceId: { type: Schema.Types.ObjectId, required: true },
    eventKey: { type: String, required: true },
    readAt: { type: Date, default: null, required: false },
  },
  { collection: 'notifications', timestamps: true, versionKey: false },
);

notificationSchema.index({ recipientId: 1, createdAt: -1, _id: -1 });
notificationSchema.index({ recipientId: 1, readAt: 1, createdAt: -1, _id: -1 });
notificationSchema.index({ eventKey: 1, recipientId: 1 }, { unique: true });

const existingModel = mongoose.models.Notification as Model<NotificationFields> | undefined;
export const Notification = existingModel ?? mongoose.model<NotificationFields>('Notification', notificationSchema);
