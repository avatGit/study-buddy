import mongoose, { Schema, Types, type Model } from 'mongoose';

export interface ReviewFields {
  sessionId: Types.ObjectId;
  learnerId: Types.ObjectId;
  tutorProfileId: Types.ObjectId;
  rating: number;
  isHidden: boolean;
}

const reviewSchema = new Schema<ReviewFields>(
  {
    sessionId: { type: Schema.Types.ObjectId, ref: 'Session', required: true },
    learnerId: { type: Schema.Types.ObjectId, ref: 'User', required: true },
    tutorProfileId: { type: Schema.Types.ObjectId, ref: 'TutorProfile', required: true },
    rating: {
      type: Number,
      required: true,
      min: 1,
      max: 5,
      validate: Number.isInteger,
    },
    isHidden: { type: Boolean, required: true, default: false },
  },
  {
    collection: 'reviews',
    timestamps: true,
    versionKey: false,
  },
);

reviewSchema.index({ sessionId: 1 }, { unique: true });
reviewSchema.index({ tutorProfileId: 1, isHidden: 1, createdAt: -1, _id: -1 });

const existingModel = mongoose.models.Review as Model<ReviewFields> | undefined;

export const Review = existingModel ?? mongoose.model<ReviewFields>('Review', reviewSchema);
