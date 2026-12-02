import { z } from 'zod';

const objectIdSchema = z.string().regex(/^[a-f\d]{24}$/i, 'Expected a MongoDB ObjectId.');

const sessionStatusValues = [
  'UPCOMING',
  'CANCELLED',
  'HELD',
  'NO_SHOW_LEARNER',
  'NO_SHOW_TUTOR',
  'DISPUTED',
  'RESOLVED_NO_FAULT',
] as const;

const roleValues = ['learner', 'tutor'] as const;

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

const dateFilterSchema = z
  .string()
  .datetime({ offset: true })
  .transform((v) => new Date(v));

export const sessionIdSchema = objectIdSchema;

export const listSessionsQuerySchema = z
  .object({
    page: positiveIntSchema.optional().default(1),
    limit: limitSchema.optional().default(20),
    role: z.enum(roleValues).optional(),
    status: z.enum(sessionStatusValues).optional(),
    from: dateFilterSchema.optional(),
    to: dateFilterSchema.optional(),
  })
  .strict()
  .refine(({ from, to }) => !from || !to || from <= to, {
    message: 'from must be earlier than or equal to to.',
    path: ['to'],
  });

export const cancelSessionSchema = z
  .object({
    reason: z.string().trim().min(1, 'A cancellation reason is required.').max(1000),
  })
  .strict();

export const completeSessionSchema = z
  .object({
    outcome: z.enum(['HELD', 'NO_SHOW_LEARNER']),
  })
  .strict();

export const openDisputeSchema = z
  .object({
    type: z.enum(['NO_SHOW_TUTOR', 'CONTEST_HELD', 'CONTEST_NO_SHOW_LEARNER']),
    reason: z.string().trim().min(1, 'A dispute reason is required.').max(2000),
  })
  .strict();

export type ListSessionsQuery = z.infer<typeof listSessionsQuerySchema>;
export type CancelSessionInput = z.infer<typeof cancelSessionSchema>;
export type CompleteSessionInput = z.infer<typeof completeSessionSchema>;
export type OpenDisputeInput = z.infer<typeof openDisputeSchema>;
