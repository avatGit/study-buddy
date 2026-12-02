import type { RequestHandler } from "express";
import { ApiError } from "../../common/api-error.js";
import {
  adminReviewIdSchema,
  hideReviewSchema,
  restoreReviewSchema,
} from "./review.schemas.js";
import { hideReviewAsAdmin, restoreReviewAsAdmin } from "./review.service.js";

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

export const postHideReview: RequestHandler = async (req, res) => {
  const claims = adminClaimsOf(req);
  const id = adminReviewIdSchema.parse(req.params.id);
  const input = hideReviewSchema.parse(req.body);
  res.status(200).json(await hideReviewAsAdmin(claims, id, input.reason));
};

export const postRestoreReview: RequestHandler = async (req, res) => {
  const claims = adminClaimsOf(req);
  const id = adminReviewIdSchema.parse(req.params.id);
  rejectBody(req);
  restoreReviewSchema.parse(req.body ?? {});
  res.status(200).json(await restoreReviewAsAdmin(claims, id));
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
