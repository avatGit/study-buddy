import { Router } from 'express';
import type { Environment } from '../../config/env.js';
import { authenticate } from '../../middleware/authenticate.js';
import { getParticipantDispute } from './dispute.controller.js';
import {
  getAdminDispute,
  getAdminDisputes,
  postResolveAdminDispute,
} from './dispute.controller.js';

export function createAdminDisputeRouter(config: Environment): Router {
  const router = Router();
  router.use(authenticate(config));

  router.get('/', getAdminDisputes);
  router.get('/:id', getAdminDispute);
  router.post('/:id/resolve', postResolveAdminDispute);

  return router;
}

export function createParticipantDisputeRouter(config: Environment): Router {
  const router = Router();
  router.use(authenticate(config));
  router.get('/:id', getParticipantDispute);
  return router;
}
