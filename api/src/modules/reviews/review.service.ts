import mongoose, { Types } from "mongoose";
import { ApiError } from "../../common/api-error.js";
import { paginatedList, paginationOffset } from "../../common/pagination.js";
import type { AuthClaims } from "../auth/auth.types.js";
import { Dispute } from "../disputes/models/dispute.js";
import { resolveParticipantSession } from "../sessions/session.service.js";
import { Session } from "../session-requests/models/session.js";
import { isSessionEligibleForReview } from "../session-requests/models/session.js";
import { TutorProfile } from "../tutors/models/tutor-profile.js";
import { findPublishedTutorProfile } from "../tutors/tutor.service.js";
import { Review } from "./models/review.js";
import type {
  CreateReviewInput,
  ListTutorReviewsQuery,
} from "./review.schemas.js";

type ReviewResponseFields = {
  _id: Types.ObjectId;
  rating: number;
  createdAt?: Date;
};

function notFound(message: string): ApiError {
  return new ApiError(404, "NOT_FOUND", message);
}

function forbidden(): ApiError {
  return new ApiError(
    403,
    "FORBIDDEN",
    "Only the assigned learner can review a session.",
  );
}

function invalidTransition(message: string): ApiError {
  return new ApiError(409, "INVALID_STATE_TRANSITION", message);
}

function reviewAlreadyExists(): ApiError {
  return new ApiError(
    409,
    "REVIEW_ALREADY_EXISTS",
    "A review already exists for this session.",
  );
}

function isDuplicateKeyError(error: unknown): boolean {
  return (
    typeof error === "object" &&
    error !== null &&
    "code" in error &&
    error.code === 11000
  );
}

function reviewResponse(review: ReviewResponseFields): Record<string, unknown> {
  if (!review.createdAt) throw new Error("Review timestamp is missing.");
  return {
    id: review._id.toString(),
    rating: review.rating,
    createdAt: review.createdAt.toISOString(),
  };
}

export async function recomputeTutorRatingAggregates(
  tutorProfileId: Types.ObjectId,
  mongoSession: mongoose.ClientSession,
): Promise<void> {
  const lock = await TutorProfile.updateOne(
    { _id: tutorProfileId },
    { $inc: { __v: 1 }, $set: { updatedAt: new Date() } },
    { session: mongoSession },
  );
  if (lock.matchedCount !== 1) {
    throw notFound("Tutor profile not found.");
  }

  const [aggregate] = await Review.aggregate<{
    reviewCount: number;
    ratingTotal: number;
  }>([
    { $match: { tutorProfileId, isHidden: false } },
    {
      $group: {
        _id: null,
        reviewCount: { $sum: 1 },
        ratingTotal: { $sum: "$rating" },
      },
    },
  ]).session(mongoSession);

  const reviewCount = aggregate?.reviewCount ?? 0;
  const ratingTotal = aggregate?.ratingTotal ?? 0;
  const averageRating = reviewCount === 0 ? 0 : ratingTotal / reviewCount;
  const update = await TutorProfile.updateOne(
    { _id: tutorProfileId },
    { $set: { averageRating, reviewCount, updatedAt: new Date() } },
    { session: mongoSession },
  );
  if (update.matchedCount !== 1) {
    throw notFound("Tutor profile not found.");
  }
}

export async function createSessionReview(
  claims: AuthClaims,
  sessionId: string,
  input: CreateReviewInput,
): Promise<Record<string, unknown>> {
  const mongoSession = await mongoose.startSession();
  let createdReview: ReviewResponseFields;

  try {
    createdReview = await mongoSession.withTransaction(async () => {
      const { doc, isLearner } = await resolveParticipantSession(
        sessionId,
        claims.sub,
        mongoSession,
      );
      if (!isLearner) throw forbidden();
      if (doc.status !== "HELD") {
        throw invalidTransition("Only a final HELD session can be reviewed.");
      }

      const sessionLock = await Session.updateOne(
        { _id: doc._id, status: "HELD" },
        { $currentDate: { updatedAt: true } },
        { session: mongoSession, timestamps: false },
      );
      if (sessionLock.matchedCount !== 1) {
        throw invalidTransition("Only a final HELD session can be reviewed.");
      }

      const openDispute = await Dispute.exists({
        sessionId: doc._id,
        status: "OPEN",
      }).session(mongoSession);
      if (openDispute) {
        throw new ApiError(
          409,
          "DISPUTE_ALREADY_OPEN",
          "A session with an open dispute cannot be reviewed.",
        );
      }
      if (!isSessionEligibleForReview(doc, Boolean(openDispute))) {
        throw invalidTransition(
          "Only a final HELD session with no open dispute can be reviewed.",
        );
      }

      if (await Review.exists({ sessionId: doc._id }).session(mongoSession)) {
        throw reviewAlreadyExists();
      }

      const [review] = await Review.create(
        [
          {
            sessionId: doc._id,
            learnerId: doc.learnerId,
            tutorProfileId: doc.tutorProfileId,
            rating: input.rating,
          },
        ],
        { session: mongoSession },
      );
      if (!review)
        throw new Error("Review creation completed without a document.");

      await recomputeTutorRatingAggregates(doc.tutorProfileId, mongoSession);
      return review.toObject() as ReviewResponseFields;
    });
  } catch (error) {
    if (isDuplicateKeyError(error)) {
      throw reviewAlreadyExists();
    }
    throw error;
  } finally {
    await mongoSession.endSession();
  }

  return reviewResponse(createdReview);
}

export async function listTutorReviews(
  claims: AuthClaims,
  tutorProfileId: string,
  query: ListTutorReviewsQuery,
): Promise<Record<string, unknown>> {
  const { profile } = await findPublishedTutorProfile(claims, tutorProfileId);
  const filter = { tutorProfileId: profile._id, isHidden: false };
  const [reviews, total] = await Promise.all([
    Review.find(filter)
      .sort({ createdAt: -1, _id: -1 })
      .skip(paginationOffset(query))
      .limit(query.limit)
      .lean(),
    Review.countDocuments(filter),
  ]);

  return paginatedList(
    reviews.map((review) => reviewResponse(review as ReviewResponseFields)),
    query,
    total,
  );
}

export async function hideReviewAsAdmin(
  claims: AuthClaims,
  reviewId: string,
  reason: string,
): Promise<Record<string, unknown>> {
  assertAdmin(claims);
  return setReviewVisibilityAsAdmin(claims, reviewId, true, reason);
}

export async function restoreReviewAsAdmin(
  claims: AuthClaims,
  reviewId: string,
): Promise<Record<string, unknown>> {
  assertAdmin(claims);
  return setReviewVisibilityAsAdmin(claims, reviewId, false);
}

async function setReviewVisibilityAsAdmin(
  claims: AuthClaims,
  reviewId: string,
  isHidden: boolean,
  reason?: string,
): Promise<Record<string, unknown>> {
  const mongoSession = await mongoose.startSession();
  let response: Record<string, unknown> | undefined;
  try {
    await mongoSession.withTransaction(async () => {
      const current = await Review.findById(reviewId).session(mongoSession);
      if (!current) throw notFound("Review not found.");
      if (current.isHidden === isHidden) {
        throw invalidTransition(
          isHidden
            ? "The review is already hidden."
            : "The review is not hidden.",
        );
      }

      const now = new Date();
      const action = isHidden ? "HIDDEN" : "RESTORED";
      const updated = await Review.findOneAndUpdate(
        { _id: current._id, isHidden: !isHidden },
        {
          $set: {
            isHidden,
            moderatedBy: new Types.ObjectId(claims.sub),
            moderatedAt: now,
            ...(isHidden ? { moderationReason: reason } : {}),
          },
          $push: {
            moderationHistory: {
              action,
              administratorId: new Types.ObjectId(claims.sub),
              ...(isHidden && reason ? { reason } : {}),
              occurredAt: now,
            },
          },
        },
        { new: true, runValidators: true, session: mongoSession },
      );
      if (!updated) {
        throw invalidTransition(
          "The review moderation state changed concurrently.",
        );
      }

      await recomputeTutorRatingAggregates(
        updated.tutorProfileId,
        mongoSession,
      );
      response = adminReviewModerationResponse(updated);
    });
  } finally {
    await mongoSession.endSession();
  }

  if (!response)
    throw new Error("Review moderation completed without a response.");
  return response;
}

function adminReviewModerationResponse(
  review: InstanceType<typeof Review>,
): Record<string, unknown> {
  return {
    id: review._id.toString(),
    rating: review.rating,
    isHidden: review.isHidden,
    moderationReason: review.moderationReason ?? null,
    moderatedBy: review.moderatedBy?.toString() ?? null,
    moderatedAt: review.moderatedAt?.toISOString() ?? null,
    moderationHistory: (review.moderationHistory ?? []).map((event) => ({
      action: event.action,
      administratorId: event.administratorId.toString(),
      ...(event.reason ? { reason: event.reason } : {}),
      occurredAt: event.occurredAt.toISOString(),
    })),
  };
}

function assertAdmin(claims: AuthClaims): void {
  if (claims.role !== "ADMIN") {
    throw new ApiError(403, "FORBIDDEN", "Administrator access is required.");
  }
}
