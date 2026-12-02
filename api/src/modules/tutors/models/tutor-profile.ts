import mongoose, { Schema, Types, type Model } from "mongoose";

export type TutorProfileStatus = "DRAFT" | "ACTIVE" | "SUSPENDED";
export type TutorStudyLevel = "LICENCE" | "MASTER" | "DOCTORAT";
export type TutorModerationAction = "SUSPENDED" | "RESTORED";

export interface TutorModerationEvent {
  action: TutorModerationAction;
  administratorId: Types.ObjectId;
  reason?: string;
  occurredAt: Date;
}

export interface TutorProfileFields {
  userId: Types.ObjectId;
  displayName: string;
  bio: string;
  studyLevel?: TutorStudyLevel;
  subjectIds: Types.ObjectId[];
  customSubjects: string[];
  status: TutorProfileStatus;
  averageRating: number;
  reviewCount: number;
  moderationHistory: TutorModerationEvent[];
}

const tutorModerationEventSchema = new Schema<TutorModerationEvent>(
  {
    action: { type: String, enum: ["SUSPENDED", "RESTORED"], required: true },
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

const tutorProfileSchema = new Schema<TutorProfileFields>(
  {
    userId: {
      type: Schema.Types.ObjectId,
      ref: "User",
      required: true,
      unique: true,
    },
    displayName: { type: String, required: true, trim: true, maxlength: 120 },
    bio: { type: String, trim: true, maxlength: 5000, default: "" },
    studyLevel: { type: String, enum: ["LICENCE", "MASTER", "DOCTORAT"] },
    subjectIds: [
      {
        type: Schema.Types.ObjectId,
        ref: "Subject",
      },
    ],
    customSubjects: { type: [String], default: [] },
    status: {
      type: String,
      enum: ["DRAFT", "ACTIVE", "SUSPENDED"],
      required: true,
      default: "DRAFT",
    },
    averageRating: {
      type: Number,
      required: true,
      min: 0,
      max: 5,
      default: 0,
    },
    reviewCount: {
      type: Number,
      required: true,
      min: 0,
      validate: Number.isInteger,
      default: 0,
    },
    moderationHistory: { type: [tutorModerationEventSchema], default: [] },
  },
  {
    collection: "tutorProfiles",
    timestamps: true,
    versionKey: "__v",
  },
);

tutorProfileSchema.index({ status: 1, updatedAt: -1 });
tutorProfileSchema.index({ status: 1, subjectIds: 1 });
tutorProfileSchema.index({
  status: 1,
  averageRating: -1,
  reviewCount: -1,
  _id: 1,
});
tutorProfileSchema.index({ status: 1, createdAt: -1, _id: -1 });
tutorProfileSchema.index({ status: 1, displayName: 1, _id: 1 });

const existingModel = mongoose.models.TutorProfile as
  Model<TutorProfileFields> | undefined;

export const TutorProfile =
  existingModel ??
  mongoose.model<TutorProfileFields>("TutorProfile", tutorProfileSchema);
