import type { RequestHandler } from 'express';
import { ApiError } from '../../common/api-error.js';
import { getNotificationPushDispatcher } from '../../common/notification-push.js';
import {
  disputeIdSchema,
  listAdminDisputesQuerySchema,
  resolveDisputeSchema,
} from './dispute.schemas.js';
import {
  getParticipantDisputeDetail,
  getAdminDisputeDetail,
  listAdminDisputes,
  resolveAdminDispute,
} from './dispute.service.js';

const claimsOf = (req: Parameters<RequestHandler>[0]) => {
  if (!req.auth) throw new ApiError(401, 'UNAUTHENTICATED', 'Authentication is required.');
  return req.auth;
};

export const getAdminDisputes: RequestHandler = async (req, res) => {
  const query = listAdminDisputesQuerySchema.parse(req.query);
  res.status(200).json(await listAdminDisputes(claimsOf(req), query));
};

export const getParticipantDispute: RequestHandler = async (req, res) => {
  const id = disputeIdSchema.parse(req.params.id);
  res.status(200).json(await getParticipantDisputeDetail(claimsOf(req), id));
};

export const getAdminDispute: RequestHandler = async (req, res) => {
  const id = disputeIdSchema.parse(req.params.id);
  res.status(200).json(await getAdminDisputeDetail(claimsOf(req), id));
};

export const postResolveAdminDispute: RequestHandler = async (req, res) => {
  const id = disputeIdSchema.parse(req.params.id);
  const input = resolveDisputeSchema.parse(req.body);
  res.status(200).json(
    await resolveAdminDispute(
      claimsOf(req),
      id,
      input,
      getNotificationPushDispatcher(req),
    ),
  );
};
