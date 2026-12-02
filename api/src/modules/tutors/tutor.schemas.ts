import { z } from "zod";

const objectIdSchema = z
  .string()
  .regex(/^[a-f\d]{24}$/i, "Expected a MongoDB ObjectId.");

export const profileInputSchema = z
  .object({
    displayName: z.string().trim().min(1).max(120),
    bio: z.string().trim().max(5000),
    studyLevel: z.enum(["LICENCE", "MASTER", "DOCTORAT"]).nullable().optional(),
    universityId: objectIdSchema.nullable().optional(),
  })
  .strict();

export const subjectIdsInputSchema = z
  .object({
    subjectIds: z
      .array(objectIdSchema)
      .max(5, "A tutor can select at most five subjects."),
    customSubjects: z
      .array(z.string().trim().min(1).max(120))
      .max(5)
      .optional(),
  })
  .strict()
  .superRefine(({ subjectIds, customSubjects = [] }, context) => {
    if (new Set(subjectIds).size !== subjectIds.length) {
      context.addIssue({
        code: "custom",
        message: "Subject IDs must not contain duplicates.",
        path: ["subjectIds"],
      });
    }
    if (subjectIds.length + customSubjects.length > 5) {
      context.addIssue({
        code: "custom",
        message: "A tutor can select at most five subjects in total.",
        path: ["customSubjects"],
      });
    }
    const normalized = customSubjects.map((name) =>
      name.normalize("NFKC").trim().replace(/\s+/g, " ").toLocaleLowerCase(),
    );
    if (new Set(normalized).size !== normalized.length) {
      context.addIssue({
        code: "custom",
        message: "Custom subjects must not contain duplicates.",
        path: ["customSubjects"],
      });
    }
  });

const dayOfWeekSchema = z.number().int().min(0).max(6);
const localTimeSchema = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/);
const timeZoneSchema = z
  .string()
  .trim()
  .min(1)
  .refine((value) => {
    try {
      new Intl.DateTimeFormat("en-US", { timeZone: value });
      return true;
    } catch (error) {
      if (error instanceof RangeError) return false;
      throw error;
    }
  }, "Expected a valid IANA time zone.");

export const availabilityInputSchema = z
  .object({
    dayOfWeek: dayOfWeekSchema,
    startTime: localTimeSchema,
    endTime: localTimeSchema,
    timeZone: timeZoneSchema,
  })
  .strict()
  .refine(({ startTime, endTime }) => startTime < endTime, {
    message: "endTime must be later than startTime on the same weekday.",
    path: ["endTime"],
  });

export const availabilityPatchSchema = z
  .object({
    dayOfWeek: dayOfWeekSchema.optional(),
    startTime: localTimeSchema.optional(),
    endTime: localTimeSchema.optional(),
    timeZone: timeZoneSchema.optional(),
  })
  .strict()
  .refine((input) => Object.keys(input).length > 0, {
    message: "At least one availability field is required.",
  });

export const tutorProfileIdSchema = objectIdSchema;
export const availabilityIdSchema = objectIdSchema;

export const adminTutorProfileIdSchema = objectIdSchema;

export const suspendTutorProfileSchema = z
  .object({
    reason: z
      .string()
      .trim()
      .min(1, "A suspension reason is required.")
      .max(2000),
  })
  .strict();

export const restoreTutorProfileSchema = z.object({}).strict();

export type ProfileInput = z.infer<typeof profileInputSchema>;
export type SubjectIdsInput = z.infer<typeof subjectIdsInputSchema>;
export type AvailabilityInput = z.infer<typeof availabilityInputSchema>;
export type AvailabilityPatch = z.infer<typeof availabilityPatchSchema>;
export type SuspendTutorProfileInput = z.infer<
  typeof suspendTutorProfileSchema
>;
