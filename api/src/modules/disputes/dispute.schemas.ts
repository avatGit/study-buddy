import { z } from 'zod';

const objectIdSchema = z.string().regex(/^[a-f\d]{24}$/i, 'Expected a MongoDB ObjectId.');

const positiveIntSchema = z
  .union([z.string(), z.number()])
  .transform((v) => Number(v))
  .refine((v) => Number.isInteger(v) && v >= 1, { message: 'Must be a positive integer.' });

const limitSchema = z
  .union([z.string(), z.number()])
  .transform((v) => Number(v))
  .refine((v) => Number.isInteger(v) && v >= 1 && v <= 100, {
    message: 'Must be an integer from 1 through 100.',
  });

export const disputeIdSchema = objectIdSchema;

export const listAdminDisputesQuerySchema = z
  .object({
    page: positiveIntSchema.optional().default(1),
    limit: limitSchema.optional().default(20),
    status: z.enum(['OPEN', 'RESOLVED']).optional(),
  })
  .strict();

export const resolveDisputeSchema = z
  .object({
    outcome: z.enum(['HELD', 'NO_SHOW_LEARNER', 'NO_SHOW_TUTOR', 'RESOLVED_NO_FAULT']),
    rationale: z.string().trim().min(1, 'A resolution rationale is required.').max(2000),
  })
  .strict();

export type ListAdminDisputesQuery = z.infer<typeof listAdminDisputesQuerySchema>;
export type ResolveDisputeInput = z.infer<typeof resolveDisputeSchema>;
