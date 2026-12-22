# Forma backend deployment

Status: **prepared, not deployed.** No cloud account, domain, or email provider
credentials were available in this workspace, so nothing here has been created
in a live environment and there is no deployed URL yet. The files and steps
below are everything needed to complete the deployment; no values in this
document are invented.

Deployment configuration reviewed in this phase:

- `render.yaml` sets `rootDir: backend`. Blueprint paths are relative to the
  repository root, so this is what makes `./Dockerfile`, `dockerContext: .` and
  `preDeployCommand` resolve inside `backend/`.
- Production config validation now rejects a placeholder `MAIL_FROM` when a mail
  provider is configured, and requires an HTTPS `PUBLIC_BASE_URL`.
- `npm audit --omit=dev` reports 0 vulnerabilities after moving to
  `nodemailer` 10.6.10 and `zod` 4.6.7.

## Provider

One provider: **Render**.

- Web service: `forma-api`, Docker (`backend/Dockerfile`), region `oregon`, paid
  `starter` plan. Free web services sleep and free Postgres expires after 30
  days, so neither is used for production.
- Database: managed Postgres 16 (`forma-postgres`), paid `basic-256mb` plan.
- TLS, public HTTPS URL, restarts, log streaming, health checks and secret
  storage are all provided by Render.
- `backend/render.yaml` is a Blueprint that creates both resources. The database
  connection string is wired automatically; secrets are marked `sync: false`
  and must be entered in the dashboard.

The application code is unchanged: same Node/Express/Socket.IO process, same
Postgres schema and migrations. Only configuration and packaging were added.

## What is already done in the repository

- Six-digit email OTP registration (see below) and verified-only Community
  access.
- `POST /auth/verify-otp` and `POST /auth/resend-otp`; registration no longer
  returns tokens.
- Real mail delivery through Resend's HTTPS API (preferred) or SMTP.
- Truthful `/health`: 503 and `status: "degraded"` when the database is down or,
  in production, when email delivery is not configured.
- `backend/Dockerfile`, `backend/.dockerignore`, `backend/tsconfig.build.json`,
  `npm run build`, and `backend/render.yaml`.
- Release-only iOS config validation:
  `native/Scripts/validate-api-config.sh` is a build phase, and
  `AppConfig.productionIssue` fails closed at runtime. Both reject non-HTTPS,
  localhost, loopback/private/LAN hosts, `.local` names and port 8787.
- `backend/.env.example` lists every variable, with no secrets.

## What still needs authorization and credentials

| Item | Who | Why it is blocked |
| --- | --- | --- |
| Render account/API key and Blueprint import | repository owner | creates billable cloud resources |
| Domain (or use the `onrender.com` hostname) | repository owner | DNS control required |
| Resend account + verified sending domain | repository owner | requires email/DNS access; API key is secret |
| `MAIL_FROM` on the verified domain | repository owner | must match the Resend domain |
| Entering secrets in Render | repository owner | secrets must never be committed |
| Pointing the iOS Release build at the deployed origin | repository owner | needs the real URL |

## 1. Create the services

1. Push this repository to GitHub (already the deployment source).
2. In Render: **New > Blueprint**, select the repo, set the Blueprint path to
   `backend/render.yaml`, and apply.
3. Wait for Postgres to become available, then open `forma-api > Environment`
   and set:
   - `MAIL_FROM` — e.g. `Forma <no-reply@yourdomain.com>` (domain must be
     verified in Resend).
   - `RESEND_API_KEY` — from the Resend dashboard (`re_...`). Never commit it.
   - `PUBLIC_BASE_URL` — the service's public origin, e.g.
     `https://forma-api.onrender.com` or `https://api.yourdomain.com`.
   - `CORS_ORIGINS` — leave empty unless a browser client is added.
   - `COMMUNITY_ADMIN_EMAILS` — comma-separated moderator addresses.
   - `GOOGLE_PLACES_API_KEY` — optional; without it gym discovery uses OSM.
4. The first deploy runs `node dist/db/migrate-cli.js` in
   `preDeployCommand`; later deploys do the same before traffic switches.
   `AUTO_MIGRATE` stays `false` in production.

### Custom domain (optional)

1. Render: `forma-api > Settings > Custom Domains`, add `api.yourdomain.com`.
2. At the DNS provider add the CNAME Render shows (usually
   `api` → `<service>.onrender.com`). Render issues and renews the TLS
   certificate. The result is an HTTPS origin with no port.

## 2. Email provider and DNS

Resend is the configured provider. SMTP remains a fallback (`SMTP_URL`) for
hosts where an existing relay is preferred.

1. Create a Resend account, add the sending domain, and publish the records
   Resend shows. Typical set (use the exact values from Resend; they are
   unique per domain):

   | Type | Name | Purpose |
   | --- | --- | --- |
   | TXT | `resend._domainkey.yourdomain.com` | DKIM signing key |
   | TXT | `send.yourdomain.com` | SPF: `v=spf1 include:amazonses.com ~all` |
   | MX | `send.yourdomain.com` | feedback/bounce handling (priority 10) |
   | TXT | `_dmarc.yourdomain.com` | `v=DMARC1; p=none; rua=mailto:dmarc@yourdomain.com` |

2. Verify the domain in Resend, then create an API key with send permission.
3. Set `RESEND_API_KEY` and `MAIL_FROM` in Render and redeploy.

The API never logs, stores in plaintext, or returns the OTP. Only the Argon2id
hash is stored. The code is written solely into the outbound email.

## 3. Verify the deployment

```bash
curl -sS https://YOUR-ORIGIN/health
# {"status":"ok","database":"up","email":{"configured":true,"provider":"resend"},...}
```

`/health` returns 503 with `status: "degraded"` if Postgres is unreachable, or
if `NODE_ENV=production` and no mail provider is configured. It never reports
`ok` in that state.

Then exercise registration end to end with a real inbox:

```bash
curl -sS -X POST https://YOUR-ORIGIN/api/v1/auth/register \
  -H 'content-type: application/json' \
  -d '{"email":"you@yourdomain.com","password":"a-long-passphrase","displayName":"You"}'
# 201 with otpSent:true and NO tokens

curl -sS -X POST https://YOUR-ORIGIN/api/v1/auth/verify-otp \
  -H 'content-type: application/json' \
  -d '{"email":"you@yourdomain.com","code":"123456"}'
# 200 with tokens only after the real code is accepted
```

Auth routes: `POST /api/v1/auth/register`, `/login`, `/logout`, `/refresh`,
`/resend-otp`, `/verify-otp`, `/password-reset`; `GET /api/v1/auth/me`;
`DELETE /api/v1/auth/account`. Health is `GET /health`.

## 4. Logs, health, restarts, backups

- Logs: Render dashboard `Logs` (also streamable). Request logs are pino JSON;
  errors include `userId`/`requestId` but never tokens, passwords or OTPs.
- Health: Render polls `/health`; a failing check stops routing to the instance.
  `/health` returns 503 when Postgres is unreachable or when production has no
  mail provider configured.
- Restarts: Render restarts a crashed process automatically. SIGTERM triggers a
  graceful close of Socket.IO, HTTP and the Postgres pool; Render waits up to
  `maxShutdownDelaySeconds: 20`. The Docker image runs as the non-root `forma`
  user with no writable application code.
- Rate limiting: limits are stored in process memory. The Render service runs
  one instance, so they apply across all requests. If the service is scaled to
  more than one instance, move limits to a shared store (for example Postgres or
  Redis).
- Backups: paid Render Postgres plans include continuous backups with
  point-in-time recovery (PITR). Confirm the recovery window in
  `forma-postgres > Recovery` and restore to a new database from there rather
  than overwriting production. For an independent logical backup, run
  `pg_dump "$DATABASE_URL" --format=custom --file=forma-$(date +%F).dump` from a
  workstation or a scheduled Render Cron Job and store the file outside Render.
  This workspace did not run or verify a cloud restore.
- Uploads: `/var/data/uploads` is a persistent Render disk so avatars survive
  redeploys. Back up this disk separately if avatars matter; database rows
  store only the URL.

## 5. Redeploying

Push to the connected branch. Render builds the Docker image, runs the
pre-deploy migration, and switches traffic only after `/health` passes. To roll
back, use Render's deploy history to redeploy a previous image, then re-run any
reverted migrations deliberately (they are forward-only).

## 6. Point the iOS and Android apps at production

Both apps must use the same deployed HTTPS origin, for example
`https://forma-api.onrender.com` or `https://api.yourdomain.com`.

### iOS

The app reads `FORMA_API_URL` from its Info.plist, injected from the build
setting of the same name. Debug keeps `http://localhost:8787` for the
Simulator. For any TestFlight/App Store build set:

```bash
FORMA_API_URL=https://YOUR-ORIGIN FORMA_BUILD_CHANNEL=production \
  DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project native/Forma.xcodeproj -scheme Forma \
  -configuration Release -destination 'generic/platform=iOS' build
```

A Release build fails if the value is not HTTPS, is a loopback/private/LAN
host, ends in `.local`, or uses port 8787. `AppConfig` also refuses such a URL
at runtime, so a misconfigured build cannot silently talk to a Mac.

### Android

The Gradle property `forma.apiUrl` or the environment variable `FORMA_API_URL`
sets the API origin. Debug builds default to `http://10.0.2.2:8787` (the host
machine from the emulator). Release builds must set it explicitly; the build
fails for non-HTTPS, loopback, private-LAN, `.local` or port-8787 values, and
`AppConfig` fails closed at runtime as well. Release builds also need a signing
configuration before they can be installed or uploaded to Play Console:

```bash
cd android
FORMA_API_URL=https://YOUR-ORIGIN ./gradlew :app:bundleRelease
# or :app:assembleRelease for an APK
```

Without a `signingConfig` the release output is unsigned. Create an upload
keystore, keep it outside Git, and add a release signing config through
`~/.gradle/gradle.properties` or CI secrets.

## Local end-to-end verification without cloud credentials

This is how the OTP flow was verified in this workspace. The app sends the code
through a real SMTP conversation to a local sink, the test reads it from the
delivered message, and the backend (not the app) accepts it. Nothing is mocked
inside the app and no code is hardcoded.

```bash
# 1. Local sink on 127.0.0.1:2525; read the latest code at
#    http://127.0.0.1:2526/code?to=<address>
node backend/scripts/local-smtp-sink.mjs

# 2. Backend on the app's Debug origin, with SMTP delivery enabled
cd backend
NODE_ENV=test PORT=8787 SMTP_URL=smtp://127.0.0.1:2525 \
  MAIL_FROM='Forma <no-reply@forma.test>' AUTO_MIGRATE=true npx tsx src/index.ts

# 3. Focused UI test (onboarding, registration, delivered OTP, relaunch)
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild test -project native/Forma.xcodeproj -scheme Forma \
  -destination 'platform=iOS Simulator,id=<UDID>' \
  -only-testing:FormaUITests/FormaFlowTests/testEmailOtpRegistrationWithDeliveredCode
```

The sink is a test tool, not a mail provider. Without a sink or
`FORMA_TEST_OTP_INBOX`, the UI test stops with a skip instead of pretending the
account was verified. Production still requires a real provider (Resend or
SMTP).

## Email templates and throttling

- Verification email: subject `Your Forma verification code`, plain text plus an
  HTML version with the six-digit code, expiry and a single-use notice. Plain
  text always contains the code, so mail clients that block HTML still work.
- Password reset email: subject `Reset your Forma password`, plain text plus an
  HTML button and fallback link using `APP_LINK_BASE` (default `forma://auth`).
- Password reset links: 60-minute lifetime, single use, stored SHA-256 hashed,
  newest link invalidates older links, 60-second per-account email cooldown,
  and a failed delivery invalidates the undelivered link.
- OTP: 10-minute lifetime, single active challenge, resend invalidates the old
  code, 60-second cooldown, 5 attempts, 5 sends/hour per account.
- `npm run mail:test -- you@example.com` sends one plain-text test message with
  the configured provider and reports the provider response. This workspace has
  no provider credentials, so real-inbox delivery is **not verified**.

## Security notes

- Passwords use Argon2id; access tokens are opaque and stored SHA-256 hashed;
  refresh tokens rotate and reuse revokes the session.
- OTP: six digits from `crypto.randomInt`, Argon2id hash stored, 10-minute TTL
  (`OTP_TTL_MINUTES`), single active challenge per account, previous challenges
  invalidated on resend, 60-second cooldown, 5 attempts, 5 sends/hour. Resend
  and verify responses do not reveal whether an address exists.
- OTP endpoints and Community REST/realtime require `email_verified_at`; an
  unverified account gets 403 `email_not_verified`.
- Authorization lives in SQL helpers and per-user queries, because this backend
  uses PostgreSQL directly (not Supabase). Cross-account isolation, blocks,
  suspension, age bands, conversation membership and admin-only routes are
  tested in `backend/tests` (51 tests).
- Avatar uploads accept JPEG/PNG up to 5 MB and now verify file magic bytes,
  not only the client-supplied content type. Files are served read-only under
  `/uploads` with `X-Content-Type-Options: nosniff` from Helmet.
- Malformed JSON returns 400 and oversized bodies return 413.
- Secrets live only in Render's environment and in the Resend dashboard. The
  mobile apps hold no email-provider key; they only call the Forma API.
- HTTPS only in production; bearer tokens never appear in logs.
