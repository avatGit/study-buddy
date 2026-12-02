import mongoose, { Schema, Types, type Model } from 'mongoose';

export type SessionStatus =
  | 'UPCOMING'
  | 'CANCELLED'
  | 'HELD'
  | 'NO_SHOW_LEARNER'
  | 'NO_SHOW_TUTOR'
  | 'DISPUTED'
  | 'RESOLVED_NO_FAULT';

export interface SessionFields {
  requestId: Types.ObjectId;
  learnerId: Types.ObjectId;
  tutorProfileId: Types.ObjectId;
  subjectId: Types.ObjectId;
  startAt: Date;
  endAt: Date;
  timeZone: string;
  status: SessionStatus;
  completedAt?: Date;
  cancelledBy?: Types.ObjectId;
  cancelledAt?: Date;
  cancellationReason?: string;
}

const sessionSchema = new Schema<SessionFields>(
  {
    requestId: { type: Schema.Types.ObjectId, ref: 'SessionRequest', required: true, unique: true },
    learnerId: { type: Schema.Types.ObjectId, ref: 'User', required: true },
    tutorProfileId: { type: Schema.Types.ObjectId, ref: 'TutorProfile', required: true },
    subjectId: { type: Schema.Types.ObjectId, ref: 'Subject', required: true },
    startAt: { type: Date, required: true },
    endAt: { type: Date, required: true },
    timeZone: { type: String, required: true },
    status: {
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
      default: 'UPCOMING',
    },
    completedAt: { type: Date },
    cancelledBy: { type: Schema.Types.ObjectId, ref: 'User' },
    cancelledAt: { type: Date },
    cancellationReason: { type: String, trim: true, maxlength: 1000 },
  },
  {
    collection: 'sessions',
    timestamps: true,
    versionKey: false,
  },
);

// Conflict detection: find UPCOMING sessions for a tutor within a time range
sessionSchema.index({ tutorProfileId: 1, status: 1, startAt: 1, endAt: 1 });
// Participant lookups
sessionSchema.index({ learnerId: 1, status: 1, startAt: -1 });
sessionSchema.index({ tutorProfileId: 1, status: 1, startAt: -1 });

/**
 * Reusable domain predicate: only a final HELD session with no OPEN dispute
 * is eligible for a standard learner review.
 */
export function isSessionEligibleForReview(
  session: Pick<SessionFields, 'status'>,
  hasOpenDispute: boolean,
): boolean {
  return session.status === 'HELD' && !hasOpenDispute;
}

const existingModel = mongoose.models.Session as Model<SessionFields> | undefined;

export const Session =
  existingModel ?? mongoose.model<SessionFields>('Session', sessionSchema);
