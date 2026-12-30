import XCTest
import GRDB
@testable import Forma

final class LocalDatabaseTests: XCTestCase {
    private var directory: URL!
    private var database: AppDatabase!
    private var repository: LocalRepository!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FormaDBTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        database = try AppDatabase.onDisk(at: directory.appendingPathComponent("forma.sqlite"))
        repository = LocalRepository(database: database)
    }

    override func tearDownWithError() throws {
        database = nil
        repository = nil
        try? FileManager.default.removeItem(at: directory)
    }

    func testSchemaContainsEveryRequiredTable() throws {
        let tables = try database.writer.read { db in
            try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name")
        }
        let required = [
            "app_settings", "completed_exercises", "completed_sets", "exercise_experience",
            "exercise_library", "muscle_group_training_records", "profiles",
            "progress_records", "reminder_settings", "user_preferences",
            "workout_days", "workout_exercises", "workout_plans", "workout_sessions",
        ]
        for table in required {
            XCTAssertTrue(tables.contains(table), "Missing table \(table)")
        }
    }

    func testForeignKeysAreEnforced() throws {
        try database.writer.write { db in
            XCTAssertTrue(try Bool.fetchOne(db, sql: "PRAGMA foreign_keys") ?? false)
            XCTAssertThrowsError(
                try db.execute(sql: """
                    INSERT INTO user_preferences
                    (user_id, workout_days, session_minutes, equipment, avoid_exercises, reminder_time, units, updated_at)
                    VALUES ('missing', '[]', 45, '[]', '[]', '18:00', 'kg', '2026-01-01')
                    """)
            )
        }
    }

    func testExerciseLibrarySeedsOnceFromBundledCatalog() async throws {
        let count = try await database.writer.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM exercise_library") ?? 0
        }
        XCTAssertEqual(count, ExerciseCatalog.all.count, "Seeded rows must match the bundled verified catalog")
        XCTAssertGreaterThan(count, 0)

        // Re-running migrations must not duplicate seeds.
        try FormaMigrations.migrate(database.writer)
        let again = try await database.writer.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM exercise_library") ?? 0
        }
        XCTAssertEqual(again, count)

        let exercises = try await repository.getExercises()
        XCTAssertEqual(exercises.count, count)
        XCTAssertEqual(exercises.first?.id, ExerciseCatalog.all.first?.id, "Catalog order must be preserved")
    }

    func testProfilePreferencesAndCascadeDelete() async throws {
        let profile = makeProfile(name: "Matt")
        let preferences = Preferences(userId: profile.id, workoutDays: [1, 3, 5], sessionMinutes: 45)
        try await repository.saveProfile(profile)
        try await repository.savePreferences(preferences)

        let loaded = try await repository.getProfile(userId: profile.id)
        XCTAssertEqual(loaded, profile)
        let loadedPreferences = try await repository.getPreferences(userId: profile.id)
        XCTAssertEqual(loadedPreferences, preferences)
        let profileIDs = try await repository.listProfiles().map(\.id)
        XCTAssertEqual(profileIDs, [profile.id])

        try await repository.deleteProfile(userId: profile.id)
        let deletedProfile = try await repository.getProfile(userId: profile.id)
        let deletedPreferences = try await repository.getPreferences(userId: profile.id)
        XCTAssertNil(deletedProfile)
        XCTAssertNil(deletedPreferences, "Preferences must cascade with the profile")
    }

    func testPlanRoundTripPreservesDaysAndExercises() async throws {
        let profile = makeProfile(name: "Matt")
        try await repository.saveProfile(profile)
        let preferences = Preferences(userId: profile.id, workoutDays: [1, 3, 5], sessionMinutes: 45)
        let plan = try XCTUnwrap(
            PlanGenerator.generateLocalPlan(userId: profile.id, profile: profile, preferences: preferences)
        )
        try await repository.savePlan(plan)

        let loaded = try await repository.getActivePlan(userId: profile.id)
        XCTAssertEqual(loaded, plan)
        XCTAssertEqual(loaded?.days.count, plan.days.count)
        XCTAssertEqual(loaded?.totalExercises, plan.totalExercises)
    }

    func testSavingANewPlanIsAtomicAndArchivesThePreviousOne() async throws {
        let profile = makeProfile(name: "Matt")
        try await repository.saveProfile(profile)
        let preferences = Preferences(userId: profile.id, workoutDays: [1, 3, 5], sessionMinutes: 45)
        let original = try XCTUnwrap(
            PlanGenerator.generateLocalPlan(userId: profile.id, profile: profile, preferences: preferences)
        )
        try await repository.savePlan(original)

        // A plan referencing a missing exercise must fail inside the transaction
        // and leave the previous plan untouched.
        var broken = original
        broken.id = IDs.uuid()
        broken.createdAt = StoredTimestamp.now()
        broken.days = broken.days.map { day in
            var copy = day
            copy.id = IDs.uuid()
            copy.planId = broken.id
            copy.exercises = copy.exercises.map { exercise in
                var item = exercise
                item.id = IDs.uuid()
                item.dayId = copy.id
                item.exerciseId = "does-not-exist"
                return item
            }
            return copy
        }
        do {
            try await repository.savePlan(broken)
            XCTFail("Saving a plan with an unknown exercise must fail")
        } catch {
            let stillActive = try await repository.getActivePlan(userId: profile.id)
            XCTAssertEqual(stillActive?.id, original.id, "Failed save must not delete the active plan")
        }
    }

    func testSessionRoundTripIncludesSetsAndFormAnalysis() async throws {
        let profile = makeProfile(name: "Matt")
        try await repository.saveProfile(profile)
        let preferences = Preferences(userId: profile.id, workoutDays: [1, 3, 5], sessionMinutes: 45)
        let plan = try XCTUnwrap(
            PlanGenerator.generateLocalPlan(userId: profile.id, profile: profile, preferences: preferences)
        )
        try await repository.savePlan(plan)
        let day = try XCTUnwrap(plan.trainingDays.first)
        let exercise = try XCTUnwrap(day.exercises.first)

        let session = WorkoutSession(
            id: IDs.uuid(),
            userId: profile.id,
            planDayId: day.id,
            title: day.title,
            focus: day.focus,
            startedAt: Date(timeIntervalSince1970: 1_800_000_000),
            endedAt: Date(timeIntervalSince1970: 1_800_001_800),
            durationSeconds: 1800,
            status: .completed,
            sets: [
                CompletedSet(
                    id: IDs.uuid(),
                    sessionId: "",
                    workoutExerciseId: exercise.id,
                    exerciseId: exercise.exerciseId,
                    setNumber: 1,
                    reps: 8,
                    weightKg: 60,
                    completedAt: Date(timeIntervalSince1970: 1_800_000_300)
                ),
            ],
            notes: "Felt strong"
        )
        var stored = session
        stored.sets = session.sets.map { set in
            var copy = set
            copy.sessionId = session.id
            return copy
        }
        let form = FormAnalysisRecord(
            sessionID: session.id,
            exercise: .squat,
            exerciseID: exercise.exerciseId,
            startedAt: session.startedAt,
            endedAt: session.endedAt ?? session.startedAt,
            durationSeconds: 120,
            repCount: 8,
            availability: .reliable,
            coverage: 0.82,
            trackingInterruptions: 1,
            observations: [],
            limitations: ["Simulator camera unavailable."],
            cameraPosition: .front
        )
        stored.formAnalysis = form

        try await repository.saveSession(stored)

        let sessions = try await repository.getSessions(userId: profile.id)
        XCTAssertEqual(sessions.count, 1)
        let loaded = try XCTUnwrap(sessions.first)
        XCTAssertEqual(loaded.id, stored.id)
        XCTAssertEqual(loaded.sets.count, 1)
        XCTAssertEqual(loaded.sets.first?.reps, 8)
        XCTAssertEqual(loaded.sets.first?.weightKg, 60)
        XCTAssertEqual(loaded.formAnalysis, form)
        let fetched = try await repository.getSession(id: stored.id)
        XCTAssertEqual(fetched, stored)
    }

    func testReplacingAPlanKeepsSessionHistoryAndClearsDayReference() async throws {
        let profile = makeProfile(name: "Matt")
        try await repository.saveProfile(profile)
        let preferences = Preferences(userId: profile.id, workoutDays: [1, 3, 5], sessionMinutes: 45)
        let first = try XCTUnwrap(
            PlanGenerator.generateLocalPlan(userId: profile.id, profile: profile, preferences: preferences)
        )
        try await repository.savePlan(first)
        let day = try XCTUnwrap(first.trainingDays.first)
        var session = WorkoutSession(
            id: IDs.uuid(),
            userId: profile.id,
            planDayId: day.id,
            title: day.title,
            focus: day.focus,
            startedAt: StoredTimestamp.now(),
            endedAt: StoredTimestamp.now(),
            durationSeconds: 600,
            status: .completed,
            sets: []
        )
        session.endedAt = StoredTimestamp.truncated(session.startedAt.addingTimeInterval(600))
        try await repository.saveSession(session)

        var second = first
        second.id = IDs.uuid()
        second.createdAt = StoredTimestamp.truncated(Date().addingTimeInterval(60))
        second.days = second.days.map { day in
            var copy = day
            copy.id = IDs.uuid()
            copy.planId = second.id
            copy.exercises = copy.exercises.map { exercise in
                var item = exercise
                item.id = IDs.uuid()
                item.dayId = copy.id
                return item
            }
            return copy
        }
        try await repository.savePlan(second)

        let sessions = try await repository.getSessions(userId: profile.id)
        XCTAssertEqual(sessions.count, 1, "History must survive a plan rebuild")
        XCTAssertNil(sessions.first?.planDayId, "Old day reference is cleared, not stale")
    }

    func testActiveProfileSettingPersists() async throws {
        try await repository.setActiveProfileID("abc")
        let stored = try await repository.activeProfileID()
        XCTAssertEqual(stored, "abc")
        try await repository.setActiveProfileID(nil)
        let cleared = try await repository.activeProfileID()
        XCTAssertNil(cleared)
    }

    func testProgressRecordsOrderedAndDeletable() async throws {
        let profile = makeProfile(name: "Matt")
        try await repository.saveProfile(profile)
        let older = ProgressRecord(
            id: IDs.uuid(), userId: profile.id,
            recordedAt: Date(timeIntervalSince1970: 1_700_000_000),
            bodyweightKg: 80, notes: nil
        )
        let newer = ProgressRecord(
            id: IDs.uuid(), userId: profile.id,
            recordedAt: Date(timeIntervalSince1970: 1_710_000_000),
            bodyweightKg: 79, notes: "Cut"
        )
        try await repository.addProgressRecord(older)
        try await repository.addProgressRecord(newer)

        let records = try await repository.listProgressRecords(userId: profile.id)
        XCTAssertEqual(records.map(\.id), [newer.id, older.id])
        try await repository.deleteProgressRecord(id: newer.id)
        let remaining = try await repository.listProgressRecords(userId: profile.id).map(\.id)
        XCTAssertEqual(remaining, [older.id])
    }

    func testReminderSettingsRoundTrip() async throws {
        let profile = makeProfile(name: "Matt")
        try await repository.saveProfile(profile)
        var settings = ReminderSettings.defaults(userId: profile.id)
        settings.enabled = true
        settings.days = [2, 4]
        settings.scheduledIds = ["a", "b"]
        try await repository.saveReminderSettings(settings)
        let stored = try await repository.getReminderSettings(userId: profile.id)
        XCTAssertEqual(stored, settings)
    }

    func testSeededLibraryCarriesTheFineTaxonomy() async throws {
        let rows = try await database.writer.read { db in
            try Row.fetchAll(db, sql: """
                SELECT id, category, primary_muscles, movement_pattern, experience_level,
                       compound_class, supported_goals, source_references, active_status
                FROM exercise_library
                """)
        }
        XCTAssertEqual(rows.count, ExerciseCatalog.all.count)
        for row in rows {
            let id: String = row["id"]
            let primary: String = row["primary_muscles"]
            let decoded = try JSONDecoder().decode([Muscle].self, from: Data(primary.utf8))
            XCTAssertFalse(decoded.isEmpty, "\(id) stored no fine muscles")
            XCTAssertTrue(decoded.allSatisfy { $0.isAnatomical || $0 == .mobility || $0 == .fullBody || $0 == .cardiovascular })
            XCTAssertNotNil(row["movement_pattern"] as String?, "\(id) stored no movement pattern")
            XCTAssertNotNil(row["experience_level"] as String?)
            if let category = row["category"] as String?, category != ExerciseCategory.mobility.rawValue {
                XCTAssertNotNil(row["compound_class"] as String?, "\(id) stored no compound/isolation class")
            }
            let goals: String = row["supported_goals"]
            XCTAssertFalse(try JSONDecoder().decode([Goal].self, from: Data(goals.utf8)).isEmpty)
            XCTAssertEqual(row["active_status"] as Bool?, true)
        }
    }

    func testCompletedSetsRejectUnknownExercises() async throws {
        let profile = makeProfile(name: "Matt")
        try await repository.saveProfile(profile)
        let session = WorkoutSession(
            id: IDs.uuid(),
            userId: profile.id,
            planDayId: nil,
            title: "Ad hoc",
            focus: [.fullBody],
            startedAt: StoredTimestamp.now(),
            endedAt: StoredTimestamp.now(),
            durationSeconds: 60,
            status: .completed,
            sets: []
        )
        try await repository.saveSession(session)

        do {
            try await database.writer.write { db in
                try db.execute(sql: """
                    INSERT INTO completed_sets
                    (id, session_id, exercise_id, set_number, reps, completed_at)
                    VALUES (?, ?, 'not-in-library', 1, 5, ?)
                    """, arguments: [IDs.uuid(), session.id, StoredTimestamp.now()])
            }
            XCTFail("A completed set must reference a real exercise")
        } catch {}
        let count = try await database.writer.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM completed_sets") ?? 0
        }
        XCTAssertEqual(count, 0)
    }

    func testPhaseTwoHistoryTablesEnforceTheirReferences() async throws {
        let profile = makeProfile(name: "Matt")
        try await repository.saveProfile(profile)
        let exercise = try XCTUnwrap(ExerciseCatalog.all.first)

        do {
            try await database.writer.write { db in
                try db.execute(sql: """
                    INSERT INTO muscle_group_training_records
                    (id, user_id, session_id, muscle, direct_sets, indirect_sets, recorded_at)
                    VALUES (?, 'missing-user', NULL, 'glutes', 3, 1, ?)
                    """, arguments: [IDs.uuid(), StoredTimestamp.now()])
            }
            XCTFail("Muscle training records must reference a real profile")
        } catch {}
        do {
            try await database.writer.write { db in
                try db.execute(sql: """
                    INSERT INTO exercise_experience (user_id, exercise_id, level, updated_at)
                    VALUES (?, 'missing-exercise', 'beginner', ?)
                    """, arguments: [profile.id, StoredTimestamp.now()])
            }
            XCTFail("Exercise experience must reference a real exercise")
        } catch {}

        try await database.writer.write { db in
            try db.execute(sql: """
                INSERT INTO muscle_group_training_records
                (id, user_id, session_id, muscle, direct_sets, indirect_sets, recorded_at)
                VALUES (?, ?, NULL, 'glutes', 3, 1, ?)
                """, arguments: [IDs.uuid(), profile.id, StoredTimestamp.now()])
            try db.execute(sql: """
                INSERT INTO exercise_experience (user_id, exercise_id, level, updated_at)
                VALUES (?, ?, 'intermediate', ?)
                """, arguments: [profile.id, exercise.id, StoredTimestamp.now()])
        }
        let muscleCount = try await database.writer.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM muscle_group_training_records") ?? 0
        }
        XCTAssertEqual(muscleCount, 1)
    }

    func testPlanPersistsAlgorithmVersionAndStatus() async throws {
        let profile = makeProfile(name: "Matt")
        try await repository.saveProfile(profile)
        let preferences = Preferences(userId: profile.id, workoutDays: [1, 3, 5], sessionMinutes: 45)
        let plan = try XCTUnwrap(
            PlanGenerator.generateLocalPlan(userId: profile.id, profile: profile, preferences: preferences)
        )
        try await repository.savePlan(plan)

        let activePlan = try await repository.getActivePlan(userId: profile.id)
        let loaded = try XCTUnwrap(activePlan)
        XCTAssertEqual(loaded.effectiveAlgorithmVersion, PlanGenerator.algorithmVersion)
        XCTAssertEqual(loaded.generatedAt, plan.generatedAt)
        XCTAssertEqual(loaded.planStatus, .active)
    }

    func testNewProfileOptionalFieldsRoundTrip() async throws {
        var profile = makeProfile(name: "Matt")
        profile.heightCm = 178.5
        profile.secondaryGoals = [.endurance, .mobility]
        profile.currentSplit = .upperLower
        try await repository.saveProfile(profile)
        let storedProfile = try await repository.getProfile(userId: profile.id)
        XCTAssertEqual(storedProfile, profile)

        var preferences = Preferences(userId: profile.id, workoutDays: [1, 3], sessionMinutes: 45)
        preferences.preferredExercises = ["push-up", "cable-row"]
        try await repository.savePreferences(preferences)
        let storedPreferences = try await repository.getPreferences(userId: profile.id)
        XCTAssertEqual(storedPreferences, preferences)
    }

    private func makeProfile(name: String) -> Profile {
        Profile(
            id: IDs.uuid(),
            name: name,
            age: 30,
            experience: .intermediate,
            environment: .both,
            goals: [.strength],
            limitations: nil,
            onboardingCompleted: true,
            createdAt: StoredTimestamp.now()
        )
    }
}

final class TrainingPriorityMigrationTests: XCTestCase {
    func testVersionThreePreferencesSurviveTheUpgrade() throws {
        let queue = try DatabaseQueue()
        try FormaMigrations.migrate(queue)
        // Take the schema back to version 3 and add a row the old app could have written.
        try queue.writeWithoutTransaction { db in
            try db.execute(sql: "PRAGMA foreign_keys = OFF")
            try db.execute(sql: """
                ALTER TABLE user_preferences DROP COLUMN priority_muscles;
                ALTER TABLE user_preferences DROP COLUMN returning_since;
                DELETE FROM grdb_migrations WHERE identifier = 'v4_training_priorities';
                INSERT INTO user_preferences (user_id, workout_days, session_minutes, equipment,
                    avoid_exercises, preferred_exercises, reminder_time, units, updated_at)
                VALUES ('u', '[1,3]', 45, '[]', '[]', '[]', '18:00', 'kg', '2026-01-01 00:00:00.000');
                """)
        }
        try FormaMigrations.migrate(queue)
        let record = try queue.read { try PreferencesRecord.fetchOne($0) }
        let preferences = try XCTUnwrap(record).toDomain()
        XCTAssertEqual(preferences.sessionMinutes, 45)
        XCTAssertEqual(preferences.workoutDays, [1, 3])
        XCTAssertNil(preferences.priorityMuscles)
        XCTAssertNil(preferences.returningSince)
    }
}
