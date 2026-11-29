import mongoose, { Schema, Types, type Model } from 'mongoose';

export type SessionRequestStatus =
  | 'PENDING'
  | 'COUNTER_PROPOSED'
  | 'ACCEPTED'
  | 'REJECTED'
  | 'CANCELLED'
  | 'EXPIRED';

export interface SessionRequestFields {
  learnerId: Types.ObjectId;
  tutorProfileId: Types.ObjectId;
  subjectId: Types.ObjectId;
  /** Original proposed interval (UTC instants) */
  startAt: Date;
  endAt: Date;
  /** IANA timezone supplied with the original request */
  timeZone: string;
  status: SessionRequestStatus;
  /** 48 h after creation; never extended on counter-proposal */
  expiresAt: Date;
  /** Set when the tutor issues a counter-proposal */
  counterProposal?: {
    startAt: Date;
    endAt: Date;
    timeZone: string;
  };
  /** ID of the UPCOMING session created on acceptance (idempotency guard) */
  sessionId?: Types.ObjectId;
  /** System-recorded reason when automatically rejected (e.g. SLOT_BOOKED) */
  rejectionReason?: string;
}

const counterProposalSchema = new Schema(
  {
    startAt: { type: Date, required: true },
    endAt: { type: Date, required: true },
    timeZone: { type: String, required: true },
  },
  { _id: false },
);

const sessionRequestSchema = new Schema<SessionRequestFields>(
  {
    learnerId: { type: Schema.Types.ObjectId, ref: 'User', required: true },
    tutorProfileId: { type: Schema.Types.ObjectId, ref: 'TutorProfile', required: true },
    subjectId: { type: Schema.Types.ObjectId, ref: 'Subject', required: true },
    startAt: { type: Date, required: true },
    endAt: { type: Date, required: true },
    timeZone: { type: String, required: true },
    status: {
      type: String,
      enum: ['PENDING', 'COUNTER_PROPOSED', 'ACCEPTED', 'REJECTED', 'CANCELLED', 'EXPIRED'],
      required: true,
      default: 'PENDING',
    },
    expiresAt: { type: Date, required: true },
    counterProposal: { type: counterProposalSchema },
    sessionId: { type: Schema.Types.ObjectId, ref: 'Session' },
    rejectionReason: { type: String },
  },
  {
    collection: 'sessionRequests',
    timestamps: true,
    versionKey: '__v',
  },
);

// Participant lookups (list endpoint)
sessionRequestSchema.index({ learnerId: 1, status: 1, createdAt: -1 });
sessionRequestSchema.index({ tutorProfileId: 1, status: 1, createdAt: -1 });

// Expiry worker: find eligible PENDING/COUNTER_PROPOSED records
sessionRequestSchema.index({ status: 1, expiresAt: 1 });
sessionRequestSchema.index({ status: 1, startAt: 1 });

// Idempotency: at most one session per accepted request
sessionRequestSchema.index(
  { sessionId: 1 },
  { unique: true, sparse: true },
);

const existingModel = mongoose.models.SessionRequest as Model<SessionRequestFields> | undefined;

export const SessionRequest =
  existingModel ?? mongoose.model<SessionRequestFields>('SessionRequest', sessionRequestSchema);
