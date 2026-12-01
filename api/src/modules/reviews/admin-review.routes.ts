import { Router } from "express";
import type { Environment } from "../../config/env.js";
import { authenticate } from "../../middleware/authenticate.js";
import {
  postHideReview,
  postRestoreReview,
} from "./admin-review.controller.js";

export function createAdminReviewRouter(config: Environment): Router {
  const router = Router();
  router.use(authenticate(config));
  router.post("/:id/hide", postHideReview);
  router.post("/:id/restore", postRestoreReview);
  return router;
}
