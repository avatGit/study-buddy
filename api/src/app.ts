import express, { type Express } from "express";
import cors from "cors";
import rateLimit from "express-rate-limit";
import helmet from "helmet";
import { ApiError } from "./common/api-error.js";
import { requestLogger } from "./common/logger.js";
import type { Environment } from "./config/env.js";
import { createErrorHandler } from "./middleware/error-handler.js";
import { createAuthRouter } from "./modules/auth/auth.routes.js";
import {
  createAdminDisputeRouter,
  createParticipantDisputeRouter,
} from "./modules/disputes/dispute.routes.js";
import { createReviewRouter } from "./modules/reviews/review.routes.js";
import { createAdminReviewRouter } from "./modules/reviews/admin-review.routes.js";
import { createNotificationRouter } from "./modules/notifications/notification.routes.js";
import { createNotificationPushDispatcher } from "./modules/notifications/notification.service.js";
import { createPushInstallationRouter } from "./modules/notifications/push-installation.routes.js";
import type { PushMessageSender } from "./modules/notifications/push-sender.js";
import { createSessionRequestRouter } from "./modules/session-requests/session-request.routes.js";
import { createSessionRouter } from "./modules/sessions/session.routes.js";
import { createSubjectRouter } from "./modules/subjects/subject.routes.js";
import { createTutorRouter } from "./modules/tutors/tutor.routes.js";
import { createAdminTutorRouter } from "./modules/tutors/admin-tutor.routes.js";
import { createUniversityRouter } from "./modules/universities/university.routes.js";
import { createUserRouter } from "./modules/users/user.routes.js";
import type { AvatarStorage } from "./modules/users/avatar-storage.js";

export function createApp(
  config: Environment,
  adapters: {
    avatarStorage?: AvatarStorage | null;
    pushSender?: PushMessageSender;
  } = {},
): Express {
  const app = express();
  if (adapters.pushSender) {
    app.locals.notificationPushDispatcher = createNotificationPushDispatcher(
      adapters.pushSender,
    );
  }
  app.disable("x-powered-by");
  app.use(requestLogger);
  app.use(helmet());
  app.use(cors({ origin: config.CLIENT_ORIGIN, credentials: true }));
  app.use(
    rateLimit({
      windowMs: 15 * 60 * 1000,
      limit: 100,
      skip: (req) => req.method === "GET" && req.path === "/health",
      standardHeaders: "draft-8",
      legacyHeaders: false,
      handler: (_req, _res, next) => {
        next(
          new ApiError(
            429,
            "RATE_LIMITED",
            "Too many requests. Please try again later.",
          ),
        );
      },
    }),
  );
  app.use(express.json({ limit: "1mb" }));
  app.use("/api/auth", createAuthRouter(config));
  app.use("/api", createReviewRouter(config));
  app.use("/api/admin/reviews", createAdminReviewRouter(config));
  app.use("/api/notifications", createNotificationRouter(config));
  app.use("/api/push-installations", createPushInstallationRouter(config));
  app.use("/api/session-requests", createSessionRequestRouter(config));
  app.use("/api/sessions", createSessionRouter(config));
  app.use("/api/disputes", createParticipantDisputeRouter(config));
  app.use("/api/admin/disputes", createAdminDisputeRouter(config));
  app.use("/api/admin/tutors", createAdminTutorRouter(config));
  app.use("/api/subjects", createSubjectRouter(config));
  app.use("/api/tutors", createTutorRouter(config));
  app.use("/api/universities", createUniversityRouter());
  app.use("/api/users", createUserRouter(config, adapters.avatarStorage));
  app.get("/health", (_req, res) => res.status(200).json({ status: "ok" }));
  app.use((_req, _res, next) => {
    next(
      new ApiError(404, "NOT_FOUND", "The requested resource was not found."),
    );
  });
  app.use(createErrorHandler(config.NODE_ENV));
  return app;
}
