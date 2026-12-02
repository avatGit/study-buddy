import { Types } from 'mongoose';
import type { AuthClaims } from '../auth/auth.types.js';
import { PushInstallation } from './models/push-installation.js';

function isDuplicateKeyError(error: unknown): boolean {
  return (
    typeof error === 'object' &&
    error !== null &&
    'code' in error &&
    error.code === 11000
  );
}

export async function registerPushInstallation(
  claims: AuthClaims,
  fid: string,
): Promise<void> {
  const userId = new Types.ObjectId(claims.sub);
  try {
    await PushInstallation.updateOne(
      { fid },
      { $set: { userId } },
      { upsert: true, runValidators: true },
    );
  } catch (error) {
    if (!isDuplicateKeyError(error)) throw error;
    await PushInstallation.updateOne(
      { fid },
      { $set: { userId } },
      { upsert: true, runValidators: true },
    );
  }
}

export async function removePushInstallation(
  claims: AuthClaims,
  fid: string,
): Promise<void> {
  await PushInstallation.deleteOne({
    fid,
    userId: new Types.ObjectId(claims.sub),
  });
}
