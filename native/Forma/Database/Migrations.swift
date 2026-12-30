import Foundation
import GRDB

enum FormaMigrations {
    static func migrate(_ writer: any DatabaseWriter) throws {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1_initial_schema") { db in
            try db.execute(sql: schemaV1)
            try db.execute(sql: "PRAGMA user_version = 1")
        }
        migrator.registerMigration("v2_seed_exercise_library") { db in
            try seedExerciseLibrary(db)
            try db.execute(sql: "PRAGMA user_version = 2")
        }
        migrator.registerMigration("v3_training_taxonomy") { db in
            try db.execute(sql: taxonomySchemaV3)
            try updateExerciseTaxonomy(db)
            try db.execute(sql: "PRAGMA user_version = 3")
        }
        migrator.registerMigration("v4_training_priorities") { db in
            try db.execute(sql: """
                ALTER TABLE user_preferences ADD COLUMN priority_muscles TEXT NOT NULL DEFAULT '[]';
                ALTER TABLE user_preferences ADD COLUMN returning_since DATETIME;
                """)
            try db.execute(sql: "PRAGMA user_version = 4")
        }
        try migrator.migrate(writer)
    }

    /// Exercises ship with the app. Seeding is idempotent so re-running a
    /// migration or reinstalling never duplicates rows.
    private static func seedExerciseLibrary(_ db: Database) throws {
        let exercises = ExerciseCatalog.all
        guard !exercises.isEmpty else { return }
        let insert = try db.makeStatement(sql: """
            INSERT OR IGNORE INTO exercise_library (
                id, name, category, primary_muscles, secondary_muscles, equipment,
                difficulty, instructions, cues, mistakes, alternatives,
                is_unilateral, source, position
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """)
        for (index, exercise) in exercises.enumerated() {
            try insert.execute(arguments: [
                exercise.id,
                exercise.name,
                exercise.category.rawValue,
                try RecordCoding.encodeJSON(exercise.primaryMuscles),
                try RecordCoding.encodeJSON(exercise.secondaryMuscles),
                try RecordCoding.encodeJSON(exercise.equipment),
                exercise.difficulty.rawValue,
                try RecordCoding.encodeJSON(exercise.instructions),
                try RecordCoding.encodeJSON(exercise.cues),
                try RecordCoding.encodeJSON(exercise.mistakes),
                try RecordCoding.encodeJSON(exercise.alternatives),
                exercise.isUnilateral,
                exercise.source,
                index,
            ])
        }
    }

    private static let schemaV1 = """
        CREATE TABLE profiles (
            id TEXT PRIMARY KEY NOT NULL,
            name TEXT NOT NULL,
            age INTEGER,
            experience TEXT NOT NULL,
            environment TEXT NOT NULL,
            goals TEXT NOT NULL,
            limitations TEXT,
            photo_path TEXT,
            onboarding_completed INTEGER NOT NULL DEFAULT 0,
            created_at DATETIME NOT NULL
        );

        CREATE TABLE user_preferences (
            user_id TEXT PRIMARY KEY NOT NULL
                REFERENCES profiles(id) ON DELETE CASCADE,
            workout_days TEXT NOT NULL,
            session_minutes INTEGER NOT NULL,
            equipment TEXT NOT NULL,
            avoid_exercises TEXT NOT NULL,
            reminder_time TEXT NOT NULL,
            units TEXT NOT NULL,
            updated_at DATETIME NOT NULL
        );

        CREATE TABLE exercise_library (
            id TEXT PRIMARY KEY NOT NULL,
            name TEXT NOT NULL,
            category TEXT NOT NULL,
            primary_muscles TEXT NOT NULL,
            secondary_muscles TEXT NOT NULL,
            equipment TEXT NOT NULL,
            difficulty TEXT NOT NULL,
            instructions TEXT NOT NULL,
            cues TEXT NOT NULL,
            mistakes TEXT NOT NULL,
            alternatives TEXT NOT NULL,
            is_unilateral INTEGER NOT NULL DEFAULT 0,
            source TEXT,
            position INTEGER NOT NULL
        );
        CREATE INDEX idx_exercise_library_name ON exercise_library(name);
        CREATE INDEX idx_exercise_library_category ON exercise_library(category);

        CREATE TABLE workout_plans (
            id TEXT PRIMARY KEY NOT NULL,
            user_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
            name TEXT NOT NULL,
            goal TEXT NOT NULL,
            experience TEXT NOT NULL,
            days_per_week INTEGER NOT NULL,
            session_minutes INTEGER NOT NULL,
            equipment TEXT NOT NULL,
            source TEXT NOT NULL,
            created_at DATETIME NOT NULL
        );
        CREATE INDEX idx_workout_plans_user_created
            ON workout_plans(user_id, created_at DESC);

        CREATE TABLE workout_days (
            id TEXT PRIMARY KEY NOT NULL,
            plan_id TEXT NOT NULL REFERENCES workout_plans(id) ON DELETE CASCADE,
            day_index INTEGER NOT NULL,
            weekday INTEGER,
            title TEXT NOT NULL,
            focus TEXT NOT NULL,
            estimated_minutes INTEGER NOT NULL,
            warmup TEXT NOT NULL,
            cooldown TEXT NOT NULL,
            is_rest_day INTEGER NOT NULL DEFAULT 0,
            rest_note TEXT,
            UNIQUE(plan_id, day_index)
        );
        CREATE INDEX idx_workout_days_plan ON workout_days(plan_id);

        CREATE TABLE workout_exercises (
            id TEXT PRIMARY KEY NOT NULL,
            day_id TEXT NOT NULL REFERENCES workout_days(id) ON DELETE CASCADE,
            exercise_id TEXT NOT NULL
                REFERENCES exercise_library(id) ON DELETE RESTRICT,
            position INTEGER NOT NULL,
            sets INTEGER NOT NULL,
            reps_min INTEGER NOT NULL,
            reps_max INTEGER NOT NULL,
            rest_seconds INTEGER NOT NULL,
            notes TEXT,
            UNIQUE(day_id, position)
        );
        CREATE INDEX idx_workout_exercises_day ON workout_exercises(day_id);
        CREATE INDEX idx_workout_exercises_exercise ON workout_exercises(exercise_id);

        CREATE TABLE workout_sessions (
            id TEXT PRIMARY KEY NOT NULL,
            user_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
            plan_day_id TEXT REFERENCES workout_days(id) ON DELETE SET NULL,
            title TEXT NOT NULL,
            focus TEXT NOT NULL,
            started_at DATETIME NOT NULL,
            ended_at DATETIME,
            duration_seconds INTEGER NOT NULL DEFAULT 0,
            status TEXT NOT NULL,
            notes TEXT,
            form_analysis TEXT
        );
        CREATE INDEX idx_workout_sessions_user_started
            ON workout_sessions(user_id, started_at DESC);
        CREATE INDEX idx_workout_sessions_day ON workout_sessions(plan_day_id);

        CREATE TABLE completed_sets (
            id TEXT PRIMARY KEY NOT NULL,
            session_id TEXT NOT NULL
                REFERENCES workout_sessions(id) ON DELETE CASCADE,
            workout_exercise_id TEXT,
            exercise_id TEXT NOT NULL,
            set_number INTEGER NOT NULL,
            reps INTEGER NOT NULL,
            weight_kg REAL,
            completed_at DATETIME NOT NULL
        );
        CREATE INDEX idx_completed_sets_session ON completed_sets(session_id);
        CREATE INDEX idx_completed_sets_exercise ON completed_sets(exercise_id);

        CREATE TABLE progress_records (
            id TEXT PRIMARY KEY NOT NULL,
            user_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
            recorded_at DATETIME NOT NULL,
            bodyweight_kg REAL,
            notes TEXT
        );
        CREATE INDEX idx_progress_records_user_recorded
            ON progress_records(user_id, recorded_at DESC);

        CREATE TABLE reminder_settings (
            user_id TEXT PRIMARY KEY NOT NULL
                REFERENCES profiles(id) ON DELETE CASCADE,
            enabled INTEGER NOT NULL,
            workout_time TEXT NOT NULL,
            days TEXT NOT NULL,
            rest_day_reminders INTEGER NOT NULL,
            hydration_reminders INTEGER NOT NULL,
            weekly_progress_reminder INTEGER NOT NULL,
            scheduled_ids TEXT NOT NULL
        );

        CREATE TABLE app_settings (
            key TEXT PRIMARY KEY NOT NULL,
            value TEXT,
            updated_at DATETIME NOT NULL
        );
        """

    /// Reclassifies the bundled library into the fine-grained taxonomy and
    /// adds the programming tables. Exercise IDs never change, so existing
    /// plans keep their references and gain the better classification.
    private static func updateExerciseTaxonomy(_ db: Database) throws {
        let exercises = ExerciseCatalog.all
        guard !exercises.isEmpty else { return }
        let update = try db.makeStatement(sql: """
            UPDATE exercise_library SET
                name = ?, alternative_names = ?, category = ?,
                primary_muscles = ?, secondary_muscles = ?, equipment = ?,
                difficulty = ?, experience_level = ?, movement_pattern = ?,
                compound_class = ?, instructions = ?, setup_instructions = ?,
                execution_steps = ?, cues = ?, breathing_guidance = ?,
                mistakes = ?, safety_considerations = ?, variations = ?,
                alternatives = ?, is_unilateral = ?, supported_goals = ?,
                source_references = ?, media_url = ?, active_status = ?, source = ?
            WHERE id = ?
            """)
        for exercise in exercises {
            try update.execute(arguments: [
                exercise.name,
                try RecordCoding.encodeJSON(exercise.alternativeNames),
                exercise.category.rawValue,
                try RecordCoding.encodeJSON(exercise.primaryMuscles),
                try RecordCoding.encodeJSON(exercise.secondaryMuscles),
                try RecordCoding.encodeJSON(exercise.equipment),
                exercise.difficulty.rawValue,
                exercise.experienceLevel.rawValue,
                exercise.movementPattern?.rawValue,
                exercise.compoundClass?.rawValue,
                try RecordCoding.encodeJSON(exercise.instructions),
                try RecordCoding.encodeJSON(exercise.setupInstructions),
                try RecordCoding.encodeJSON(exercise.executionSteps),
                try RecordCoding.encodeJSON(exercise.cues),
                exercise.breathingGuidance,
                try RecordCoding.encodeJSON(exercise.mistakes),
                try RecordCoding.encodeJSON(exercise.safetyConsiderations),
                try RecordCoding.encodeJSON(exercise.variations),
                try RecordCoding.encodeJSON(exercise.alternatives),
                exercise.isUnilateral,
                try RecordCoding.encodeJSON(exercise.supportedGoals),
                try RecordCoding.encodeJSON(exercise.sourceReferences),
                exercise.mediaURL,
                exercise.isActive,
                exercise.source,
                exercise.id,
            ])
        }
    }

    private static let taxonomySchemaV3 = """
        ALTER TABLE exercise_library ADD COLUMN alternative_names TEXT NOT NULL DEFAULT '[]';
        ALTER TABLE exercise_library ADD COLUMN movement_pattern TEXT;
        ALTER TABLE exercise_library ADD COLUMN experience_level TEXT NOT NULL DEFAULT 'beginner';
        ALTER TABLE exercise_library ADD COLUMN compound_class TEXT;
        ALTER TABLE exercise_library ADD COLUMN setup_instructions TEXT NOT NULL DEFAULT '[]';
        ALTER TABLE exercise_library ADD COLUMN execution_steps TEXT NOT NULL DEFAULT '[]';
        ALTER TABLE exercise_library ADD COLUMN breathing_guidance TEXT;
        ALTER TABLE exercise_library ADD COLUMN safety_considerations TEXT NOT NULL DEFAULT '[]';
        ALTER TABLE exercise_library ADD COLUMN variations TEXT NOT NULL DEFAULT '[]';
        ALTER TABLE exercise_library ADD COLUMN supported_goals TEXT NOT NULL DEFAULT '[]';
        ALTER TABLE exercise_library ADD COLUMN source_references TEXT NOT NULL DEFAULT '[]';
        ALTER TABLE exercise_library ADD COLUMN media_url TEXT;
        ALTER TABLE exercise_library ADD COLUMN active_status INTEGER NOT NULL DEFAULT 1;

        ALTER TABLE profiles ADD COLUMN height_cm REAL;
        ALTER TABLE profiles ADD COLUMN secondary_goals TEXT NOT NULL DEFAULT '[]';
        ALTER TABLE profiles ADD COLUMN current_split TEXT;
        ALTER TABLE profiles ADD COLUMN updated_at DATETIME;

        ALTER TABLE user_preferences ADD COLUMN preferred_exercises TEXT NOT NULL DEFAULT '[]';

        ALTER TABLE workout_plans ADD COLUMN algorithm_version INTEGER NOT NULL DEFAULT 1;
        ALTER TABLE workout_plans ADD COLUMN generated_at DATETIME;
        ALTER TABLE workout_plans ADD COLUMN status TEXT NOT NULL DEFAULT 'active';
        ALTER TABLE workout_plans ADD COLUMN start_date DATETIME;
        ALTER TABLE workout_plans ADD COLUMN end_date DATETIME;
        UPDATE workout_plans SET generated_at = created_at WHERE generated_at IS NULL;

        ALTER TABLE workout_sessions ADD COLUMN perceived_exertion INTEGER;
        ALTER TABLE workout_sessions ADD COLUMN user_feedback TEXT;
        ALTER TABLE workout_sessions ADD COLUMN difficulty_feedback TEXT;

        ALTER TABLE completed_sets ADD COLUMN rir REAL;
        ALTER TABLE completed_sets ADD COLUMN is_warmup INTEGER NOT NULL DEFAULT 0;

        CREATE TABLE exercise_experience (
            user_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
            exercise_id TEXT NOT NULL REFERENCES exercise_library(id) ON DELETE CASCADE,
            level TEXT NOT NULL,
            updated_at DATETIME NOT NULL,
            PRIMARY KEY (user_id, exercise_id)
        );

        CREATE TABLE completed_exercises (
            id TEXT PRIMARY KEY NOT NULL,
            session_id TEXT NOT NULL REFERENCES workout_sessions(id) ON DELETE CASCADE,
            planned_exercise_id TEXT REFERENCES workout_exercises(id) ON DELETE SET NULL,
            exercise_id TEXT NOT NULL REFERENCES exercise_library(id) ON DELETE RESTRICT,
            sequence INTEGER NOT NULL,
            planned_sets INTEGER NOT NULL,
            completed_sets INTEGER NOT NULL,
            skipped INTEGER NOT NULL DEFAULT 0,
            difficulty_feedback TEXT,
            notes TEXT,
            completed_at DATETIME
        );
        CREATE INDEX idx_completed_exercises_session ON completed_exercises(session_id);
        CREATE INDEX idx_completed_exercises_exercise ON completed_exercises(exercise_id);

        CREATE TABLE muscle_group_training_records (
            id TEXT PRIMARY KEY NOT NULL,
            user_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
            session_id TEXT REFERENCES workout_sessions(id) ON DELETE CASCADE,
            muscle TEXT NOT NULL,
            direct_sets REAL NOT NULL,
            indirect_sets REAL NOT NULL,
            recorded_at DATETIME NOT NULL,
            UNIQUE(session_id, muscle)
        );
        CREATE INDEX idx_muscle_records_user_recorded
            ON muscle_group_training_records(user_id, recorded_at DESC);
        CREATE INDEX idx_muscle_records_session
            ON muscle_group_training_records(session_id);

        CREATE TRIGGER completed_sets_exercise_insert
        BEFORE INSERT ON completed_sets
        WHEN NOT EXISTS (SELECT 1 FROM exercise_library WHERE id = NEW.exercise_id)
        BEGIN
            SELECT RAISE(ABORT, 'completed_sets.exercise_id is not in exercise_library');
        END;

        CREATE TRIGGER completed_sets_exercise_update
        BEFORE UPDATE OF exercise_id ON completed_sets
        WHEN NOT EXISTS (SELECT 1 FROM exercise_library WHERE id = NEW.exercise_id)
        BEGIN
            SELECT RAISE(ABORT, 'completed_sets.exercise_id is not in exercise_library');
        END;
        """
}
