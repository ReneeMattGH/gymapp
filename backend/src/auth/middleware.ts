import type { RequestHandler } from 'express';
import type { Pool } from '../db/pool.js';
import { AppError, unauthorized } from '../errors.js';
import { hashToken } from './tokens.js';

export interface AuthContext {
  userId: string;
  sessionId: string;
  email: string;
  emailVerified: boolean;
}

declare global {
  // eslint-disable-next-line @typescript-eslint/no-namespace
  namespace Express {
    interface Request {
      auth?: AuthContext;
    }
  }
}

const LAST_SEEN_REFRESH_MS = 5 * 60 * 1000;

/**
 * Rejects requests without a live session; attaches `req.auth` when valid.
 * With `requireVerified`, sessions whose account still has to confirm its email
 * are rejected from protected resources such as Community.
 */
export function createRequireAuth(
  pool: Pool,
  options: { requireVerified?: boolean } = {},
): RequestHandler {
  return (req, _res, next) => {
    void (async () => {
      const header = req.header('authorization') ?? '';
      const [scheme, token] = header.split(' ');
      if (scheme?.toLowerCase() !== 'bearer' || !token) throw unauthorized();

      const result = await pool.query<{
        session_id: string;
        user_id: string;
        email: string;
        email_verified_at: Date | null;
        last_seen_at: Date | null;
      }>(
        `SELECT s.id AS session_id, s.last_seen_at, u.id AS user_id, u.email, u.email_verified_at
         FROM sessions s
         JOIN users u ON u.id = s.user_id
         WHERE s.access_token_hash = $1
           AND s.revoked_at IS NULL
           AND s.access_expires_at > now()
           AND s.expires_at > now()`,
        [hashToken(token)],
      );
      const session = result.rows[0];
      if (!session) throw unauthorized('Your session expired. Sign in again.');

      const emailVerified = session.email_verified_at !== null;
      if (options.requireVerified && !emailVerified) {
        throw new AppError(
          403,
          'email_not_verified',
          'Confirm your email address with the six-digit code to use Community.',
        );
      }

      req.auth = {
        userId: session.user_id,
        sessionId: session.session_id,
        email: session.email,
        emailVerified,
      };

      if (!session.last_seen_at || Date.now() - session.last_seen_at.getTime() > LAST_SEEN_REFRESH_MS) {
        void pool
          .query('UPDATE sessions SET last_seen_at = now() WHERE id = $1', [session.session_id])
          .catch(() => undefined);
      }
      next();
    })().catch(next);
  };
}
