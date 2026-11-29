import { z } from 'zod';

const positiveIntegerQuery = z
  .string()
  .regex(/^\d+$/, 'Expected a positive integer.')
  .transform(Number)
  .pipe(z.number().int().safe().min(1));

export const notificationIdSchema = z.string().regex(/^[a-f\d]{24}$/i, 'Expected a MongoDB ObjectId.');

export const listNotificationsQuerySchema = z
  .object({
    page: positiveIntegerQuery.optional(),
    limit: positiveIntegerQuery.pipe(z.number().max(100)).optional(),
    read: z.enum(['true', 'false']).transform((value) => value === 'true').optional(),
  })
  .strict()
  .superRefine(({ page, limit }, context) => {
    if (!Number.isSafeInteger(((page ?? 1) - 1) * (limit ?? 20))) {
      context.addIssue({ code: 'custom', path: ['page'], message: 'The requested page offset is too large.' });
    }
  })
  .transform(({ page, limit, ...rest }) => ({ page: page ?? 1, limit: limit ?? 20, ...rest }));

export type ListNotificationsQuery = z.infer<typeof listNotificationsQuerySchema>;
