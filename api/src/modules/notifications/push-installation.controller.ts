import type { RequestHandler } from 'express';
import { ApiError } from '../../common/api-error.js';
import { pushInstallationSchema } from './push-installation.schemas.js';
import {
  registerPushInstallation,
  removePushInstallation,
} from './push-installation.service.js';

const claimsOf = (req: Parameters<RequestHandler>[0]) => {
  if (!req.auth) {
    throw new ApiError(401, 'UNAUTHENTICATED', 'Authentication is required.');
  }
  return req.auth;
};

export const postPushInstallation: RequestHandler = async (req, res) => {
  const { fid } = pushInstallationSchema.parse(req.body);
  await registerPushInstallation(claimsOf(req), fid);
  res.status(204).end();
};

export const deletePushInstallation: RequestHandler = async (req, res) => {
  const { fid } = pushInstallationSchema.parse(req.body);
  await removePushInstallation(claimsOf(req), fid);
  res.status(204).end();
};
