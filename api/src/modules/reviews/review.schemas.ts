import { z } from 'zod';
import { sessionIdSchema } from '../sessions/session.schemas.js';
import { tutorProfileIdSchema } from '../tutors/tutor.schemas.js';

const positiveIntegerQuery = z
  .string()
  .regex(/^\d+$/, 'Expected a positive integer.')
  .transform(Number)
  .pipe(z.number().int().safe().min(1));

export const reviewSessionIdSchema = sessionIdSchema;
export const reviewTutorIdSchema = tutorProfileIdSchema;

export const createReviewSchema = z
  .object({
    rating: z.number().int().min(1).max(5),
  })
  .strict();

export const listTutorReviewsQuerySchema = z
  .object({
    page: positiveIntegerQuery.optional(),
    limit: positiveIntegerQuery.pipe(z.number().max(100)).optional(),
  })
  .strict()
  .superRefine(({ page, limit }, context) => {
    const currentPage = page ?? 1;
    const currentLimit = limit ?? 20;
    if (!Number.isSafeInteger((currentPage - 1) * currentLimit)) {
      context.addIssue({
        code: 'custom',
        path: ['page'],
        message: 'The requested page offset is too large.',
      });
    }
  })
  .transform((query) => ({
    page: query.page ?? 1,
    limit: query.limit ?? 20,
  }));

export type CreateReviewInput = z.infer<typeof createReviewSchema>;
export type ListTutorReviewsQuery = z.infer<typeof listTutorReviewsQuerySchema>;
