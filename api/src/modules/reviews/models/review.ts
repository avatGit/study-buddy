import mongoose, { Schema, Types, type Model } from "mongoose";

export interface ReviewFields {
  sessionId: Types.ObjectId;
  learnerId: Types.ObjectId;
  tutorProfileId: Types.ObjectId;
  rating: number;
  isHidden: boolean;
  moderationReason?: string;
  moderatedBy?: Types.ObjectId;
  moderatedAt?: Date;
  moderationHistory: ReviewModerationEvent[];
}

export type ReviewModerationAction = "HIDDEN" | "RESTORED";

export interface ReviewModerationEvent {
  action: ReviewModerationAction;
  administratorId: Types.ObjectId;
  reason?: string;
  occurredAt: Date;
}

const moderationEventSchema = new Schema<ReviewModerationEvent>(
  {
    action: { type: String, enum: ["HIDDEN", "RESTORED"], required: true },
    administratorId: {
      type: Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    reason: { type: String, trim: true, maxlength: 2000 },
    occurredAt: { type: Date, required: true },
  },
  { _id: false },
);

const reviewSchema = new Schema<ReviewFields>(
  {
    sessionId: { type: Schema.Types.ObjectId, ref: "Session", required: true },
    learnerId: { type: Schema.Types.ObjectId, ref: "User", required: true },
    tutorProfileId: {
      type: Schema.Types.ObjectId,
      ref: "TutorProfile",
      required: true,
    },
    rating: {
      type: Number,
      required: true,
      min: 1,
      max: 5,
      validate: Number.isInteger,
    },
    isHidden: { type: Boolean, required: true, default: false },
    moderationReason: { type: String, trim: true, maxlength: 2000 },
    moderatedBy: { type: Schema.Types.ObjectId, ref: "User" },
    moderatedAt: { type: Date },
    moderationHistory: { type: [moderationEventSchema], default: [] },
  },
  {
    collection: "reviews",
    timestamps: true,
    versionKey: false,
  },
);

reviewSchema.index({ sessionId: 1 }, { unique: true });
reviewSchema.index({ tutorProfileId: 1, isHidden: 1, createdAt: -1, _id: -1 });

const existingModel = mongoose.models.Review as Model<ReviewFields> | undefined;

export const Review =
  existingModel ?? mongoose.model<ReviewFields>("Review", reviewSchema);
