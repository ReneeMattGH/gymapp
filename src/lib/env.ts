// Expo inlines EXPO_PUBLIC_* at bundle time, so these must stay as direct
// `process.env.X` reads. Editing .env requires a restart of Metro.
const rawUrl = (process.env.EXPO_PUBLIC_SUPABASE_URL ?? '').trim();
const rawKey = (process.env.EXPO_PUBLIC_SUPABASE_ANON_KEY ?? '').trim();

export type ConfigProblem =
  | 'missing-url'
  | 'missing-key'
  | 'placeholder'
  | 'invalid-url'
  | 'invalid-key';

// Values copied from the Setup screen snippet, a dashboard template, or a
// docs example are never real credentials.
const PLACEHOLDER_PATTERN = /(xxxx|your-project|your-project-ref|example\.com|<project|changeme)/i;
const LEGACY_ANON_KEY = /^eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/;
const PUBLISHABLE_KEY = /^sb_publishable_[A-Za-z0-9_-]+$/;

function normalizeUrl(value: string): string | null {
  if (!value) return null;
  let parsed: URL;
  try {
    parsed = new URL(value);
  } catch {
    return null;
  }
  if (parsed.protocol !== 'https:') return null;
  if (!parsed.hostname.includes('.')) return null;
  return parsed.origin;
}

function detectProblem(): ConfigProblem | null {
  if (!rawUrl) return 'missing-url';
  if (!rawKey) return 'missing-key';
  if (PLACEHOLDER_PATTERN.test(rawUrl) || PLACEHOLDER_PATTERN.test(rawKey)) return 'placeholder';
  if (!normalizeUrl(rawUrl)) return 'invalid-url';
  if (!LEGACY_ANON_KEY.test(rawKey) && !PUBLISHABLE_KEY.test(rawKey)) return 'invalid-key';
  return null;
}

const problem = detectProblem();

export const supabaseConfig = {
  url: normalizeUrl(rawUrl) ?? rawUrl.replace(/\/+$/, ''),
  anonKey: rawKey,
  problem,
  isConfigured: problem === null,
};
