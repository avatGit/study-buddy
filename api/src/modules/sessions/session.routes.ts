import { Router } from 'express';
import type { Environment } from '../../config/env.js';
import { authenticate } from '../../middleware/authenticate.js';
import {
  getSession,
  getSessions,
  postCancelSession,
  postCompleteSession,
  postOpenDispute,
} from './session.controller.js';

export function createSessionRouter(config: Environment): Router {
  const router = Router();
  router.use(authenticate(config));

  router.get('/', getSessions);
  router.get('/:id', getSession);
  router.post('/:id/cancel', postCancelSession);
  router.post('/:id/complete', postCompleteSession);
  router.post('/:id/disputes', postOpenDispute);

  return router;
}
