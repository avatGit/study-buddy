import { ApiError } from "../../common/api-error.js";
import argon2 from "argon2";
import mongoose, { Types } from "mongoose";
import type { AuthClaims, PublicUser } from "../auth/auth.types.js";
import { serializeUser } from "../auth/auth.service.js";
import type {
  ChangeCurrentPasswordInput,
  UpdateCurrentUserInput,
} from "./user.schemas.js";
import { AuthSession } from "../auth/models/auth-session.js";
import { User } from "../auth/models/user.js";
import type { Environment } from "../../config/env.js";

export async function getCurrentUser(
  claims: AuthClaims,
  config: Environment,
): Promise<PublicUser> {
  const user = await User.findById(claims.sub)
    .select("fullName email role universityId +avatarPublicId +avatarVersion")
    .lean();
  if (!user)
    throw new ApiError(401, "UNAUTHENTICATED", "Authentication is required.");

  return serializeUser(user, config.CLOUDINARY_CLOUD_NAME);
}

export async function updateCurrentUser(
  claims: AuthClaims,
  input: UpdateCurrentUserInput,
  config: Environment,
): Promise<PublicUser> {
  const user = await User.findById(claims.sub).select(
    "+avatarPublicId +avatarVersion",
  );
  if (!user)
    throw new ApiError(401, "UNAUTHENTICATED", "Authentication is required.");

  user.fullName = input.fullName;
  await user.save();
  return serializeUser(user, config.CLOUDINARY_CLOUD_NAME);
}

export async function changeCurrentPassword(
  claims: AuthClaims,
  input: ChangeCurrentPasswordInput,
): Promise<void> {
  const user = await User.findById(claims.sub).select("+passwordHash");
  if (!user?.passwordHash) {
    throw new ApiError(401, "UNAUTHENTICATED", "Authentication is required.");
  }

  if (!(await argon2.verify(user.passwordHash, input.currentPassword))) {
    throw new ApiError(
      422,
      "VALIDATION_ERROR",
      "The current password is incorrect.",
      [
        {
          path: "currentPassword",
          message: "The current password is incorrect.",
        },
      ],
    );
  }

  const passwordHash = await argon2.hash(input.newPassword, {
    type: argon2.argon2id,
  });
  const userId = new Types.ObjectId(claims.sub);
  const previousHash = user.passwordHash;
  const revokedAt = new Date();

  await mongoose.connection.transaction(async (session) => {
    const updated = await User.updateOne(
      { _id: userId, passwordHash: previousHash },
      { $set: { passwordHash } },
      { session },
    );
    if (updated.modifiedCount !== 1) {
      throw new ApiError(
        409,
        "CONFLICT",
        "Account credentials changed. Please retry.",
      );
    }

    await AuthSession.updateMany(
      { userId, revokedAt: null },
      { $set: { revokedAt } },
      { session },
    );
  });
}
