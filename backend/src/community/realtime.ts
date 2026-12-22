import { randomUUID } from 'node:crypto';
import type { Server } from 'socket.io';
import type { Pool } from 'pg';
import type { Logger } from 'pino';
import { hashToken } from '../auth/tokens.js';
import type { CommunityRealtime } from './service.js';

export function userRoom(userId: string): string {
  return `user:${userId}`;
}

const DEFAULT_SESSION_RECHECK_MS = 60_000;
const DEFAULT_MAX_AUTH_FAILURES = 30;
const DEFAULT_AUTH_FAILURE_WINDOW_MS = 10 * 60_000;

interface AuthFailureRecord {
  count: number;
  resetAt: number;
}

/**
 * Authenticated Socket.IO. A connection authenticates with the access token in
 * the Socket.IO CONNECT auth payload (`auth: { token }`), never a query string
 * that proxies and access logs would record. A connection only joins its own
 * user room, so a client can never subscribe to another member's stream.
 *
 * The token is checked against the live session table on connect and re-checked
 * periodically; logout, password change, reset, account deletion and refresh
 * rotation call `disconnectUser` through the auth service so revoked or rotated
 * streams close at once. No client-to-server application events are accepted:
 * clients only receive signals and refetch through REST.
 */
export function attachCommunityRealtime(options: {
  io: Server;
  pool: Pool;
  logger: Logger;
  /** How often an open socket re-checks that its session is still valid. */
  sessionRecheckMs?: number;
  /** Failed handshakes allowed per IP inside the window before rejecting. */
  maxAuthFailures?: number;
  authFailureWindowMs?: number;
}): CommunityRealtime {
  const { io, pool, logger } = options;
  const sessionRecheckMs = options.sessionRecheckMs ?? DEFAULT_SESSION_RECHECK_MS;
  const maxAuthFailures = options.maxAuthFailures ?? DEFAULT_MAX_AUTH_FAILURES;
  const authFailureWindowMs = options.authFailureWindowMs ?? DEFAULT_AUTH_FAILURE_WINDOW_MS;
  const authFailures = new Map<string, AuthFailureRecord>();

  function blocked(address: string, now: number): boolean {
    const record = authFailures.get(address);
    if (!record) return false;
    if (record.resetAt <= now) {
      authFailures.delete(address);
      return false;
    }
    return record.count >= maxAuthFailures;
  }

  function recordFailure(address: string, now: number): void {
    const record = authFailures.get(address);
    if (!record || record.resetAt <= now) {
      authFailures.set(address, { count: 1, resetAt: now + authFailureWindowMs });
    } else {
      record.count += 1;
    }
    if (authFailures.size > 1_000) {
      for (const [key, value] of authFailures) {
        if (value.resetAt <= now) authFailures.delete(key);
      }
    }
  }

  io.use((socket, next) => {
    void (async () => {
      const address = socket.handshake.address || 'unknown';
      const now = Date.now();
      if (blocked(address, now)) {
        next(new Error('Too many connection attempts.'));
        return;
      }
      const rawToken = socket.handshake.auth?.token;
      if (typeof rawToken !== 'string' || rawToken.length < 20) {
        recordFailure(address, now);
        next(new Error('Authentication required.'));
        return;
      }
      const tokenHash = hashToken(rawToken);
      const result = await pool.query<{ user_id: string }>(
        `SELECT s.user_id
           FROM sessions s
           JOIN users u ON u.id = s.user_id
          WHERE s.access_token_hash = $1
            AND s.revoked_at IS NULL
            AND s.access_expires_at > now()
            AND s.expires_at > now()
            AND u.email_verified_at IS NOT NULL`,
        [tokenHash],
      );
      const userId = result.rows[0]?.user_id;
      if (!userId) {
        recordFailure(address, now);
        next(new Error('Authentication required.'));
        return;
      }
      authFailures.delete(address);
      socket.data.userId = userId;
      socket.data.tokenHash = tokenHash;
      socket.data.streamId = randomUUID();
      next();
    })().catch((error: unknown) => {
      logger.warn({ err: error }, 'community socket authentication failed');
      next(new Error('Authentication required.'));
    });
  });

  io.on('connection', (socket) => {
    const userId = socket.data.userId as string;
    socket.join(userRoom(userId));
    socket.emit('ready', { user_id: userId, stream_id: socket.data.streamId });

    // Revoking a session (logout, password change, deletion) or letting it
    // expire must end an already-open stream, even if the immediate disconnect
    // signal never ran (for example after a process restart).
    const recheck = setInterval(() => {
      void pool
        .query(
          `SELECT 1
             FROM sessions s
             JOIN users u ON u.id = s.user_id
            WHERE s.access_token_hash = $1
              AND s.revoked_at IS NULL
              AND s.access_expires_at > now()
              AND s.expires_at > now()
              AND u.email_verified_at IS NOT NULL`,
          [socket.data.tokenHash as string],
        )
        .then((result) => {
          if (result.rowCount === 0) {
            logger.debug({ userId, socketId: socket.id }, 'community socket session no longer valid');
            socket.disconnect(true);
          }
        })
        .catch((error: unknown) => {
          logger.warn({ err: error, userId }, 'community socket session recheck failed');
        });
    }, sessionRecheckMs);
    recheck.unref?.();

    socket.on('disconnect', () => {
      clearInterval(recheck);
      logger.debug({ userId, socketId: socket.id }, 'community socket disconnected');
    });
  });

  return {
    emitToUser(userId: string, event: string, payload: unknown): void {
      io.to(userRoom(userId)).emit(event, payload);
    },
    disconnectUser(userId: string): void {
      for (const socket of io.sockets.sockets.values()) {
        if (socket.data.userId === userId) {
          logger.debug({ userId, socketId: socket.id }, 'closing socket after session change');
          socket.disconnect(true);
        }
      }
    },
  };
}
