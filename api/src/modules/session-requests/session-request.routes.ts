import { Router } from 'express';
import { authenticate } from '../../middleware/authenticate.js';
import type { Environment } from '../../config/env.js';
import {
  getSessionRequest,
  getSessionRequests,
  postAcceptCounterProposal,
  postAcceptSessionRequest,
  postCancelSessionRequest,
  postCounterProposal,
  postRejectSessionRequest,
  postSessionRequest,
} from './session-request.controller.js';

export function createSessionRequestRouter(config: Environment): Router {
  const router = Router();
  router.use(authenticate(config));

  router.post('/', postSessionRequest);
  router.get('/', getSessionRequests);
  router.get('/:id', getSessionRequest);
  router.post('/:id/accept', postAcceptSessionRequest);
  router.post('/:id/reject', postRejectSessionRequest);
  router.post('/:id/counter-proposals', postCounterProposal);
  router.post('/:id/accept-counter-proposal', postAcceptCounterProposal);
  router.post('/:id/cancel', postCancelSessionRequest);

  return router;
}
