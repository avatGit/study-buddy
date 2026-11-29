import { Router } from 'express';
import type { Environment } from '../../config/env.js';
import { authenticate } from '../../middleware/authenticate.js';
import { getTutorReviews, postSessionReview } from './review.controller.js';

export function createReviewRouter(config: Environment): Router {
  const router = Router();
  router.post('/sessions/:id/reviews', authenticate(config), postSessionReview);
  router.get('/tutors/:id/reviews', authenticate(config), getTutorReviews);
  return router;
}
