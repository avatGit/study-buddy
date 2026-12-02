# StudyBuddy API

## Local quick start

Requires Node.js 24 or newer, npm, and MongoDB running as a replica set (or an Atlas development cluster).

1. Install dependencies:

   ```powershell
   cd api
   npm install
   Copy-Item .env.example .env
   ```

2. Set a private `ACCESS_TOKEN_SECRET` of at least 32 characters and configure `MONGODB_URI` in `.env`. Do not commit `.env`.

3. Start MongoDB. For a single-node local replica set with Docker:

   ```powershell
   docker run --name studybuddy-mongo -d -p 27017:27017 mongo:8 --replSet rs0 --bind_ip_all
   docker exec studybuddy-mongo mongosh --quiet --eval "rs.initiate({_id:'rs0',members:[{_id:0,host:'127.0.0.1:27017'}]})"
   ```

   Use the local URI in `.env`:

   ```text
   MONGODB_URI=mongodb://127.0.0.1:27017/studybuddy_demo?replicaSet=rs0
   ```

   An Atlas development URI can be used to run the API, but the demo seed script intentionally refuses remote MongoDB hosts. Keep Atlas credentials in `.env` and never use a production cluster for local development.

4. Start the API and check liveness:

   ```powershell
   npm run dev
   ```

   In another terminal:

   ```powershell
   Invoke-RestMethod http://localhost:3000/health
   ```

   Expected response: `{"status":"ok"}`.

## Demo records

The seed creates deterministic university, global and university-scoped subjects, learner/tutor/admin accounts, an ACTIVE tutor profile, recurring availability, and a future dated time-block exception. It uses Argon2id for all password hashes.

To opt in, set these values in the local `.env` first. Choose distinct email addresses and passwords of 8–128 characters; these values are local-only and are not printed by the script:

```text
DEMO_SEED_ENABLED=true
DEMO_LEARNER_EMAIL=learner@example.test
DEMO_LEARNER_PASSWORD=<choose-a-local-password>
DEMO_TUTOR_EMAIL=tutor@example.test
DEMO_TUTOR_PASSWORD=<choose-a-local-password>
DEMO_ADMIN_EMAIL=admin@example.test
DEMO_ADMIN_PASSWORD=<choose-a-local-password>
```

The script requires `NODE_ENV` other than `production`, a loopback MongoDB host, and the exact database name `studybuddy_demo`. It does not seed an Atlas or production database. The admin role is assigned only by this trusted script; public registration always creates `USER` accounts.

Run or reset the seed from `api/`:

```powershell
npm run seed:demo
npm run seed:demo:reset
```

Seeding is idempotent and updates only its reserved record IDs. The explicit reset command removes only those IDs and never drops collections or deletes unrelated records. Keep the configured demo emails stable; if you need different emails, reset the demo records first, update `.env`, then seed again. The dated exception is set one week in the future so it remains valid when seeding later.

## Provision the first Atlas administrator

The demo seed's ADMIN account is restricted to the local `studybuddy_demo` database and must not be used for deployment. To create the first administrator in the Atlas database used by the deployed API:

1. On your computer, configure `api/.env` with the same `MONGODB_URI` used by the deployed API. Compare the cluster host and database name against Render's private environment settings and the Atlas cluster/database you intend to use. Do not copy the URI into chat or a command argument.
2. Ensure the Atlas database user can read and write the target database. Grant no broader role than required. If Atlas network access blocks the connection, temporarily allow only your current public IP and remove that access when provisioning is complete; do not use `0.0.0.0/0`.
3. From the `api/` directory, run:

   ```powershell
   npm run admin:create -- --target atlas
   ```

The command accepts only an Atlas SRV URI (`mongodb+srv://…mongodb.net/<database>`), prints only its cluster host and database name, and requires the exact phrase `CREATE ADMIN IN ATLAS` before connecting. It then asks for the email and a password entered without echo. The email and password are never printed. It uses the normal login email/password validation and Argon2id password hashing, creates a new ADMIN account only, and refuses an existing email or any database that already contains an administrator. The command does not create sessions, alter existing users, or expose a public registration path.

Public registration remains unable to assign ADMIN: the server always creates `USER` accounts. Admin API controllers/services continue to check the verified ADMIN role server-side. After provisioning, sign in again through the deployed API so it issues an access token containing the ADMIN role. Existing tokens retain their role claim until renewed.

## Checks

```powershell
npm run lint
npm run typecheck
npm run build
npm test
```

Tests use an in-memory MongoDB replica set. The API also uses transactions for tutor availability/profile operations, so a standalone MongoDB server is insufficient; use the local replica set above or a transaction-capable Atlas deployment.

## Render staging deployment

The root `render.yaml` describes a native Node web service rooted at `api/`, pinned to Node.js 24, with the production build/start commands and `/health` liveness check. It follows the `dev` branch and has automatic deployment disabled. After this PR is reviewed and merged, create/sync the service from the Blueprint, choose its region, and deploy manually from Render. No Render service has been created or deployed by this change.

Before the first manual deploy, configure a dedicated, transaction-capable staging Atlas cluster/database and database user. Select the Render region when creating the service, then use that service's **Connect → Outbound** IP ranges shown in the Render dashboard to configure the Atlas Network Access list. Allow only those required ranges; never use `0.0.0.0/0`. The Blueprint does not guess or configure an Atlas allowlist because the ranges depend on the selected region and account.

Enter `MONGODB_URI` and a randomly generated `ACCESS_TOKEN_SECRET` of at least 32 characters privately in the Render dashboard when prompted by the Blueprint. Do not put their values in this repository. Render's region defaults to Oregon if none is selected; confirm the intended region before creating the service and match the Atlas allowlist to it. `/health` reports process liveness, not database readiness; the server connects to MongoDB before it starts listening.

Do not run `seed:demo` against the deployed database. The seed remains opt-in, rejects production, and only permits loopback MongoDB targeting the local `studybuddy_demo` database. The Blueprint contains no seed or pre-deploy command.

## API reference and limitations

The implemented API is documented in [openapi.yaml](./openapi.yaml). Every `/api/subjects` and `/api/tutors` route, including public tutor reads, requires a valid Bearer access token. Public tutor serializers exclude account credentials and internal moderation fields.

Only routes listed in the OpenAPI file are currently mounted. The session, dispute, and review routes described there are implemented, including transactional tutor rating aggregates. Notifications and admin tutor-management routes shown as future contract areas in `docs/backend-architecture.md` are not available yet. Review moderation is not exposed as an API endpoint.
