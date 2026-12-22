import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import net from 'node:net';
import {
  createMailer,
  type FetchLike,
  type MailerLogger,
  type OutboundMail,
} from '../src/auth/mailer.js';
import { AppError } from '../src/errors.js';

const MAIL: OutboundMail = {
  to: 'real-athlete@example.com',
  subject: 'Your Forma verification code',
  text: 'Your Forma verification code is 482913. Do not share it.',
  html: '<p>Your Forma verification code is <b>482913</b>.</p>',
};

function captureLogger() {
  const entries: Array<{ level: 'info' | 'warn'; data: Record<string, unknown>; message?: string }> = [];
  const logger = {
    info: (data: unknown, message?: string) => {
      entries.push({ level: 'info', data: data as Record<string, unknown>, message });
    },
    warn: (data: unknown, message?: string) => {
      entries.push({ level: 'warn', data: data as Record<string, unknown>, message });
    },
  } as unknown as MailerLogger;
  return { logger, entries };
}

function jsonResponse(status: number, body: unknown, headers: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json', ...headers },
  });
}

async function assertEmailFailed(promise: Promise<unknown>): Promise<AppError> {
  try {
    await promise;
  } catch (error) {
    assert.ok(error instanceof AppError, 'expected an AppError');
    assert.equal(error.status, 503);
    assert.equal(error.code, 'email_delivery_failed');
    return error;
  }
  assert.fail('expected the send to fail');
}

async function unusedPort(): Promise<number> {
  const server = net.createServer();
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  const address = server.address() as net.AddressInfo;
  await new Promise<void>((resolve) => server.close(() => resolve()));
  return address.port;
}

interface FakeSmtp {
  port: number;
  messages: string[];
  connectionCount: () => number;
  close: () => Promise<void>;
}

/** Minimal SMTP server for exercising the real nodemailer transport locally. */
async function startFakeSmtp(options: { rejectAuth?: boolean } = {}): Promise<FakeSmtp> {
  const messages: string[] = [];
  let connections = 0;
  const server = net.createServer((socket) => {
    connections += 1;
    socket.write('220 test.local ESMTP\r\n');
    let inData = false;
    let data = '';
    let buffer = '';
    socket.on('data', (chunk) => {
      buffer += chunk.toString('utf8');
      let index = buffer.indexOf('\r\n');
      while (index >= 0) {
        const line = buffer.slice(0, index);
        buffer = buffer.slice(index + 2);
        index = buffer.indexOf('\r\n');
        if (inData) {
          if (line === '.') {
            inData = false;
            messages.push(data);
            data = '';
            socket.write('250 2.0.0 OK queued as <test-message-1>\r\n');
          } else {
            data += `${line}\n`;
          }
          continue;
        }
        const upper = line.toUpperCase();
        if (upper.startsWith('EHLO')) {
          socket.write(
            options.rejectAuth
              ? '250-test.local\r\n250 AUTH PLAIN LOGIN\r\n'
              : '250 test.local\r\n',
          );
        } else if (upper.startsWith('HELO')) {
          socket.write('250 test.local\r\n');
        } else if (upper.startsWith('AUTH')) {
          socket.write(
            options.rejectAuth
              ? '535 5.7.8 Authentication credentials invalid\r\n'
              : '235 2.7.0 Authentication successful\r\n',
          );
        } else if (upper.startsWith('MAIL FROM') || upper.startsWith('RCPT TO')) {
          socket.write('250 2.1.0 OK\r\n');
        } else if (upper === 'DATA') {
          inData = true;
          socket.write('354 End data with <CR><LF>.<CR><LF>\r\n');
        } else if (upper === 'QUIT') {
          socket.write('221 Bye\r\n');
          socket.end();
        } else {
          socket.write('250 OK\r\n');
        }
      }
    });
    socket.on('error', () => undefined);
  });
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  const address = server.address() as net.AddressInfo;
  return {
    port: address.port,
    messages,
    connectionCount: () => connections,
    close: () => new Promise<void>((resolve) => server.close(() => resolve())),
  };
}

describe('email delivery', () => {
  it('reports an unconfigured mailer instead of claiming success', async () => {
    const mailer = createMailer({ from: 'Forma <no-reply@example.com>' });
    assert.equal(mailer.configured, false);
    assert.equal(mailer.provider, 'none');
    await assert.rejects(mailer.send(MAIL), (error: unknown) => {
      assert.ok(error instanceof AppError);
      assert.equal(error.code, 'email_delivery_unconfigured');
      return true;
    });
  });

  it('sends through Resend, records the provider id and logs no personal data', async () => {
    const captured = captureLogger();
    const calls: Array<{ url: string; init: RequestInit }> = [];
    const fetchImpl: FetchLike = async (input, init) => {
      calls.push({ url: String(input), init: init ?? {} });
      return jsonResponse(200, { id: 're_msg_123' });
    };
    const mailer = createMailer({
      resendApiKey: 're_test_key',
      from: 'Forma <no-reply@forma.example>',
      logger: captured.logger,
      fetchImpl,
      retryDelayMs: 0,
    });

    const result = await mailer.send(MAIL);
    assert.deepEqual(result, {
      status: 'accepted',
      provider: 'resend',
      providerMessageId: 're_msg_123',
      attempts: 1,
    });
    assert.equal(calls.length, 1);
    assert.equal(calls[0]!.url, 'https://api.resend.com/emails');
    const headers = calls[0]!.init.headers as Record<string, string>;
    assert.equal(headers.authorization, 'Bearer re_test_key');
    const body = JSON.parse(String(calls[0]!.init.body)) as Record<string, unknown>;
    assert.deepEqual(body.to, [MAIL.to]);
    assert.equal(body.html, MAIL.html);

    const serialized = JSON.stringify(captured.entries);
    assert.match(serialized, /email_accepted/);
    assert.match(serialized, /re_msg_123/);
    assert.ok(!serialized.includes('real-athlete@example.com'), 'logs must not contain the recipient');
    assert.ok(!serialized.includes('482913'), 'logs must not contain the OTP');
  });

  it('retries transient Resend failures and succeeds', async () => {
    const captured = captureLogger();
    let call = 0;
    const fetchImpl: FetchLike = async () => {
      call += 1;
      if (call === 1) throw Object.assign(new TypeError('fetch failed'), { code: 'ECONNRESET' });
      if (call === 2) return jsonResponse(503, { message: 'temporarily unavailable' });
      return jsonResponse(200, { id: 're_msg_after_retry' });
    };
    const mailer = createMailer({
      resendApiKey: 're_test_key',
      from: 'Forma <no-reply@forma.example>',
      logger: captured.logger,
      fetchImpl,
      retryDelayMs: 0,
    });

    const result = await mailer.send(MAIL);
    assert.equal(result.attempts, 3);
    assert.equal(result.providerMessageId, 're_msg_after_retry');
    const retries = captured.entries.filter((entry) => entry.data.event === 'email_delivery_retry');
    assert.equal(retries.length, 2);
  });

  it('fails with 503 after bounded retries on provider timeout', async () => {
    const captured = captureLogger();
    let calls = 0;
    const fetchImpl: FetchLike = async () => {
      calls += 1;
      throw Object.assign(new Error('The operation was aborted due to timeout'), { name: 'TimeoutError' });
    };
    const mailer = createMailer({
      resendApiKey: 're_test_key',
      from: 'Forma <no-reply@forma.example>',
      logger: captured.logger,
      fetchImpl,
      retryDelayMs: 0,
    });

    const error = await assertEmailFailed(mailer.send(MAIL));
    assert.equal(calls, 3, 'three total attempts, no uncontrolled retry loop');
    const failed = captured.entries.filter((entry) => entry.data.event === 'email_delivery_failed');
    assert.equal(failed.length, 1);
    assert.equal(failed[0]!.data.attempts, 3);
    assert.equal(failed[0]!.data.reason, 'TimeoutError');
    assert.ok(!JSON.stringify(captured.entries).includes('real-athlete@example.com'));
    assert.ok(!String(error.message).includes('real-athlete@example.com'));
  });

  it('does not retry a rejected key and never leaks the provider body', async () => {
    const captured = captureLogger();
    let calls = 0;
    const fetchImpl: FetchLike = async () => {
      calls += 1;
      return jsonResponse(401, {
        statusCode: 401,
        message: 'API key is invalid for real-athlete@example.com with code 482913',
      });
    };
    const mailer = createMailer({
      resendApiKey: 're_bad_key',
      from: 'Forma <no-reply@forma.example>',
      logger: captured.logger,
      fetchImpl,
      retryDelayMs: 0,
    });

    const error = await assertEmailFailed(mailer.send(MAIL));
    assert.equal(calls, 1, 'authentication errors are not retried');
    assert.equal(error.message, 'The email provider rejected the message (HTTP 401).');
    const serialized = JSON.stringify(captured.entries);
    assert.ok(!serialized.includes('real-athlete@example.com'));
    assert.ok(!serialized.includes('482913'));
    assert.equal(captured.entries.at(-1)!.data.providerStatus, 401);
  });

  it('honours Retry-After on a rate-limited Resend response', async () => {
    let calls = 0;
    const fetchImpl: FetchLike = async () => {
      calls += 1;
      if (calls === 1) return jsonResponse(429, { message: 'slow down' }, { 'retry-after': '0' });
      return jsonResponse(200, { id: 're_msg_after_429' });
    };
    const mailer = createMailer({
      resendApiKey: 're_test_key',
      from: 'Forma <no-reply@forma.example>',
      fetchImpl,
      retryDelayMs: 0,
    });
    const result = await mailer.send(MAIL);
    assert.equal(result.attempts, 2);
    assert.equal(result.providerMessageId, 're_msg_after_429');
  });

  it('delivers through SMTP with text and HTML and reports acceptance', async () => {
    const smtp = await startFakeSmtp();
    const captured = captureLogger();
    try {
      const mailer = createMailer({
        smtpUrl: `smtp://127.0.0.1:${smtp.port}`,
        from: 'Forma <no-reply@forma.example>',
        logger: captured.logger,
        retryDelayMs: 0,
        timeoutMs: 2000,
      });
      const result = await mailer.send(MAIL);
      assert.equal(result.status, 'accepted');
      assert.equal(result.provider, 'smtp');
      assert.equal(result.attempts, 1);
      assert.match(result.providerMessageId ?? '', /@forma\.example>$/);
      assert.equal(smtp.messages.length, 1);
      assert.ok(smtp.messages[0]!.includes('real-athlete@example.com'));
      assert.ok(smtp.messages[0]!.includes('Your Forma verification code'), 'text part present');
      const serialized = JSON.stringify(captured.entries);
      assert.match(serialized, /email_accepted/);
      assert.ok(!serialized.includes('real-athlete@example.com'));
      assert.ok(!serialized.includes('482913'));
    } finally {
      await smtp.close();
    }
  });

  it('does not retry SMTP authentication failures', async () => {
    const smtp = await startFakeSmtp({ rejectAuth: true });
    const captured = captureLogger();
    try {
      const mailer = createMailer({
        smtpUrl: `smtp://mailer:wrong-password@127.0.0.1:${smtp.port}`,
        from: 'Forma <no-reply@forma.example>',
        logger: captured.logger,
        retryDelayMs: 0,
        timeoutMs: 2000,
      });
      await assertEmailFailed(mailer.send(MAIL));
      assert.equal(smtp.connectionCount(), 1, 'invalid credentials must not be retried');
      const failed = captured.entries.filter((entry) => entry.data.event === 'email_delivery_failed');
      assert.equal(failed.length, 1);
      assert.equal(failed[0]!.data.attempts, 1);
      assert.equal(failed[0]!.data.reason, 'EAUTH');
    } finally {
      await smtp.close();
    }
  });

  it('fails with 503 and bounded retries when the SMTP server is unreachable', async () => {
    const port = await unusedPort();
    const captured = captureLogger();
    const mailer = createMailer({
      smtpUrl: `smtp://127.0.0.1:${port}`,
      from: 'Forma <no-reply@forma.example>',
      logger: captured.logger,
      retryDelayMs: 0,
      timeoutMs: 500,
    });
    await assertEmailFailed(mailer.send(MAIL));
    const failed = captured.entries.filter((entry) => entry.data.event === 'email_delivery_failed');
    assert.equal(failed.length, 1);
    assert.equal(failed[0]!.data.attempts, 3);
    const retries = captured.entries.filter((entry) => entry.data.event === 'email_delivery_retry');
    assert.equal(retries.length, 2);
  });
});
