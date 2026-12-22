import { randomUUID } from 'node:crypto';
import path from 'node:path';
import cors from 'cors';
import express, { type Express } from 'express';
import helmet from 'helmet';
import { pinoHttp } from 'pino-http';
import type { Logger } from 'pino';
import type { Config } from '../config.js';
import type { Pool } from '../db/pool.js';
import { createAuthRouter } from '../auth/routes.js';
import { createRequireAuth } from '../auth/middleware.js';
import type { AuthService } from '../auth/service.js';
import { createCommunityRouter } from '../community/routes.js';
import type { CommunityService } from '../community/service.js';
import {
  AppError,
  asyncHandler,
  badRequest,
  createErrorHandler,
  notFoundHandler,
  serviceUnavailable,
} from '../errors.js';
import type { Mailer } from '../auth/mailer.js';
import { verifyResendSignature } from '../auth/resendWebhook.js';
import { verifySchema } from '../db/migrate.js';
import {
  GENERAL_LIMIT,
  PostgresRateLimitStore,
  SENSITIVE_LIMIT,
  createGeneralLimiter,
  createSensitiveLimiter,
} from './rateLimit.js';

export interface AppDependencies {
  config: Config;
  pool: Pool;
  logger: Logger;
  auth: AuthService;
  community: CommunityService;
  mailer: Mailer;
}

export function createApp({ config, pool, logger, auth, community, mailer }: AppDependencies): Express {
  const app = express();
  app.disable('x-powered-by');
  app.set('trust proxy', config.trustProxy);

  app.use(helmet());
  if (config.corsOrigins.length > 0) {
    app.use(
      cors({
        origin: config.corsOrigins,
        methods: ['GET', 'POST', 'PATCH', 'DELETE'],
        allowedHeaders: ['content-type', 'authorization'],
        maxAge: 600,
      }),
    );
  }

  app.use(
    pinoHttp({
      logger,
      genReqId: (req, res) => {
        const id = randomUUID();
        res.setHeader('x-request-id', id);
        return id;
      },
      serializers: {
        req: (req) => ({ id: req.id, method: req.method, path: req.url?.split('?')[0] }),
      },
      customLogLevel: (_req, res, error) => {
        if (error || res.statusCode >= 500) return 'error';
        if (res.statusCode >= 400) return 'warn';
        return 'info';
      },
      autoLogging: { ignore: (req) => req.url === '/health' },
    }),
  );

  // Provider delivery webhook. Registered before the JSON parser and the API
  // rate limiter: it needs the raw body for signature verification and must not
  // be throttled like a user request.
  app.post(
    '/api/v1/webhooks/resend',
    express.raw({ type: 'application/json', limit: '256kb' }),
    asyncHandler(async (req, res) => {
      if (!config.resendWebhookSecret) {
        throw serviceUnavailable(
          'webhook_unconfigured',
          'The email webhook signing secret is not configured on this server.',
        );
      }
      const payload = Buffer.isBuffer(req.body) ? req.body.toString('utf8') : '';
      const valid = verifyResendSignature({
        secret: config.resendWebhookSecret,
        headers: {
          id: req.header('svix-id'),
          timestamp: req.header('svix-timestamp'),
          signature: req.header('svix-signature'),
        },
        payload,
      });
      if (!valid) {
        throw new AppError(401, 'invalid_signature', 'The webhook signature is invalid.');
      }
      let event: { type?: unknown; created_at?: unknown; data?: { email_id?: unknown } };
      try {
        event = JSON.parse(payload) as typeof event;
      } catch {
        throw badRequest('invalid_json', 'The webhook payload is not valid JSON.');
      }
      const type = typeof event.type === 'string' ? event.type : '';
      const providerMessageId =
        typeof event.data?.email_id === 'string' ? event.data.email_id : '';
      if (type && providerMessageId) {
        const parsedDate = typeof event.created_at === 'string' ? new Date(event.created_at) : null;
        const occurredAt = parsedDate && !Number.isNaN(parsedDate.getTime()) ? parsedDate : new Date();
        await pool.query(
          `INSERT INTO email_delivery_events
             (provider, provider_message_id, event_type, occurred_at)
           VALUES ('resend', $1, $2, $3)
           ON CONFLICT (provider, provider_message_id, event_type) DO NOTHING`,
          [providerMessageId, type, occurredAt],
        );
        logger.info(
          { event: 'email_delivery_event', provider: 'resend', eventType: type, providerMessageId },
          'email delivery status update',
        );
      }
      res.status(200).json({ received: true });
    }),
  );

  app.use(express.json({ limit: '64kb' }));
  app.use('/uploads', express.static(path.resolve(config.uploadDir), { index: false, maxAge: '1h' }));

  app.get('/health', async (_req, res) => {
    let databaseUp = false;
    try {
      await pool.query('SELECT 1');
      databaseUp = true;
    } catch (error) {
      logger.error({ err: error }, 'health check: database unavailable');
    }
    // Registration cannot work without email delivery, so a production
    // deployment without it is not healthy even while the database is up.
    const emailUp = mailer.configured;
    const healthy = databaseUp && (config.nodeEnv !== 'production' || emailUp);
    res.status(healthy ? 200 : 503).json({
      status: healthy ? 'ok' : 'degraded',
      database: databaseUp ? 'up' : 'down',
      email: { configured: emailUp, provider: mailer.provider },
      uptimeSeconds: Math.round(process.uptime()),
      time: new Date().toISOString(),
    });
  });

  // Readiness adds a schema check to the liveness probe. A deploy that is
  // missing migrations answers 503 here and should not receive traffic.
  app.get('/ready', async (_req, res) => {
    let databaseUp = false;
    let schemaProblems: string[] = ['not checked'];
    try {
      await pool.query('SELECT 1');
      databaseUp = true;
      schemaProblems = await verifySchema(pool);
    } catch (error) {
      logger.error({ err: error }, 'readiness check: database unavailable');
    }
    const schemaOk = databaseUp && schemaProblems.length === 0;
    const emailUp = mailer.configured;
    const ready = schemaOk && (config.nodeEnv !== 'production' || emailUp);
    res.status(ready ? 200 : 503).json({
      status: ready ? 'ready' : 'not_ready',
      database: databaseUp ? 'up' : 'down',
      schema: schemaOk ? 'ok' : 'incompatible',
      email: { configured: emailUp, provider: mailer.provider },
      time: new Date().toISOString(),
    });
  });

  const limitsEnabled = config.nodeEnv !== 'test';
  // Production limits are shared through PostgreSQL, so several instances
  // enforce one ceiling. Tests skip the middleware entirely.
  const generalLimiter = createGeneralLimiter(
    limitsEnabled,
    limitsEnabled
      ? new PostgresRateLimitStore(pool, 'general', GENERAL_LIMIT.windowMs)
      : undefined,
  );
  const sensitiveLimiter = createSensitiveLimiter(
    limitsEnabled,
    limitsEnabled
      ? new PostgresRateLimitStore(pool, 'sensitive', SENSITIVE_LIMIT.windowMs)
      : undefined,
  );

  app.use('/api/v1', generalLimiter);
  const requireAuth = createRequireAuth(pool);
  const requireVerifiedAuth = createRequireAuth(pool, { requireVerified: true });
  app.use(
    '/api/v1/auth',
    createAuthRouter({
      service: auth,
      requireAuth,
      sensitiveLimiter,
    }),
  );
  app.use(
    '/api/v1/community',
    createCommunityRouter({
      service: community,
      requireAuth: requireVerifiedAuth,
    }),
  );

  app.use(notFoundHandler);
  app.use(createErrorHandler(logger));

  return app;
}
