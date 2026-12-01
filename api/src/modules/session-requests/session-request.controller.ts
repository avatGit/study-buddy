import type { RequestHandler } from 'express';
import { ApiError } from '../../common/api-error.js';
import { getNotificationPushDispatcher } from '../../common/notification-push.js';
import {
  counterProposalSchema,
  createSessionRequestSchema,
  listSessionRequestsQuerySchema,
  sessionRequestIdSchema,
} from './session-request.schemas.js';
import {
  acceptCounterProposal,
  acceptSessionRequest,
  cancelSessionRequest,
  counterProposeSessionRequest,
  createSessionRequest,
  getSessionRequestById,
  listSessionRequests,
  rejectSessionRequest,
} from './session-request.service.js';

const claimsOf = (req: Parameters<RequestHandler>[0]) => {
  if (!req.auth) throw new ApiError(401, 'UNAUTHENTICATED', 'Authentication is required.');
  return req.auth;
};

export const postSessionRequest: RequestHandler = async (req, res) => {
  const input = createSessionRequestSchema.parse(req.body);
  const result = await createSessionRequest(
    claimsOf(req),
    input,
    getNotificationPushDispatcher(req),
  );
  res.status(201).json(result);
};

export const getSessionRequests: RequestHandler = async (req, res) => {
  const query = listSessionRequestsQuerySchema.parse(req.query);
  const result = await listSessionRequests(claimsOf(req), query);
  res.status(200).json(result);
};

export const getSessionRequest: RequestHandler = async (req, res) => {
  const id = sessionRequestIdSchema.parse(req.params.id);
  const result = await getSessionRequestById(claimsOf(req), id);
  res.status(200).json(result);
};

export const postAcceptSessionRequest: RequestHandler = async (req, res) => {
  const id = sessionRequestIdSchema.parse(req.params.id);
  const result = await acceptSessionRequest(
    claimsOf(req),
    id,
    getNotificationPushDispatcher(req),
  );
  res.status(201).json(result);
};

export const postRejectSessionRequest: RequestHandler = async (req, res) => {
  const id = sessionRequestIdSchema.parse(req.params.id);
  const result = await rejectSessionRequest(
    claimsOf(req),
    id,
    getNotificationPushDispatcher(req),
  );
  res.status(200).json(result);
};

export const postCounterProposal: RequestHandler = async (req, res) => {
  const id = sessionRequestIdSchema.parse(req.params.id);
  const input = counterProposalSchema.parse(req.body);
  const result = await counterProposeSessionRequest(
    claimsOf(req),
    id,
    input,
    getNotificationPushDispatcher(req),
  );
  res.status(200).json(result);
};

export const postAcceptCounterProposal: RequestHandler = async (req, res) => {
  const id = sessionRequestIdSchema.parse(req.params.id);
  const result = await acceptCounterProposal(
    claimsOf(req),
    id,
    getNotificationPushDispatcher(req),
  );
  res.status(201).json(result);
};

export const postCancelSessionRequest: RequestHandler = async (req, res) => {
  const id = sessionRequestIdSchema.parse(req.params.id);
  const result = await cancelSessionRequest(claimsOf(req), id);
  res.status(200).json(result);
};
