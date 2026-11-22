import type * as SQLite from 'expo-sqlite';

import {
  ACTIVE_PROFILE_KEY,
  ensureLocalProfile,
  getActiveProfileId,
  getDatabase,
  nowIso,
} from '@/database/database';
import type { AuthResult, GymRepository, RepositoryKind } from './repository';
import type {
  AppUser,
  CoachConversation,
  CoachMessage,
  CompletedSet,
  Exercise,
  MuscleGroup,
  Preferences,
  Profile,
  ProgressRecord,
  ReminderSettings,
  WorkoutDay,
  WorkoutExercise,
  WorkoutPlan,
  WorkoutSession,
} from './types';

type SqlRow = Record<string, any>;

function parseJson<T>(value: unknown, fallback: T): T {
  if (typeof value !== 'string' || value.length === 0) return fallback;
  try {
    return JSON.parse(value) as T;
  } catch {
    return fallback;
  }
}

function mapExercise(row: SqlRow): Exercise {
  return {
    id: row.id,
    name: row.name,
    category: row.category,
    primaryMuscles: parseJson<MuscleGroup[]>(row.primary_muscles, []),
    secondaryMuscles: parseJson<MuscleGroup[]>(row.secondary_muscles, []),
    equipment: parseJson(row.equipment, []),
    difficulty: row.difficulty,
    instructions: parseJson<string[]>(row.instructions, []),
    cues: parseJson<string[]>(row.cues, []),
    mistakes: parseJson<string[]>(row.mistakes, []),
    alternatives: parseJson<string[]>(row.alternatives, []),
    isUnilateral: Boolean(row.is_unilateral),
  };
}

function mapExerciseRow(row: SqlRow): WorkoutExercise {
  return {
    id: row.id,
    dayId: row.day_id,
    exerciseId: row.exercise_id,
    position: row.position ?? 0,
    sets: row.sets ?? 3,
    repsMin: row.reps_min ?? 8,
    repsMax: row.reps_max ?? 12,
    restSeconds: row.rest_seconds ?? 90,
    notes: row.notes ?? null,
  };
}

function mapProfile(row: SqlRow): Profile {
  return {
    id: row.id,
    name: row.name ?? 'Athlete',
    age: row.age ?? null,
    experience: row.experience ?? 'beginner',
    environment: row.environment ?? 'both',
    goals: parseJson(row.goals, []),
    limitations: row.limitations ?? null,
    onboardingCompleted: Boolean(row.onboarding_completed),
    createdAt: row.created_at,
  };
}

function mapPlan(row: SqlRow, dayRows: SqlRow[], exerciseRows: SqlRow[]): WorkoutPlan {
  const days: WorkoutDay[] = dayRows
    .map((day) => ({
      id: day.id,
      planId: day.plan_id,
      dayIndex: day.day_index ?? 0,
      weekday: day.weekday ?? null,
      title: day.title,
      focus: parseJson<MuscleGroup[]>(day.focus, []),
      estimatedMinutes: day.estimated_minutes ?? 0,
      warmup: parseJson<string[]>(day.warmup, []),
      cooldown: parseJson<string[]>(day.cooldown, []),
      isRestDay: Boolean(day.is_rest_day),
      restNote: day.rest_note ?? null,
      exercises: exerciseRows
        .filter((exercise) => exercise.day_id === day.id)
        .sort((a, b) => (a.position ?? 0) - (b.position ?? 0))
        .map(mapExerciseRow),
    }))
    .sort((a, b) => a.dayIndex - b.dayIndex);

  return {
    id: row.id,
    userId: row.user_id,
    name: row.name,
    goal: row.goal,
    experience: row.experience,
    daysPerWeek: row.days_per_week ?? days.filter((day) => !day.isRestDay).length,
    sessionMinutes: row.session_minutes ?? 45,
    equipment: parseJson(row.equipment, []),
    source: row.generated_by === 'ai' ? 'ai' : 'on-device',
    createdAt: row.created_at,
    days,
  };
}

function mapSet(row: SqlRow): CompletedSet {
  return {
    id: row.id,
    sessionId: row.session_id,
    workoutExerciseId: row.workout_exercise_id ?? null,
    exerciseId: row.exercise_id,
    setNumber: row.set_number ?? 1,
    reps: row.reps ?? 0,
    weightKg: row.weight_kg === null || row.weight_kg === undefined ? null : Number(row.weight_kg),
    completedAt: row.completed_at,
  };
}

function mapSession(row: SqlRow): WorkoutSession {
  return {
    id: row.id,
    userId: row.user_id,
    planDayId: row.plan_day_id ?? null,
    title: row.title,
    focus: parseJson<MuscleGroup[]>(row.focus, []),
    startedAt: row.started_at,
    endedAt: row.ended_at ?? null,
    durationSeconds: row.duration_seconds ?? 0,
    status: row.status ?? 'completed',
    sets: [],
    notes: row.notes ?? null,
  };
}

export class LocalRepository implements GymRepository {
  kind: RepositoryKind = 'local';
  backendConfigured = true;

  private get db(): Promise<SQLite.SQLiteDatabase> {
    return getDatabase();
  }

  async getExercises(): Promise<Exercise[]> {
    const db = await this.db;
    const rows = await db.getAllAsync<SqlRow>('SELECT * FROM exercise_library ORDER BY name');
    return rows.map(mapExercise);
  }

  async getCurrentUser(): Promise<AppUser | null> {
    const db = await this.db;
    const id = await getActiveProfileId(db);
    return id ? { id, email: null } : null;
  }

  onAuthStateChange(): () => void {
    // A local profile cannot change out-of-band; nothing to subscribe to.
    return () => {};
  }

  async signIn(): Promise<void> {
    throw new Error('This build stores your profile on this device. There is no remote sign-in.');
  }

  async signUp(): Promise<AuthResult> {
    throw new Error('This build stores your profile on this device. There is no remote account to create.');
  }

  async signOut(): Promise<void> {
    throw new Error('Local profiles have no sign-out. Delete your local profile to start fresh.');
  }

  async resetPassword(): Promise<void> {
    throw new Error('Local profiles do not use passwords, so there is no password to reset.');
  }

  async updatePassword(): Promise<void> {
    throw new Error('Local profiles do not use passwords.');
  }

  async deleteAccount(): Promise<void> {
    const db = await this.db;
    const id = await getActiveProfileId(db);

    if (id) {
      await db.withTransactionAsync(async () => {
        // Cascades remove preferences, plans, days, exercises, sessions, sets,
        // progress, reminders and coach history.
        await db.runAsync('DELETE FROM profiles WHERE id = ?', [id]);
        await db.runAsync('DELETE FROM app_settings WHERE key = ?', [ACTIVE_PROFILE_KEY]);
      });
    }

    await ensureLocalProfile(db);
  }

  async getProfile(userId: string): Promise<Profile | null> {
    const db = await this.db;
    const row = await db.getFirstAsync<SqlRow>('SELECT * FROM profiles WHERE id = ?', [userId]);
    return row ? mapProfile(row) : null;
  }

  async saveProfile(profile: Profile): Promise<void> {
    const db = await this.db;
    await db.runAsync(
      `INSERT INTO profiles
         (id, name, age, experience, environment, goals, limitations, onboarding_completed, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT (id) DO UPDATE SET
         name = excluded.name,
         age = excluded.age,
         experience = excluded.experience,
         environment = excluded.environment,
         goals = excluded.goals,
         limitations = excluded.limitations,
         onboarding_completed = excluded.onboarding_completed,
         updated_at = excluded.updated_at`,
      [
        profile.id,
        profile.name,
        profile.age,
        profile.experience,
        profile.environment,
        JSON.stringify(profile.goals),
        profile.limitations,
        profile.onboardingCompleted ? 1 : 0,
        profile.createdAt,
        nowIso(),
      ],
    );
  }

  async getPreferences(userId: string): Promise<Preferences | null> {
    const db = await this.db;
    const row = await db.getFirstAsync<SqlRow>('SELECT * FROM user_preferences WHERE user_id = ?', [userId]);
    if (!row) return null;
    return {
      userId: row.user_id,
      workoutDays: parseJson(row.workout_days, []),
      sessionMinutes: row.session_minutes ?? 45,
      equipment: parseJson(row.equipment, []),
      avoidExercises: parseJson(row.avoid_exercises, []),
      reminderTime: row.reminder_time ?? '18:00',
      units: row.units === 'lb' ? 'lb' : 'kg',
    };
  }

  async savePreferences(preferences: Preferences): Promise<void> {
    const db = await this.db;
    await db.runAsync(
      `INSERT INTO user_preferences
         (user_id, workout_days, session_minutes, equipment, avoid_exercises, reminder_time, units, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT (user_id) DO UPDATE SET
         workout_days = excluded.workout_days,
         session_minutes = excluded.session_minutes,
         equipment = excluded.equipment,
         avoid_exercises = excluded.avoid_exercises,
         reminder_time = excluded.reminder_time,
         units = excluded.units,
         updated_at = excluded.updated_at`,
      [
        preferences.userId,
        JSON.stringify(preferences.workoutDays),
        preferences.sessionMinutes,
        JSON.stringify(preferences.equipment),
        JSON.stringify(preferences.avoidExercises),
        preferences.reminderTime,
        preferences.units,
        nowIso(),
        nowIso(),
      ],
    );
  }

  async getActivePlan(userId: string): Promise<WorkoutPlan | null> {
    const db = await this.db;
    const plan = await db.getFirstAsync<SqlRow>(
      `SELECT * FROM workout_plans WHERE user_id = ? AND status = 'active'
       ORDER BY created_at DESC LIMIT 1`,
      [userId],
    );
    if (!plan) return null;

    const [days, exercises] = await Promise.all([
      db.getAllAsync<SqlRow>('SELECT * FROM workout_days WHERE plan_id = ? ORDER BY day_index', [plan.id]),
      db.getAllAsync<SqlRow>('SELECT * FROM workout_exercises WHERE plan_id = ? ORDER BY position', [plan.id]),
    ]);

    return mapPlan(plan, days, exercises);
  }

  async savePlan(plan: WorkoutPlan): Promise<void> {
    const db = await this.db;

    await db.withTransactionAsync(async () => {
      await db.runAsync(
        `INSERT INTO workout_plans
           (id, user_id, name, goal, experience, days_per_week, session_minutes, equipment, generated_by, status, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'archived', ?)`,
        [
          plan.id,
          plan.userId,
          plan.name,
          plan.goal,
          plan.experience,
          plan.daysPerWeek,
          plan.sessionMinutes,
          JSON.stringify(plan.equipment),
          plan.source === 'ai' ? 'ai' : 'on-device',
          plan.createdAt,
        ],
      );

      for (const day of plan.days) {
        await db.runAsync(
          `INSERT INTO workout_days
             (id, plan_id, user_id, day_index, weekday, title, focus, estimated_minutes,
              warmup, cooldown, is_rest_day, rest_note)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          [
            day.id,
            plan.id,
            plan.userId,
            day.dayIndex,
            day.weekday,
            day.title,
            JSON.stringify(day.focus),
            day.estimatedMinutes,
            JSON.stringify(day.warmup),
            JSON.stringify(day.cooldown),
            day.isRestDay ? 1 : 0,
            day.restNote,
          ],
        );

        for (const exercise of day.exercises) {
          await db.runAsync(
            `INSERT INTO workout_exercises
               (id, day_id, plan_id, user_id, exercise_id, position, sets, reps_min, reps_max, rest_seconds, notes)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
            [
              exercise.id,
              day.id,
              plan.id,
              plan.userId,
              exercise.exerciseId,
              exercise.position,
              exercise.sets,
              exercise.repsMin,
              exercise.repsMax,
              exercise.restSeconds,
              exercise.notes,
            ],
          );
        }
      }

      await db.runAsync(
        `UPDATE workout_plans SET status = 'archived' WHERE user_id = ? AND status = 'active'`,
        [plan.userId],
      );
      await db.runAsync(`UPDATE workout_plans SET status = 'active' WHERE id = ?`, [plan.id]);
    });
  }

  async getSessions(userId: string): Promise<WorkoutSession[]> {
    const db = await this.db;
    const [sessions, sets] = await Promise.all([
      db.getAllAsync<SqlRow>(
        `SELECT * FROM workout_sessions WHERE user_id = ? ORDER BY started_at DESC LIMIT 200`,
        [userId],
      ),
      db.getAllAsync<SqlRow>(
        `SELECT * FROM completed_sets
         WHERE session_id IN (
           SELECT id FROM workout_sessions WHERE user_id = ? ORDER BY started_at DESC LIMIT 200
         )
         ORDER BY completed_at`,
        [userId],
      ),
    ]);

    return sessions.map((row) => ({
      ...mapSession(row),
      sets: sets.filter((set) => set.session_id === row.id).map(mapSet),
    }));
  }

  async getSession(sessionId: string): Promise<WorkoutSession | null> {
    const db = await this.db;
    const row = await db.getFirstAsync<SqlRow>('SELECT * FROM workout_sessions WHERE id = ?', [sessionId]);
    if (!row) return null;
    const sets = await db.getAllAsync<SqlRow>(
      'SELECT * FROM completed_sets WHERE session_id = ? ORDER BY completed_at',
      [sessionId],
    );
    return { ...mapSession(row), sets: sets.map(mapSet) };
  }

  async saveSession(session: WorkoutSession): Promise<void> {
    const db = await this.db;

    await db.withTransactionAsync(async () => {
      await db.runAsync(
        `INSERT INTO workout_sessions
           (id, user_id, plan_day_id, title, focus, started_at, ended_at, duration_seconds, status, notes, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT (id) DO UPDATE SET
           plan_day_id = excluded.plan_day_id,
           title = excluded.title,
           focus = excluded.focus,
           started_at = excluded.started_at,
           ended_at = excluded.ended_at,
           duration_seconds = excluded.duration_seconds,
           status = excluded.status,
           notes = excluded.notes`,
        [
          session.id,
          session.userId,
          session.planDayId,
          session.title,
          JSON.stringify(session.focus),
          session.startedAt,
          session.endedAt,
          session.durationSeconds,
          session.status,
          session.notes,
          nowIso(),
        ],
      );

      for (const set of session.sets) {
        await db.runAsync(
          `INSERT INTO completed_sets
             (id, session_id, user_id, workout_exercise_id, exercise_id, set_number, reps, weight_kg, completed_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
           ON CONFLICT (id) DO UPDATE SET
             workout_exercise_id = excluded.workout_exercise_id,
             exercise_id = excluded.exercise_id,
             set_number = excluded.set_number,
             reps = excluded.reps,
             weight_kg = excluded.weight_kg,
             completed_at = excluded.completed_at`,
          [
            set.id,
            session.id,
            session.userId,
            set.workoutExerciseId,
            set.exerciseId,
            set.setNumber,
            set.reps,
            set.weightKg,
            set.completedAt,
          ],
        );
      }

      const keepIds = session.sets.map((set) => set.id);
      if (keepIds.length > 0) {
        const placeholders = keepIds.map(() => '?').join(', ');
        await db.runAsync(
          `DELETE FROM completed_sets WHERE session_id = ? AND id NOT IN (${placeholders})`,
          [session.id, ...keepIds],
        );
      } else {
        await db.runAsync('DELETE FROM completed_sets WHERE session_id = ?', [session.id]);
      }
    });
  }

  async getReminderSettings(userId: string): Promise<ReminderSettings | null> {
    const db = await this.db;
    const row = await db.getFirstAsync<SqlRow>('SELECT * FROM reminder_settings WHERE user_id = ?', [userId]);
    if (!row) return null;
    return {
      userId: row.user_id,
      enabled: Boolean(row.enabled),
      workoutTime: row.workout_time ?? '18:00',
      days: parseJson(row.days, []),
      restDayReminders: Boolean(row.rest_day_reminders),
      hydrationReminders: Boolean(row.hydration_reminders),
      weeklyProgressReminder: Boolean(row.weekly_progress_reminder),
      scheduledIds: parseJson(row.scheduled_ids, []),
    };
  }

  async saveReminderSettings(settings: ReminderSettings): Promise<void> {
    const db = await this.db;
    await db.runAsync(
      `INSERT INTO reminder_settings
         (user_id, enabled, workout_time, days, rest_day_reminders, hydration_reminders,
          weekly_progress_reminder, scheduled_ids, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT (user_id) DO UPDATE SET
         enabled = excluded.enabled,
         workout_time = excluded.workout_time,
         days = excluded.days,
         rest_day_reminders = excluded.rest_day_reminders,
         hydration_reminders = excluded.hydration_reminders,
         weekly_progress_reminder = excluded.weekly_progress_reminder,
         scheduled_ids = excluded.scheduled_ids,
         updated_at = excluded.updated_at`,
      [
        settings.userId,
        settings.enabled ? 1 : 0,
        settings.workoutTime,
        JSON.stringify(settings.days),
        settings.restDayReminders ? 1 : 0,
        settings.hydrationReminders ? 1 : 0,
        settings.weeklyProgressReminder ? 1 : 0,
        JSON.stringify(settings.scheduledIds),
        nowIso(),
        nowIso(),
      ],
    );
  }

  async listConversations(userId: string): Promise<CoachConversation[]> {
    const db = await this.db;
    const rows = await db.getAllAsync<SqlRow>(
      'SELECT * FROM coach_conversations WHERE user_id = ? ORDER BY updated_at DESC',
      [userId],
    );
    return rows.map((row) => ({
      id: row.id,
      userId: row.user_id,
      title: row.title ?? 'Coach chat',
      createdAt: row.created_at,
      updatedAt: row.updated_at ?? row.created_at,
    }));
  }

  async createConversation(conversation: CoachConversation): Promise<void> {
    const db = await this.db;
    await db.runAsync(
      `INSERT INTO coach_conversations (id, user_id, title, created_at, updated_at) VALUES (?, ?, ?, ?, ?)`,
      [conversation.id, conversation.userId, conversation.title, conversation.createdAt, conversation.updatedAt],
    );
  }

  async updateConversation(conversation: CoachConversation): Promise<void> {
    const db = await this.db;
    await db.runAsync('UPDATE coach_conversations SET title = ?, updated_at = ? WHERE id = ?', [
      conversation.title,
      conversation.updatedAt,
      conversation.id,
    ]);
  }

  async deleteConversation(conversationId: string): Promise<void> {
    const db = await this.db;
    await db.runAsync('DELETE FROM coach_conversations WHERE id = ?', [conversationId]);
  }

  async listMessages(conversationId: string): Promise<CoachMessage[]> {
    const db = await this.db;
    const rows = await db.getAllAsync<SqlRow>(
      'SELECT * FROM coach_messages WHERE conversation_id = ? ORDER BY created_at',
      [conversationId],
    );
    return rows.map((row) => ({
      id: row.id,
      conversationId: row.conversation_id,
      userId: row.user_id,
      role: row.role,
      content: row.content,
      createdAt: row.created_at,
    }));
  }

  async addMessage(message: CoachMessage): Promise<void> {
    const db = await this.db;
    await db.runAsync(
      `INSERT INTO coach_messages (id, conversation_id, user_id, role, content, created_at)
       VALUES (?, ?, ?, ?, ?, ?)`,
      [message.id, message.conversationId, message.userId, message.role, message.content, message.createdAt],
    );
  }

  async listProgressRecords(userId: string): Promise<ProgressRecord[]> {
    const db = await this.db;
    const rows = await db.getAllAsync<SqlRow>(
      'SELECT * FROM progress_records WHERE user_id = ? ORDER BY recorded_at DESC',
      [userId],
    );
    return rows.map((row) => ({
      id: row.id,
      userId: row.user_id,
      recordedAt: row.recorded_at,
      bodyweightKg:
        row.bodyweight_kg === null || row.bodyweight_kg === undefined ? null : Number(row.bodyweight_kg),
      notes: row.notes ?? null,
    }));
  }

  async addProgressRecord(record: ProgressRecord): Promise<void> {
    const db = await this.db;
    await db.runAsync(
      `INSERT INTO progress_records (id, user_id, recorded_at, bodyweight_kg, notes, created_at)
       VALUES (?, ?, ?, ?, ?, ?)`,
      [record.id, record.userId, record.recordedAt, record.bodyweightKg, record.notes, nowIso()],
    );
  }
}
