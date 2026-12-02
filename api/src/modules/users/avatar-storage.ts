import { v2 as cloudinary } from "cloudinary";
import type { Environment } from "../../config/env.js";

export interface AvatarAsset {
  publicId: string;
  version: number;
}

export interface AvatarStorage {
  upload(bytes: Buffer): Promise<AvatarAsset>;
  remove(publicId: string): Promise<void>;
}

export function hasAvatarStorage(config: Environment): boolean {
  return Boolean(
    config.CLOUDINARY_CLOUD_NAME &&
    config.CLOUDINARY_API_KEY &&
    config.CLOUDINARY_API_SECRET,
  );
}

export function createCloudinaryAvatarStorage(
  config: Environment,
): AvatarStorage | null {
  if (!hasAvatarStorage(config)) return null;
  cloudinary.config({
    cloud_name: config.CLOUDINARY_CLOUD_NAME!,
    api_key: config.CLOUDINARY_API_KEY!,
    api_secret: config.CLOUDINARY_API_SECRET!,
    secure: true,
  });
  return {
    upload: (bytes) =>
      new Promise((resolve, reject) => {
        const stream = cloudinary.uploader.upload_stream(
          {
            folder: "studybuddy/avatars",
            resource_type: "image",
            format: "webp",
          },
          (error, result) => {
            if (error || !result)
              return reject(new Error("Avatar provider upload failed."));
            resolve({ publicId: result.public_id, version: result.version });
          },
        );
        stream.end(bytes);
      }),
    remove: async (publicId) => {
      const result = await cloudinary.uploader.destroy(publicId, {
        resource_type: "image",
        invalidate: true,
      });
      if (result.result !== "ok" && result.result !== "not found") {
        throw new Error("Avatar provider deletion failed.");
      }
    },
  };
}
