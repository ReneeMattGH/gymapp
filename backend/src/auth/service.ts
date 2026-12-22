import { randomInt } from 'node:crypto';
import type { Logger } from 'pino';
import type { Pool, PoolClient } from 'pg';
import type { Config } from '../config.js';
import {
  AppError,
  badRequest,
  conflict,
  serviceUnavailable,
  tooManyRequests,
  unauthorized,
} from '../errors.js';
import type { Mailer } from './mailer.js';
import { hashPassword, verifyAgainstDummy, verifyPassword } from './passwords.js';
import { generateToken, hashToken } from './tokens.js';

export interface PublicUser {
  id: string;
  email: string;
  displayName: string | null;
  emailVerified: boolean;
}

export interface AuthTokens {
  accessToken: string;
  accessTokenExpiresAt: string;
  refreshToken: string;
  refreshTokenExpiresAt: string;
}

export interface AuthResult {
  user: PublicUser;
  tokens: AuthTokens;
}

export interface OtpDelivery {
  resendAfterSeconds: number;
  expiresInSeconds: number;
}

export interface RegistrationResult {
  user: PublicUser;
  otpSent: boolean;
  resendAfterSeconds: number;
  expiresInSeconds: number;
}

export interface ResendOtpResult {
  status: 'accepted';
  resendAfterSeconds: number;
}

interface UserRow {
  id: string;
  email: string;
  password_hash: string;
  display_name: string | null;
  email_verified_at: Date | null;
}

interface OtpRow {
  id: string;
  code_hash: string;
  attempts: number;
  max_attempts: number;
  expires_at: Date;
  consumed_at: Date | null;
  invalidated_at: Date | null;
}

const RESET_TTL_MS = 60 * 60 * 1000;

function toPublicUser(row: UserRow): PublicUser {
  return {
    id: row.id,
    email: row.email,
    displayName: row.display_name,
    emailVerified: row.email_verified_at !== null,
  };
}

function normalizeEmail(email: string): string {
  return email.trim().toLowerCase();
}

function isUniqueViolation(error: unknown): boolean {
  return typeof error === 'object' && error !== null && 'code' in error && error.code === '23505';
}

/** Six digits, uniformly distributed, including leading zeros. */
function generateOtpCode(): string {
  return randomInt(0, 1_000_000).toString().padStart(6, '0');
}

function escapeHtml(value: string): string {
  const map: Record<string, string> = {
    '&': '&amp;',
    '<': '&lt;',
    '>': '&gt;',
    '"': '&quot;',
    "'": '&#39;',
  };
  return value.replace(/[&<>"']/g, (char) => map[char] ?? char);
}

/** Brand-neutral HTML shell. Inline styles work in Gmail, Apple Mail and Outlook. */
function emailShell(heading: string, body: string): string {
  return [
    '<div style="margin:0;padding:24px;background:#0f1115;font-family:-apple-system,BlinkMacSystemFont,Segoe UI,Roboto,Helvetica,Arial,sans-serif;">',
    '<div style="max-width:520px;margin:0 auto;background:#171a21;border-radius:16px;padding:28px;color:#e7e9ee;">',
    '<p style="margin:0 0 20px;font-size:12px;letter-spacing:0.14em;color:#9aa3b2;text-transform:uppercase;">Forma</p>',
    `<h1 style="margin:0 0 16px;font-size:22px;line-height:1.3;color:#ffffff;">${escapeHtml(heading)}</h1>`,
    body,
    '<p style="margin:24px 0 0;font-size:12px;line-height:1.5;color:#8b93a3;">If you did not request this, you can ignore this email.</p>',
    '</div>',
    '</div>',
  ].join('');
}

function otpEmail(code: string, minutes: number): { subject: string; text: string; html: string } {
  return {
    subject: 'Your Forma verification code',
    text: [
      `Your Forma verification code is ${code}.`,
      '',
      `Enter it in the app. The code expires in ${minutes} minutes and can be used once.`,
      'If you did not try to create a Forma account, you can ignore this email.',
    ].join('\n'),
    html: emailShell(
      'Verify your email',
      [
        '<p style="margin:0 0 20px;font-size:15px;line-height:1.5;color:#c3c9d4;">Enter this six-digit code in Forma:</p>',
        `<p style="margin:0 0 20px;font-size:34px;letter-spacing:0.28em;font-weight:600;color:#ffffff;">${escapeHtml(code)}</p>`,
        `<p style="margin:0;font-size:14px;line-height:1.5;color:#c3c9d4;">The code expires in ${minutes} minutes and can be used once.</p>`,
      ].join(''),
    ),
  };
}

function passwordResetEmail(link: string): { subject: string; text: string; html: string } {
  return {
    subject: 'Reset your Forma password',
    text: [
      'Open this link in Forma to choose a new password:',
      link,
      '',
      'The link expires in one hour. If you did not request this, ignore this message.',
    ].join('\n'),
    html: emailShell(
      'Reset your password',
      [
        '<p style="margin:0 0 20px;font-size:15px;line-height:1.5;color:#c3c9d4;">Open this link in Forma to choose a new password:</p>',
        `<p style="margin:0 0 20px;"><a href="${escapeHtml(link)}" style="display:inline-block;padding:12px 18px;border-radius:999px;background:#d7ff5f;color:#11130f;font-weight:600;text-decoration:none;">Choose a new password</a></p>`,
        `<p style="margin:0;font-size:13px;line-height:1.5;color:#8b93a3;word-break:break-all;">${escapeHtml(link)}</p>`,
        '<p style="margin:16px 0 0;font-size:14px;line-height:1.5;color:#c3c9d4;">The link expires in one hour.</p>',
      ].join(''),
    ),
  };
}

const RESET_COOLDOWN_MS = 60_000;

function invalidOtp(): AppError {
  return badRequest('invalid_otp', 'That code is incorrect or has expired. Try again.');
}

function emailNotVerified(): AppError {
  return new AppError(
    403,
    'email_not_verified',
    'Confirm your email address with the six-digit code before signing in.',
  );
}

export function createAuthService(options: {
  pool: Pool;
  config: Config;
  mailer: Mailer;
  logger: Logger;
  /** Called after a commit that revokes or rotates sessions, so open realtime
   *  streams stop at once instead of waiting for the next periodic recheck. */
  onSessionsChanged?: (userId: string) => void;
}) {
  const { pool, config, mailer, logger } = options;

  function notifySessionsChanged(userId: string): void {
    if (!options.onSessionsChanged) return;
    try {
      options.onSessionsChanged(userId);
    } catch (error) {
      logger.warn({ err: error, userId }, 'realtime session sync failed');
    }
  }

  async function issueSession(client: PoolClient, userId: string): Promise<AuthTokens> {
    const accessToken = generateToken();
    const refreshToken = generateToken();
    const accessExpires = new Date(Date.now() + config.accessTokenTtlMinutes * 60_000);
    const refreshExpires = new Date(Date.now() + config.refreshTokenTtlDays * 86_400_000);

    const session = await client.query<{ id: string }>(
      `INSERT INTO sessions (user_id, access_token_hash, access_expires_at, expires_at)
       VALUES ($1, $2, $3, $4) RETURNING id`,
      [userId, hashToken(accessToken), accessExpires, refreshExpires],
    );
    const sessionId = session.rows[0]!.id;
    await client.query(
      `INSERT INTO refresh_tokens (session_id, user_id, token_hash, expires_at)
       VALUES ($1, $2, $3, $4)`,
      [sessionId, userId, hashToken(refreshToken), refreshExpires],
    );

    return {
      accessToken,
      accessTokenExpiresAt: accessExpires.toISOString(),
      refreshToken,
      refreshTokenExpiresAt: refreshExpires.toISOString(),
    };
  }

  async function findUserByEmail(email: string): Promise<UserRow | undefined> {
    const found = await pool.query<UserRow>(
      `SELECT id, email, password_hash, display_name, email_verified_at
       FROM users WHERE lower(email) = $1`,
      [normalizeEmail(email)],
    );
    return found.rows[0];
  }

  /**
   * Issues a fresh code, invalidating every earlier live code. Enforces the
   * per-account cooldown and the hourly send ceiling before doing any work.
   */
  async function issueOtp(user: UserRow): Promise<OtpDelivery> {
    if (!mailer.configured) {
      throw serviceUnavailable(
        'email_delivery_unconfigured',
        'Email delivery is not configured on this server, so no code was sent.',
      );
    }
    const cooldown = config.otpResendCooldownSeconds;
    const recent = await pool.query<{ created_at: Date; total: string }>(
      `SELECT created_at,
              (SELECT count(*)::text FROM email_otp_challenges
                WHERE user_id = $1 AND created_at > now() - interval '1 hour') AS total
         FROM email_otp_challenges
        WHERE user_id = $1
        ORDER BY created_at DESC
        LIMIT 1`,
      [user.id],
    );
    const latest = recent.rows[0];
    if (latest) {
      const elapsedSeconds = (Date.now() - latest.created_at.getTime()) / 1000;
      if (elapsedSeconds < cooldown) {
        const retryAfter = Math.max(1, Math.ceil(cooldown - elapsedSeconds));
        throw tooManyRequests(
          'otp_cooldown',
          `Wait ${retryAfter} seconds before requesting another code.`,
        );
      }
      if (Number(latest.total) >= config.otpMaxSendsPerHour) {
        throw tooManyRequests(
          'otp_rate_limited',
          'Too many codes were requested for this account. Try again later.',
        );
      }
    }

    const code = generateOtpCode();
    const codeHash = await hashPassword(code);
    const expiresAt = new Date(Date.now() + config.otpTtlMinutes * 60_000);

    const client = await pool.connect();
    try {
      await client.query('BEGIN');
      await client.query(
        `UPDATE email_otp_challenges
            SET invalidated_at = now()
          WHERE user_id = $1 AND consumed_at IS NULL AND invalidated_at IS NULL`,
        [user.id],
      );
      await client.query(
        `INSERT INTO email_otp_challenges
           (user_id, code_hash, max_attempts, expires_at)
         VALUES ($1, $2, $3, $4)`,
        [user.id, codeHash, config.otpMaxAttempts, expiresAt],
      );
      await client.query('COMMIT');
    } catch (error) {
      await client.query('ROLLBACK').catch(() => undefined);
      if (isUniqueViolation(error)) {
        throw tooManyRequests('otp_cooldown', 'A code was just sent. Wait a moment and try again.');
      }
      throw error;
    } finally {
      client.release();
    }

    try {
      await mailer.send({ to: user.email, ...otpEmail(code, config.otpTtlMinutes) });
    } catch (error) {
      await pool
        .query(
          `UPDATE email_otp_challenges
              SET invalidated_at = now()
            WHERE user_id = $1 AND consumed_at IS NULL AND invalidated_at IS NULL`,
          [user.id],
        )
        .catch(() => undefined);
      logger.warn({ err: error, userId: user.id }, 'verification code could not be sent');
      throw error;
    }

    return {
      resendAfterSeconds: cooldown,
      expiresInSeconds: config.otpTtlMinutes * 60,
    };
  }

  return {
    async register(input: {
      email: string;
      password: string;
      displayName?: string | undefined;
    }): Promise<RegistrationResult> {
      const email = normalizeEmail(input.email);
      const passwordHash = await hashPassword(input.password);
      const client = await pool.connect();
      let user: UserRow;
      try {
        await client.query('BEGIN');
        const inserted = await client.query<UserRow>(
          `INSERT INTO users (email, password_hash, display_name)
           VALUES ($1, $2, $3)
           RETURNING id, email, password_hash, display_name, email_verified_at`,
          [email, passwordHash, input.displayName?.trim() || null],
        );
        user = inserted.rows[0]!;
        await client.query('COMMIT');
      } catch (error) {
        await client.query('ROLLBACK').catch(() => undefined);
        if (isUniqueViolation(error)) {
          throw conflict('email_taken', 'An account with that email already exists.');
        }
        throw error;
      } finally {
        client.release();
      }

      try {
        const delivery = await issueOtp(user);
        return { user: toPublicUser(user), otpSent: true, ...delivery };
      } catch (error) {
        // The account was created but the code never reached the user. Remove
        // the unverified row so the same address can be registered again.
        await pool
          .query('DELETE FROM users WHERE id = $1 AND email_verified_at IS NULL', [user.id])
          .catch((cleanupError: unknown) => {
            logger.error({ err: cleanupError, userId: user.id }, 'could not roll back registration');
          });
        throw error;
      }
    },

    async login(input: { email: string; password: string }): Promise<AuthResult> {
      const user = await findUserByEmail(input.email);
      if (!user) {
        await verifyAgainstDummy(input.password);
        throw unauthorized('Incorrect email or password.');
      }
      if (!(await verifyPassword(user.password_hash, input.password))) {
        throw unauthorized('Incorrect email or password.');
      }
      if (!user.email_verified_at) {
        throw emailNotVerified();
      }
      const client = await pool.connect();
      try {
        await client.query('BEGIN');
        const tokens = await issueSession(client, user.id);
        await client.query('COMMIT');
        return { user: toPublicUser(user), tokens };
      } catch (error) {
        await client.query('ROLLBACK');
        throw error;
      } finally {
        client.release();
      }
    },

    /**
     * Exchanges a six-digit code for a session. The code is compared against an
     * Argon2 hash, counted before comparison, and consumed atomically so two
     * concurrent requests cannot both succeed.
     */
    async verifyOtp(input: { email: string; code: string }): Promise<AuthResult> {
      const user = await findUserByEmail(input.email);
      if (!user) {
        await verifyAgainstDummy(input.code);
        throw invalidOtp();
      }
      if (user.email_verified_at) {
        // Deliberately indistinguishable from a bad code: the endpoint must not
        // reveal whether an address exists or is already verified.
        throw invalidOtp();
      }

      const client = await pool.connect();
      let settled = false;
      try {
        await client.query('BEGIN');
        const found = await client.query<OtpRow>(
          `SELECT id, code_hash, attempts, max_attempts, expires_at, consumed_at, invalidated_at
             FROM email_otp_challenges
            WHERE user_id = $1 AND consumed_at IS NULL AND invalidated_at IS NULL
            ORDER BY created_at DESC
            LIMIT 1
            FOR UPDATE`,
          [user.id],
        );
        const challenge = found.rows[0];
        if (!challenge) {
          await client.query('ROLLBACK');
          settled = true;
          throw invalidOtp();
        }
        if (challenge.attempts >= challenge.max_attempts) {
          await client.query(
            'UPDATE email_otp_challenges SET invalidated_at = now() WHERE id = $1',
            [challenge.id],
          );
          await client.query('COMMIT');
          settled = true;
          throw badRequest('otp_attempts_exceeded', 'Too many incorrect codes. Request a new one.');
        }
        if (challenge.expires_at.getTime() <= Date.now()) {
          await client.query(
            'UPDATE email_otp_challenges SET invalidated_at = now() WHERE id = $1',
            [challenge.id],
          );
          await client.query('COMMIT');
          settled = true;
          throw badRequest('otp_expired', 'That code has expired. Request a new one.');
        }

        const attempts = challenge.attempts + 1;
        if (!(await verifyPassword(challenge.code_hash, input.code))) {
          const exhausted = attempts >= challenge.max_attempts;
          await client.query(
            `UPDATE email_otp_challenges
                SET attempts = $2,
                    invalidated_at = CASE WHEN $3 THEN now() ELSE invalidated_at END
              WHERE id = $1`,
            [challenge.id, attempts, exhausted],
          );
          await client.query('COMMIT');
          settled = true;
          if (exhausted) {
            throw badRequest('otp_attempts_exceeded', 'Too many incorrect codes. Request a new one.');
          }
          throw invalidOtp();
        }

        await client.query(
          'UPDATE email_otp_challenges SET attempts = $2, consumed_at = now() WHERE id = $1',
          [challenge.id, attempts],
        );
        await client.query(
          'UPDATE users SET email_verified_at = now(), updated_at = now() WHERE id = $1',
          [user.id],
        );
        const tokens = await issueSession(client, user.id);
        await client.query('COMMIT');
        settled = true;
        return {
          user: {
            id: user.id,
            email: user.email,
            displayName: user.display_name,
            emailVerified: true,
          },
          tokens,
        };
      } catch (error) {
        if (!settled) await client.query('ROLLBACK').catch(() => undefined);
        throw error;
      } finally {
        client.release();
      }
    },

    async resendOtp(email: string): Promise<ResendOtpResult> {
      if (!mailer.configured) {
        throw serviceUnavailable(
          'email_delivery_unconfigured',
          'Email delivery is not configured on this server, so no code was sent.',
        );
      }
      const user = await findUserByEmail(email);
      // Unknown and already-verified addresses get the same accepted response so
      // the endpoint cannot be used to enumerate accounts.
      if (!user || user.email_verified_at) {
        return {
          status: 'accepted',
          resendAfterSeconds: config.otpResendCooldownSeconds,
        };
      }
      await issueOtp(user);
      return {
        status: 'accepted',
        resendAfterSeconds: config.otpResendCooldownSeconds,
      };
    },

    async refresh(refreshToken: string): Promise<AuthTokens> {
      const invalid = unauthorized('Your session expired. Sign in again.');
      const client = await pool.connect();
      try {
        await client.query('BEGIN');
        const tokenResult = await client.query<{
          id: string;
          session_id: string;
          user_id: string;
          expires_at: Date;
          rotated_at: Date | null;
          revoked_at: Date | null;
        }>(
          `SELECT id, session_id, user_id, expires_at, rotated_at, revoked_at
           FROM refresh_tokens WHERE token_hash = $1 FOR UPDATE`,
          [hashToken(refreshToken)],
        );
        const stored = tokenResult.rows[0];
        if (!stored) {
          await client.query('ROLLBACK');
          throw invalid;
        }
        if (stored.revoked_at || stored.expires_at.getTime() <= Date.now()) {
          await client.query('ROLLBACK');
          throw invalid;
        }
        if (stored.rotated_at) {
          // A rotated token being presented again means it leaked. Kill the session.
          await client.query('UPDATE sessions SET revoked_at = now() WHERE id = $1', [
            stored.session_id,
          ]);
          await client.query(
            `UPDATE refresh_tokens SET revoked_at = now()
             WHERE session_id = $1 AND revoked_at IS NULL`,
            [stored.session_id],
          );
          await client.query('COMMIT');
          notifySessionsChanged(stored.user_id);
          logger.warn({ sessionId: stored.session_id }, 'refresh token reuse detected');
          throw invalid;
        }

        const sessionResult = await client.query<{ id: string; expires_at: Date; revoked_at: Date | null }>(
          'SELECT id, expires_at, revoked_at FROM sessions WHERE id = $1 FOR UPDATE',
          [stored.session_id],
        );
        const session = sessionResult.rows[0];
        if (!session || session.revoked_at || session.expires_at.getTime() <= Date.now()) {
          await client.query('ROLLBACK');
          throw invalid;
        }

        const accessToken = generateToken();
        const nextRefresh = generateToken();
        const accessExpires = new Date(Date.now() + config.accessTokenTtlMinutes * 60_000);
        const refreshExpires = new Date(Date.now() + config.refreshTokenTtlDays * 86_400_000);

        const inserted = await client.query<{ id: string }>(
          `INSERT INTO refresh_tokens (session_id, user_id, token_hash, expires_at)
           VALUES ($1, $2, $3, $4) RETURNING id`,
          [stored.session_id, stored.user_id, hashToken(nextRefresh), refreshExpires],
        );
        await client.query(
          `UPDATE refresh_tokens SET rotated_at = now(), replaced_by = $2 WHERE id = $1`,
          [stored.id, inserted.rows[0]!.id],
        );
        // Rotation replaces the access token and slides the session and the
        // new refresh token to the same 30-day deadline.
        await client.query(
          `UPDATE sessions
              SET access_token_hash = $2, access_expires_at = $3, expires_at = $4
            WHERE id = $1`,
          [stored.session_id, hashToken(accessToken), accessExpires, refreshExpires],
        );
        await client.query('COMMIT');
        // The old access-token hash no longer authenticates a socket, so open
        // streams for this account reconnect with the fresh token.
        notifySessionsChanged(stored.user_id);

        return {
          accessToken,
          accessTokenExpiresAt: accessExpires.toISOString(),
          refreshToken: nextRefresh,
          refreshTokenExpiresAt: refreshExpires.toISOString(),
        };
      } catch (error) {
        await client.query('ROLLBACK').catch(() => undefined);
        throw error;
      } finally {
        client.release();
      }
    },

    async logout(accessToken: string): Promise<void> {
      const client = await pool.connect();
      try {
        await client.query('BEGIN');
        const session = await client.query<{ id: string; user_id: string }>(
          `UPDATE sessions SET revoked_at = now()
           WHERE access_token_hash = $1 AND revoked_at IS NULL RETURNING id, user_id`,
          [hashToken(accessToken)],
        );
        const sessionId = session.rows[0]?.id;
        const sessionUserId = session.rows[0]?.user_id;
        if (sessionId) {
          await client.query(
            `UPDATE refresh_tokens SET revoked_at = now()
             WHERE session_id = $1 AND revoked_at IS NULL`,
            [sessionId],
          );
        }
        await client.query('COMMIT');
        if (sessionUserId) notifySessionsChanged(sessionUserId);
      } catch (error) {
        await client.query('ROLLBACK');
        throw error;
      } finally {
        client.release();
      }
    },

    async me(userId: string): Promise<PublicUser> {
      const result = await pool.query<UserRow>(
        `SELECT id, email, password_hash, display_name, email_verified_at
         FROM users WHERE id = $1`,
        [userId],
      );
      const user = result.rows[0];
      if (!user) throw unauthorized();
      return toPublicUser(user);
    },

    async deleteAccount(userId: string, password: string): Promise<void> {
      const result = await pool.query<UserRow>(
        'SELECT id, email, password_hash, display_name, email_verified_at FROM users WHERE id = $1',
        [userId],
      );
      const user = result.rows[0];
      if (!user || !(await verifyPassword(user.password_hash, password))) {
        throw unauthorized('Password is incorrect.');
      }
      const client = await pool.connect();
      try {
        await client.query('BEGIN');
        // Pending user-submitted gyms are only visible to their submitter. Left
        // behind they become rows nobody can see or re-submit, because dedupe
        // still treats them as existing. Joined gyms stay put.
        await client.query(
          `DELETE FROM gyms g
            WHERE g.submitted_by = $1
              AND g.verification_status = 'pending'
              AND NOT EXISTS (
                SELECT 1 FROM gym_memberships m WHERE m.gym_id = g.id AND m.user_id <> $1
              )`,
          [userId],
        );
        await client.query('DELETE FROM users WHERE id = $1', [userId]);
        await client.query('COMMIT');
        notifySessionsChanged(userId);
      } catch (error) {
        await client.query('ROLLBACK');
        throw error;
      } finally {
        client.release();
      }
    },

    async changePassword(
      userId: string,
      currentSessionId: string,
      currentPassword: string,
      newPassword: string,
    ): Promise<void> {
      const result = await pool.query<UserRow>(
        'SELECT id, email, password_hash, display_name, email_verified_at FROM users WHERE id = $1',
        [userId],
      );
      const user = result.rows[0];
      if (!user || !(await verifyPassword(user.password_hash, currentPassword))) {
        throw unauthorized('Current password is incorrect.');
      }
      const client = await pool.connect();
      try {
        await client.query('BEGIN');
        await client.query('UPDATE users SET password_hash = $2, updated_at = now() WHERE id = $1', [
          userId,
          await hashPassword(newPassword),
        ]);
        // Other devices must sign in again; this session keeps working.
        await client.query(
          'UPDATE sessions SET revoked_at = now() WHERE user_id = $1 AND id <> $2 AND revoked_at IS NULL',
          [userId, currentSessionId],
        );
        await client.query(
          `UPDATE refresh_tokens SET revoked_at = now()
           WHERE user_id = $1 AND session_id <> $2 AND revoked_at IS NULL`,
          [userId, currentSessionId],
        );
        await client.query('COMMIT');
        notifySessionsChanged(userId);
      } catch (error) {
        await client.query('ROLLBACK').catch(() => undefined);
        throw error;
      } finally {
        client.release();
      }
    },

    async requestPasswordReset(email: string): Promise<void> {
      if (!mailer.configured) {
        throw serviceUnavailable(
          'email_delivery_unconfigured',
          'Password reset needs email delivery, which is not configured on this server.',
        );
      }
      const user = await findUserByEmail(email);
      if (!user) return;
      // Per-account cooldown: extra requests within the window are accepted
      // silently, so an attacker cannot flood one inbox or probe accounts.
      const recent = await pool.query<{ created_at: Date }>(
        'SELECT created_at FROM password_resets WHERE user_id = $1 ORDER BY created_at DESC LIMIT 1',
        [user.id],
      );
      const latest = recent.rows[0];
      if (latest && Date.now() - latest.created_at.getTime() < RESET_COOLDOWN_MS) return;
      const token = generateToken();
      const tokenHash = hashToken(token);
      const client = await pool.connect();
      try {
        await client.query('BEGIN');
        // Only the newest link stays usable.
        await client.query(
          'UPDATE password_resets SET consumed_at = now() WHERE user_id = $1 AND consumed_at IS NULL',
          [user.id],
        );
        await client.query(
          `INSERT INTO password_resets (user_id, token_hash, expires_at)
           VALUES ($1, $2, $3)`,
          [user.id, tokenHash, new Date(Date.now() + RESET_TTL_MS)],
        );
        await client.query('COMMIT');
      } catch (error) {
        await client.query('ROLLBACK').catch(() => undefined);
        throw error;
      } finally {
        client.release();
      }
      const mail = passwordResetEmail(`${config.appLinkBase}/reset-password?token=${token}`);
      try {
        await mailer.send({ to: user.email, ...mail });
      } catch (error) {
        // No message left the server, so do not let the undelivered link work.
        await pool
          .query('UPDATE password_resets SET consumed_at = now() WHERE token_hash = $1', [tokenHash])
          .catch(() => undefined);
        throw error;
      }
    },

    async resetPassword(token: string, newPassword: string): Promise<void> {
      const invalid = unauthorized('This reset link is invalid or has expired.');
      const client = await pool.connect();
      try {
        await client.query('BEGIN');
        const found = await client.query<{ id: string; user_id: string; expires_at: Date; consumed_at: Date | null }>(
          `SELECT id, user_id, expires_at, consumed_at FROM password_resets
           WHERE token_hash = $1 FOR UPDATE`,
          [hashToken(token)],
        );
        const reset = found.rows[0];
        if (!reset || reset.consumed_at || reset.expires_at.getTime() <= Date.now()) {
          await client.query('ROLLBACK');
          throw invalid;
        }
        await client.query('UPDATE password_resets SET consumed_at = now() WHERE id = $1', [
          reset.id,
        ]);
        await client.query('UPDATE users SET password_hash = $2, updated_at = now() WHERE id = $1', [
          reset.user_id,
          await hashPassword(newPassword),
        ]);
        await client.query('UPDATE sessions SET revoked_at = now() WHERE user_id = $1 AND revoked_at IS NULL', [
          reset.user_id,
        ]);
        await client.query(
          `UPDATE refresh_tokens SET revoked_at = now() WHERE user_id = $1 AND revoked_at IS NULL`,
          [reset.user_id],
        );
        await client.query('COMMIT');
        notifySessionsChanged(reset.user_id);
      } catch (error) {
        await client.query('ROLLBACK').catch(() => undefined);
        throw error;
      } finally {
        client.release();
      }
    },
  };
}

export type AuthService = ReturnType<typeof createAuthService>;
