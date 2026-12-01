import type { RequestHandler } from 'express';
import { ApiError } from '../../common/api-error.js';
import { getNotificationPushDispatcher } from '../../common/notification-push.js';
import {
  cancelSessionSchema,
  completeSessionSchema,
  listSessionsQuerySchema,
  openDisputeSchema,
  sessionIdSchema,
} from './session.schemas.js';
import {
  cancelSession,
  completeSession,
  getSessionById,
  listSessions,
  openSessionDispute,
} from './session.service.js';

const claimsOf = (req: Parameters<RequestHandler>[0]) => {
  if (!req.auth) throw new ApiError(401, 'UNAUTHENTICATED', 'Authentication is required.');
  return req.auth;
};

export const getSessions: RequestHandler = async (req, res) => {
  const query = listSessionsQuerySchema.parse(req.query);
  res.status(200).json(await listSessions(claimsOf(req), query));
};

export const getSession: RequestHandler = async (req, res) => {
  const id = sessionIdSchema.parse(req.params.id);
  res.status(200).json(await getSessionById(claimsOf(req), id));
};

export const postCancelSession: RequestHandler = async (req, res) => {
  const id = sessionIdSchema.parse(req.params.id);
  const input = cancelSessionSchema.parse(req.body);
  res
    .status(200)
    .json(
      await cancelSession(
        claimsOf(req),
        id,
        input,
        getNotificationPushDispatcher(req),
      ),
    );
};

export const postCompleteSession: RequestHandler = async (req, res) => {
  const id = sessionIdSchema.parse(req.params.id);
  const input = completeSessionSchema.parse(req.body);
  res.status(200).json(await completeSession(claimsOf(req), id, input));
};

export const postOpenDispute: RequestHandler = async (req, res) => {
  const id = sessionIdSchema.parse(req.params.id);
  const input = openDisputeSchema.parse(req.body);
  res.status(201).json(
    await openSessionDispute(
      claimsOf(req),
      id,
      input,
      getNotificationPushDispatcher(req),
    ),
  );
};
