import Foundation
import GRDB

// Row types mirror the SQLite schema one-to-one. Array-valued columns are
// JSON text; scalar columns are indexed and constrained in the schema.

private func decodeEnum<T: RawRepresentable>(_ type: T.Type, _ raw: String, field: String) throws -> T
where T.RawValue == String {
    guard let value = T(rawValue: raw) else {
        throw DatabaseFailure.corruptValue(field: field, value: raw)
    }
    return value
}

struct ProfileRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "profiles"

    private enum CodingKeys: String, CodingKey {
        case id, name, age, heightCm = "height_cm", experience, environment, goals
        case secondaryGoals = "secondary_goals", currentSplit = "current_split"
        case limitations, photoPath = "photo_path"
        case onboardingCompleted = "onboarding_completed", createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var id: String
    var name: String
    var age: Int?
    var heightCm: Double?
    var experience: String
    var environment: String
    var goals: String
    var secondaryGoals: String
    var currentSplit: String?
    var limitations: String?
    var photoPath: String?
    var onboardingCompleted: Bool
    var createdAt: Date
    var updatedAt: Date?

    init(profile: Profile) throws {
        id = profile.id
        name = profile.name
        age = profile.age
        heightCm = profile.heightCm
        experience = profile.experience.rawValue
        environment = profile.environment.rawValue
        goals = try RecordCoding.encodeJSON(profile.goals)
        secondaryGoals = try RecordCoding.encodeJSON(profile.secondaryGoals ?? [])
        currentSplit = profile.currentSplit?.rawValue
        limitations = profile.limitations
        photoPath = profile.photoPath
        onboardingCompleted = profile.onboardingCompleted
        createdAt = profile.createdAt
        updatedAt = StoredTimestamp.now()
    }

    func toDomain() throws -> Profile {
        Profile(
            id: id,
            name: name,
            age: age,
            heightCm: heightCm,
            experience: try decodeEnum(Experience.self, experience, field: "profiles.experience"),
            environment: try decodeEnum(TrainingEnvironment.self, environment, field: "profiles.environment"),
            goals: try RecordCoding.decodeJSON([Goal].self, from: goals, field: "profiles.goals"),
            secondaryGoals: try {
                let decoded = try RecordCoding.decodeJSON([Goal].self, from: secondaryGoals, field: "profiles.secondary_goals")
                return decoded.isEmpty ? nil : decoded
            }(),
            currentSplit: try currentSplit.map {
                try decodeEnum(TrainingSplit.self, $0, field: "profiles.current_split")
            },
            limitations: limitations,
            photoPath: photoPath,
            onboardingCompleted: onboardingCompleted,
            createdAt: createdAt
        )
    }
}

struct PreferencesRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "user_preferences"

    private enum CodingKeys: String, CodingKey {
        case userId = "user_id", workoutDays = "workout_days", sessionMinutes = "session_minutes"
        case equipment, avoidExercises = "avoid_exercises"
        case preferredExercises = "preferred_exercises"
        case reminderTime = "reminder_time", units
        case updatedAt = "updated_at"
        case priorityMuscles = "priority_muscles", returningSince = "returning_since"
    }

    var userId: String
    var workoutDays: String
    var sessionMinutes: Int
    var equipment: String
    var avoidExercises: String
    var preferredExercises: String
    var reminderTime: String
    var units: String
    var updatedAt: Date
    var priorityMuscles: String
    var returningSince: Date?

    init(preferences: Preferences, updatedAt: Date = StoredTimestamp.now()) throws {
        userId = preferences.userId
        workoutDays = try RecordCoding.encodeJSON(preferences.workoutDays)
        sessionMinutes = preferences.sessionMinutes
        equipment = try RecordCoding.encodeJSON(preferences.equipment)
        avoidExercises = try RecordCoding.encodeJSON(preferences.avoidExercises)
        preferredExercises = try RecordCoding.encodeJSON(preferences.preferredExercises ?? [])
        reminderTime = preferences.reminderTime
        units = preferences.units.rawValue
        priorityMuscles = try RecordCoding.encodeJSON(preferences.priorityMuscles ?? [])
        returningSince = preferences.returningSince
        self.updatedAt = updatedAt
    }

    func toDomain() throws -> Preferences {
        Preferences(
            userId: userId,
            workoutDays: try RecordCoding.decodeJSON([Int].self, from: workoutDays, field: "user_preferences.workout_days"),
            sessionMinutes: sessionMinutes,
            equipment: try RecordCoding.decodeJSON([Equipment].self, from: equipment, field: "user_preferences.equipment"),
            avoidExercises: try RecordCoding.decodeJSON([String].self, from: avoidExercises, field: "user_preferences.avoid_exercises"),
            preferredExercises: try {
                let decoded = try RecordCoding.decodeJSON([String].self, from: preferredExercises, field: "user_preferences.preferred_exercises")
                return decoded.isEmpty ? nil : decoded
            }(),
            reminderTime: reminderTime,
            units: try decodeEnum(UnitSystem.self, units, field: "user_preferences.units"),
            priorityMuscles: try {
                let value = try RecordCoding.decodeJSON([MuscleGroup].self, from: priorityMuscles, field: "user_preferences.priority_muscles")
                return value.isEmpty ? nil : value
            }(),
            returningSince: returningSince
        )
    }
}

struct ExerciseRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "exercise_library"

    private enum CodingKeys: String, CodingKey {
        case id, name, alternativeNames = "alternative_names", category
        case primaryMuscles = "primary_muscles", secondaryMuscles = "secondary_muscles"
        case equipment, difficulty, experienceLevel = "experience_level"
        case movementPattern = "movement_pattern", compoundClass = "compound_class"
        case instructions, setupInstructions = "setup_instructions"
        case executionSteps = "execution_steps", cues, breathingGuidance = "breathing_guidance"
        case mistakes, safetyConsiderations = "safety_considerations", variations
        case alternatives, isUnilateral = "is_unilateral", supportedGoals = "supported_goals"
        case sourceReferences = "source_references", mediaURL = "media_url"
        case activeStatus = "active_status", source, position
    }

    var id: String
    var name: String
    var alternativeNames: String
    var category: String
    var primaryMuscles: String
    var secondaryMuscles: String
    var equipment: String
    var difficulty: String
    var experienceLevel: String
    var movementPattern: String?
    var compoundClass: String?
    var instructions: String
    var setupInstructions: String
    var executionSteps: String
    var cues: String
    var breathingGuidance: String?
    var mistakes: String
    var safetyConsiderations: String
    var variations: String
    var alternatives: String
    var isUnilateral: Bool
    var supportedGoals: String
    var sourceReferences: String
    var mediaURL: String?
    var activeStatus: Bool
    var source: String?
    var position: Int

    func toDomain() throws -> Exercise {
        Exercise(
            id: id,
            name: name,
            alternativeNames: try RecordCoding.decodeJSON([String].self, from: alternativeNames, field: "exercise_library.alternative_names"),
            category: try decodeEnum(ExerciseCategory.self, category, field: "exercise_library.category"),
            primaryMuscles: try decodeMuscles(primaryMuscles, field: "exercise_library.primary_muscles"),
            secondaryMuscles: try decodeMuscles(secondaryMuscles, field: "exercise_library.secondary_muscles"),
            equipment: try RecordCoding.decodeJSON([Equipment].self, from: equipment, field: "exercise_library.equipment"),
            difficulty: try decodeEnum(Difficulty.self, difficulty, field: "exercise_library.difficulty"),
            experienceLevel: try decodeEnum(Experience.self, experienceLevel, field: "exercise_library.experience_level"),
            movementPattern: try movementPattern.map {
                try decodeEnum(MovementPattern.self, $0, field: "exercise_library.movement_pattern")
            },
            compoundClass: try compoundClass.map {
                try decodeEnum(CompoundClass.self, $0, field: "exercise_library.compound_class")
            },
            instructions: try RecordCoding.decodeJSON([String].self, from: instructions, field: "exercise_library.instructions"),
            setupInstructions: try RecordCoding.decodeJSON([String].self, from: setupInstructions, field: "exercise_library.setup_instructions"),
            executionSteps: try RecordCoding.decodeJSON([String].self, from: executionSteps, field: "exercise_library.execution_steps"),
            cues: try RecordCoding.decodeJSON([String].self, from: cues, field: "exercise_library.cues"),
            breathingGuidance: breathingGuidance,
            mistakes: try RecordCoding.decodeJSON([String].self, from: mistakes, field: "exercise_library.mistakes"),
            safetyConsiderations: try RecordCoding.decodeJSON([String].self, from: safetyConsiderations, field: "exercise_library.safety_considerations"),
            variations: try RecordCoding.decodeJSON([String].self, from: variations, field: "exercise_library.variations"),
            alternatives: try RecordCoding.decodeJSON([String].self, from: alternatives, field: "exercise_library.alternatives"),
            isUnilateral: isUnilateral,
            supportedGoals: try RecordCoding.decodeJSON([Goal].self, from: supportedGoals, field: "exercise_library.supported_goals"),
            sourceReferences: try RecordCoding.decodeJSON([ExerciseSource].self, from: sourceReferences, field: "exercise_library.source_references"),
            mediaURL: mediaURL,
            isActive: activeStatus,
            source: source
        )
    }

    private func decodeMuscles(_ string: String, field: String) throws -> [Muscle] {
        if let fine = try? RecordCoding.decodeJSON([Muscle].self, from: string, field: field) {
            return fine
        }
        let legacy = try RecordCoding.decodeJSON([MuscleGroup].self, from: string, field: field)
        return legacy.map(Muscle.legacy)
    }
}

struct PlanRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "workout_plans"

    private enum CodingKeys: String, CodingKey {
        case id, userId = "user_id", name, goal, experience, daysPerWeek = "days_per_week"
        case sessionMinutes = "session_minutes", equipment, source, createdAt = "created_at"
        case algorithmVersion = "algorithm_version", generatedAt = "generated_at", status
        case startDate = "start_date", endDate = "end_date"
    }

    var id: String
    var userId: String
    var name: String
    var goal: String
    var experience: String
    var daysPerWeek: Int
    var sessionMinutes: Int
    var equipment: String
    var source: String
    var createdAt: Date
    var algorithmVersion: Int
    var generatedAt: Date?
    var status: String
    var startDate: Date?
    var endDate: Date?

    init(plan: WorkoutPlan) throws {
        id = plan.id
        userId = plan.userId
        name = plan.name
        goal = plan.goal.rawValue
        experience = plan.experience.rawValue
        daysPerWeek = plan.daysPerWeek
        sessionMinutes = plan.sessionMinutes
        equipment = try RecordCoding.encodeJSON(plan.equipment)
        source = plan.source.rawValue
        createdAt = plan.createdAt
        algorithmVersion = plan.effectiveAlgorithmVersion
        generatedAt = plan.generatedAt ?? plan.createdAt
        status = plan.planStatus.rawValue
        startDate = plan.startDate
        endDate = plan.endDate
    }

    func toDomain(days: [WorkoutDay]) throws -> WorkoutPlan {
        WorkoutPlan(
            id: id,
            userId: userId,
            name: name,
            goal: try decodeEnum(Goal.self, goal, field: "workout_plans.goal"),
            experience: try decodeEnum(Experience.self, experience, field: "workout_plans.experience"),
            daysPerWeek: daysPerWeek,
            sessionMinutes: sessionMinutes,
            equipment: try RecordCoding.decodeJSON([Equipment].self, from: equipment, field: "workout_plans.equipment"),
            source: try decodeEnum(PlanSource.self, source, field: "workout_plans.source"),
            createdAt: createdAt,
            days: days,
            algorithmVersion: algorithmVersion,
            generatedAt: generatedAt,
            status: try decodeEnum(PlanStatus.self, status, field: "workout_plans.status"),
            startDate: startDate,
            endDate: endDate
        )
    }
}

struct DayRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "workout_days"

    private enum CodingKeys: String, CodingKey {
        case id, planId = "plan_id", dayIndex = "day_index", weekday, title, focus
        case estimatedMinutes = "estimated_minutes", warmup, cooldown, isRestDay = "is_rest_day"
        case restNote = "rest_note"
    }

    var id: String
    var planId: String
    var dayIndex: Int
    var weekday: Int?
    var title: String
    var focus: String
    var estimatedMinutes: Int
    var warmup: String
    var cooldown: String
    var isRestDay: Bool
    var restNote: String?

    init(day: WorkoutDay) throws {
        id = day.id
        planId = day.planId
        dayIndex = day.dayIndex
        weekday = day.weekday
        title = day.title
        focus = try RecordCoding.encodeJSON(day.focus)
        estimatedMinutes = day.estimatedMinutes
        warmup = try RecordCoding.encodeJSON(day.warmup)
        cooldown = try RecordCoding.encodeJSON(day.cooldown)
        isRestDay = day.isRestDay
        restNote = day.restNote
    }

    func toDomain(exercises: [WorkoutExercise]) throws -> WorkoutDay {
        WorkoutDay(
            id: id,
            planId: planId,
            dayIndex: dayIndex,
            weekday: weekday,
            title: title,
            focus: try RecordCoding.decodeJSON([MuscleGroup].self, from: focus, field: "workout_days.focus"),
            estimatedMinutes: estimatedMinutes,
            warmup: try RecordCoding.decodeJSON([String].self, from: warmup, field: "workout_days.warmup"),
            cooldown: try RecordCoding.decodeJSON([String].self, from: cooldown, field: "workout_days.cooldown"),
            isRestDay: isRestDay,
            restNote: restNote,
            exercises: exercises
        )
    }
}

struct PlanExerciseRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "workout_exercises"

    private enum CodingKeys: String, CodingKey {
        case id, dayId = "day_id", exerciseId = "exercise_id", position, sets
        case repsMin = "reps_min", repsMax = "reps_max", restSeconds = "rest_seconds", notes
    }

    var id: String
    var dayId: String
    var exerciseId: String
    var position: Int
    var sets: Int
    var repsMin: Int
    var repsMax: Int
    var restSeconds: Int
    var notes: String?

    init(exercise: WorkoutExercise) {
        id = exercise.id
        dayId = exercise.dayId
        exerciseId = exercise.exerciseId
        position = exercise.position
        sets = exercise.sets
        repsMin = exercise.repsMin
        repsMax = exercise.repsMax
        restSeconds = exercise.restSeconds
        notes = exercise.notes
    }

    func toDomain() -> WorkoutExercise {
        WorkoutExercise(
            id: id,
            dayId: dayId,
            exerciseId: exerciseId,
            position: position,
            sets: sets,
            repsMin: repsMin,
            repsMax: repsMax,
            restSeconds: restSeconds,
            notes: notes
        )
    }
}

struct SessionRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "workout_sessions"

    private enum CodingKeys: String, CodingKey {
        case id, userId = "user_id", planDayId = "plan_day_id", title, focus
        case startedAt = "started_at", endedAt = "ended_at", durationSeconds = "duration_seconds"
        case status, notes, formAnalysis = "form_analysis"
        case perceivedExertion = "perceived_exertion", userFeedback = "user_feedback"
        case difficultyFeedback = "difficulty_feedback"
    }

    var id: String
    var userId: String
    var planDayId: String?
    var title: String
    var focus: String
    var startedAt: Date
    var endedAt: Date?
    var durationSeconds: Int
    var status: String
    var notes: String?
    var formAnalysis: String?
    var perceivedExertion: Int?
    var userFeedback: String?
    var difficultyFeedback: String?

    init(session: WorkoutSession) throws {
        id = session.id
        userId = session.userId
        planDayId = session.planDayId
        title = session.title
        focus = try RecordCoding.encodeJSON(session.focus)
        startedAt = session.startedAt
        endedAt = session.endedAt
        durationSeconds = session.durationSeconds
        status = session.status.rawValue
        notes = session.notes
        formAnalysis = try session.formAnalysis.map { try RecordCoding.encodeJSON($0) }
        perceivedExertion = session.perceivedExertion
        userFeedback = session.userFeedback
        difficultyFeedback = session.difficultyFeedback?.rawValue
    }

    func toDomain(sets: [CompletedSet]) throws -> WorkoutSession {
        WorkoutSession(
            id: id,
            userId: userId,
            planDayId: planDayId,
            title: title,
            focus: try RecordCoding.decodeJSON([MuscleGroup].self, from: focus, field: "workout_sessions.focus"),
            startedAt: startedAt,
            endedAt: endedAt,
            durationSeconds: durationSeconds,
            status: try decodeEnum(SessionStatus.self, status, field: "workout_sessions.status"),
            sets: sets,
            notes: notes,
            formAnalysis: try formAnalysis.map {
                try RecordCoding.decodeJSON(FormAnalysisRecord.self, from: $0, field: "workout_sessions.form_analysis")
            },
            perceivedExertion: perceivedExertion,
            userFeedback: userFeedback,
            difficultyFeedback: try difficultyFeedback.map {
                try decodeEnum(ExerciseDifficultyFeedback.self, $0, field: "workout_sessions.difficulty_feedback")
            }
        )
    }
}

struct CompletedSetRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "completed_sets"

    private enum CodingKeys: String, CodingKey {
        case id, sessionId = "session_id", workoutExerciseId = "workout_exercise_id"
        case exerciseId = "exercise_id", setNumber = "set_number", reps, weightKg = "weight_kg"
        case completedAt = "completed_at", rir, isWarmup = "is_warmup"
    }

    var id: String
    var sessionId: String
    var workoutExerciseId: String?
    var exerciseId: String
    var setNumber: Int
    var reps: Int
    var weightKg: Double?
    var completedAt: Date
    var rir: Double?
    var isWarmup: Bool

    init(set: CompletedSet) {
        id = set.id
        sessionId = set.sessionId
        workoutExerciseId = set.workoutExerciseId
        exerciseId = set.exerciseId
        setNumber = set.setNumber
        reps = set.reps
        weightKg = set.weightKg
        completedAt = set.completedAt
        rir = set.rir
        isWarmup = set.isWarmupSet
    }

    func toDomain() -> CompletedSet {
        CompletedSet(
            id: id,
            sessionId: sessionId,
            workoutExerciseId: workoutExerciseId,
            exerciseId: exerciseId,
            setNumber: setNumber,
            reps: reps,
            weightKg: weightKg,
            completedAt: completedAt,
            rir: rir,
            isWarmup: isWarmup ? true : nil
        )
    }
}

struct CompletedExerciseRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "completed_exercises"

    private enum CodingKeys: String, CodingKey {
        case id, sessionId = "session_id", plannedExerciseId = "planned_exercise_id"
        case exerciseId = "exercise_id", sequence, plannedSets = "planned_sets"
        case completedSets = "completed_sets", skipped
        case difficultyFeedback = "difficulty_feedback", notes, completedAt = "completed_at"
    }

    var id: String
    var sessionId: String
    var plannedExerciseId: String?
    var exerciseId: String
    var sequence: Int
    var plannedSets: Int
    var completedSets: Int
    var skipped: Bool
    var difficultyFeedback: String?
    var notes: String?
    var completedAt: Date?

    init(entry: CompletedExercise) {
        id = entry.id
        sessionId = entry.sessionId
        plannedExerciseId = entry.plannedExerciseId
        exerciseId = entry.exerciseId
        sequence = entry.sequence
        plannedSets = entry.plannedSets
        completedSets = entry.completedSets
        skipped = entry.skipped
        difficultyFeedback = entry.difficultyFeedback?.rawValue
        notes = entry.notes
        completedAt = entry.completedAt
    }

    func toDomain() throws -> CompletedExercise {
        CompletedExercise(
            id: id,
            sessionId: sessionId,
            plannedExerciseId: plannedExerciseId,
            exerciseId: exerciseId,
            sequence: sequence,
            plannedSets: plannedSets,
            completedSets: completedSets,
            skipped: skipped,
            difficultyFeedback: try difficultyFeedback.map {
                try decodeEnum(ExerciseDifficultyFeedback.self, $0, field: "completed_exercises.difficulty_feedback")
            },
            notes: notes,
            completedAt: completedAt
        )
    }
}

struct MuscleTrainingRecordRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "muscle_group_training_records"

    private enum CodingKeys: String, CodingKey {
        case id, userId = "user_id", sessionId = "session_id", muscle
        case directSets = "direct_sets", indirectSets = "indirect_sets"
        case recordedAt = "recorded_at"
    }

    var id: String
    var userId: String
    var sessionId: String?
    var muscle: String
    var directSets: Double
    var indirectSets: Double
    var recordedAt: Date

    init(record: MuscleGroupTrainingRecord) {
        id = record.id
        userId = record.userId
        sessionId = record.sessionId
        muscle = record.muscle.rawValue
        directSets = record.directSets
        indirectSets = record.indirectSets
        recordedAt = record.recordedAt
    }

    func toDomain() throws -> MuscleGroupTrainingRecord {
        MuscleGroupTrainingRecord(
            id: id,
            userId: userId,
            sessionId: sessionId,
            muscle: try decodeEnum(Muscle.self, muscle, field: "muscle_group_training_records.muscle"),
            directSets: directSets,
            indirectSets: indirectSets,
            recordedAt: recordedAt
        )
    }
}

struct ExerciseExperienceRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "exercise_experience"

    private enum CodingKeys: String, CodingKey {
        case userId = "user_id", exerciseId = "exercise_id", level, updatedAt = "updated_at"
    }

    var userId: String
    var exerciseId: String
    var level: String
    var updatedAt: Date

    init(entry: ExerciseExperience) {
        userId = entry.userId
        exerciseId = entry.exerciseId
        level = entry.level.rawValue
        updatedAt = entry.updatedAt
    }

    func toDomain() throws -> ExerciseExperience {
        ExerciseExperience(
            userId: userId,
            exerciseId: exerciseId,
            level: try decodeEnum(Experience.self, level, field: "exercise_experience.level"),
            updatedAt: updatedAt
        )
    }
}

struct ProgressEntryRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "progress_records"

    private enum CodingKeys: String, CodingKey {
        case id, userId = "user_id", recordedAt = "recorded_at", bodyweightKg = "bodyweight_kg"
        case notes
    }

    var id: String
    var userId: String
    var recordedAt: Date
    var bodyweightKg: Double?
    var notes: String?

    init(record: ProgressRecord) {
        id = record.id
        userId = record.userId
        recordedAt = record.recordedAt
        bodyweightKg = record.bodyweightKg
        notes = record.notes
    }

    func toDomain() -> ProgressRecord {
        ProgressRecord(
            id: id,
            userId: userId,
            recordedAt: recordedAt,
            bodyweightKg: bodyweightKg,
            notes: notes
        )
    }
}

struct ReminderRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "reminder_settings"

    private enum CodingKeys: String, CodingKey {
        case userId = "user_id", enabled, workoutTime = "workout_time", days
        case restDayReminders = "rest_day_reminders", hydrationReminders = "hydration_reminders"
        case weeklyProgressReminder = "weekly_progress_reminder", scheduledIds = "scheduled_ids"
    }

    var userId: String
    var enabled: Bool
    var workoutTime: String
    var days: String
    var restDayReminders: Bool
    var hydrationReminders: Bool
    var weeklyProgressReminder: Bool
    var scheduledIds: String

    init(settings: ReminderSettings) throws {
        userId = settings.userId
        enabled = settings.enabled
        workoutTime = settings.workoutTime
        days = try RecordCoding.encodeJSON(settings.days)
        restDayReminders = settings.restDayReminders
        hydrationReminders = settings.hydrationReminders
        weeklyProgressReminder = settings.weeklyProgressReminder
        scheduledIds = try RecordCoding.encodeJSON(settings.scheduledIds)
    }

    func toDomain() throws -> ReminderSettings {
        ReminderSettings(
            userId: userId,
            enabled: enabled,
            workoutTime: workoutTime,
            days: try RecordCoding.decodeJSON([Int].self, from: days, field: "reminder_settings.days"),
            restDayReminders: restDayReminders,
            hydrationReminders: hydrationReminders,
            weeklyProgressReminder: weeklyProgressReminder,
            scheduledIds: try RecordCoding.decodeJSON([String].self, from: scheduledIds, field: "reminder_settings.scheduled_ids")
        )
    }
}

struct AppSettingRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "app_settings"

    private enum CodingKeys: String, CodingKey {
        case key, value, updatedAt = "updated_at"
    }

    var key: String
    var value: String?
    var updatedAt: Date
}
