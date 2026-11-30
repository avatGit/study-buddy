import { v2 as cloudinary } from "cloudinary";

export function avatarUrl(
  cloudName: string | undefined,
  publicId: string | null | undefined,
  version: number | null | undefined,
): string | null {
  if (!cloudName || !publicId || version === null || version === undefined)
    return null;
  return cloudinary.url(publicId, {
    cloud_name: cloudName,
    secure: true,
    version,
    format: "webp",
    analytics: false,
  });
}
