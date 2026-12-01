import argon2 from "argon2";
import mongoose from "mongoose";
import { createInterface, emitKeypressEvents } from "node:readline";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { connectDatabase } from "../config/database.js";
import { loadEnvironment, type Environment } from "../config/env.js";
import { loginSchema, type Credentials } from "../modules/auth/auth.schemas.js";
import { User } from "../modules/auth/models/user.js";

const atlasConfirmation = "CREATE ADMIN IN ATLAS";
const atlasHostSuffix = ".mongodb.net";

export interface AtlasTarget {
  host: string;
  database: string;
}

export class AdminProvisioningError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "AdminProvisioningError";
  }
}

export function parseAdminTargetArgs(args: string[]): void {
  if (args.length !== 2 || args[0] !== "--target" || args[1] !== "atlas") {
    throw new AdminProvisioningError(
      "Usage: npm run admin:create -- --target atlas",
    );
  }
}

export function describeAtlasTarget(uri: string): AtlasTarget {
  let target: URL;
  try {
    target = new URL(uri);
  } catch {
    throw new AdminProvisioningError(
      "The configured MongoDB URI is not a valid Atlas SRV connection string.",
    );
  }

  const host = target.hostname.toLowerCase();
  let database: string;
  try {
    database = decodeURIComponent(target.pathname.slice(1).split("/")[0] ?? "");
  } catch {
    throw new AdminProvisioningError(
      "The configured Atlas URI does not contain a valid database name.",
    );
  }
  if (
    target.protocol !== "mongodb+srv:" ||
    !host.endsWith(atlasHostSuffix) ||
    host.length <= atlasHostSuffix.length ||
    !database ||
    [...database].some((character) => {
      const codePoint = character.codePointAt(0) ?? 0;
      return codePoint <= 31 || codePoint === 127;
    })
  ) {
    throw new AdminProvisioningError(
      "The configured database could not be verified as an Atlas SRV target with a database name.",
    );
  }

  return { host, database };
}

export function validateAdminBootstrapEnvironment(
  source: NodeJS.ProcessEnv = process.env,
): { environment: Environment; target: AtlasTarget } {
  let environment: Environment;
  try {
    environment = loadEnvironment(source);
  } catch {
    throw new AdminProvisioningError(
      "The API environment is invalid. Check the required settings in .env against .env.example.",
    );
  }
  return {
    environment,
    target: describeAtlasTarget(environment.MONGODB_URI),
  };
}

export function isAtlasConfirmation(value: string): boolean {
  return value.trim() === atlasConfirmation;
}

export function validateAdminCredentials(
  email: string,
  password: string,
): Credentials {
  const result = loginSchema.safeParse({ email, password });
  if (!result.success) {
    throw new AdminProvisioningError(
      "Enter a valid email address and a password between 8 and 128 characters.",
    );
  }
  return result.data;
}

export async function createFirstAdmin(
  credentials: Credentials,
): Promise<void> {
  if (await User.exists({ email: credentials.email })) {
    throw new AdminProvisioningError(
      "An account with this email already exists. Provisioning never promotes existing accounts.",
    );
  }
  if (await User.exists({ role: "ADMIN" })) {
    throw new AdminProvisioningError(
      "An administrator already exists. This command only provisions the first administrator.",
    );
  }

  const passwordHash = await argon2.hash(credentials.password, {
    type: argon2.argon2id,
  });
  try {
    await new User({
      email: credentials.email,
      passwordHash,
      role: "ADMIN",
      universityId: null,
    }).save();
  } catch (error) {
    if (isDuplicateKeyError(error)) {
      throw new AdminProvisioningError(
        "An account with this email already exists. Provisioning never promotes existing accounts.",
      );
    }
    throw error;
  }
}

async function readLine(prompt: string): Promise<string> {
  const interfaceInstance = createInterface({
    input: process.stdin,
    output: process.stdout,
  });
  try {
    return await new Promise((resolve) =>
      interfaceInstance.question(prompt, resolve),
    );
  } finally {
    interfaceInstance.close();
  }
}

async function readHiddenPassword(): Promise<string> {
  if (!process.stdin.isTTY || !process.stdout.isTTY) {
    throw new AdminProvisioningError(
      "Run this command in an interactive terminal so the password can be entered without echo.",
    );
  }

  emitKeypressEvents(process.stdin);
  process.stdin.setRawMode(true);
  process.stdin.resume();
  process.stdout.write("Admin password (input hidden): ");
  let password = "";

  try {
    return await new Promise<string>((resolve, reject) => {
      const onKeypress = (character: string, key: { name?: string; ctrl?: boolean }) => {
        if (key.ctrl && key.name === "c") {
          process.stdin.off("keypress", onKeypress);
          reject(new AdminProvisioningError("Provisioning cancelled."));
          return;
        }
        if (key.name === "return" || key.name === "enter") {
          process.stdin.off("keypress", onKeypress);
          process.stdout.write("\n");
          resolve(password);
          return;
        }
        if (key.name === "backspace") {
          password = password.slice(0, -1);
          return;
        }
        if (!key.ctrl && character.length === 1) password += character;
      };
      process.stdin.on("keypress", onKeypress);
    });
  } finally {
    process.stdin.setRawMode(false);
  }
}

function isDuplicateKeyError(error: unknown): boolean {
  return (
    typeof error === "object" &&
    error !== null &&
    "code" in error &&
    error.code === 11000
  );
}

export function mapAdminProvisioningError(error: unknown): string {
  if (error instanceof AdminProvisioningError) return error.message;

  const signals = collectErrorSignals(error);
  const codes = signals.codes;
  const names = signals.names.join(" ").toLowerCase();
  const messages = signals.messages.join(" ").toLowerCase();

  if (codes.has("11000")) {
    return "An account with this email already exists. Provisioning never promotes existing accounts.";
  }
  if (
    codes.has("18") ||
    names.includes("authenticationfailed") ||
    /authentication failed|failed to authenticate|bad auth|unable to authenticate/.test(
      messages,
    )
  ) {
    return "MongoDB authentication failed. Check the Atlas database username, password, and authentication database in the private API environment configuration.";
  }
  if (
    codes.has("13") ||
    names.includes("unauthorized") ||
    /not authorized|unauthorized|insufficient (database )?permissions|not permitted/.test(
      messages,
    )
  ) {
    return "The Atlas database user lacks permission to create the account in this database. Grant the minimum required read/write access to the target database.";
  }
  if (
    [
      "eai_again",
      "enotfound",
      "eservfail",
      "etimedout",
      "econnrefused",
      "econnreset",
      "ehostunreach",
      "enetunreach",
    ].some((code) => codes.has(code)) ||
    /mongoserverselectionerror|mongonetwork(error|timeouterror)/i.test(names) ||
    /server selection timed out|network timeout|connection timed out|getaddrinfo|dns lookup|socket hang up/.test(
      messages,
    )
  ) {
    return "Could not reach the Atlas cluster. Check DNS resolution, your current IP's Atlas network access, and network connectivity or timeout.";
  }

  return "Admin provisioning failed for an unexpected reason. Check Atlas connectivity and database permissions; sensitive connection details were not printed.";
}

interface ErrorSignals {
  codes: Set<string>;
  names: string[];
  messages: string[];
}

function collectErrorSignals(error: unknown): ErrorSignals {
  const signals: ErrorSignals = {
    codes: new Set<string>(),
    names: [],
    messages: [],
  };
  const visited = new Set<object>();

  function visit(value: unknown, depth: number): void {
    if (depth > 8 || value === null || value === undefined) return;
    if (typeof value === "string") {
      signals.messages.push(value);
      return;
    }
    if (typeof value !== "object" || visited.has(value)) return;
    visited.add(value);

    const record = value as Record<string, unknown>;
    if (typeof record.name === "string") signals.names.push(record.name);
    if (typeof record.message === "string") {
      signals.messages.push(record.message);
    }
    if (
      typeof record.code === "string" ||
      typeof record.code === "number"
    ) {
      signals.codes.add(String(record.code).toLowerCase());
    }
    if (typeof record.codeName === "string") {
      signals.names.push(record.codeName);
    }

    for (const key of ["cause", "reason", "error", "errors", "servers"]) {
      const nested = record[key];
      if (nested instanceof Map) {
        for (const entry of nested.values()) visit(entry, depth + 1);
      } else if (Array.isArray(nested)) {
        for (const entry of nested) visit(entry, depth + 1);
      } else {
        visit(nested, depth + 1);
      }
    }
  }

  visit(error, 0);
  return signals;
}

async function main(): Promise<void> {
  parseAdminTargetArgs(process.argv.slice(2));
  const { environment, target } = validateAdminBootstrapEnvironment();

  process.stdout.write(
    `Atlas cluster: ${target.host}\nDatabase: ${target.database}\n`,
  );
  const confirmation = await readLine(
    `Type "${atlasConfirmation}" to continue: `,
  );
  if (!isAtlasConfirmation(confirmation)) {
    throw new AdminProvisioningError(
      "Target confirmation did not match; no database connection was made.",
    );
  }

  const email = await readLine("Admin email: ");
  const password = readHiddenPassword();
  const credentials = validateAdminCredentials(email, await password);

  try {
    await connectDatabase(environment.MONGODB_URI);
    await createFirstAdmin(credentials);
    process.stdout.write(
      "The first ADMIN account was created. Sign in again to receive an ADMIN access token.\n",
    );
  } finally {
    if (mongoose.connection.readyState !== 0) await mongoose.disconnect();
  }
}

if (
  process.argv[1] &&
  fileURLToPath(import.meta.url) === resolve(process.argv[1])
) {
  main().catch((error: unknown) => {
    process.stderr.write(
      `${mapAdminProvisioningError(error)}\n`,
    );
    process.exitCode = 1;
  });
}
