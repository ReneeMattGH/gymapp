import { createServer } from 'node:http';
import { Server } from 'socket.io';
import { loadConfig } from './config.js';
import { createLogger } from './logger.js';
import { createPool } from './db/pool.js';
import { runMigrations, verifySchema } from './db/migrate.js';
import { createMailer } from './auth/mailer.js';
import { createAuthService } from './auth/service.js';
import {
  createCommunityService,
  noRealtime,
  type CommunityRealtime,
} from './community/service.js';
import { attachCommunityRealtime } from './community/realtime.js';
import { createApp } from './http/app.js';

const config = loadConfig();
const logger = createLogger(config.logLevel);
const pool = createPool(config.databaseUrl);

if (config.autoMigrate) {
  const applied = await runMigrations(pool, logger);
  logger.info({ applied }, 'database schema up to date');
}

// Refuse to serve traffic against a database this build does not understand,
// instead of failing later with confusing SQL errors.
const schemaProblems = await verifySchema(pool);
if (schemaProblems.length > 0) {
  logger.error({ problems: schemaProblems }, 'database schema is incompatible; run `npm run migrate`');
  await pool.end();
  process.exit(1);
}

const mailer = createMailer({
  smtpUrl: config.smtpUrl,
  resendApiKey: config.resendApiKey,
  from: config.mailFrom,
  logger,
});
if (!mailer.configured) {
  if (config.nodeEnv === 'production') {
    // Fail closed: a production server that cannot send verification or reset
    // email must not start and quietly serve broken registration.
    logger.error('No email provider is configured; refusing to start in production');
    await pool.end();
    process.exit(1);
  }
  logger.warn('No email provider is configured; verification and password reset will answer 503');
} else {
  logger.info({ provider: mailer.provider }, 'email delivery configured');
}

// The socket server attaches to the HTTP server below, after the express app
// exists. The mutable handle lets the auth service and Community service call
// into it once it is wired, without a hard construction-order cycle.
let realtime: CommunityRealtime = noRealtime;
const realtimeCallbacks: CommunityRealtime = {
  emitToUser: (userId, event, payload) => realtime.emitToUser(userId, event, payload),
  disconnectUser: (userId) => realtime.disconnectUser(userId),
};

const community = createCommunityService({
  pool,
  config,
  logger,
  realtime: realtimeCallbacks,
});

const auth = createAuthService({
  pool,
  config,
  mailer,
  logger,
  onSessionsChanged: (userId) => realtime.disconnectUser(userId),
});

const app = createApp({ config, pool, logger, auth, community, mailer });
const server = createServer(app);

const io = new Server(server, {
  serveClient: false,
  cors: config.corsOrigins.length > 0 ? { origin: config.corsOrigins } : undefined,
});
realtime = attachCommunityRealtime({ io, pool, logger });

server.listen(config.port, config.host, () => {
  logger.info({ host: config.host, port: config.port }, 'forma backend listening');
});

let shuttingDown = false;
async function shutdown(signal: string): Promise<void> {
  if (shuttingDown) return;
  shuttingDown = true;
  logger.info({ signal }, 'shutting down');
  // Bound the drain so a stuck connection cannot keep the old release alive.
  const force = setTimeout(() => {
    logger.error('graceful shutdown timed out; forcing exit');
    process.exit(1);
  }, 15_000);
  force.unref();
  try {
    // io.close closes the attached HTTP server and disconnects socket clients.
    await new Promise<void>((resolve) => io.close(() => resolve()));
    await pool.end();
    clearTimeout(force);
    logger.info('shutdown complete');
    process.exit(0);
  } catch (error) {
    logger.error({ err: error }, 'shutdown failed');
    clearTimeout(force);
    process.exit(1);
  }
}

process.on('SIGINT', () => void shutdown('SIGINT'));
process.on('SIGTERM', () => void shutdown('SIGTERM'));
process.on('unhandledRejection', (reason) => {
  logger.fatal({ err: reason }, 'unhandled promise rejection; exiting');
  process.exit(1);
});
process.on('uncaughtException', (error) => {
  logger.fatal({ err: error }, 'uncaught exception; exiting');
  process.exit(1);
});
