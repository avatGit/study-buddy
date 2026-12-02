import { z } from 'zod';

const passwordSchema = z.string().min(8).max(128);

export const updateCurrentUserSchema = z
  .object({
    fullName: z.string().trim().min(1).max(120),
  })
  .strict();

export const changeCurrentPasswordSchema = z
  .object({
    currentPassword: passwordSchema,
    newPassword: passwordSchema,
  })
  .strict();

export type UpdateCurrentUserInput = z.infer<typeof updateCurrentUserSchema>;
export type ChangeCurrentPasswordInput = z.infer<typeof changeCurrentPasswordSchema>;
