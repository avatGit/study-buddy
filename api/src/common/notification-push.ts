import type { Request } from 'express';
import type { NotificationPushDispatcher } from '../modules/notifications/notification.service.js';

export function getNotificationPushDispatcher(
  req: Request,
): NotificationPushDispatcher | undefined {
  const dispatcher: unknown = req.app.locals.notificationPushDispatcher;
  return typeof dispatcher === 'function'
    ? (dispatcher as NotificationPushDispatcher)
    : undefined;
}
