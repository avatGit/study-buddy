import { z } from 'zod';

export const pushInstallationSchema = z
  .object({
    fid: z
      .string()
      .regex(/^[cdef][A-Za-z0-9_-]{21}$/, 'Invalid Firebase installation ID.'),
  })
  .strict();
