import type { RequestHandler } from "express";
import { ApiError } from "../../common/api-error.js";
import {
  adminTutorProfileIdSchema,
  restoreTutorProfileSchema,
  suspendTutorProfileSchema,
} from "./tutor.schemas.js";
import {
  restoreTutorProfileAsAdmin,
  suspendTutorProfileAsAdmin,
} from "./tutor.service.js";

const claimsOf = (req: Parameters<RequestHandler>[0]) => {
  if (!req.auth) {
    throw new ApiError(401, "UNAUTHENTICATED", "Authentication is required.");
  }
  return req.auth;
};

const adminClaimsOf = (req: Parameters<RequestHandler>[0]) => {
  const claims = claimsOf(req);
  if (claims.role !== "ADMIN") {
    throw new ApiError(403, "FORBIDDEN", "Administrator access is required.");
  }
  return claims;
};

export const postSuspendTutorProfile: RequestHandler = async (req, res) => {
  const claims = adminClaimsOf(req);
  const id = adminTutorProfileIdSchema.parse(req.params.id);
  const input = suspendTutorProfileSchema.parse(req.body);
  res
    .status(200)
    .json(await suspendTutorProfileAsAdmin(claims, id, input.reason));
};

export const postRestoreTutorProfile: RequestHandler = async (req, res) => {
  const claims = adminClaimsOf(req);
  const id = adminTutorProfileIdSchema.parse(req.params.id);
  rejectBody(req);
  restoreTutorProfileSchema.parse(req.body ?? {});
  res.status(200).json(await restoreTutorProfileAsAdmin(claims, id));
};

function rejectBody(req: Parameters<RequestHandler>[0]): void {
  const contentLength = Number(req.get("content-length") ?? 0);
  if (contentLength > 0 || req.get("transfer-encoding") !== undefined) {
    throw new ApiError(
      422,
      "VALIDATION_ERROR",
      "This route does not accept a request body.",
      [{ path: "body", message: "A request body is not allowed." }],
    );
  }
}
