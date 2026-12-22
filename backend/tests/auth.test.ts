import { after, before, beforeEach, describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { createHmac, randomBytes } from 'node:crypto';
import request from 'supertest';
import type { Express } from 'express';
import { loadConfig, type Config } from '../src/config.js';
import { createLogger } from '../src/logger.js';
import { createPool, type Pool } from '../src/db/pool.js';
import { runMigrations } from '../src/db/migrate.js';
import {
  createMailer,
  type Mailer,
  type MailSendResult,
  type OutboundMail,
} from '../src/auth/mailer.js';
import { createAuthService } from '../src/auth/service.js';
import { generateToken, hashToken } from '../src/auth/tokens.js';
import { createCommunityService, noRealtime } from '../src/community/service.js';
import { createApp } from '../src/http/app.js';

class RecordingMailer implements Mailer {
  readonly configured = true;
  readonly provider = 'smtp' as const;
  readonly sent: OutboundMail[] = [];
  async send(mail: OutboundMail): Promise<MailSendResult> {
    this.sent.push(mail);
    return { status: 'accepted', provider: 'smtp', attempts: 1 };
  }
  lastCode(): string {
    const mail = this.sent.at(-1);
    assert.ok(mail, 'expected an email to have been sent');
    const match = mail.text.match(/\b(\d{6})\b/);
    assert.ok(match, 'expected a six-digit code in the email');
    return match[1]!;
  }
  lastToken(): string {
    const mail = this.sent.at(-1);
    assert.ok(mail, 'expected an email to have been sent');
    const match = mail.text.match(/token=([A-Za-z0-9_-]+)/);
    assert.ok(match, 'expected a token link in the email');
    return match[1]!;
  }
}

describe('auth API', () => {
  let pool: Pool;
  let app: Express;
  let recordingMailer: RecordingMailer;
  let silentMailer: Mailer;

  const baseConfig: Config = loadConfig({
    NODE_ENV: 'test',
    DATABASE_URL: process.env.TEST_DATABASE_URL ?? 'postgres://localhost:5432/forma_test',
    LOG_LEVEL: 'silent',
  });

  function buildApp(
    mailer: Mailer,
    config: Config = baseConfig,
    onSessionsChanged?: (userId: string) => void,
  ): Express {
    const logger = createLogger('silent');
    const auth = createAuthService({ pool, config, mailer, logger, onSessionsChanged });
    const community = createCommunityService({ pool, config, logger, realtime: noRealtime });
    return createApp({ config, pool, logger, auth, community, mailer });
  }

  before(async () => {
    pool = createPool(baseConfig.databaseUrl);
    await runMigrations(pool);
  });

  beforeEach(async () => {
    await pool.query('TRUNCATE users CASCADE');
    recordingMailer = new RecordingMailer();
    silentMailer = createMailer({ from: 'Forma <no-reply@example.com>' });
    app = buildApp(recordingMailer);
  });

  after(async () => {
    await pool.end();
  });

  const credentials = { email: 'matt@example.com', password: 'correct horse battery' };

  function differentCode(code: string, offset = 1): string {
    return String((Number(code) + offset) % 1_000_000).padStart(6, '0');
  }

  async function register(
    email = credentials.email,
    password = credentials.password,
  ): Promise<request.Response> {
    return request(app).post('/api/v1/auth/register').send({ email, password });
  }

  async function verify(email: string, code: string): Promise<request.Response> {
    return request(app).post('/api/v1/auth/verify-otp').send({ email, code });
  }

  interface VerifiedAccount {
    userId: string;
    email: string;
    accessToken: string;
    refreshToken: string;
  }

  async function registerVerified(
    email = credentials.email,
    password = credentials.password,
  ): Promise<VerifiedAccount> {
    const registration = await register(email, password);
    assert.equal(registration.status, 201, registration.text);
    const code = recordingMailer.lastCode();
    const verified = await verify(email, code);
    assert.equal(verified.status, 200, verified.text);
    return {
      userId: verified.body.user.id,
      email,
      accessToken: verified.body.tokens.accessToken,
      refreshToken: verified.body.tokens.refreshToken,
    };
  }

  async function insertUnverifiedSession(userId: string): Promise<string> {
    const token = generateToken();
    await pool.query(
      `INSERT INTO sessions (user_id, access_token_hash, access_expires_at, expires_at)
       VALUES ($1, $2, now() + interval '1 hour', now() + interval '1 day')`,
      [userId, hashToken(token)],
    );
    return token;
  }

  it('reports health with a live database and configured email', async () => {
    const response = await request(app).get('/health');
    assert.equal(response.status, 200);
    assert.equal(response.body.status, 'ok');
    assert.equal(response.body.database, 'up');
    assert.equal(response.body.email.configured, true);
    assert.equal(response.body.email.provider, 'smtp');
  });

  it('reports degraded health in production when email is not configured', async () => {
    const productionConfig = loadConfig({
      NODE_ENV: 'production',
      DATABASE_URL: baseConfig.databaseUrl,
      LOG_LEVEL: 'silent',
      PUBLIC_BASE_URL: 'https://api.forma.example',
    });
    const productionApp = buildApp(silentMailer, productionConfig);
    const response = await request(productionApp).get('/health');
    assert.equal(response.status, 503);
    assert.equal(response.body.status, 'degraded');
    assert.equal(response.body.database, 'up');
    assert.equal(response.body.email.configured, false);
  });

  it('registers without a session, emails a code and only signs in after verification', async () => {
    const response = await register();
    assert.equal(response.status, 201, response.text);
    assert.equal(response.body.user.email, credentials.email);
    assert.equal(response.body.user.emailVerified, false);
    assert.equal(response.body.otpSent, true);
    assert.equal(response.body.tokens, undefined, 'an unverified account must not get tokens');
    assert.equal(response.body.resendAfterSeconds, baseConfig.otpResendCooldownSeconds);
    assert.equal(response.body.expiresInSeconds, baseConfig.otpTtlMinutes * 60);

    const code = recordingMailer.lastCode();
    assert.match(code, /^\d{6}$/);
    assert.ok(
      !JSON.stringify(response.body).includes(code),
      'the API response must never contain the code',
    );

    const blockedLogin = await request(app)
      .post('/api/v1/auth/login')
      .send(credentials);
    assert.equal(blockedLogin.status, 403);
    assert.equal(blockedLogin.body.error.code, 'email_not_verified');

    const verified = await verify(credentials.email, code);
    assert.equal(verified.status, 200, verified.text);
    assert.equal(verified.body.verified, true);
    assert.equal(verified.body.user.emailVerified, true);
    assert.ok(verified.body.tokens.accessToken);

    const me = await request(app)
      .get('/api/v1/auth/me')
      .set('authorization', `Bearer ${verified.body.tokens.accessToken}`);
    assert.equal(me.status, 200);
    assert.equal(me.body.user.id, verified.body.user.id);
    assert.equal(me.body.user.emailVerified, true);
  });

  it('fails registration truthfully when email delivery is not configured', async () => {
    const appWithoutMail = buildApp(silentMailer);
    const response = await request(appWithoutMail).post('/api/v1/auth/register').send(credentials);
    assert.equal(response.status, 503);
    assert.equal(response.body.error.code, 'email_delivery_unconfigured');

    const remaining = await pool.query('SELECT count(*)::int AS count FROM users');
    assert.equal(remaining.rows[0].count, 0, 'the unverified account must be rolled back');

    await register().then((retry) => assert.equal(retry.status, 201));
  });

  it('rejects duplicate emails regardless of case', async () => {
    await register().then((response) => assert.equal(response.status, 201));
    const duplicate = await request(app)
      .post('/api/v1/auth/register')
      .send({ ...credentials, email: 'MATT@Example.com' });
    assert.equal(duplicate.status, 409);
    assert.equal(duplicate.body.error.code, 'email_taken');
  });

  it('validates the request body', async () => {
    const response = await request(app)
      .post('/api/v1/auth/register')
      .send({ email: 'not-an-email', password: 'short' });
    assert.equal(response.status, 400);
    assert.equal(response.body.error.code, 'validation_error');
    assert.ok(response.body.error.fields.length >= 2);
  });

  it('accepts only the six-digit code format', async () => {
    await register().then((response) => assert.equal(response.status, 201));
    const response = await verify(credentials.email, '12345');
    assert.equal(response.status, 400);
    assert.equal(response.body.error.code, 'validation_error');
  });

  it('answers incorrect credentials with the same generic error', async () => {
    await registerVerified();
    const wrongPassword = await request(app)
      .post('/api/v1/auth/login')
      .send({ email: credentials.email, password: 'wrong password here' });
    const unknownEmail = await request(app)
      .post('/api/v1/auth/login')
      .send({ email: 'nobody@example.com', password: 'wrong password here' });
    assert.equal(wrongPassword.status, 401);
    assert.equal(unknownEmail.status, 401);
    assert.equal(wrongPassword.body.error.message, unknownEmail.body.error.message);
  });

  it('rejects a code that does not match the registered email', async () => {
    const first = await register('first@example.com');
    assert.equal(first.status, 201);
    const firstCode = recordingMailer.lastCode();
    const second = await register('second@example.com');
    assert.equal(second.status, 201);
    const secondCode = recordingMailer.lastCode();

    const mismatched = await verify('first@example.com', secondCode);
    assert.equal(mismatched.status, 400);
    assert.equal(mismatched.body.error.code, 'invalid_otp');

    const correct = await verify('first@example.com', firstCode);
    assert.equal(correct.status, 200, correct.text);
  });

  it('consumes a code exactly once', async () => {
    await register().then((response) => assert.equal(response.status, 201));
    const code = recordingMailer.lastCode();
    await verify(credentials.email, code).then((response) => assert.equal(response.status, 200));
    const replay = await verify(credentials.email, code);
    assert.equal(replay.status, 400);
    assert.equal(replay.body.error.code, 'invalid_otp');
  });

  it('expires a code after its lifetime', async () => {
    await register().then((response) => assert.equal(response.status, 201));
    const code = recordingMailer.lastCode();
    await pool.query("UPDATE email_otp_challenges SET expires_at = now() - interval '1 second'");
    const expired = await verify(credentials.email, code);
    assert.equal(expired.status, 400);
    assert.equal(expired.body.error.code, 'otp_expired');
  });

  it('locks a code after the configured number of failed attempts', async () => {
    await register().then((response) => assert.equal(response.status, 201));
    const code = recordingMailer.lastCode();
    for (let attempt = 1; attempt <= 4; attempt += 1) {
      const failed = await verify(credentials.email, differentCode(code, attempt));
      assert.equal(failed.status, 400);
      assert.equal(failed.body.error.code, 'invalid_otp');
    }
    const exhausted = await verify(credentials.email, differentCode(code, 5));
    assert.equal(exhausted.status, 400);
    assert.equal(exhausted.body.error.code, 'otp_attempts_exceeded');

    const correct = await verify(credentials.email, code);
    assert.equal(correct.status, 400);
    assert.equal(correct.body.error.code, 'invalid_otp', 'the locked code must not work');
  });

  it('enforces the resend cooldown and invalidates the previous code', async () => {
    await register().then((response) => assert.equal(response.status, 201));
    const firstCode = recordingMailer.lastCode();

    const tooSoon = await request(app)
      .post('/api/v1/auth/resend-otp')
      .send({ email: credentials.email });
    assert.equal(tooSoon.status, 429);
    assert.equal(tooSoon.body.error.code, 'otp_cooldown');

    await pool.query("UPDATE email_otp_challenges SET created_at = now() - interval '2 minutes'");
    const resent = await request(app)
      .post('/api/v1/auth/resend-otp')
      .send({ email: credentials.email });
    assert.equal(resent.status, 202, resent.text);
    assert.equal(resent.body.status, 'accepted');
    const secondCode = recordingMailer.lastCode();

    if (secondCode !== firstCode) {
      const oldCode = await verify(credentials.email, firstCode);
      assert.equal(oldCode.status, 400);
      assert.equal(oldCode.body.error.code, 'invalid_otp', 'an older code must be invalidated');
    }
    const current = await verify(credentials.email, secondCode);
    assert.equal(current.status, 200, current.text);
  });

  it('accepts resend requests for unknown addresses without revealing them', async () => {
    const before = recordingMailer.sent.length;
    const response = await request(app)
      .post('/api/v1/auth/resend-otp')
      .send({ email: 'nobody@example.com' });
    assert.equal(response.status, 202);
    assert.equal(response.body.status, 'accepted');
    assert.equal(recordingMailer.sent.length, before, 'no email is sent for an unknown address');
  });

  it('keeps unverified accounts out of Community REST and realtime access', async () => {
    const registered = await register();
    assert.equal(registered.status, 201);
    const token = await insertUnverifiedSession(registered.body.user.id);

    const denied = await request(app)
      .get('/api/v1/community/bootstrap')
      .set('authorization', `Bearer ${token}`);
    assert.equal(denied.status, 403);
    assert.equal(denied.body.error.code, 'email_not_verified');

    const code = recordingMailer.lastCode();
    const verified = await verify(credentials.email, code);
    assert.equal(verified.status, 200, verified.text);

    const allowed = await request(app)
      .get('/api/v1/community/bootstrap')
      .set('authorization', `Bearer ${verified.body.tokens.accessToken}`);
    assert.equal(allowed.status, 200, allowed.text);
  });

  it('rotates refresh tokens and revokes the session on reuse', async () => {
    const registered = await registerVerified();
    const firstRefresh = registered.refreshToken;

    const rotated = await request(app)
      .post('/api/v1/auth/refresh')
      .send({ refreshToken: firstRefresh });
    assert.equal(rotated.status, 200);
    assert.notEqual(rotated.body.tokens.refreshToken, firstRefresh);
    const secondRefresh = rotated.body.tokens.refreshToken;

    const reuse = await request(app)
      .post('/api/v1/auth/refresh')
      .send({ refreshToken: firstRefresh });
    assert.equal(reuse.status, 401);

    // Reuse must kill the whole session, including the newest refresh token.
    const afterBreach = await request(app)
      .post('/api/v1/auth/refresh')
      .send({ refreshToken: secondRefresh });
    assert.equal(afterBreach.status, 401);

    const me = await request(app)
      .get('/api/v1/auth/me')
      .set('authorization', `Bearer ${rotated.body.tokens.accessToken}`);
    assert.equal(me.status, 401);
  });

  it('refreshes after the access token expires while the session is alive', async () => {
    const registered = await registerVerified();

    // Expire only the access token; the session and refresh token stay valid.
    await pool.query("UPDATE sessions SET access_expires_at = now() - interval '1 minute' WHERE user_id = $1", [
      registered.userId,
    ]);

    const expired = await request(app)
      .get('/api/v1/auth/me')
      .set('authorization', `Bearer ${registered.accessToken}`);
    assert.equal(expired.status, 401);

    const refreshed = await request(app)
      .post('/api/v1/auth/refresh')
      .send({ refreshToken: registered.refreshToken });
    assert.equal(refreshed.status, 200, refreshed.text);

    const after = await request(app)
      .get('/api/v1/auth/me')
      .set('authorization', `Bearer ${refreshed.body.tokens.accessToken}`);
    assert.equal(after.status, 200);

    const replay = await request(app)
      .get('/api/v1/auth/me')
      .set('authorization', `Bearer ${registered.accessToken}`);
    assert.equal(replay.status, 401, 'the rotated-out access token must stop working');
  });

  it('revokes access on logout', async () => {
    const registered = await registerVerified();

    await request(app)
      .post('/api/v1/auth/logout')
      .set('authorization', `Bearer ${registered.accessToken}`)
      .expect(204);

    const me = await request(app)
      .get('/api/v1/auth/me')
      .set('authorization', `Bearer ${registered.accessToken}`);
    assert.equal(me.status, 401);

    const refresh = await request(app)
      .post('/api/v1/auth/refresh')
      .send({ refreshToken: registered.refreshToken });
    assert.equal(refresh.status, 401);
  });

  it('answers 503 for password reset when email delivery is missing', async () => {
    await registerVerified();
    const appWithoutMail = buildApp(silentMailer);
    const response = await request(appWithoutMail)
      .post('/api/v1/auth/password-reset')
      .send({ email: credentials.email });
    assert.equal(response.status, 503);
    assert.equal(response.body.error.code, 'email_delivery_unconfigured');
  });

  it('resets the password and revokes every session', async () => {
    const registered = await registerVerified();

    const requested = await request(app)
      .post('/api/v1/auth/password-reset')
      .send({ email: credentials.email });
    assert.equal(requested.status, 202);
    const token = recordingMailer.lastToken();

    await request(app)
      .post('/api/v1/auth/password-reset/confirm')
      .send({ token, password: 'a brand new passphrase' })
      .expect(204);

    const oldMe = await request(app)
      .get('/api/v1/auth/me')
      .set('authorization', `Bearer ${registered.accessToken}`);
    assert.equal(oldMe.status, 401);

    await request(app)
      .post('/api/v1/auth/login')
      .send(credentials)
      .expect(401);
    const fresh = await request(app)
      .post('/api/v1/auth/login')
      .send({ email: credentials.email, password: 'a brand new passphrase' });
    assert.equal(fresh.status, 200);
  });

  it('changes the password and signs out other sessions only', async () => {
    const registered = await registerVerified();
    const otherLogin = await request(app).post('/api/v1/auth/login').send(credentials);
    const otherAccessToken = otherLogin.body.tokens.accessToken;

    const wrong = await request(app)
      .post('/api/v1/auth/change-password')
      .set('authorization', `Bearer ${registered.accessToken}`)
      .send({ currentPassword: 'definitely wrong', newPassword: 'a different passphrase' });
    assert.equal(wrong.status, 401);

    await request(app)
      .post('/api/v1/auth/change-password')
      .set('authorization', `Bearer ${registered.accessToken}`)
      .send({ currentPassword: credentials.password, newPassword: 'a different passphrase' })
      .expect(204);

    const currentMe = await request(app)
      .get('/api/v1/auth/me')
      .set('authorization', `Bearer ${registered.accessToken}`);
    assert.equal(currentMe.status, 200);

    const otherMe = await request(app)
      .get('/api/v1/auth/me')
      .set('authorization', `Bearer ${otherAccessToken}`);
    assert.equal(otherMe.status, 401);

    const login = await request(app)
      .post('/api/v1/auth/login')
      .send({ email: credentials.email, password: 'a different passphrase' });
    assert.equal(login.status, 200);
  });

  it('rate limits repeated credential attempts outside the test environment', async () => {
    const devConfig = loadConfig({
      NODE_ENV: 'development',
      DATABASE_URL: baseConfig.databaseUrl,
      LOG_LEVEL: 'silent',
    });
    const devApp = buildApp(recordingMailer, devConfig);

    let status = 0;
    for (let attempt = 0; attempt < 11; attempt += 1) {
      const response = await request(devApp)
        .post('/api/v1/auth/login')
        .send({ email: 'nobody@example.com', password: 'whatever-password' });
      status = response.status;
    }
    assert.equal(status, 429);
  });

  it('shares rate-limit counters across app instances through PostgreSQL', async () => {
    const sharedConfig = loadConfig({
      NODE_ENV: 'development',
      DATABASE_URL: baseConfig.databaseUrl,
      LOG_LEVEL: 'silent',
      TRUST_PROXY: '1',
    });
    const first = buildApp(recordingMailer, sharedConfig);
    const second = buildApp(recordingMailer, sharedConfig);
    const ip = `203.0.113.${Math.floor(Math.random() * 200) + 1}`;

    let status = 0;
    for (let attempt = 0; attempt < 11; attempt += 1) {
      const target = attempt % 2 === 0 ? first : second;
      const response = await request(target)
        .post('/api/v1/auth/login')
        .set('x-forwarded-for', ip)
        .send({ email: 'nobody@example.com', password: 'whatever-password' });
      status = response.status;
    }
    assert.equal(status, 429, 'two instances must share one credential-attempt ceiling');
  });

  it('reports readiness separately from liveness', async () => {
    const ready = await request(app).get('/ready');
    assert.equal(ready.status, 200, ready.text);
    assert.equal(ready.body.status, 'ready');
    assert.equal(ready.body.schema, 'ok');

    const prodConfig = loadConfig({
      NODE_ENV: 'production',
      DATABASE_URL: baseConfig.databaseUrl,
      LOG_LEVEL: 'silent',
      PUBLIC_BASE_URL: 'https://api.forma.example',
      CORS_ORIGINS: 'https://app.forma.example',
    });
    const prodApp = buildApp(silentMailer, prodConfig);
    const degraded = await request(prodApp).get('/ready');
    assert.equal(degraded.status, 503);
    assert.equal(degraded.body.email.configured, false);
  });

  it('rejects insecure production link and CORS origins', () => {
    const base = {
      NODE_ENV: 'production',
      DATABASE_URL: baseConfig.databaseUrl,
      LOG_LEVEL: 'silent',
    };
    assert.throws(
      () => loadConfig({ ...base, PUBLIC_BASE_URL: 'https://api.forma.example', CORS_ORIGINS: 'http://app.forma.example' }),
      /CORS_ORIGINS/,
    );
    assert.throws(
      () => loadConfig({ ...base, PUBLIC_BASE_URL: 'https://api.forma.example', APP_LINK_BASE: 'http://localhost:3000/auth' }),
      /APP_LINK_BASE/,
    );
    assert.throws(
      () => loadConfig({ ...base, PUBLIC_BASE_URL: 'https://api.forma.example', APP_LINK_BASE: 'https://localhost/auth' }),
      /APP_LINK_BASE/,
    );
    assert.throws(() => loadConfig({ ...base, APP_LINK_BASE: 'forma://auth' }), /PUBLIC_BASE_URL/);
    assert.doesNotThrow(() =>
      loadConfig({
        ...base,
        PUBLIC_BASE_URL: 'https://api.forma.example',
        APP_LINK_BASE: 'forma://auth',
        CORS_ORIGINS: 'https://app.forma.example',
      }),
    );
  });

  it('verifies Resend delivery webhooks and stores only provider identifiers', async () => {
    const secret = `whsec_${randomBytes(24).toString('base64')}`;
    const webhookConfig = loadConfig({
      NODE_ENV: 'test',
      DATABASE_URL: baseConfig.databaseUrl,
      LOG_LEVEL: 'silent',
      RESEND_WEBHOOK_SECRET: secret,
    });
    const webhookApp = buildApp(recordingMailer, webhookConfig);
    const payload = JSON.stringify({
      type: 'email.delivered',
      created_at: '2026-12-22T10:00:00.000Z',
      data: { email_id: `msg_${randomBytes(6).toString('hex')}`, to: ['private@example.com'] },
    });
    const messageId = (JSON.parse(payload) as { data: { email_id: string } }).data.email_id;
    const id = `svix_${randomBytes(4).toString('hex')}`;
    const timestamp = String(Math.floor(Date.now() / 1000));
    const key = Buffer.from(secret.slice('whsec_'.length), 'base64');
    const signature = createHmac('sha256', key).update(`${id}.${timestamp}.${payload}`).digest('base64');

    const accepted = await request(webhookApp)
      .post('/api/v1/webhooks/resend')
      .set('content-type', 'application/json')
      .set('svix-id', id)
      .set('svix-timestamp', timestamp)
      .set('svix-signature', `v1,${signature}`)
      .send(payload);
    assert.equal(accepted.status, 200, accepted.text);

    const stored = await pool.query(
      'SELECT provider, provider_message_id, event_type, occurred_at FROM email_delivery_events WHERE provider_message_id = $1',
      [messageId],
    );
    assert.equal(stored.rowCount, 1);
    assert.equal(stored.rows[0].provider, 'resend');
    assert.equal(stored.rows[0].event_type, 'email.delivered');

    // Replayed webhook is accepted but not stored twice.
    const replay = await request(webhookApp)
      .post('/api/v1/webhooks/resend')
      .set('content-type', 'application/json')
      .set('svix-id', id)
      .set('svix-timestamp', timestamp)
      .set('svix-signature', `v1,${signature}`)
      .send(payload);
    assert.equal(replay.status, 200, replay.text);
    const count = await pool.query(
      'SELECT count(*)::int AS total FROM email_delivery_events WHERE provider_message_id = $1',
      [messageId],
    );
    assert.equal(count.rows[0].total, 1);

    const forged = await request(webhookApp)
      .post('/api/v1/webhooks/resend')
      .set('content-type', 'application/json')
      .set('svix-id', id)
      .set('svix-timestamp', timestamp)
      .set('svix-signature', 'v1,AAAA')
      .send(payload);
    assert.equal(forged.status, 401);

    const staleTimestamp = String(Math.floor(Date.now() / 1000) - 3600);
    const staleSignature = createHmac('sha256', key)
      .update(`${id}.${staleTimestamp}.${payload}`)
      .digest('base64');
    const stale = await request(webhookApp)
      .post('/api/v1/webhooks/resend')
      .set('content-type', 'application/json')
      .set('svix-id', id)
      .set('svix-timestamp', staleTimestamp)
      .set('svix-signature', `v1,${staleSignature}`)
      .send(payload);
    assert.equal(stale.status, 401);

    const unconfigured = await request(app)
      .post('/api/v1/webhooks/resend')
      .set('content-type', 'application/json')
      .set('svix-id', id)
      .set('svix-timestamp', timestamp)
      .set('svix-signature', `v1,${signature}`)
      .send(payload);
    assert.equal(unconfigured.status, 503);
  });

  it('rejects malformed JSON with a clear client error', async () => {
    const response = await request(app)
      .post('/api/v1/auth/login')
      .set('content-type', 'application/json')
      .send('{"email":');
    assert.equal(response.status, 400);
    assert.equal(response.body.error.code, 'invalid_json');
  });

  it('rejects an oversized JSON body with 413 instead of 500', async () => {
    const response = await request(app)
      .post('/api/v1/auth/register')
      .send({ email: 'big@example.com', password: 'correct horse battery', displayName: 'a'.repeat(70_000) });
    assert.equal(response.status, 413);
    assert.equal(response.body.error.code, 'payload_too_large');
  });

  it('refuses a placeholder sender in production when a mail provider is set', () => {
    assert.throws(
      () =>
        loadConfig({
          NODE_ENV: 'production',
          DATABASE_URL: baseConfig.databaseUrl,
          RESEND_API_KEY: 're_test',
        }),
      /MAIL_FROM must be a verified sender/,
    );
    const valid = loadConfig({
      NODE_ENV: 'production',
      DATABASE_URL: baseConfig.databaseUrl,
      RESEND_API_KEY: 're_test',
      MAIL_FROM: 'Forma <no-reply@forma.example>',
      PUBLIC_BASE_URL: 'https://api.forma.example',
    });
    assert.equal(valid.mailFrom, 'Forma <no-reply@forma.example>');
  });

  it('throttles password reset emails and keeps only the newest link valid', async () => {
    const registered = await registerVerified();

    const first = await request(app)
      .post('/api/v1/auth/password-reset')
      .send({ email: credentials.email });
    assert.equal(first.status, 202);
    const firstToken = recordingMailer.lastToken();
    const sentBefore = recordingMailer.sent.length;
    assert.match(recordingMailer.sent.at(-1)?.html ?? '', /Reset your password/);

    // Asking again inside the cooldown is accepted but sends nothing.
    const tooSoon = await request(app)
      .post('/api/v1/auth/password-reset')
      .send({ email: credentials.email });
    assert.equal(tooSoon.status, 202);
    assert.equal(recordingMailer.sent.length, sentBefore);

    await pool.query("UPDATE password_resets SET created_at = now() - interval '2 minutes'");
    const second = await request(app)
      .post('/api/v1/auth/password-reset')
      .send({ email: credentials.email });
    assert.equal(second.status, 202);
    const secondToken = recordingMailer.lastToken();
    assert.notEqual(secondToken, firstToken);

    const oldLink = await request(app)
      .post('/api/v1/auth/password-reset/confirm')
      .send({ token: firstToken, password: 'a brand new passphrase' });
    assert.equal(oldLink.status, 401, 'an older reset link must stop working');

    await request(app)
      .post('/api/v1/auth/password-reset/confirm')
      .send({ token: secondToken, password: 'a brand new passphrase' })
      .expect(204);

    const reused = await request(app)
      .post('/api/v1/auth/password-reset/confirm')
      .send({ token: secondToken, password: 'another brand new passphrase' });
    assert.equal(reused.status, 401, 'a used reset link must not work twice');
    void registered;
  });

  it('requires the password to delete an account and then erases it', async () => {
    const registered = await registerVerified();

    const wrong = await request(app)
      .delete('/api/v1/auth/account')
      .set('authorization', `Bearer ${registered.accessToken}`)
      .send({ password: 'not the password' });
    assert.equal(wrong.status, 401);

    await request(app)
      .delete('/api/v1/auth/account')
      .set('authorization', `Bearer ${registered.accessToken}`)
      .send({ password: credentials.password })
      .expect(204);

    const login = await request(app).post('/api/v1/auth/login').send(credentials);
    assert.equal(login.status, 401);
  });
});
