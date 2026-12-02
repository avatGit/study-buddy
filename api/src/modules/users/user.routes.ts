import { Router } from "express";
import multer, { MulterError } from "multer";
import rateLimit from "express-rate-limit";
import { ApiError } from "../../common/api-error.js";
import type { Environment } from "../../config/env.js";
import { authenticate } from "../../middleware/authenticate.js";
import { createUserController } from "./user.controller.js";
import {
  createCloudinaryAvatarStorage,
  type AvatarStorage,
} from "./avatar-storage.js";

export function createUserRouter(
  config: Environment,
  injectedStorage?: AvatarStorage | null,
): Router {
  const router = Router();
  router.use(authenticate(config));
  const storage =
    injectedStorage === undefined
      ? createCloudinaryAvatarStorage(config)
      : injectedStorage;
  const controller = createUserController(config, storage);
  const avatarUpload = multer({
    storage: multer.memoryStorage(),
    limits: { fileSize: 5 * 1024 * 1024, files: 1, fields: 0 },
  });
  const parseAvatar: import("express").RequestHandler = (req, res, next) => {
    avatarUpload.single("avatar")(req, res, (error: unknown) => {
      if (!error) return next();
      if (error instanceof MulterError) {
        const message =
          error.code === "LIMIT_FILE_SIZE"
            ? "Image must be 5 MB or smaller."
            : "Upload exactly one file in the avatar field.";
        return next(
          new ApiError(
            422,
            "VALIDATION_ERROR",
            "The selected avatar is invalid.",
            [{ path: "avatar", message }],
          ),
        );
      }
      next(error);
    });
  };
  router.get("/me", controller.getMe);
  router.patch("/me", controller.updateMe);
  router.put("/me/avatar", parseAvatar, controller.uploadMyAvatar);
  router.delete("/me/avatar", controller.deleteMyAvatar);
  router.post(
    "/me/password",
    rateLimit({
      windowMs: 15 * 60 * 1000,
      limit: 10,
      standardHeaders: "draft-8",
      legacyHeaders: false,
      handler: (_req, _res, next) => {
        next(
          new ApiError(
            429,
            "RATE_LIMITED",
            "Too many password change attempts. Try again later.",
          ),
        );
      },
    }),
    controller.changeMyPassword,
  );
  return router;
}
