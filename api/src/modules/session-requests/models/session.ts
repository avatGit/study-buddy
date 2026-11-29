import mongoose, { Schema, Types, type Model } from 'mongoose';

export type SessionStatus = 'UPCOMING' | 'CANCELLED' | 'HELD' | 'NO_SHOW_LEARNER' | 'DISPUTED';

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
      enum: ['UPCOMING', 'CANCELLED', 'HELD', 'NO_SHOW_LEARNER', 'DISPUTED'],
      required: true,
      default: 'UPCOMING',
    },
    completedAt: { type: Date },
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

const existingModel = mongoose.models.Session as Model<SessionFields> | undefined;

export const Session =
  existingModel ?? mongoose.model<SessionFields>('Session', sessionSchema);
