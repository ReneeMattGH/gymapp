import rateLimit, { type Store } from 'express-rate-limit';
import type { Pool } from '../db/pool.js';

const body = (code: string, message: string) => ({ error: { code, message } });

export const GENERAL_LIMIT = { windowMs: 60 * 1000, limit: 120 } as const;
export const SENSITIVE_LIMIT = { windowMs: 15 * 60 * 1000, limit: 10 } as const;

/**
 * Fixed-window counter stored in PostgreSQL. Every backend instance shares the
 * same rows, so limits hold with more than one web service and survive a
 * restart. The upsert is atomic: concurrent requests cannot lose an increment.
 */
export class PostgresRateLimitStore implements Store {
  localKeys = false;
  private calls = 0;

  constructor(
    private readonly pool: Pool,
    private readonly bucket: string,
    private readonly windowMs: number,
  ) {}

  async increment(key: string): Promise<{ totalHits: number; resetTime: Date }> {
    const result = await this.pool.query<{ hits: number; reset_at: Date }>(
      `INSERT INTO rate_limit_counters (bucket, key, hits, reset_at)
       VALUES ($1, $2, 1, now() + ($3::double precision * interval '1 millisecond'))
       ON CONFLICT (bucket, key) DO UPDATE
          SET hits = CASE WHEN rate_limit_counters.reset_at <= now()
                          THEN 1 ELSE rate_limit_counters.hits + 1 END,
              reset_at = CASE WHEN rate_limit_counters.reset_at <= now()
                              THEN now() + ($3::double precision * interval '1 millisecond')
                              ELSE rate_limit_counters.reset_at END
       RETURNING hits, reset_at`,
      [this.bucket, key, this.windowMs],
    );
    const row = result.rows[0]!;
    // Old rows only exist to block requests; prune them periodically without
    // adding a background timer to every process.
    this.calls += 1;
    if (this.calls % 500 === 0) {
      void this.pool
        .query("DELETE FROM rate_limit_counters WHERE reset_at < now() - interval '1 hour'")
        .catch(() => undefined);
    }
    return { totalHits: row.hits, resetTime: row.reset_at };
  }

  async decrement(key: string): Promise<void> {
    await this.pool.query(
      `UPDATE rate_limit_counters
          SET hits = GREATEST(hits - 1, 0)
        WHERE bucket = $1 AND key = $2 AND reset_at > now()`,
      [this.bucket, key],
    );
  }

  async resetKey(key: string): Promise<void> {
    await this.pool.query('DELETE FROM rate_limit_counters WHERE bucket = $1 AND key = $2', [
      this.bucket,
      key,
    ]);
  }
}

/** Brute-force protection for credential endpoints. */
export function createSensitiveLimiter(enabled: boolean, store?: Store) {
  return rateLimit({
    windowMs: SENSITIVE_LIMIT.windowMs,
    limit: SENSITIVE_LIMIT.limit,
    standardHeaders: 'draft-7',
    legacyHeaders: false,
    skip: () => !enabled,
    ...(store ? { store } : {}),
    message: body('rate_limited', 'Too many attempts. Try again in a few minutes.'),
  });
}

/** Coarse ceiling for everything else. */
export function createGeneralLimiter(enabled: boolean, store?: Store) {
  return rateLimit({
    windowMs: GENERAL_LIMIT.windowMs,
    limit: GENERAL_LIMIT.limit,
    standardHeaders: 'draft-7',
    legacyHeaders: false,
    skip: () => !enabled,
    ...(store ? { store } : {}),
    message: body('rate_limited', 'Too many requests. Slow down.'),
  });
}
