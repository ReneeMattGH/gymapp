import Foundation

// MARK: - Enumerations

enum Experience: String, Codable, CaseIterable, Identifiable, Sendable {
    case beginner, intermediate, advanced
    var id: String { rawValue }
    var label: String {
        switch self {
        case .beginner: "Beginner"
        case .intermediate: "Intermediate"
        case .advanced: "Advanced"
        }
    }
}

enum TrainingEnvironment: String, Codable, CaseIterable, Identifiable, Sendable {
    case gym, home, both
    var id: String { rawValue }
    var label: String {
        switch self {
        case .gym: "Gym"
        case .home: "Home"
        case .both: "Both"
        }
    }
}

enum Goal: String, Codable, CaseIterable, Identifiable, Sendable {
    case strength
    case muscleDevelopment = "muscle-development"
    case endurance
    case athleticConditioning = "athletic-conditioning"
    case mobility
    case general
    case consistency

    var id: String { rawValue }
    var label: String {
        switch self {
        case .strength: "Build strength"
        case .muscleDevelopment: "Build muscle"
        case .endurance: "Improve endurance"
        case .athleticConditioning: "Athletic conditioning"
        case .mobility: "Move better"
        case .general: "General fitness"
        case .consistency: "Build consistency"
        }
    }
    var shortLabel: String {
        switch self {
        case .strength: "Strength"
        case .muscleDevelopment: "Muscle"
        case .endurance: "Endurance"
        case .athleticConditioning: "Athletic"
        case .mobility: "Mobility"
        case .general: "General"
        case .consistency: "Consistency"
        }
    }
    var icon: String {
        switch self {
        case .strength: "figure.strengthtraining.traditional"
        case .muscleDevelopment: "figure.strengthtraining.functional"
        case .endurance: "figure.run"
        case .athleticConditioning: "figure.highintensity.intervaltraining"
        case .mobility: "figure.flexibility"
        case .general: "figure.mixed.cardio"
        case .consistency: "calendar"
        }
    }
}

enum Equipment: String, Codable, CaseIterable, Identifiable, Sendable {
    case bodyweight
    case dumbbells
    case barbell
    case kettlebell
    case resistanceBand = "resistance-band"
    case cable
    case machine
    case bench
    case pullUpBar = "pull-up-bar"
    case jumpRope = "jump-rope"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .bodyweight: "Bodyweight"
        case .dumbbells: "Dumbbells"
        case .barbell: "Barbell"
        case .kettlebell: "Kettlebell"
        case .resistanceBand: "Resistance bands"
        case .cable: "Cable station"
        case .machine: "Machines"
        case .bench: "Bench"
        case .pullUpBar: "Pull-up bar"
        case .jumpRope: "Jump rope"
        }
    }
}

enum ExerciseCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case strength, conditioning, mobility
    var id: String { rawValue }
    var label: String {
        switch self {
        case .strength: "Strength"
        case .conditioning: "Conditioning"
        case .mobility: "Mobility"
        }
    }
}

enum MuscleGroup: String, Codable, CaseIterable, Identifiable, Sendable {
    case chest, back, shoulders, arms, quads, hamstrings, glutes, calves, core, hips
    case fullBody = "full-body"
    case cardio
    case mobility

    var id: String { rawValue }
    var label: String {
        switch self {
        case .chest: "Chest"
        case .back: "Back"
        case .shoulders: "Shoulders"
        case .arms: "Arms"
        case .quads: "Quads"
        case .hamstrings: "Hamstrings"
        case .glutes: "Glutes"
        case .calves: "Calves"
        case .core: "Core"
        case .hips: "Hips"
        case .fullBody: "Full body"
        case .cardio: "Cardio"
        case .mobility: "Mobility"
        }
    }
}

/// Fine-grained anatomical classification used by volume, frequency and
/// recovery analysis. Coarse `MuscleGroup` remains the presentation grouping.
enum Muscle: String, Codable, CaseIterable, Identifiable, Sendable {
    case upperChest = "upper-chest"
    case middleChest = "middle-chest"
    case lowerChest = "lower-chest"

    case lats
    case upperBack = "upper-back"
    case traps
    case rhomboids

    case frontDeltoids = "front-deltoids"
    case sideDeltoids = "side-deltoids"
    case rearDeltoids = "rear-deltoids"

    case biceps
    case triceps
    case forearms

    case quadriceps
    case hamstrings
    case glutes
    case calves
    case hipAbductors = "hip-abductors"
    case hipAdductors = "hip-adductors"
    case hipFlexors = "hip-flexors"

    case rectusAbdominis = "rectus-abdominis"
    case obliques
    case transverseAbdominis = "transverse-abdominis"
    case spinalErectors = "spinal-erectors"

    case fullBody = "full-body"
    case cardiovascular
    case mobility

    var id: String { rawValue }

    var label: String {
        switch self {
        case .upperChest: "Upper chest"
        case .middleChest: "Middle chest"
        case .lowerChest: "Lower chest"
        case .lats: "Lats"
        case .upperBack: "Upper back"
        case .traps: "Traps"
        case .rhomboids: "Rhomboids"
        case .frontDeltoids: "Front delts"
        case .sideDeltoids: "Side delts"
        case .rearDeltoids: "Rear delts"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .quadriceps: "Quadriceps"
        case .hamstrings: "Hamstrings"
        case .glutes: "Glutes"
        case .calves: "Calves"
        case .hipAbductors: "Hip abductors"
        case .hipAdductors: "Hip adductors"
        case .hipFlexors: "Hip flexors"
        case .rectusAbdominis: "Rectus abdominis"
        case .obliques: "Obliques"
        case .transverseAbdominis: "Transverse abdominis"
        case .spinalErectors: "Spinal erectors"
        case .fullBody: "Full body"
        case .cardiovascular: "Cardiovascular"
        case .mobility: "Mobility"
        }
    }

    /// Presentation and coarse-analysis grouping. Volume analysis always uses
    /// the fine muscle; the group is only for weekly summaries and UI chips.
    var group: MuscleGroup {
        switch self {
        case .upperChest, .middleChest, .lowerChest: .chest
        case .lats, .upperBack, .traps, .rhomboids: .back
        case .frontDeltoids, .sideDeltoids, .rearDeltoids: .shoulders
        case .biceps, .triceps, .forearms: .arms
        case .quadriceps: .quads
        case .hamstrings: .hamstrings
        case .glutes: .glutes
        case .calves: .calves
        case .hipAbductors, .hipAdductors, .hipFlexors: .hips
        case .rectusAbdominis, .obliques, .transverseAbdominis, .spinalErectors: .core
        case .fullBody: .fullBody
        case .cardiovascular: .cardio
        case .mobility: .mobility
        }
    }

    var isAnatomical: Bool {
        switch self {
        case .fullBody, .cardiovascular, .mobility: false
        default: true
        }
    }

    /// Search should still find "back" when the stored muscle is "lats".
    var searchTerms: [String] { [label, group.label] }

    static var anatomical: [Muscle] { allCases.filter(\.isAnatomical) }

    /// Used only when reading records written before the fine taxonomy
    /// existed. New data must always store a fine muscle.
    static func legacy(_ group: MuscleGroup) -> Muscle {
        switch group {
        case .chest: .middleChest
        case .back: .lats
        case .shoulders: .frontDeltoids
        case .arms: .biceps
        case .quads: .quadriceps
        case .hamstrings: .hamstrings
        case .glutes: .glutes
        case .calves: .calves
        case .core: .rectusAbdominis
        case .hips: .hipAbductors
        case .fullBody: .fullBody
        case .cardio: .cardiovascular
        case .mobility: .mobility
        }
    }
}

enum MovementPattern: String, Codable, CaseIterable, Sendable {
    case horizontalPush = "horizontal-push"
    case verticalPush = "vertical-push"
    case horizontalPull = "horizontal-pull"
    case verticalPull = "vertical-pull"
    case squat
    case hinge
    case lunge
    case carry
    case antiExtension = "anti-extension"
    case antiRotation = "anti-rotation"
    case lateralStability = "lateral-stability"
    case coreFlexion = "core-flexion"
    case rotation
    case elbowFlexion = "elbow-flexion"
    case elbowExtension = "elbow-extension"
    case kneeFlexion = "knee-flexion"
    case plantarFlexion = "plantar-flexion"
    case shoulderAbduction = "shoulder-abduction"
    case locomotion
    case jump
    case mobility

    var label: String {
        switch self {
        case .horizontalPush: "Horizontal push"
        case .verticalPush: "Vertical push"
        case .horizontalPull: "Horizontal pull"
        case .verticalPull: "Vertical pull"
        case .squat: "Squat"
        case .hinge: "Hinge"
        case .lunge: "Lunge"
        case .carry: "Carry"
        case .antiExtension: "Anti-extension"
        case .antiRotation: "Anti-rotation"
        case .lateralStability: "Lateral stability"
        case .coreFlexion: "Core flexion"
        case .rotation: "Rotation"
        case .elbowFlexion: "Elbow flexion"
        case .elbowExtension: "Elbow extension"
        case .kneeFlexion: "Knee flexion"
        case .plantarFlexion: "Plantar flexion"
        case .shoulderAbduction: "Shoulder abduction"
        case .locomotion: "Locomotion"
        case .jump: "Jump"
        case .mobility: "Mobility"
        }
    }
}

enum CompoundClass: String, Codable, CaseIterable, Sendable {
    case compound, isolation
    var label: String { rawValue.capitalized }
}

struct ExerciseSource: Codable, Hashable, Sendable {
    var title: String
    var publisher: String?
    var url: String?
    var note: String?
}

enum PlanStatus: String, Codable, CaseIterable, Sendable {
    case active, archived, completed
}

enum TrainingSplit: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case fullBody = "full-body"
    case upperLower = "upper-lower"
    case pushPullLegs = "push-pull-legs"
    case other

    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: "No current split"
        case .fullBody: "Full body"
        case .upperLower: "Upper / lower"
        case .pushPullLegs: "Push / pull / legs"
        case .other: "Other"
        }
    }
}

enum ExerciseDifficultyFeedback: String, Codable, CaseIterable, Identifiable, Sendable {
    case tooEasy = "too-easy"
    case appropriate
    case tooHard = "too-hard"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .tooEasy: "Too easy"
        case .appropriate: "About right"
        case .tooHard: "Too hard"
        }
    }
}

enum Difficulty: String, Codable, CaseIterable, Identifiable, Sendable {
    case beginner, intermediate, advanced
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

enum PlanSource: String, Codable, Sendable {
    case ai
    case onDevice = "on-device"
    var label: String { self == .ai ? "AI generated" : "On-device" }
}

enum SessionStatus: String, Codable, Sendable {
    case active, paused, completed, abandoned
}

enum UnitSystem: String, Codable, CaseIterable, Identifiable, Sendable {
    case kg, lb
    var id: String { rawValue }
    var label: String { self == .kg ? "Kilograms" : "Pounds" }
    var abbreviation: String { rawValue }
}

enum PlanKind: String, Codable, Sendable {
    case full, upper, lower, push, pull, legs, mobility
}

enum WorkoutRunStatus: String, Codable, Sendable {
    case active, paused
}

enum RepositoryKind: String, Sendable {
    case local, remote
}

// MARK: - Domain models

struct Profile: Codable, Equatable, Sendable {
    var id: String
    var name: String
    var age: Int?
    var heightCm: Double?
    var experience: Experience
    var environment: TrainingEnvironment
    var goals: [Goal]
    var secondaryGoals: [Goal]?
    var currentSplit: TrainingSplit?
    var limitations: String?
    /// Relative file name inside the app's profile photo directory. Local only.
    var photoPath: String? = nil
    var onboardingCompleted: Bool
    var createdAt: Date

    init(
        id: String,
        name: String,
        age: Int?,
        heightCm: Double? = nil,
        experience: Experience,
        environment: TrainingEnvironment,
        goals: [Goal],
        secondaryGoals: [Goal]? = nil,
        currentSplit: TrainingSplit? = nil,
        limitations: String?,
        photoPath: String? = nil,
        onboardingCompleted: Bool,
        createdAt: Date
    ) {
        self.id = id
        self.name = name
        self.age = age
        self.heightCm = heightCm
        self.experience = experience
        self.environment = environment
        self.goals = goals
        self.secondaryGoals = secondaryGoals
        self.currentSplit = currentSplit
        self.limitations = limitations
        self.photoPath = photoPath
        self.onboardingCompleted = onboardingCompleted
        self.createdAt = createdAt
    }
}

struct Preferences: Codable, Equatable, Sendable {
    var userId: String
    var workoutDays: [Int]
    var sessionMinutes: Int
    var equipment: [Equipment]
    var avoidExercises: [String]
    var preferredExercises: [String]?
    var reminderTime: String
    var units: UnitSystem
    /// Up to two muscle groups that get extra weekly work.
    var priorityMuscles: [MuscleGroup]?
    /// When the user said they are coming back from a break.
    var returningSince: Date?

    init(
        userId: String,
        workoutDays: [Int] = [1, 3, 5],
        sessionMinutes: Int = 45,
        equipment: [Equipment] = [.bodyweight, .dumbbells, .bench],
        avoidExercises: [String] = [],
        preferredExercises: [String]? = nil,
        reminderTime: String = "18:00",
        units: UnitSystem = .kg,
        priorityMuscles: [MuscleGroup]? = nil,
        returningSince: Date? = nil
    ) {
        self.userId = userId
        self.workoutDays = workoutDays
        self.sessionMinutes = sessionMinutes
        self.equipment = equipment
        self.avoidExercises = avoidExercises
        self.preferredExercises = preferredExercises
        self.reminderTime = reminderTime
        self.units = units
        self.priorityMuscles = priorityMuscles
        self.returningSince = returningSince
    }
}

struct Exercise: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var alternativeNames: [String]
    var category: ExerciseCategory
    var primaryMuscles: [Muscle]
    var secondaryMuscles: [Muscle]
    var equipment: [Equipment]
    var difficulty: Difficulty
    var experienceLevel: Experience
    var movementPattern: MovementPattern?
    var compoundClass: CompoundClass?
    var instructions: [String]
    var setupInstructions: [String]
    var executionSteps: [String]
    var cues: [String]
    var breathingGuidance: String?
    var mistakes: [String]
    var safetyConsiderations: [String]
    var variations: [String]
    var alternatives: [String]
    var isUnilateral: Bool
    var supportedGoals: [Goal]
    var sourceReferences: [ExerciseSource]
    var mediaURL: String?
    var isActive: Bool
    /// Where this record came from. Shown in the library so provenance is never invented.
    var source: String?

    var primaryGroups: [MuscleGroup] {
        Array(Set(primaryMuscles.map(\.group))).sorted { $0.rawValue < $1.rawValue }
    }

    var secondaryGroups: [MuscleGroup] {
        Array(Set(secondaryMuscles.map(\.group))).sorted { $0.rawValue < $1.rawValue }
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, alternativeNames, category, primaryMuscles, secondaryMuscles, equipment
        case difficulty, experienceLevel, movementPattern, compoundClass, instructions
        case setupInstructions, executionSteps, cues, breathingGuidance, mistakes
        case safetyConsiderations, variations, alternatives, isUnilateral
        case supportedGoals, sourceReferences, mediaURL, isActive, source
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        alternativeNames = try container.decodeIfPresent([String].self, forKey: .alternativeNames) ?? []
        category = try container.decode(ExerciseCategory.self, forKey: .category)
        primaryMuscles = try Self.decodeMuscles(from: container, forKey: .primaryMuscles)
        secondaryMuscles = try Self.decodeMuscles(from: container, forKey: .secondaryMuscles)
        equipment = try container.decodeIfPresent([Equipment].self, forKey: .equipment) ?? []
        difficulty = try container.decodeIfPresent(Difficulty.self, forKey: .difficulty) ?? .beginner
        experienceLevel = try container.decodeIfPresent(Experience.self, forKey: .experienceLevel) ?? Self.experience(from: difficulty)
        movementPattern = try container.decodeIfPresent(MovementPattern.self, forKey: .movementPattern)
        compoundClass = try container.decodeIfPresent(CompoundClass.self, forKey: .compoundClass)
        instructions = try container.decodeIfPresent([String].self, forKey: .instructions) ?? []
        setupInstructions = try container.decodeIfPresent([String].self, forKey: .setupInstructions) ?? []
        executionSteps = try container.decodeIfPresent([String].self, forKey: .executionSteps) ?? []
        if executionSteps.isEmpty { executionSteps = instructions }
        cues = try container.decodeIfPresent([String].self, forKey: .cues) ?? []
        breathingGuidance = try container.decodeIfPresent(String.self, forKey: .breathingGuidance)
        mistakes = try container.decodeIfPresent([String].self, forKey: .mistakes) ?? []
        safetyConsiderations = try container.decodeIfPresent([String].self, forKey: .safetyConsiderations) ?? []
        variations = try container.decodeIfPresent([String].self, forKey: .variations) ?? []
        alternatives = try container.decodeIfPresent([String].self, forKey: .alternatives) ?? []
        isUnilateral = try container.decodeIfPresent(Bool.self, forKey: .isUnilateral) ?? false
        supportedGoals = try container.decodeIfPresent([Goal].self, forKey: .supportedGoals) ?? []
        sourceReferences = try container.decodeIfPresent([ExerciseSource].self, forKey: .sourceReferences) ?? []
        mediaURL = try container.decodeIfPresent(String.self, forKey: .mediaURL)
        isActive = try container.decodeIfPresent(Bool.self, forKey: .isActive) ?? true
        source = try container.decodeIfPresent(String.self, forKey: .source)
    }

    private static func experience(from difficulty: Difficulty) -> Experience {
        switch difficulty {
        case .beginner: .beginner
        case .intermediate: .intermediate
        case .advanced: .advanced
        }
    }

    private static func decodeMuscles(
        from container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) throws -> [Muscle] {
        if let fine = try? container.decode([Muscle].self, forKey: key) {
            return fine
        }
        // Records written before the fine taxonomy stored coarse groups.
        let legacy = try container.decodeIfPresent([String].self, forKey: key) ?? []
        return legacy.compactMap { raw in
            if let muscle = Muscle(rawValue: raw) { return muscle }
            if let group = MuscleGroup(rawValue: raw) { return Muscle.legacy(group) }
            return nil
        }
    }

    init(
        id: String,
        name: String,
        alternativeNames: [String] = [],
        category: ExerciseCategory,
        primaryMuscles: [Muscle],
        secondaryMuscles: [Muscle],
        equipment: [Equipment],
        difficulty: Difficulty,
        experienceLevel: Experience? = nil,
        movementPattern: MovementPattern? = nil,
        compoundClass: CompoundClass? = nil,
        instructions: [String],
        setupInstructions: [String] = [],
        executionSteps: [String] = [],
        cues: [String],
        breathingGuidance: String? = nil,
        mistakes: [String],
        safetyConsiderations: [String] = [],
        variations: [String] = [],
        alternatives: [String],
        isUnilateral: Bool,
        supportedGoals: [Goal] = [],
        sourceReferences: [ExerciseSource] = [],
        mediaURL: String? = nil,
        isActive: Bool = true,
        source: String? = nil
    ) {
        self.id = id
        self.name = name
        self.alternativeNames = alternativeNames
        self.category = category
        self.primaryMuscles = primaryMuscles
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.difficulty = difficulty
        self.experienceLevel = experienceLevel ?? Self.experience(from: difficulty)
        self.movementPattern = movementPattern
        self.compoundClass = compoundClass
        self.instructions = instructions
        self.setupInstructions = setupInstructions
        self.executionSteps = executionSteps.isEmpty ? instructions : executionSteps
        self.cues = cues
        self.breathingGuidance = breathingGuidance
        self.mistakes = mistakes
        self.safetyConsiderations = safetyConsiderations
        self.variations = variations
        self.alternatives = alternatives
        self.isUnilateral = isUnilateral
        self.supportedGoals = supportedGoals
        self.sourceReferences = sourceReferences
        self.mediaURL = mediaURL
        self.isActive = isActive
        self.source = source
    }
}

struct WorkoutExercise: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var dayId: String
    var exerciseId: String
    var position: Int
    var sets: Int
    var repsMin: Int
    var repsMax: Int
    var restSeconds: Int
    var notes: String?
}

struct WorkoutDay: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var planId: String
    var dayIndex: Int
    var weekday: Int?
    var title: String
    var focus: [MuscleGroup]
    var estimatedMinutes: Int
    var warmup: [String]
    var cooldown: [String]
    var isRestDay: Bool
    var restNote: String?
    var exercises: [WorkoutExercise]
}

struct WorkoutPlan: Codable, Identifiable, Equatable, Sendable {
    var id: String
    var userId: String
    var name: String
    var goal: Goal
    var experience: Experience
    var daysPerWeek: Int
    var sessionMinutes: Int
    var equipment: [Equipment]
    var source: PlanSource
    var createdAt: Date
    var days: [WorkoutDay]
    /// Metadata for the generated programme. Optional so older encoded plans
    /// still decode; all newly generated and persisted plans populate them.
    var algorithmVersion: Int? = nil
    var generatedAt: Date? = nil
    var status: PlanStatus? = nil
    var startDate: Date? = nil
    var endDate: Date? = nil

    var trainingDays: [WorkoutDay] { days.filter { !$0.isRestDay } }
    var totalExercises: Int { days.reduce(0) { $0 + $1.exercises.count } }
    var planStatus: PlanStatus { status ?? .active }
    var effectiveAlgorithmVersion: Int { algorithmVersion ?? 1 }
}

struct CompletedSet: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var sessionId: String
    var workoutExerciseId: String?
    var exerciseId: String
    var setNumber: Int
    var reps: Int
    var weightKg: Double?
    var completedAt: Date
    /// Reps in reserve as reported by the user, not an estimate.
    var rir: Double? = nil
    var isWarmup: Bool? = nil

    var isWarmupSet: Bool { isWarmup ?? false }
}

struct WorkoutSession: Codable, Identifiable, Equatable, Sendable {
    var id: String
    var userId: String
    var planDayId: String?
    var title: String
    var focus: [MuscleGroup]
    var startedAt: Date
    var endedAt: Date?
    var durationSeconds: Int
    var status: SessionStatus
    var sets: [CompletedSet]
    var notes: String?
    /// Present only for sessions recorded by the camera form check. Validated
    /// reps live here instead of in `sets`, so they are never double-counted.
    var formAnalysis: FormAnalysisRecord? = nil
    /// User-reported effort on a 1–10 scale. Nil means the user did not report it.
    var perceivedExertion: Int? = nil
    var userFeedback: String? = nil
    var difficultyFeedback: ExerciseDifficultyFeedback? = nil

    var isCompleted: Bool { status == .completed && endedAt != nil }
}

struct CompletedExercise: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var sessionId: String
    var plannedExerciseId: String?
    var exerciseId: String
    var sequence: Int
    var plannedSets: Int
    var completedSets: Int
    var skipped: Bool
    var difficultyFeedback: ExerciseDifficultyFeedback?
    var notes: String?
    var completedAt: Date?
}

struct MuscleGroupTrainingRecord: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var userId: String
    var sessionId: String?
    var muscle: Muscle
    var directSets: Double
    var indirectSets: Double
    var recordedAt: Date
}

struct ExerciseExperience: Codable, Identifiable, Hashable, Sendable {
    var userId: String
    var exerciseId: String
    var level: Experience
    var updatedAt: Date

    var id: String { "\(userId):\(exerciseId)" }
}

struct ReminderSettings: Codable, Equatable, Sendable {
    var userId: String
    var enabled: Bool
    var workoutTime: String
    var days: [Int]
    var restDayReminders: Bool
    var hydrationReminders: Bool
    var weeklyProgressReminder: Bool
    var scheduledIds: [String]

    static func defaults(userId: String) -> ReminderSettings {
        ReminderSettings(
            userId: userId,
            enabled: false,
            workoutTime: "18:00",
            days: [1, 3, 5],
            restDayReminders: true,
            hydrationReminders: false,
            weeklyProgressReminder: true,
            scheduledIds: []
        )
    }
}

struct ProgressRecord: Codable, Identifiable, Equatable, Sendable {
    var id: String
    var userId: String
    var recordedAt: Date
    var bodyweightKg: Double?
    var notes: String?
}

struct AppUser: Identifiable, Equatable, Sendable {
    var id: String
    var email: String?
    /// Only meaningful for a remote account; always false for a local profile.
    var emailVerified: Bool = false
}

// MARK: - Active workout

struct ActiveRest: Codable, Hashable, Sendable {
    var endsAt: Date?
    var durationSeconds: Int
    var pausedRemaining: Int?
    var exerciseId: String

    func remaining(at date: Date) -> Int {
        if let pausedRemaining { return max(0, pausedRemaining) }
        guard let endsAt else { return 0 }
        return max(0, Int(endsAt.timeIntervalSince(date).rounded(.up)))
    }

    var isPaused: Bool { pausedRemaining != nil }
}

struct ActiveWorkout: Codable, Equatable, Sendable {
    var sessionId: String
    var userId: String
    var planDayId: String
    var planId: String
    var title: String
    var focus: [MuscleGroup]
    var warmup: [String]
    var cooldown: [String]
    var startedAt: Date
    var status: WorkoutRunStatus
    var pausedAt: Date?
    var pausedSeconds: Int
    var currentExerciseIndex: Int
    var exercises: [WorkoutExercise]
    var sets: [CompletedSet]
    var rest: ActiveRest?

    func elapsedSeconds(at date: Date) -> Int {
        var elapsed = date.timeIntervalSince(startedAt) - Double(pausedSeconds)
        if status == .paused, let pausedAt {
            elapsed -= date.timeIntervalSince(pausedAt)
        }
        return max(0, Int(elapsed.rounded(.down)))
    }

    var currentExercise: WorkoutExercise? {
        guard exercises.indices.contains(currentExerciseIndex) else { return nil }
        return exercises[currentExerciseIndex]
    }

    func sets(for exercise: WorkoutExercise) -> [CompletedSet] {
        sets.filter { $0.exerciseId == exercise.exerciseId && $0.workoutExerciseId == exercise.id }
    }

    var totalPlannedSets: Int { exercises.reduce(0) { $0 + $1.sets } }

    func allSetsComplete(for exercise: WorkoutExercise) -> Bool {
        sets(for: exercise).count >= exercise.sets
    }

    var isComplete: Bool {
        exercises.allSatisfy { allSetsComplete(for: $0) }
    }
}

// MARK: - Labels & helpers

enum Weekday {
    static let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    static func short(_ weekday: Int) -> String {
        guard (1...7).contains(weekday) else { return "—" }
        return names[weekday - 1]
    }

    static func isoWeekday(_ date: Date, calendar: Calendar = .current) -> Int {
        let component = calendar.component(.weekday, from: date)
        return component == 1 ? 7 : component - 1
    }
}

func weekdayShort(_ weekday: Int) -> String { Weekday.short(weekday) }
