import 'dotenv/config';
import { z } from 'zod';

const configSchema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  // Hosting platforms inject PORT. Local development sets it explicitly; the
  // server itself never assumes a development port in production.
  PORT: z.coerce.number().int().positive().default(8080),
  HOST: z.string().min(1).default('0.0.0.0'),
  DATABASE_URL: z.string().min(1, 'DATABASE_URL is required'),
  ACCESS_TOKEN_TTL_MINUTES: z.coerce.number().int().positive().default(60),
  REFRESH_TOKEN_TTL_DAYS: z.coerce.number().int().positive().default(30),
  CORS_ORIGINS: z.string().default(''),
  SMTP_URL: z.string().url().optional(),
  RESEND_API_KEY: z.string().trim().optional(),
  RESEND_WEBHOOK_SECRET: z.string().trim().optional(),
  MAIL_FROM: z.string().min(1).default('Forma <no-reply@example.com>'),
  APP_LINK_BASE: z.string().min(1).default('forma://auth'),
  OTP_TTL_MINUTES: z.coerce.number().int().positive().max(60).default(10),
  OTP_RESEND_COOLDOWN_SECONDS: z.coerce.number().int().min(10).max(600).default(60),
  OTP_MAX_ATTEMPTS: z.coerce.number().int().min(3).max(10).default(5),
  OTP_MAX_SENDS_PER_HOUR: z.coerce.number().int().min(1).max(20).default(5),
  COMMUNITY_ADMIN_EMAILS: z.string().default(''),
  UPLOAD_DIR: z.string().min(1).default('./uploads'),
  PUBLIC_BASE_URL: z.string().url().optional(),
  // Gym directory provider. `auto` uses Google Places when a key is present
  // and the OpenStreetMap Overpass provider otherwise.
  GYM_PROVIDER: z.enum(['auto', 'google', 'osm', 'none']).default('auto'),
  GOOGLE_PLACES_API_KEY: z.string().trim().optional(),
  OSM_OVERPASS_URL: z.string().url().default('https://overpass-api.de/api/interpreter'),
  // Global name search through public Overpass is expensive; it stays off
  // until a deployment either self-hosts Overpass or accepts the public cost.
  OSM_TEXT_SEARCH: z
    .enum(['true', 'false'])
    .default('false')
    .transform((value) => value === 'true'),
  GYM_PROVIDER_CACHE_TTL_HOURS: z.coerce.number().int().positive().default(24),
  GYM_PROVIDER_MIN_INTERVAL_MS: z.coerce.number().int().min(0).default(1100),
  GYM_PROVIDER_TIMEOUT_MS: z.coerce.number().int().positive().default(12000),
  AUTO_MIGRATE: z
    .enum(['true', 'false'])
    .default('true')
    .transform((value) => value === 'true'),
  TRUST_PROXY: z.coerce.number().int().min(0).default(0),
  LOG_LEVEL: z.enum(['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent']).default('info'),
});

export interface Config {
  nodeEnv: 'development' | 'test' | 'production';
  port: number;
  host: string;
  databaseUrl: string;
  accessTokenTtlMinutes: number;
  refreshTokenTtlDays: number;
  corsOrigins: string[];
  smtpUrl?: string;
  resendApiKey?: string;
  resendWebhookSecret?: string;
  mailFrom: string;
  appLinkBase: string;
  otpTtlMinutes: number;
  otpResendCooldownSeconds: number;
  otpMaxAttempts: number;
  otpMaxSendsPerHour: number;
  communityAdminEmails: string[];
  uploadDir: string;
  publicBaseUrl?: string;
  gymProvider: 'auto' | 'google' | 'osm' | 'none';
  googlePlacesApiKey?: string;
  osmOverpassUrl: string;
  osmTextSearch: boolean;
  gymProviderCacheTtlHours: number;
  gymProviderMinIntervalMs: number;
  gymProviderTimeoutMs: number;
  autoMigrate: boolean;
  trustProxy: number;
  logLevel: string;
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const parsed = configSchema.safeParse(env);
  if (!parsed.success) {
    const details = parsed.error.issues
      .map((issue) => `${issue.path.join('.') || 'env'}: ${issue.message}`)
      .join('; ');
    throw new Error(`Invalid configuration: ${details}`);
  }
  const value = parsed.data;
  if (value.NODE_ENV === 'production') {
    if (value.SMTP_URL) {
      const host = new URL(value.SMTP_URL).hostname.toLowerCase();
      if (host === 'localhost' || host === '::1' || host === '[::1]' || host.startsWith('127.')
        || host.endsWith('.local')) {
        throw new Error('Invalid configuration: SMTP_URL must not point at a local host in production');
      }
    }
    // A provider is configured, so delivery will be attempted with this
    // sender. The placeholder address is never a verified sender.
    if ((value.SMTP_URL || value.RESEND_API_KEY) && value.MAIL_FROM.includes('no-reply@example.com')) {
      throw new Error(
        'Invalid configuration: MAIL_FROM must be a verified sender on your own domain in production',
      );
    }
    if (value.PUBLIC_BASE_URL && !value.PUBLIC_BASE_URL.startsWith('https://')) {
      throw new Error('Invalid configuration: PUBLIC_BASE_URL must use https in production');
    }
    // Avatar URLs and shared public links are built from this origin. Without
    // it the server would fall back to the request's Host header.
    if (!value.PUBLIC_BASE_URL) {
      throw new Error('Invalid configuration: PUBLIC_BASE_URL is required in production');
    }
    for (const origin of value.CORS_ORIGINS.split(',').map((item) => item.trim()).filter(Boolean)) {
      if (!origin.startsWith('https://')) {
        throw new Error('Invalid configuration: CORS_ORIGINS entries must use https in production');
      }
    }
    // Password-reset emails carry this link. A plain-HTTP or loopback base
    // would put a credential in transit or point at a developer machine.
    if (/^http:\/\//i.test(value.APP_LINK_BASE)) {
      throw new Error('Invalid configuration: APP_LINK_BASE must not use plain http in production');
    }
    const linkHost = (() => {
      try {
        return new URL(value.APP_LINK_BASE).hostname.toLowerCase();
      } catch {
        return '';
      }
    })();
    if (linkHost === 'localhost' || linkHost === '127.0.0.1' || linkHost === '::1' || linkHost === '[::1]') {
      throw new Error('Invalid configuration: APP_LINK_BASE must not point at localhost in production');
    }
  }
  return {
    nodeEnv: value.NODE_ENV,
    port: value.PORT,
    host: value.HOST,
    databaseUrl: value.DATABASE_URL,
    accessTokenTtlMinutes: value.ACCESS_TOKEN_TTL_MINUTES,
    refreshTokenTtlDays: value.REFRESH_TOKEN_TTL_DAYS,
    corsOrigins: value.CORS_ORIGINS.split(',')
      .map((origin) => origin.trim())
      .filter(Boolean),
    ...(value.SMTP_URL ? { smtpUrl: value.SMTP_URL } : {}),
    ...(value.RESEND_API_KEY ? { resendApiKey: value.RESEND_API_KEY } : {}),
    ...(value.RESEND_WEBHOOK_SECRET ? { resendWebhookSecret: value.RESEND_WEBHOOK_SECRET } : {}),
    mailFrom: value.MAIL_FROM,
    appLinkBase: value.APP_LINK_BASE.replace(/\/+$/, ''),
    otpTtlMinutes: value.OTP_TTL_MINUTES,
    otpResendCooldownSeconds: value.OTP_RESEND_COOLDOWN_SECONDS,
    otpMaxAttempts: value.OTP_MAX_ATTEMPTS,
    otpMaxSendsPerHour: value.OTP_MAX_SENDS_PER_HOUR,
    communityAdminEmails: value.COMMUNITY_ADMIN_EMAILS.split(',')
      .map((email) => email.trim().toLowerCase())
      .filter(Boolean),
    uploadDir: value.UPLOAD_DIR,
    ...(value.PUBLIC_BASE_URL ? { publicBaseUrl: value.PUBLIC_BASE_URL.replace(/\/+$/, '') } : {}),
    gymProvider: value.GYM_PROVIDER,
    ...(value.GOOGLE_PLACES_API_KEY ? { googlePlacesApiKey: value.GOOGLE_PLACES_API_KEY } : {}),
    osmOverpassUrl: value.OSM_OVERPASS_URL,
    osmTextSearch: value.OSM_TEXT_SEARCH,
    gymProviderCacheTtlHours: value.GYM_PROVIDER_CACHE_TTL_HOURS,
    gymProviderMinIntervalMs: value.GYM_PROVIDER_MIN_INTERVAL_MS,
    gymProviderTimeoutMs: value.GYM_PROVIDER_TIMEOUT_MS,
    autoMigrate: value.AUTO_MIGRATE,
    trustProxy: value.TRUST_PROXY,
    logLevel: value.LOG_LEVEL,
  };
}
