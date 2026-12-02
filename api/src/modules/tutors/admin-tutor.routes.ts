import { Router } from "express";
import type { Environment } from "../../config/env.js";
import { authenticate } from "../../middleware/authenticate.js";
import {
  postRestoreTutorProfile,
  postSuspendTutorProfile,
} from "./admin-tutor.controller.js";

export function createAdminTutorRouter(config: Environment): Router {
  const router = Router();
  router.use(authenticate(config));
  router.post("/:id/suspend", postSuspendTutorProfile);
  router.post("/:id/restore", postRestoreTutorProfile);
  return router;
}
