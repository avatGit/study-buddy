import type { RequestHandler } from 'express';
import { ApiError } from '../../common/api-error.js';
import {
  createReviewSchema,
  listTutorReviewsQuerySchema,
  reviewSessionIdSchema,
  reviewTutorIdSchema,
} from './review.schemas.js';
import { createSessionReview, listTutorReviews } from './review.service.js';

const claimsOf = (req: Parameters<RequestHandler>[0]) => {
  if (!req.auth) throw new ApiError(401, 'UNAUTHENTICATED', 'Authentication is required.');
  return req.auth;
};

export const postSessionReview: RequestHandler = async (req, res) => {
  const id = reviewSessionIdSchema.parse(req.params.id);
  const input = createReviewSchema.parse(req.body);
  res.status(201).json(await createSessionReview(claimsOf(req), id, input));
};

export const getTutorReviews: RequestHandler = async (req, res) => {
  const id = reviewTutorIdSchema.parse(req.params.id);
  const query = listTutorReviewsQuerySchema.parse(req.query);
  res.status(200).json(await listTutorReviews(claimsOf(req), id, query));
};
