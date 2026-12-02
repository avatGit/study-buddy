import type { RequestHandler } from "express";
import { ApiError } from "../../common/api-error.js";
import {
  changeCurrentPassword,
  getCurrentUser,
  updateCurrentUser,
} from "./user.service.js";
import {
  changeCurrentPasswordSchema,
  updateCurrentUserSchema,
} from "./user.schemas.js";
import type { Environment } from "../../config/env.js";
import type { AvatarStorage } from "./avatar-storage.js";
import { deleteCurrentAvatar, uploadCurrentAvatar } from "./avatar.service.js";

export function createUserController(
  config: Environment,
  storage: AvatarStorage | null,
) {
  const getMe: RequestHandler = async (req, res) => {
    if (!req.auth)
      throw new ApiError(401, "UNAUTHENTICATED", "Authentication is required.");
    res.status(200).json({ user: await getCurrentUser(req.auth, config) });
  };

  const updateMe: RequestHandler = async (req, res) => {
    if (!req.auth)
      throw new ApiError(401, "UNAUTHENTICATED", "Authentication is required.");
    const input = updateCurrentUserSchema.parse(req.body);
    res
      .status(200)
      .json({ user: await updateCurrentUser(req.auth, input, config) });
  };

  const changeMyPassword: RequestHandler = async (req, res) => {
    if (!req.auth)
      throw new ApiError(401, "UNAUTHENTICATED", "Authentication is required.");
    const input = changeCurrentPasswordSchema.parse(req.body);
    await changeCurrentPassword(req.auth, input);
    res.status(204).end();
  };

  const uploadMyAvatar: RequestHandler = async (req, res) => {
    if (!req.auth)
      throw new ApiError(401, "UNAUTHENTICATED", "Authentication is required.");
    res
      .status(200)
      .json({
        user: await uploadCurrentAvatar(req.auth, req.file, config, storage),
      });
  };

  const deleteMyAvatar: RequestHandler = async (req, res) => {
    if (!req.auth)
      throw new ApiError(401, "UNAUTHENTICATED", "Authentication is required.");
    await deleteCurrentAvatar(req.auth, storage);
    res.status(204).end();
  };

  return { getMe, updateMe, changeMyPassword, uploadMyAvatar, deleteMyAvatar };
}
