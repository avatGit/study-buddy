import { z } from "zod";

const optionalSecret = z.preprocess(
  (value) =>
    typeof value === "string" && value.trim() === "" ? undefined : value,
  z.string().min(1).optional(),
);

const envSchema = z
  .object({
    NODE_ENV: z
      .enum(["development", "test", "production"])
      .default("development"),
    PORT: z.coerce.number().int().positive().default(3000),
    MONGODB_URI: z.string().min(1),
    ACCESS_TOKEN_SECRET: z.string().min(32),
    ACCESS_TOKEN_TTL: z
      .string()
      .regex(/^[1-9]\d*[smhd]$/)
      .default("15m"),
    REFRESH_TOKEN_TTL_DAYS: z.coerce.number().int().positive().default(30),
    CLIENT_ORIGIN: z
      .string()
      .url()
      .refine((value) => {
        const url = new URL(value);
        return (
          (url.protocol === "http:" || url.protocol === "https:") &&
          url.pathname === "/" &&
          !url.search &&
          !url.hash
        );
      }, "CLIENT_ORIGIN must be an HTTP(S) origin without a path")
      .transform((value) => new URL(value).origin)
      .default("http://localhost:3000"),
    CLOUDINARY_CLOUD_NAME: optionalSecret,
    CLOUDINARY_API_KEY: optionalSecret,
    CLOUDINARY_API_SECRET: optionalSecret,
    FIREBASE_SERVICE_ACCOUNT_PATH: optionalSecret,
  })
  .superRefine((env, context) => {
    const configured = [
      env.CLOUDINARY_CLOUD_NAME,
      env.CLOUDINARY_API_KEY,
      env.CLOUDINARY_API_SECRET,
    ];
    if (configured.some(Boolean) && configured.some((value) => !value)) {
      context.addIssue({
        code: "custom",
        message:
          "Cloudinary configuration must be provided completely or omitted.",
      });
    }
  });

export type Environment = z.infer<typeof envSchema>;

export function loadEnvironment(
  source: NodeJS.ProcessEnv = process.env,
): Environment {
  return envSchema.parse(source);
}
