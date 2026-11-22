import { supabaseConfig, type ConfigProblem } from './env';

export type CheckState =
  | 'missing-env'
  | 'placeholder'
  | 'invalid-url'
  | 'invalid-key'
  | 'network'
  | 'unreachable'
  | 'auth-unavailable'
  | 'schema-incomplete'
  | 'ok';

export type CheckResult = {
  state: CheckState;
  title: string;
  detail: string;
};

const TIMEOUT_MS = 7000;

// One table per migrated area, so a partial schema is reported precisely.
const REQUIRED_TABLES = [
  'profiles',
  'user_preferences',
  'exercise_library',
  'workout_plans',
  'workout_sessions',
  'coach_conversations',
] as const;

const RESTART_HINT = 'Then restart Metro so the new values are bundled: npx expo start -c';

function describeProblem(problem: ConfigProblem): CheckResult {
  switch (problem) {
    case 'missing-url':
      return {
        state: 'missing-env',
        title: 'Supabase URL is missing',
        detail: `Add EXPO_PUBLIC_SUPABASE_URL to .env at the project root. ${RESTART_HINT}`,
      };
    case 'missing-key':
      return {
        state: 'missing-env',
        title: 'Supabase anon key is missing',
        detail: `Add EXPO_PUBLIC_SUPABASE_ANON_KEY to .env at the project root. ${RESTART_HINT}`,
      };
    case 'placeholder':
      return {
        state: 'placeholder',
        title: 'Placeholder values detected',
        detail: `The URL or key still contains template text. Use the real values from Project Settings → API. ${RESTART_HINT}`,
      };
    case 'invalid-url':
      return {
        state: 'invalid-url',
        title: 'Supabase URL is not valid',
        detail: 'The URL must be an HTTPS address such as https://<project-ref>.supabase.co',
      };
    case 'invalid-key':
      return {
        state: 'invalid-key',
        title: 'Supabase anon key is not valid',
        detail: 'Expected a legacy anon JWT (eyJ…) or a publishable key (sb_publishable_…).',
      };
  }
}

type Probe = { status: number; body: string } | { failed: true };

async function probe(path: string): Promise<Probe> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);
  try {
    const response = await fetch(`${supabaseConfig.url}${path}`, {
      headers: {
        apikey: supabaseConfig.anonKey,
        Authorization: `Bearer ${supabaseConfig.anonKey}`,
      },
      signal: controller.signal,
    });
    return { status: response.status, body: await response.text() };
  } catch {
    return { failed: true };
  } finally {
    clearTimeout(timer);
  }
}

function isMissingTable(body: string): boolean {
  return body.includes('42P01') || body.includes('PGRST205') || body.includes('Could not find the table');
}

export async function checkSupabaseConnection(): Promise<CheckResult> {
  if (supabaseConfig.problem) return describeProblem(supabaseConfig.problem);

  const host = new URL(supabaseConfig.url).host;

  const health = await probe('/auth/v1/health');
  if ('failed' in health) {
    return {
      state: 'network',
      title: 'Cannot reach Supabase',
      detail: `No response from ${host}. Check your internet connection, then try again.`,
    };
  }
  if (health.status === 401 || health.status === 403) {
    return {
      state: 'invalid-key',
      title: 'Supabase rejected the anon key',
      detail: 'The key does not belong to this project or has been rotated. Copy the current key from Project Settings → API.',
    };
  }
  if (health.status >= 500) {
    return {
      state: 'unreachable',
      title: 'Supabase is unavailable',
      detail: `${host} responded with HTTP ${health.status}. Check the project status in the Supabase dashboard.`,
    };
  }
  if (health.status !== 200) {
    return {
      state: 'auth-unavailable',
      title: 'Authentication service is not reachable',
      detail: `Expected the auth health endpoint on ${host} to return 200, got ${health.status}.`,
    };
  }

  const missing: string[] = [];
  for (const table of REQUIRED_TABLES) {
    const result = await probe(`/rest/v1/${table}?select=*&limit=1`);
    if ('failed' in result) {
      return {
        state: 'network',
        title: 'Cannot reach the database',
        detail: `Authentication responded, but the database request to ${host} failed. Try again.`,
      };
    }
    if (result.status === 401 || result.status === 403) {
      return {
        state: 'invalid-key',
        title: 'Database rejected the anon key',
        detail: 'Authentication accepts the key but PostgREST does not. Confirm the key belongs to this project.',
      };
    }
    if (result.status === 404 || isMissingTable(result.body)) {
      missing.push(table);
      continue;
    }
    if (result.status >= 500) {
      return {
        state: 'unreachable',
        title: 'Database is unavailable',
        detail: `${host} returned HTTP ${result.status} while reading ${table}.`,
      };
    }
  }

  if (missing.length > 0) {
    return {
      state: 'schema-incomplete',
      title: 'Database schema is incomplete',
      detail: `Missing table${missing.length > 1 ? 's' : ''}: ${missing.join(', ')}. Apply migrations 0001 → 0002 → 0003 → 0009.`,
    };
  }

  return {
    state: 'ok',
    title: 'Connected',
    detail: `${host} is reachable, authentication is healthy, and the required schema is present.`,
  };
}
