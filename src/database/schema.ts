// Versioned SQLite schema. Each entry runs once, tracked by PRAGMA user_version.
// Column names mirror supabase/migrations so a future Supabase repository can
// reuse the same mapping code.

export type Migration = {
  version: number;
  sql: string;
};

export const MIGRATIONS: Migration[] = [
  {
    version: 1,
    sql: `
      CREATE TABLE IF NOT EXISTS profiles (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL DEFAULT 'Athlete',
        age INTEGER,
        experience TEXT NOT NULL DEFAULT 'beginner'
          CHECK (experience IN ('beginner', 'intermediate', 'advanced')),
        environment TEXT NOT NULL DEFAULT 'both'
          CHECK (environment IN ('gym', 'home', 'both')),
        goals TEXT NOT NULL DEFAULT '[]',
        limitations TEXT,
        onboarding_completed INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS user_preferences (
        user_id TEXT PRIMARY KEY REFERENCES profiles (id) ON DELETE CASCADE,
        workout_days TEXT NOT NULL DEFAULT '[1,3,5]',
        session_minutes INTEGER NOT NULL DEFAULT 45,
        equipment TEXT NOT NULL DEFAULT '[]',
        avoid_exercises TEXT NOT NULL DEFAULT '[]',
        reminder_time TEXT NOT NULL DEFAULT '18:00',
        units TEXT NOT NULL DEFAULT 'kg' CHECK (units IN ('kg', 'lb')),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS exercise_library (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        category TEXT NOT NULL CHECK (category IN ('strength', 'conditioning', 'mobility')),
        primary_muscles TEXT NOT NULL DEFAULT '[]',
        secondary_muscles TEXT NOT NULL DEFAULT '[]',
        equipment TEXT NOT NULL DEFAULT '[]',
        difficulty TEXT NOT NULL DEFAULT 'beginner'
          CHECK (difficulty IN ('beginner', 'intermediate', 'advanced')),
        instructions TEXT NOT NULL DEFAULT '[]',
        cues TEXT NOT NULL DEFAULT '[]',
        mistakes TEXT NOT NULL DEFAULT '[]',
        alternatives TEXT NOT NULL DEFAULT '[]',
        is_unilateral INTEGER NOT NULL DEFAULT 0
      );

      CREATE TABLE IF NOT EXISTS workout_plans (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL REFERENCES profiles (id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        goal TEXT NOT NULL DEFAULT 'general',
        experience TEXT NOT NULL DEFAULT 'beginner',
        days_per_week INTEGER NOT NULL DEFAULT 3,
        session_minutes INTEGER NOT NULL DEFAULT 45,
        equipment TEXT NOT NULL DEFAULT '[]',
        generated_by TEXT NOT NULL DEFAULT 'on-device' CHECK (generated_by IN ('ai', 'on-device')),
        status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'archived')),
        created_at TEXT NOT NULL
      );
      CREATE INDEX IF NOT EXISTS workout_plans_user_created_idx
        ON workout_plans (user_id, created_at DESC);
      CREATE UNIQUE INDEX IF NOT EXISTS workout_plans_one_active_idx
        ON workout_plans (user_id) WHERE status = 'active';

      CREATE TABLE IF NOT EXISTS workout_days (
        id TEXT PRIMARY KEY,
        plan_id TEXT NOT NULL REFERENCES workout_plans (id) ON DELETE CASCADE,
        user_id TEXT NOT NULL REFERENCES profiles (id) ON DELETE CASCADE,
        day_index INTEGER NOT NULL,
        weekday INTEGER,
        title TEXT NOT NULL,
        focus TEXT NOT NULL DEFAULT '[]',
        estimated_minutes INTEGER NOT NULL DEFAULT 0,
        warmup TEXT NOT NULL DEFAULT '[]',
        cooldown TEXT NOT NULL DEFAULT '[]',
        is_rest_day INTEGER NOT NULL DEFAULT 0,
        rest_note TEXT,
        UNIQUE (plan_id, day_index)
      );
      CREATE INDEX IF NOT EXISTS workout_days_user_idx ON workout_days (user_id);

      CREATE TABLE IF NOT EXISTS workout_exercises (
        id TEXT PRIMARY KEY,
        day_id TEXT NOT NULL REFERENCES workout_days (id) ON DELETE CASCADE,
        plan_id TEXT NOT NULL REFERENCES workout_plans (id) ON DELETE CASCADE,
        user_id TEXT NOT NULL REFERENCES profiles (id) ON DELETE CASCADE,
        exercise_id TEXT NOT NULL REFERENCES exercise_library (id) ON DELETE RESTRICT,
        position INTEGER NOT NULL DEFAULT 0,
        sets INTEGER NOT NULL DEFAULT 3,
        reps_min INTEGER NOT NULL DEFAULT 8,
        reps_max INTEGER NOT NULL DEFAULT 12,
        rest_seconds INTEGER NOT NULL DEFAULT 90,
        notes TEXT,
        UNIQUE (day_id, position)
      );
      CREATE INDEX IF NOT EXISTS workout_exercises_user_idx ON workout_exercises (user_id);
      CREATE INDEX IF NOT EXISTS workout_exercises_day_idx ON workout_exercises (day_id);

      CREATE TABLE IF NOT EXISTS workout_sessions (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL REFERENCES profiles (id) ON DELETE CASCADE,
        plan_day_id TEXT REFERENCES workout_days (id) ON DELETE SET NULL,
        title TEXT NOT NULL,
        focus TEXT NOT NULL DEFAULT '[]',
        started_at TEXT NOT NULL,
        ended_at TEXT,
        duration_seconds INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'active'
          CHECK (status IN ('active', 'paused', 'completed', 'abandoned')),
        notes TEXT,
        created_at TEXT NOT NULL
      );
      CREATE INDEX IF NOT EXISTS workout_sessions_user_started_idx
        ON workout_sessions (user_id, started_at DESC);

      CREATE TABLE IF NOT EXISTS completed_sets (
        id TEXT PRIMARY KEY,
        session_id TEXT NOT NULL REFERENCES workout_sessions (id) ON DELETE CASCADE,
        user_id TEXT NOT NULL REFERENCES profiles (id) ON DELETE CASCADE,
        workout_exercise_id TEXT REFERENCES workout_exercises (id) ON DELETE SET NULL,
        exercise_id TEXT NOT NULL REFERENCES exercise_library (id) ON DELETE RESTRICT,
        set_number INTEGER NOT NULL DEFAULT 1,
        reps INTEGER NOT NULL DEFAULT 0,
        weight_kg REAL,
        completed_at TEXT NOT NULL
      );
      CREATE INDEX IF NOT EXISTS completed_sets_session_idx ON completed_sets (session_id);
      CREATE INDEX IF NOT EXISTS completed_sets_user_exercise_idx
        ON completed_sets (user_id, exercise_id, completed_at DESC);

      CREATE TABLE IF NOT EXISTS progress_records (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL REFERENCES profiles (id) ON DELETE CASCADE,
        recorded_at TEXT NOT NULL,
        bodyweight_kg REAL,
        notes TEXT,
        created_at TEXT NOT NULL
      );
      CREATE INDEX IF NOT EXISTS progress_records_user_recorded_idx
        ON progress_records (user_id, recorded_at DESC);

      CREATE TABLE IF NOT EXISTS reminder_settings (
        user_id TEXT PRIMARY KEY REFERENCES profiles (id) ON DELETE CASCADE,
        enabled INTEGER NOT NULL DEFAULT 0,
        workout_time TEXT NOT NULL DEFAULT '18:00',
        days TEXT NOT NULL DEFAULT '[]',
        rest_day_reminders INTEGER NOT NULL DEFAULT 1,
        hydration_reminders INTEGER NOT NULL DEFAULT 0,
        weekly_progress_reminder INTEGER NOT NULL DEFAULT 1,
        scheduled_ids TEXT NOT NULL DEFAULT '[]',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS coach_conversations (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL REFERENCES profiles (id) ON DELETE CASCADE,
        title TEXT NOT NULL DEFAULT 'Coach chat',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );
      CREATE INDEX IF NOT EXISTS coach_conversations_user_updated_idx
        ON coach_conversations (user_id, updated_at DESC);

      CREATE TABLE IF NOT EXISTS coach_messages (
        id TEXT PRIMARY KEY,
        conversation_id TEXT NOT NULL REFERENCES coach_conversations (id) ON DELETE CASCADE,
        user_id TEXT NOT NULL REFERENCES profiles (id) ON DELETE CASCADE,
        role TEXT NOT NULL CHECK (role IN ('user', 'assistant')),
        content TEXT NOT NULL,
        created_at TEXT NOT NULL
      );
      CREATE INDEX IF NOT EXISTS coach_messages_conversation_idx
        ON coach_messages (conversation_id, created_at);

      CREATE TABLE IF NOT EXISTS app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
    `,
  },
];
