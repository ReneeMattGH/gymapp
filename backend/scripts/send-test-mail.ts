import { loadConfig } from '../src/config.js';
import { createMailer } from '../src/auth/mailer.js';

const to = process.argv[2]?.trim();
if (!to) {
  console.error('Usage: npm run mail:test -- you@gmail.com');
  process.exit(1);
}

const config = loadConfig();
const mailer = createMailer({
  smtpUrl: config.smtpUrl,
  resendApiKey: config.resendApiKey,
  from: config.mailFrom,
});

if (!mailer.configured) {
  console.error('No email provider configured. Set SMTP_URL or RESEND_API_KEY in backend/.env.');
  process.exit(1);
}

console.log(`provider: ${mailer.provider}`);
console.log(`from: ${config.mailFrom}`);
console.log(`to: ${to}`);

try {
  await mailer.send({
    to,
    subject: 'Forma mail delivery test',
    text: 'This is a delivery test from the Forma backend. If you can read this, real email delivery works.',
  });
  console.log('accepted by the provider. Check the inbox and the spam folder.');
} catch (error) {
  const cause = error instanceof Error && error.cause instanceof Error ? error.cause.message : '';
  console.error('delivery failed:', error instanceof Error ? error.message : error);
  if (cause) console.error('provider said:', cause);
  process.exit(2);
}
