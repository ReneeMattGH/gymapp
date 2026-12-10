// Minimal SMTP sink for local end-to-end OTP verification. Writes each message
// to /tmp/forma-smtp/*.eml and exposes the latest code over HTTP for UI tests.
// Not part of the application.
import { createServer as createHttpServer } from 'node:http';
import { createServer } from 'node:net';
import { mkdirSync, writeFileSync } from 'node:fs';

const outDir = '/tmp/forma-smtp';
mkdirSync(outDir, { recursive: true });
const messages = [];

createServer((socket) => {
  let buffer = '';
  let inData = false;
  let message = '';
  let recipients = [];
  socket.setEncoding('utf8');
  socket.write('220 localhost ESMTP forma-sink\r\n');

  socket.on('data', (chunk) => {
    buffer += chunk;
    while (true) {
      if (inData) {
        const end = buffer.indexOf('\r\n.\r\n');
        if (end === -1) return;
        message += buffer.slice(0, end);
        buffer = buffer.slice(end + 5);
        const file = `${outDir}/${Date.now()}-${Math.random().toString(16).slice(2)}.eml`;
        writeFileSync(file, message);
        const match = /verification code is (\d{6})/.exec(message);
        if (match) {
          messages.push({ to: recipients.join(','), code: match[1], file });
          console.log(`captured code for ${recipients.join(',')} in ${file}`);
        } else {
          console.log(`wrote ${file} (no OTP)`);
        }
        message = '';
        recipients = [];
        inData = false;
        socket.write('250 2.0.0 queued\r\n');
        continue;
      }
      const lineEnd = buffer.indexOf('\r\n');
      if (lineEnd === -1) return;
      const line = buffer.slice(0, lineEnd);
      buffer = buffer.slice(lineEnd + 2);
      const command = line.split(' ')[0]?.toUpperCase();
      if (command === 'EHLO') socket.write('250-localhost\r\n250-8BITMIME\r\n250 SIZE 10485760\r\n');
      else if (command === 'HELO') socket.write('250 localhost\r\n');
      else if (command === 'MAIL') socket.write('250 2.0.0 ok\r\n');
      else if (command === 'RCPT') {
        const match = /<([^>]+)>/.exec(line);
        if (match) recipients.push(match[1]);
        socket.write('250 2.0.0 ok\r\n');
      } else if (command === 'DATA') { inData = true; socket.write('354 end with <CRLF>.<CRLF>\r\n'); }
      else if (command === 'QUIT') { socket.write('221 bye\r\n'); socket.end(); }
      else socket.write('250 2.0.0 ok\r\n');
    }
  });
}).listen(2525, '127.0.0.1', () => console.log('smtp sink on 127.0.0.1:2525'));

createHttpServer((request, response) => {
  const url = new URL(request.url, 'http://127.0.0.1:2526');
  if (url.pathname !== '/code') {
    response.writeHead(404).end();
    return;
  }
  const to = (url.searchParams.get('to') ?? '').toLowerCase();
  const found = [...messages].reverse().find((item) => item.to.toLowerCase() === to);
  response.writeHead(found ? 200 : 404, { 'content-type': 'application/json' });
  response.end(JSON.stringify(found ? { code: found.code } : { error: 'no code' }));
}).listen(2526, '127.0.0.1', () => console.log('otp inbox on http://127.0.0.1:2526/code?to='));
