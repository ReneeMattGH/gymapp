import nodemailer from 'nodemailer';
import type { Transporter } from 'nodemailer';
import { serviceUnavailable } from '../errors.js';

export interface OutboundMail {
  to: string;
  subject: string;
  text: string;
}

export type MailProvider = 'resend' | 'smtp' | 'none';

export interface Mailer {
  /** False means no provider is configured; callers must not claim mail was sent. */
  readonly configured: boolean;
  readonly provider: MailProvider;
  send(mail: OutboundMail): Promise<void>;
}

const RESEND_ENDPOINT = 'https://api.resend.com/emails';
const SEND_TIMEOUT_MS = 10_000;

/**
 * Gmail and most providers need explicit transport settings: port 465 is TLS
 * from the first byte, port 587 upgrades with STARTTLS. Building the options
 * ourselves keeps `smtp://` and `smtps://` URLs behaving the same.
 */
function createSmtpTransport(smtpUrl: string): Transporter {
  const parsed = new URL(smtpUrl);
  const secure = parsed.protocol === 'smtps:' || parsed.port === '465';
  const port = parsed.port ? Number(parsed.port) : secure ? 465 : 587;
  return nodemailer.createTransport({
    host: parsed.hostname,
    port,
    secure,
    requireTLS: !secure,
    ...(parsed.username
      ? {
          auth: {
            user: decodeURIComponent(parsed.username),
            pass: decodeURIComponent(parsed.password),
          },
        }
      : {}),
    connectionTimeout: SEND_TIMEOUT_MS,
    greetingTimeout: SEND_TIMEOUT_MS,
    socketTimeout: SEND_TIMEOUT_MS,
  });
}

/**
 * Production email delivery. Resend is preferred when an API key is present;
 * any SMTP-compatible provider (Postmark, SES, SendGrid) works through SMTP_URL.
 * The message body contains the verification code only on its way to the
 * provider — it is never logged here.
 */
export function createMailer(options: {
  smtpUrl?: string;
  resendApiKey?: string;
  from: string;
}): Mailer {
  if (options.resendApiKey) {
    const apiKey = options.resendApiKey;
    return {
      configured: true,
      provider: 'resend',
      async send(mail) {
        let response: Response;
        try {
          response = await fetch(RESEND_ENDPOINT, {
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
            }),
            signal: AbortSignal.timeout(SEND_TIMEOUT_MS),
          });
        } catch (error) {
          throw serviceUnavailable(
            'email_delivery_failed',
            'The email provider could not be reached, so no message was sent.',
            error,
          );
        }
        if (!response.ok) {
          const detail = await response.text().catch(() => '');
          throw serviceUnavailable(
            'email_delivery_failed',
            `The email provider rejected the message (HTTP ${response.status}).`,
            new Error(detail || `HTTP ${response.status}`),
          );
        }
      },
    };
  }

  if (options.smtpUrl) {
    const transport: Transporter = createSmtpTransport(options.smtpUrl);
    return {
      configured: true,
      provider: 'smtp',
      async send(mail) {
        try {
          await transport.sendMail({ from: options.from, ...mail });
        } catch (error) {
          throw serviceUnavailable(
            'email_delivery_failed',
            'The mail server could not deliver the message.',
            error,
          );
        }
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
