import sharp from "sharp";
import { Types } from "mongoose";
import { ApiError } from "../../common/api-error.js";
import type { Environment } from "../../config/env.js";
import { serializeUser } from "../auth/auth.service.js";
import type { AuthClaims, PublicUser } from "../auth/auth.types.js";
import { User } from "../auth/models/user.js";
import type { AvatarStorage } from "./avatar-storage.js";

const allowedFormats = new Set(["jpeg", "png", "webp"]);
const maxUploadBytes = 5 * 1024 * 1024;
const maxInputPixels = 40_000_000;

export async function uploadCurrentAvatar(
  claims: AuthClaims,
  file: Express.Multer.File | undefined,
  config: Environment,
  storage: AvatarStorage | null,
): Promise<PublicUser> {
  if (!storage) throw storageUnavailable();
  if (!file) throw avatarValidation("avatar", "Choose one image file.");
  if (file.size > maxUploadBytes)
    throw avatarValidation("avatar", "Image must be 5 MB or smaller.");
  const supportedMime = new Map([
    ["image/jpeg", "jpeg"],
    ["image/png", "png"],
    ["image/webp", "webp"],
  ]);
  if (!supportedMime.has(file.mimetype)) {
    throw avatarValidation(
      "avatar",
      "Only JPEG, PNG and WebP images are supported.",
    );
  }

  let normalized: Buffer;
  try {
    const source = sharp(file.buffer, {
      limitInputPixels: maxInputPixels,
      failOn: "error",
    });
    const metadata = await source.metadata();
    if (
      !metadata.format ||
      !allowedFormats.has(metadata.format) ||
      supportedMime.get(file.mimetype) !== metadata.format
    ) {
      throw new Error("Image format does not match the supported file type.");
    }
    if (
      !metadata.width ||
      !metadata.height ||
      metadata.width * metadata.height > maxInputPixels
    ) {
      throw new Error("Image dimensions are invalid or too large.");
    }
    normalized = await source
      .rotate()
      .resize(512, 512, { fit: "cover" })
      .webp({ quality: 82 })
      .toBuffer();
  } catch {
    throw avatarValidation(
      "avatar",
      "The selected file is not a valid supported image.",
    );
  }

  const userId = new Types.ObjectId(claims.sub);
  const existing = await User.findById(userId).select(
    "+avatarPublicId +avatarVersion",
  );
  if (!existing)
    throw new ApiError(401, "UNAUTHENTICATED", "Authentication is required.");
  const previousPublicId = existing.avatarPublicId ?? null;
  const previousVersion = existing.avatarVersion ?? null;
  let uploaded;
  try {
    uploaded = await storage.upload(normalized);
  } catch {
    throw new ApiError(
      502,
      "AVATAR_PROVIDER_ERROR",
      "The profile photo could not be uploaded. Please retry.",
    );
  }
  let saved;
  try {
    const expectedAvatar = previousPublicId
      ? { avatarPublicId: previousPublicId, avatarVersion: previousVersion }
      : {
          $or: [
            { avatarPublicId: null },
            { avatarPublicId: { $exists: false } },
          ],
        };
    saved = await User.findOneAndUpdate(
      { _id: userId, ...expectedAvatar },
      {
        $set: {
          avatarPublicId: uploaded.publicId,
          avatarVersion: uploaded.version,
        },
      },
      { new: true, runValidators: true },
    ).select("+avatarPublicId +avatarVersion");
    if (!saved) {
      throw new ApiError(
        409,
        "CONFLICT",
        "Avatar changed concurrently. Please retry.",
      );
    }
  } catch (error) {
    await tryRemove(storage, uploaded.publicId);
    throw error;
  }

  if (previousPublicId && previousPublicId !== uploaded.publicId) {
    await tryRemove(storage, previousPublicId);
  }
  return serializeUser(saved, config.CLOUDINARY_CLOUD_NAME);
}

export async function deleteCurrentAvatar(
  claims: AuthClaims,
  storage: AvatarStorage | null,
): Promise<void> {
  if (!storage) throw storageUnavailable();
  const userId = new Types.ObjectId(claims.sub);
  const user = await User.findById(userId).select(
    "+avatarPublicId +avatarVersion",
  );
  if (!user)
    throw new ApiError(401, "UNAUTHENTICATED", "Authentication is required.");
  const publicId = user.avatarPublicId;
  if (!publicId) return;
  const cleared = await User.findOneAndUpdate(
    {
      _id: userId,
      avatarPublicId: publicId,
      avatarVersion: user.avatarVersion,
    },
    { $set: { avatarPublicId: null, avatarVersion: null } },
    { new: true },
  );
  if (!cleared)
    throw new ApiError(
      409,
      "CONFLICT",
      "Avatar changed concurrently. Please retry.",
    );
  await tryRemove(storage, publicId);
}

function storageUnavailable(): ApiError {
  return new ApiError(
    503,
    "SERVICE_UNAVAILABLE",
    "Profile photos are not configured on this service.",
  );
}

function avatarValidation(path: string, message: string): ApiError {
  return new ApiError(
    422,
    "VALIDATION_ERROR",
    "The selected avatar is invalid.",
    [{ path, message }],
  );
}

async function tryRemove(
  storage: AvatarStorage,
  publicId: string,
): Promise<void> {
  try {
    await storage.remove(publicId);
  } catch {
    // Provider cleanup is best-effort after the database points at the new asset or no asset.
  }
}
