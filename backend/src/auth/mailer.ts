import nodemailer from 'nodemailer';
import type { Transporter } from 'nodemailer';
import type { Logger } from 'pino';
import { serviceUnavailable } from '../errors.js';

export interface OutboundMail {
  to: string;
  subject: string;
  text: string;
  /** Optional HTML alternative. Plain text is always sent as well. */
  html?: string;
}

export type MailProvider = 'resend' | 'smtp' | 'none';

/**
 * The provider's synchronous answer. `accepted` means the provider took
 * responsibility for the message (Resend returned a message id, or the SMTP
 * server queued it). Final `delivered` / `bounced` / `complained` states are
 * reported asynchronously by the provider webhook, never guessed here.
 */
export interface MailSendResult {
  status: 'accepted';
  provider: 'resend' | 'smtp';
  providerMessageId?: string;
  attempts: number;
}

export interface Mailer {
  /** False means no provider is configured; callers must not claim mail was sent. */
  readonly configured: boolean;
  readonly provider: MailProvider;
  send(mail: OutboundMail): Promise<MailSendResult>;
}

export type FetchLike = typeof fetch;
export type MailerLogger = Pick<Logger, 'info' | 'warn'>;

export interface MailerOptions {
  smtpUrl?: string | undefined;
  resendApiKey?: string | undefined;
  from: string;
  logger?: MailerLogger | undefined;
  /** Injectable for tests; production uses the global fetch. */
  fetchImpl?: FetchLike | undefined;
  timeoutMs?: number | undefined;
  maxAttempts?: number | undefined;
  retryDelayMs?: number | undefined;
}

const RESEND_ENDPOINT = 'https://api.resend.com/emails';
const DEFAULT_TIMEOUT_MS = 10_000;
const DEFAULT_MAX_ATTEMPTS = 3;
const DEFAULT_RETRY_DELAY_MS = 500;
const MAX_RETRY_AFTER_MS = 5_000;

// Error codes that mean the SMTP connection failed before the server accepted
// the message. Authentication and envelope errors are not retried.
const TRANSIENT_SMTP_CODES = new Set([
  'ECONNECTION',
  'ETIMEDOUT',
  'ESOCKET',
  'EDNS',
  'ECONNRESET',
  'EPIPE',
]);

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function backoffMs(attempt: number, base: number): number {
  return base * 2 ** Math.max(0, attempt - 1);
}

/** Error code or class only: messages from providers can contain addresses. */
function reasonFor(error: unknown): string {
  if (typeof error === 'object' && error !== null) {
    const code = (error as { code?: unknown }).code;
    if (typeof code === 'string' && code.length > 0) return code;
    if (error instanceof Error && error.name) return error.name;
  }
  return 'unknown';
}

function retryAfterMs(header: string | null): number | undefined {
  if (!header) return undefined;
  const seconds = Number(header.trim());
  if (!Number.isFinite(seconds) || seconds <= 0) return undefined;
  return Math.min(MAX_RETRY_AFTER_MS, Math.round(seconds * 1000));
}

/**
 * Gmail and most providers need explicit transport settings: port 465 is TLS
 * from the first byte, port 587 upgrades with STARTTLS. Building the options
 * ourselves keeps `smtp://` and `smtps://` URLs behaving the same.
 */
function isLoopbackHost(host: string): boolean {
  const value = host.toLowerCase();
  return value === 'localhost' || value === '::1' || value === '[::1]' || value.startsWith('127.');
}

function createSmtpTransport(smtpUrl: string, timeoutMs: number): Transporter {
  const parsed = new URL(smtpUrl);
  const secure = parsed.protocol === 'smtps:' || parsed.port === '465';
  const port = parsed.port ? Number(parsed.port) : secure ? 465 : 587;
  // Production configuration rejects loopback SMTP hosts. In development the
  // local mail sink speaks plain SMTP, so STARTTLS stays optional there.
  return nodemailer.createTransport({
    host: parsed.hostname,
    port,
    secure,
    requireTLS: !secure && !isLoopbackHost(parsed.hostname),
    tls: { minVersion: 'TLSv1.2' },
    ...(parsed.username
      ? {
          auth: {
            user: decodeURIComponent(parsed.username),
            pass: decodeURIComponent(parsed.password),
          },
        }
      : {}),
    connectionTimeout: timeoutMs,
    greetingTimeout: timeoutMs,
    socketTimeout: timeoutMs,
  });
}

/**
 * Production email delivery. Resend is preferred when an API key is present;
 * any SMTP-compatible provider (Postmark, SES, SendGrid) works through SMTP_URL.
 * The message body contains the verification code only on its way to the
 * provider — logs carry the provider, attempt count, message id and a safe
 * failure reason, never the recipient, subject, body, OTP or token.
 */
export function createMailer(options: MailerOptions): Mailer {
  const logger = options.logger;
  const timeoutMs = options.timeoutMs ?? DEFAULT_TIMEOUT_MS;
  const maxAttempts = Math.max(1, options.maxAttempts ?? DEFAULT_MAX_ATTEMPTS);
  const retryDelayMs = options.retryDelayMs ?? DEFAULT_RETRY_DELAY_MS;

  if (options.resendApiKey) {
    const apiKey = options.resendApiKey;
    const fetchImpl: FetchLike = options.fetchImpl ?? fetch;
    return {
      configured: true,
      provider: 'resend',
      async send(mail): Promise<MailSendResult> {
        let lastFailure: unknown;
        for (let attempt = 1; attempt <= maxAttempts; attempt += 1) {
          let response: Response;
          try {
            response = await fetchImpl(RESEND_ENDPOINT, {
              method: 'POST',
              headers: {
                authorization: `Bearer ${apiKey}`,
                'content-type': 'application/json',
              },
              body: JSON.stringify({
                from: options.from,
                to: [mail.to],
                subject: mail.subject,
                text: mail.text,
                ...(mail.html ? { html: mail.html } : {}),
              }),
              signal: AbortSignal.timeout(timeoutMs),
            });
          } catch (error) {
            lastFailure = error;
            if (attempt < maxAttempts) {
              logger?.warn(
                { event: 'email_delivery_retry', provider: 'resend', attempt, reason: reasonFor(error) },
                'email provider request failed; retrying',
              );
              await sleep(backoffMs(attempt, retryDelayMs));
              continue;
            }
            break;
          }

          if (response.ok) {
            let providerMessageId: string | undefined;
            try {
              const payload = (await response.json()) as { id?: unknown };
              if (typeof payload.id === 'string' && payload.id.length > 0) providerMessageId = payload.id;
            } catch {
              // A success without a readable body still means the provider accepted it.
            }
            logger?.info(
              {
                event: 'email_accepted',
                provider: 'resend',
                providerMessageId,
                attempts: attempt,
              },
              'email accepted by provider',
            );
            return {
              status: 'accepted',
              provider: 'resend',
              ...(providerMessageId ? { providerMessageId } : {}),
              attempts: attempt,
            };
          }

          const status = response.status;
          const retryAfter = retryAfterMs(response.headers.get('retry-after'));
          // Drain the body to release the connection. It can echo the
          // recipient address, so it is never logged or returned.
          await response.text().catch(() => '');
          lastFailure = new Error(`The email provider rejected the message (HTTP ${status}).`);
          const retryable = status === 408 || status === 425 || status === 429 || status >= 500;
          if (retryable && attempt < maxAttempts) {
            logger?.warn(
              { event: 'email_delivery_retry', provider: 'resend', attempt, providerStatus: status },
              'email provider rejected the message; retrying',
            );
            await sleep(retryAfter ?? backoffMs(attempt, retryDelayMs));
            continue;
          }
          logger?.warn(
            {
              event: 'email_delivery_failed',
              provider: 'resend',
              attempts: attempt,
              providerStatus: status,
              retryable,
            },
            'email delivery failed',
          );
          throw serviceUnavailable(
            'email_delivery_failed',
            `The email provider rejected the message (HTTP ${status}).`,
            lastFailure,
          );
        }

        logger?.warn(
          { event: 'email_delivery_failed', provider: 'resend', attempts: maxAttempts, reason: reasonFor(lastFailure) },
          'email delivery failed',
        );
        throw serviceUnavailable(
          'email_delivery_failed',
          'The email provider could not be reached, so no message was sent.',
          lastFailure,
        );
      },
    };
  }

  if (options.smtpUrl) {
    const transport: Transporter = createSmtpTransport(options.smtpUrl, timeoutMs);
    return {
      configured: true,
      provider: 'smtp',
      async send(mail): Promise<MailSendResult> {
        let lastFailure: unknown;
        for (let attempt = 1; attempt <= maxAttempts; attempt += 1) {
          try {
            const info = await transport.sendMail({
              from: options.from,
              to: mail.to,
              subject: mail.subject,
              text: mail.text,
              ...(mail.html ? { html: mail.html } : {}),
            });
            const accepted = Array.isArray(info?.accepted) ? info.accepted : [];
            if (accepted.length === 0) {
              const rejection = Object.assign(new Error('The mail server rejected the recipient.'), {
                code: 'EENVELOPE',
              });
              throw rejection;
            }
            const providerMessageId = typeof info?.messageId === 'string' ? info.messageId : undefined;
            logger?.info(
              { event: 'email_accepted', provider: 'smtp', providerMessageId, attempts: attempt },
              'email accepted by provider',
            );
            return {
              status: 'accepted',
              provider: 'smtp',
              ...(providerMessageId ? { providerMessageId } : {}),
              attempts: attempt,
            };
          } catch (error) {
            lastFailure = error;
            const reason = reasonFor(error);
            const retryable = TRANSIENT_SMTP_CODES.has(reason);
            if (retryable && attempt < maxAttempts) {
              logger?.warn(
                { event: 'email_delivery_retry', provider: 'smtp', attempt, reason },
                'mail server connection failed; retrying',
              );
              await sleep(backoffMs(attempt, retryDelayMs));
              continue;
            }
            logger?.warn(
              { event: 'email_delivery_failed', provider: 'smtp', attempts: attempt, reason },
              'email delivery failed',
            );
            throw serviceUnavailable(
              'email_delivery_failed',
              'The mail server could not deliver the message.',
              lastFailure,
            );
          }
        }
        logger?.warn(
          { event: 'email_delivery_failed', provider: 'smtp', attempts: maxAttempts, reason: reasonFor(lastFailure) },
          'email delivery failed',
        );
        throw serviceUnavailable(
          'email_delivery_failed',
          'The mail server could not deliver the message.',
          lastFailure,
        );
      },
    };
  }

  return {
    configured: false,
    provider: 'none',
    async send() {
      throw serviceUnavailable(
        'email_delivery_unconfigured',
        'Email delivery is not configured on this server, so no message was sent.',
      );
    },
  };
}
