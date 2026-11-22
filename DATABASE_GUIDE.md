# Database & Backend Setup Guide for Forma

Forma currently ships in **local mode**: everything is stored in a SQLite
database on the device (`forma.db` via `expo-sqlite`). No backend credentials,
network access or Supabase project is required to start the app.

Supabase is still the intended production backend. `SupabaseRepository` and the
migration files in `supabase/migrations/` are kept in the tree so the switch back
is a one-line change in `src/data/index.ts`.

---

## Architecture (local mode)

```
Forma screens → AppProvider → GymRepository interface → LocalRepository → SQLite
```

- `src/data/repository.ts` defines `GymRepository`. Screens never see SQL.
- `src/database/schema.ts` holds versioned migrations tracked by `PRAGMA user_version`.
- `src/database/database.ts` owns the single connection: WAL, `PRAGMA foreign_keys = ON`,
  migrations, exercise seeding, and local-profile bootstrap.
- `src/data/LocalRepository.ts` implements every entity area over that connection.
- There is no sign-in. A single local profile exists per install; `signIn`/`signOut`
  throw explicit "local profile" errors instead of pretending to authenticate.

## Local ↔ remote mapping

Column names deliberately mirror `supabase/migrations` so `SupabaseRepository`
can reuse the same row mappers.

| Local SQLite | Supabase | Notes |
| --- | --- | --- |
| `profiles` | `profiles` | local `id` is `local_<uuid>`; remote uses `auth.uid()` |
| `user_preferences` | `user_preferences` | arrays stored as JSON TEXT locally |
| `exercise_library` | `exercise_library` | same 60-row seed, `INSERT OR IGNORE` |
| `workout_plans` | `workout_plans` | one active plan per user (partial unique index) |
| `workout_days`, `workout_exercises` | same | cascade from plan/day |
| `workout_sessions`, `completed_sets` | same | sets cascade from session |
| `progress_records` | `progress_records` | user-entered measurements only |
| `reminder_settings` | `reminder_settings` | asyncstorage/native scheduling stays on device |
| `coach_conversations`, `coach_messages` | same | restored by migration `0009` |
| `app_settings` | — | local only: `active_profile_id` |

Identifiers are UUIDs (`local_`-prefixed locally), so rows can be copied to a
remote project once a user is mapped to an `auth.users` account.

## Switching back to Supabase

1. Configure `EXPO_PUBLIC_SUPABASE_URL` / `EXPO_PUBLIC_SUPABASE_ANON_KEY`.
2. Apply migrations `0001`, `0002`, `0003`, `0009` (the others target removed features).
3. In `src/data/index.ts` return `new SupabaseRepository()` and restore the real
   `setupRequired` flag from `src/lib/env.ts`.

The rest of this guide describes that Supabase setup.

---

## Supabase setup

The previous Supabase-only behaviour: `SupabaseRepository`
(`src/data/SupabaseRepository.ts`) was the only implementation.

```
Forma screens → AppProvider → SupabaseRepository → Supabase (Postgres + Auth + RLS)
                                                    └─ Edge Function: delete-account
```

- **Auth**: Supabase email/password, sessions persisted in AsyncStorage
  (PKCE, auto-refresh). Sign-up returns `needsEmailConfirmation` when the project
  requires email confirmation.
- **RLS**: every table scopes rows to `auth.uid()`. Only the anon key ships in the
  app.
- **Account deletion**: runs through the `delete-account` Edge Function, which
  uses the service-role key server-side.

---

## Setup

### 1. Create a project

Create a project at https://supabase.com/dashboard. From **Project Settings →
API** copy:

- **Project URL** → `EXPO_PUBLIC_SUPABASE_URL`
- **anon / publishable key** → `EXPO_PUBLIC_SUPABASE_ANON_KEY`

### 2. Apply migrations

Apply `supabase/migrations/*.sql` in filename order (0001 → 0009). Either paste
them into the SQL editor, or use the CLI:

```bash
npx supabase login
npx supabase link --project-ref <your-project-ref>
npx supabase db push
```

What each file sets up:

| File | Purpose |
| --- | --- |
| `0001_forma_schema.sql` | Profiles, preferences, exercise library, plans, sessions, sets, reminders, progress, signup trigger |
| `0002_forma_rls.sql` | Row Level Security and grants |
| `0003_seed_exercises.sql` | 60-exercise catalog (ids match `src/data/exercises.json`) |
| `0004` / `0005` | Historical AI tables — archived and dropped by `0008` |
| `0006_form_analysis.sql` | Form-analysis sessions (native client) |
| `0007_community.sql` | Community tables, RPCs, storage, Realtime (native client) |
| `0008_remove_ai_coach.sql` | Archives legacy coach rows, drops AI tables |
| `0009_restore_coach_history.sql` | Restores `coach_conversations` / `coach_messages` for the Expo coach screen, with RLS |

### 3. Deploy the Edge Function

```bash
npx supabase functions deploy delete-account
```

The runtime injects `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and
`SUPABASE_SERVICE_ROLE_KEY`. No other secrets are required — there is no AI
provider in this build.

### 4. Configure `.env`

```env
EXPO_PUBLIC_SUPABASE_URL=https://<project-ref>.supabase.co
EXPO_PUBLIC_SUPABASE_ANON_KEY=<anon key>
```

Restart the dev server after editing: `npx expo start -c`.

---

## Email confirmation and password reset

- If **Confirm email** is enabled in Auth settings (default), `signUp` returns
  `needsEmailConfirmation` and the app asks the athlete to confirm before
  signing in.
- Password reset emails are sent by Supabase Auth and deep-link back to
  `/update-password`.

---

## Useful commands

```bash
npm run typecheck     # tsc --noEmit
npm run lint          # expo lint
npm run web           # Expo web (http://localhost:8081)
```

---

## Troubleshooting

| Symptom | Cause |
| --- | --- |
| Setup screen instead of sign-in | `.env` missing the URL or anon key (restart with `npx expo start -c`) |
| `Invalid login credentials` | Wrong password, or email not confirmed |
| `new row violates row-level security policy` | Migrations 0002/0009 not applied |
| Empty exercise list | `0003_seed_exercises.sql` not applied |
| `Failed to send a request to the Edge Function` | `delete-account` not deployed |
