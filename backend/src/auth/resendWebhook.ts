import { createHmac, timingSafeEqual } from 'node:crypto';

export interface WebhookSignatureHeaders {
  id?: string | undefined;
  timestamp?: string | undefined;
  signature?: string | undefined;
}

/**
 * Verifies a Resend webhook signature, which follows the Svix scheme:
 * `svix-signature` carries one or more space-separated `v1,<base64>` values,
 * each an HMAC-SHA256 of `${svix-id}.${svix-timestamp}.${rawBody}` keyed with
 * the base64-decoded secret after its `whsec_` prefix.
 */
export function verifyResendSignature(options: {
  secret: string;
  headers: WebhookSignatureHeaders;
  payload: string;
  toleranceSeconds?: number;
  nowMs?: number;
}): boolean {
  const { secret, headers, payload } = options;
  const id = headers.id?.trim();
  const timestamp = headers.timestamp?.trim();
  const signatureHeader = headers.signature?.trim();
  if (!id || !timestamp || !signatureHeader) return false;

  if (!/^\d+$/.test(timestamp)) return false;
  const timestampSeconds = Number(timestamp);
  const tolerance = options.toleranceSeconds ?? 300;
  const nowSeconds = Math.floor((options.nowMs ?? Date.now()) / 1000);
  if (Math.abs(nowSeconds - timestampSeconds) > tolerance) return false;

  const rawSecret = secret.startsWith('whsec_') ? secret.slice('whsec_'.length) : secret;
  if (rawSecret.length === 0) return false;
  const key = Buffer.from(rawSecret, 'base64');
  if (key.length === 0) return false;

  const expected = createHmac('sha256', key)
    .update(`${id}.${timestamp}.${payload}`)
    .digest();

  return signatureHeader.split(' ').some((part) => {
    const [version, value] = part.split(',');
    if (version !== 'v1' || !value) return false;
    const candidate = Buffer.from(value, 'base64');
    return candidate.length === expected.length && timingSafeEqual(candidate, expected);
  });
}
