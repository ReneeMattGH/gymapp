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
  provider is configured, requires an HTTPS `PUBLIC_BASE_URL` (it builds avatar
  URLs), rejects plain-HTTP or loopback `APP_LINK_BASE` and non-HTTPS
  `CORS_ORIGINS`, and the server refuses to start in production without a mail
  provider.
- `npm audit --omit=dev` reports 0 vulnerabilities after moving to
  `nodemailer` 10.6.10 and `zod` 4.6.7.
- HTTP rate limits are stored in PostgreSQL (`rate_limit_counters`, migration
  `0006`) so every web instance shares one ceiling; no Redis is needed.
- `GET /health` is the liveness probe; `GET /ready` also checks migrations and
  schema compatibility before reporting ready.
- The mailer retries transient Resend/SMTP failures with bounded backoff,
  never retries authentication errors, records the provider message id, and
  logs only the provider, attempt count, status and safe failure reason.
- Resend delivery webhooks (`POST /api/v1/webhooks/resend`) are verified with
  the Svix signature scheme and stored in `email_delivery_events` by provider
  message id and event type only.
- Socket.IO authenticates from the CONNECT `auth.token` payload (query-string
  tokens are rejected), throttles failed handshakes per IP, and closes sockets
  immediately when a session is revoked, logged out, or rotated.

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
   - `PUBLIC_BASE_URL` — required; the service's public origin, e.g.
     `https://forma-api.onrender.com` or `https://api.yourdomain.com`.
   - `RESEND_WEBHOOK_SECRET` — optional; the `whsec_...` signing secret from
     the Resend webhook you create below.
   - `CORS_ORIGINS` — leave empty unless a browser client is added. Any entry
     must be https in production.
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
4. Optional but recommended: in Resend add a webhook for
   `email.sent`, `email.delivered`, `email.bounced`, `email.complained`,
   `email.failed` and `email.delivery_delayed` pointing at
   `https://YOUR-ORIGIN/api/v1/webhooks/resend`. Copy its signing secret into
   `RESEND_WEBHOOK_SECRET` and redeploy. Each event is verified and stored in
   `email_delivery_events` (provider message id and event type only) and logged
   as `email_delivery_event`.

The API never logs, stores in plaintext, or returns the OTP. Only the Argon2id
hash is stored. The code is written solely into the outbound email.

Delivery statuses are distinct: `accepted` is returned by the API when Resend
answers 200 with a message id (or the SMTP server queues the message).
`delivered`, `bounced`, `complained`, `failed` and `delayed` arrive later only
through the provider webhook; the API never reports them before the provider
does. `GET /health` and `/ready` show whether email is configured, not whether
a specific message was delivered.

## 3. Verify the deployment

```bash
curl -sS https://YOUR-ORIGIN/health
# {"status":"ok","database":"up","email":{"configured":true,"provider":"resend"},...}
curl -sS https://YOUR-ORIGIN/ready
# {"status":"ready","database":"up","schema":"ok","email":{"configured":true,...}}
```

`/health` returns 503 with `status: "degraded"` if Postgres is unreachable, or
if `NODE_ENV=production` and no mail provider is configured. `/ready` also
returns 503 when migrations are missing or the schema does not match this
build. Neither ever reports `ok`/`ready` in that state. The production process
exits at startup rather than serve traffic without a mail provider.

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
  mail provider configured. Use `/ready` for a deeper readiness probe that also
  verifies the migration table and required schema.
- Restarts: Render restarts a crashed process automatically. SIGTERM triggers a
  graceful close of Socket.IO (which also closes the HTTP server), waits for
  the Postgres pool to drain, and has a 15-second forced-exit guard; Render waits
  up to `maxShutdownDelaySeconds: 20`. The Docker image runs as the non-root
  `forma` user with no writable application code.
- Rate limiting: HTTP limits (`120/min` general, `10/15 min` for sensitive auth
  routes) are stored in the `rate_limit_counters` table, so they apply across
  every web instance and survive restarts without Redis. Entries expire from
  the window automatically and old rows are pruned periodically. Socket.IO
  failed-handshake throttling and Community per-account action limits remain
  per process/account; scale concerns are noted in Security notes.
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

Without signing credentials the release output is unsigned. To produce a
signed release, create an upload keystore outside Git and set:

```bash
FORMA_RELEASE_KEYSTORE=/absolute/path/to/upload-keystore.jks \
FORMA_RELEASE_KEYSTORE_PASSWORD='...' \
FORMA_RELEASE_KEY_ALIAS='upload' \
FORMA_RELEASE_KEY_PASSWORD='...' \
FORMA_API_URL=https://YOUR-ORIGIN ./gradlew :app:bundleRelease
```

The matching machine-local Gradle properties are `forma.release.keystore`,
`forma.release.keystorePassword`, `forma.release.keyAlias` and
`forma.release.keyPassword`. A partial configuration fails the build with a
clear error; secrets are never read from the repository. This workspace had no
keystore, so no signed release artifact was produced.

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

## Email delivery implementation and verification

- Provider order: Resend when `RESEND_API_KEY` is set, otherwise SMTP via
  `SMTP_URL`. SMTP requires TLS (`smtps://` on 465 or STARTTLS on 587); loopback
  plain SMTP is allowed only outside production config.
- Timeouts: 10-second connect/greeting/socket limit for SMTP and a 10-second
  request timeout for Resend. Transient failures (network errors, timeouts,
  HTTP 408/425/429/5xx, SMTP connection errors) get up to 3 total attempts with
  exponential backoff and a capped `Retry-After`. Authentication and envelope
  errors are not retried.
- Truthful failure: the API returns 503 `email_delivery_failed` when the
  provider rejects or cannot be reached. OTP registration removes the
  unverified account so the address can register again; a password-reset link
  whose email failed is invalidated.
- Structured logs: `email_accepted` (provider, message id, attempts),
  `email_delivery_retry`, `email_delivery_failed` (provider, attempts, status or
  error code), and `email_delivery_event` from webhooks. Recipient, subject,
  body, OTP and tokens are never logged, and provider error bodies are discarded
  because they can echo the recipient.
- Automated coverage in `backend/tests/mailer.test.ts` uses an injected fetch
  and a real local SMTP conversation to test acceptance, timeout, transient
  retry, invalid credentials, server rejection and SMTP auth failure. These are
  provider-protocol tests, **not** proof of real-inbox delivery.
- Still required for live verification: a Resend account with verified domain
  (or trusted SMTP relay), `RESEND_API_KEY`/`SMTP_URL`, `MAIL_FROM` and DNS.
  Then run `npm run mail:test -- you@example.com`, register a real account, and
  confirm the OTP and reset emails arrive in an external inbox.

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
  tested in `backend/tests` (67 tests: auth, community, mailer).
- Socket.IO accepts the access token only in the CONNECT auth payload, rejects
  invalid, expired, revoked and unverified sessions, limits failed handshakes
  per IP, has no client-to-server event handlers, and disconnects a user's
  sockets immediately on logout, password change/reset, deletion, refresh
  rotation and reuse detection. A periodic session recheck is a fallback.
  Reconnect backoff is capped on both mobile clients; REST remains the source
  of truth.
- Avatar uploads accept JPEG/PNG up to 5 MB and verify file magic bytes, not
  only the client-supplied content type; unknown media types are rejected in
  the service as well as the route. Files are served read-only under `/uploads`
  with `X-Content-Type-Options: nosniff` from Helmet.
- Malformed JSON returns 400 and oversized bodies return 413.
- Known low-severity residual: `POST /auth/register` returns 409
  `email_taken` for an existing address, which can reveal that an address is
  registered. Login, OTP verify and resend, and password reset use generic
  responses. A user-facing flow that avoids the 409 would require a new
  "account exists" email template and UI change.
- Socket handshake failure counters are per process; HTTP limits are shared in
  PostgreSQL. On a multi-instance deployment an attacker can multiply socket
  handshake attempts by the instance count, which stays bounded by the 30
  failures/10 minutes per instance and the DB-backed auth route limits.
- Secrets live only in Render's environment and in the Resend dashboard. The
  mobile apps hold no email-provider key; they only call the Forma API.
- HTTPS only in production; bearer tokens never appear in logs.
