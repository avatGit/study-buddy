import { z } from 'zod';

const objectIdSchema = z.string().regex(/^[a-f\d]{24}$/i, 'Expected a MongoDB ObjectId.');

const timeZoneSchema = z
  .string()
  .trim()
  .min(1)
  .refine((value) => {
    try {
      new Intl.DateTimeFormat('en-US', { timeZone: value });
      return true;
    } catch (error) {
      if (error instanceof RangeError) return false;
      throw error;
    }
  }, 'Expected a valid IANA time zone.');

const utcDateSchema = z
  .string()
  .datetime({ offset: true })
  .transform((v) => new Date(v));

export const createSessionRequestSchema = z
  .object({
    tutorProfileId: objectIdSchema,
    subjectId: objectIdSchema,
    startAt: utcDateSchema,
    endAt: utcDateSchema,
    timeZone: timeZoneSchema,
  })
  .strict()
  .refine(({ startAt, endAt }) => endAt > startAt, {
    message: 'endAt must be after startAt.',
    path: ['endAt'],
  })
  .refine(({ startAt }) => startAt > new Date(), {
    message: 'startAt must be in the future.',
    path: ['startAt'],
  });

export const counterProposalSchema = z
  .object({
    startAt: utcDateSchema,
    endAt: utcDateSchema,
    timeZone: timeZoneSchema,
  })
  .strict()
  .refine(({ startAt, endAt }) => endAt > startAt, {
    message: 'endAt must be after startAt.',
    path: ['endAt'],
  })
  .refine(({ startAt }) => startAt > new Date(), {
    message: 'startAt must be in the future.',
    path: ['startAt'],
  });

export const sessionRequestIdSchema = objectIdSchema;

const statusValues = ['PENDING', 'COUNTER_PROPOSED', 'ACCEPTED', 'REJECTED', 'CANCELLED', 'EXPIRED'] as const;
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

export const listSessionRequestsQuerySchema = z
  .object({
    page: positiveIntSchema.optional().default(1),
    limit: limitSchema.optional().default(20),
    status: z.enum(statusValues).optional(),
    role: z.enum(roleValues).optional(),
  })
  .strict();

export type CreateSessionRequestInput = z.infer<typeof createSessionRequestSchema>;
export type CounterProposalInput = z.infer<typeof counterProposalSchema>;
export type ListSessionRequestsQuery = z.infer<typeof listSessionRequestsQuerySchema>;
