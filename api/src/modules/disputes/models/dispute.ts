import mongoose, { Schema, Types, type Model } from 'mongoose';
import type { SessionStatus } from '../../session-requests/models/session.js';

export type DisputeStatus = 'OPEN' | 'RESOLVED';
export type DisputeType = 'NO_SHOW_TUTOR' | 'CONTEST_HELD' | 'CONTEST_NO_SHOW_LEARNER';
export type DisputeResolutionOutcome =
  | 'HELD'
  | 'NO_SHOW_LEARNER'
  | 'NO_SHOW_TUTOR'
  | 'RESOLVED_NO_FAULT';

export interface DisputeResolution {
  outcome: DisputeResolutionOutcome;
  rationale: string;
  resolvedBy: Types.ObjectId;
  resolvedAt: Date;
}

export interface DisputeFields {
  sessionId: Types.ObjectId;
  openedBy: Types.ObjectId;
  type: DisputeType;
  reason: string;
  status: DisputeStatus;
  priorSessionStatus: SessionStatus;
  priorCompletedAt?: Date;
  resolution?: DisputeResolution;
}

const resolutionSchema = new Schema<DisputeResolution>(
  {
    outcome: {
      type: String,
      enum: ['HELD', 'NO_SHOW_LEARNER', 'NO_SHOW_TUTOR', 'RESOLVED_NO_FAULT'],
      required: true,
    },
    rationale: { type: String, required: true, trim: true, maxlength: 2000 },
    resolvedBy: { type: Schema.Types.ObjectId, ref: 'User', required: true },
    resolvedAt: { type: Date, required: true },
  },
  { _id: false },
);

const disputeSchema = new Schema<DisputeFields>(
  {
    sessionId: { type: Schema.Types.ObjectId, ref: 'Session', required: true },
    openedBy: { type: Schema.Types.ObjectId, ref: 'User', required: true },
    type: {
      type: String,
      enum: ['NO_SHOW_TUTOR', 'CONTEST_HELD', 'CONTEST_NO_SHOW_LEARNER'],
      required: true,
    },
    reason: { type: String, required: true, trim: true, maxlength: 2000 },
    status: {
      type: String,
      enum: ['OPEN', 'RESOLVED'],
      required: true,
      default: 'OPEN',
    },
    priorSessionStatus: {
      type: String,
      enum: [
        'UPCOMING',
        'CANCELLED',
        'HELD',
        'NO_SHOW_LEARNER',
        'NO_SHOW_TUTOR',
        'DISPUTED',
        'RESOLVED_NO_FAULT',
      ],
      required: true,
    },
    priorCompletedAt: { type: Date },
    resolution: { type: resolutionSchema },
  },
  {
    collection: 'disputes',
    timestamps: true,
    versionKey: false,
  },
);

// Enforce at most one OPEN dispute per session while preserving resolved history.
disputeSchema.index(
  { sessionId: 1 },
  { unique: true, partialFilterExpression: { status: 'OPEN' } },
);
// Admin list and session history lookups.
disputeSchema.index({ status: 1, createdAt: -1, _id: -1 });
disputeSchema.index({ sessionId: 1, createdAt: -1 });

const existingModel = mongoose.models.Dispute as Model<DisputeFields> | undefined;

export const Dispute =
  existingModel ?? mongoose.model<DisputeFields>('Dispute', disputeSchema);
