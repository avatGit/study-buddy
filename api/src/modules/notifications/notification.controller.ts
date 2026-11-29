import type { RequestHandler } from 'express';
import { ApiError } from '../../common/api-error.js';
import { listNotificationsQuerySchema, notificationIdSchema } from './notification.schemas.js';
import { listNotifications, markNotificationRead } from './notification.service.js';

const claimsOf = (req: Parameters<RequestHandler>[0]) => {
  if (!req.auth) throw new ApiError(401, 'UNAUTHENTICATED', 'Authentication is required.');
  return req.auth;
};

export const getNotifications: RequestHandler = async (req, res) => {
  const query = listNotificationsQuerySchema.parse(req.query);
  res.status(200).json(await listNotifications(claimsOf(req), query));
};

export const patchNotificationRead: RequestHandler = async (req, res) => {
  const id = notificationIdSchema.parse(req.params.id);
  res.status(200).json(await markNotificationRead(claimsOf(req), id));
};
