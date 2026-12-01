import { Router } from 'express';
import type { Environment } from '../../config/env.js';
import { authenticate } from '../../middleware/authenticate.js';
import {
  deletePushInstallation,
  postPushInstallation,
} from './push-installation.controller.js';

export function createPushInstallationRouter(config: Environment): Router {
  const router = Router();
  router.use(authenticate(config));
  router.post('/', postPushInstallation);
  router.delete('/', deletePushInstallation);
  return router;
}
