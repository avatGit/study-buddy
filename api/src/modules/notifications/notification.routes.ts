import { Router } from 'express';
import type { Environment } from '../../config/env.js';
import { authenticate } from '../../middleware/authenticate.js';
import { getNotifications, patchNotificationRead } from './notification.controller.js';

export function createNotificationRouter(config: Environment): Router {
  const router = Router();
  router.use(authenticate(config));
  router.get('/', getNotifications);
  router.patch('/:id/read', patchNotificationRead);
  return router;
}
