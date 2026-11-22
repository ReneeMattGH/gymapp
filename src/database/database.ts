import * as SQLite from 'expo-sqlite';

import exercisesJson from '@/data/exercises.json';
import type { Exercise } from '@/data/types';
import { newId } from '@/lib/id';
import { MIGRATIONS } from './schema';

const DB_NAME = 'forma.db';
export const ACTIVE_PROFILE_KEY = 'active_profile_id';

let connection: Promise<SQLite.SQLiteDatabase> | null = null;

export function nowIso(): string {
  return new Date().toISOString();
}

export function getDatabase(): Promise<SQLite.SQLiteDatabase> {
  if (!connection) {
    connection = openDatabase().catch((error) => {
      connection = null;
      throw error;
    });
  }
  return connection;
}

async function openDatabase(): Promise<SQLite.SQLiteDatabase> {
  const db = await SQLite.openDatabaseAsync(DB_NAME);

  // Foreign keys are per-connection in SQLite and default to off.
  await db.execAsync('PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON;');

  await migrate(db);
  await seedExerciseLibrary(db);
  await ensureLocalProfile(db);

  return db;
}

async function migrate(db: SQLite.SQLiteDatabase): Promise<void> {
  const row = await db.getFirstAsync<{ user_version: number }>('PRAGMA user_version');
  const current = row?.user_version ?? 0;

  for (const migration of MIGRATIONS) {
    if (migration.version <= current) continue;
    await db.withTransactionAsync(async () => {
      await db.execAsync(migration.sql);
      await db.execAsync(`PRAGMA user_version = ${migration.version}`);
    });
  }
}

async function seedExerciseLibrary(db: SQLite.SQLiteDatabase): Promise<void> {
  const row = await db.getFirstAsync<{ count: number }>('SELECT COUNT(*) AS count FROM exercise_library');
  if ((row?.count ?? 0) > 0) return;

  const exercises = exercisesJson as Exercise[];
  await db.withTransactionAsync(async () => {
    for (const exercise of exercises) {
      await db.runAsync(
        `INSERT OR IGNORE INTO exercise_library
           (id, name, category, primary_muscles, secondary_muscles, equipment, difficulty,
            instructions, cues, mistakes, alternatives, is_unilateral)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
        [
          exercise.id,
          exercise.name,
          exercise.category,
          JSON.stringify(exercise.primaryMuscles ?? []),
          JSON.stringify(exercise.secondaryMuscles ?? []),
          JSON.stringify(exercise.equipment ?? []),
          exercise.difficulty,
          JSON.stringify(exercise.instructions ?? []),
          JSON.stringify(exercise.cues ?? []),
          JSON.stringify(exercise.mistakes ?? []),
          JSON.stringify(exercise.alternatives ?? []),
          exercise.isUnilateral ? 1 : 0,
        ],
      );
    }
  });
}

export async function getActiveProfileId(db: SQLite.SQLiteDatabase): Promise<string | null> {
  const row = await db.getFirstAsync<{ value: string }>(
    'SELECT value FROM app_settings WHERE key = ?',
    [ACTIVE_PROFILE_KEY],
  );
  if (!row?.value) return null;

  const exists = await db.getFirstAsync<{ id: string }>('SELECT id FROM profiles WHERE id = ?', [row.value]);
  return exists ? row.value : null;
}

export async function setActiveProfileId(db: SQLite.SQLiteDatabase, id: string): Promise<void> {
  await db.runAsync(
    `INSERT INTO app_settings (key, value) VALUES (?, ?)
     ON CONFLICT (key) DO UPDATE SET value = excluded.value`,
    [ACTIVE_PROFILE_KEY, id],
  );
}

// A local install always has exactly one active profile; there is no remote
// account to sign in to. A future Supabase repository replaces this bootstrap.
export async function ensureLocalProfile(db: SQLite.SQLiteDatabase): Promise<string> {
  const existing = await getActiveProfileId(db);
  if (existing) return existing;

  const id = newId('local');
  const timestamp = nowIso();

  await db.withTransactionAsync(async () => {
    await db.runAsync(
      `INSERT INTO profiles (id, name, created_at, updated_at) VALUES (?, ?, ?, ?)`,
      [id, 'Athlete', timestamp, timestamp],
    );
    await db.runAsync(
      `INSERT INTO user_preferences (user_id, created_at, updated_at) VALUES (?, ?, ?)`,
      [id, timestamp, timestamp],
    );
    await db.runAsync(
      `INSERT INTO reminder_settings (user_id, created_at, updated_at) VALUES (?, ?, ?)`,
      [id, timestamp, timestamp],
    );
    await setActiveProfileId(db, id);
  });

  return id;
}
