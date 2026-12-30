import Foundation

// MARK: - Engine types
//
// A deterministic, rule-based programming engine. The same rules are ported to
// Kotlin in `android/.../domain/programming/`. Both implementations are pinned
// by the fixtures in `shared/programming-parity.json` and documented in
// `docs/PROGRAMMING_ENGINE.md`.

enum SlotRole: String, Sendable, Equatable {
    case primaryCompound = "primary-compound"
    case secondaryCompound = "secondary-compound"
    case accessory
    case isolation
    case core
}

struct SessionSlot: Equatable, Sendable {
    var group: MuscleGroup
    var pattern: MovementPattern?
    var role: SlotRole
    /// Optional slots are trimmed first when the session budget is small.
    var optional: Bool = false
}

struct SessionBlueprint: Equatable, Sendable {
    var kind: PlanKind
    var title: String
    var focus: [MuscleGroup]
    var purpose: String
    var slots: [SessionSlot]
}

struct ProgrammeSplit: Equatable, Sendable {
    var identifier: String
    var name: String
    var rationale: String
    var dayKinds: [PlanKind]
}

struct ProgrammePrescription: Equatable, Sendable {
    var sets: Int
    var repsMin: Int
    var repsMax: Int
    var restSeconds: Int
    /// Reps in reserve target, stored in the exercise note so it survives the
    /// existing schema without inventing an unpersisted column.
    var rir: Int
}

struct MuscleVolume: Equatable, Sendable {
    var direct: Double
    var indirect: Double
    var targetMin: Double
    var targetMax: Double

    /// `indirect` is already weighted at half a set per secondary contribution.
    var total: Double { direct + indirect }
    var isDeficient: Bool { total < targetMin }
    var isExcessive: Bool { total > targetMax }
}

struct WeeklyVolumeReport: Equatable, Sendable {
    var byGroup: [MuscleGroup: MuscleVolume]
    var notes: [String]

    var deficientGroups: [MuscleGroup] {
        byGroup.filter { $0.value.isDeficient }.keys.sorted { $0.rawValue < $1.rawValue }
    }

    var excessiveGroups: [MuscleGroup] {
        byGroup.filter { $0.value.isExcessive }.keys.sorted { $0.rawValue < $1.rawValue }
    }
}

struct ProgrammeWeekPlan: Equatable, Sendable {
    var index: Int
    var label: String
    var setAdjustment: Int
    var rirTarget: Int
    var repAdjustment: Int
    var note: String
}

struct ProgrammeBlock: Equatable, Sendable {
    var weeks: Int
    var weeks_: [ProgrammeWeekPlan]
    var deloadWeek: Int?
    var rationale: String
}

struct GeneratedProgramme: Sendable {
    var plan: WorkoutPlan
    var split: ProgrammeSplit
    var volume: WeeklyVolumeReport
    var block: ProgrammeBlock
    var issues: [PlanIssue]

    var errors: [PlanIssue] { issues.filter { $0.severity == .error } }
}

// MARK: - Group helpers

extension MuscleGroup {
    /// Groups the engine plans volume for, in display order.
    static let trainingGroups: [MuscleGroup] = [
        .chest, .back, .shoulders, .arms, .quads, .hamstrings, .glutes, .calves, .core,
    ]

    var isSmallMuscle: Bool { self == .calves || self == .arms }

    var displayOrder: Int { MuscleGroup.trainingGroups.firstIndex(of: self) ?? 99 }
}

enum ExerciseShape {
    /// Some bundled records have no `compoundClass`; infer it from the muscles
    /// and movement pattern rather than guessing randomly.
    static func isCompound(_ exercise: Exercise) -> Bool {
        if let compound = exercise.compoundClass { return compound == .compound }
        if exercise.primaryMuscles.count > 1 { return true }
        switch exercise.movementPattern {
        case .horizontalPush, .verticalPush, .horizontalPull, .verticalPull,
             .squat, .hinge, .lunge, .carry, .locomotion, .jump:
            return true
        default:
            return false
        }
    }

    /// The library marks these as compound, but they are not loaded lifts.
    static let holds: Set<String> = ["plank", "side-plank", "hollow-hold", "wall-sit"]
    static let carries: Set<String> = ["farmer-carry"]
    static let notMainLifts: Set<String> = holds.union(carries).union(["face-pull", "pallof-press", "mountain-climber"])

    static func suits(_ exercise: Exercise, role: SlotRole) -> Bool {
        switch role {
        case .primaryCompound, .secondaryCompound: !notMainLifts.contains(exercise.id)
        case .accessory, .isolation: !holds.contains(exercise.id) && !carries.contains(exercise.id)
        case .core: true
        }
    }

    /// Resistance can be added in small steps.
    static func isLoadable(_ exercise: Exercise) -> Bool {
        exercise.equipment.contains { [.barbell, .dumbbells, .machine, .cable, .kettlebell].contains($0) }
    }

    static func patternFamily(_ pattern: MovementPattern?) -> String {
        guard let pattern else { return "none" }
        switch pattern {
        case .horizontalPush, .verticalPush: return "push"
        case .horizontalPull, .verticalPull: return "pull"
        case .squat, .lunge, .kneeFlexion: return "squat"
        case .hinge, .plantarFlexion: return "hinge"
        case .shoulderAbduction, .elbowFlexion, .elbowExtension: return "isolation"
        case .antiExtension, .antiRotation, .lateralStability, .coreFlexion, .rotation: return "core"
        default: return pattern.rawValue
        }
    }
}

// MARK: - Stage 1–3: profile and goal analysis

struct TrainingProfileSummary: Equatable, Sendable {
    var trainingDays: Int
    var weekdays: [Int]
    var goal: Goal
    var secondaryGoal: Goal?
    var experience: Experience
    /// Experience used for volume and difficulty caps. Older or younger users
    /// get a conservative cap, never a more aggressive one.
    var programmingExperience: Experience
    var volumeFactor: Double
    var maxDifficulty: Difficulty
    var supervisionNote: String?
    /// Recorded history ends more than four weeks ago.
    var isReturning: Bool = false
    var priority: Set<MuscleGroup> = []

    static func make(
        profile: Profile,
        preferences: Preferences,
        sessions: [WorkoutSession] = [],
        now: Date = Date()
    ) -> TrainingProfileSummary {
        let goal = profile.goals.first ?? .general
        let secondary = profile.secondaryGoals?.first
        var experience = profile.experience

        var note: String?
        var factor = 1.0
        if let age = profile.age {
            if age >= 65 {
                if experience == .advanced { experience = .intermediate }
                factor *= 0.8
                note = "Training loads and volume start conservatively for your age. Progress only while technique and recovery hold."
            } else if age < 18 {
                if experience != .beginner { experience = .beginner }
                factor *= 0.75
                note = "Sessions are kept conservative. Train with qualified supervision and never lift to failure."
            } else if age >= 55 {
                factor *= 0.9
            }
        }
        if let limitations = profile.limitations?.trimmingCharacters(in: .whitespacesAndNewlines),
           !limitations.isEmpty {
            if experience == .advanced { experience = .intermediate }
            let filtered = !ExerciseSelectionEngine.limitationExclusions(limitations).isEmpty
                || !TrainingHistoryAnalyzer.reportedUnavailable(in: profile).isEmpty
            note = note ?? (filtered
                ? "Some movements are left out because of your recorded limitation. This is not a medical assessment. Stop anything that hurts and see a qualified professional."
                : "Elha could not filter exercises automatically for your recorded limitation. Add the movements to skip in your training profile and ask a qualified professional what is safe.")
        }

        let selected = preferences.workoutDays.filter { (1...7).contains($0) }
        let days = max(1, min(7, selected.isEmpty ? 3 : selected.count))
        let weekdays = PlanGenerator.normaliseWeekdays(preferences.workoutDays, count: days)

        let history = TrainingHistoryAnalyzer.history(sessions: sessions, trainingDays: days, now: now)
        let declared = TrainingHistoryAnalyzer.isDeclaredReturning(since: preferences.returningSince, now: now)
        let returning = history.isReturning || declared
        if returning {
            factor *= 0.7
            note = note ?? (history.isReturning
                ? "Your last recorded session was more than four weeks ago, so volume and effort start lower. Build back over two or three weeks."
                : "You said you are coming back after a break, so volume and effort start lower. Rebuild your plan after four weeks.")
        } else if history.isInconsistent {
            factor *= 0.85
        }
        let maxDifficulty: Difficulty
        switch experience {
        case .beginner: maxDifficulty = .beginner
        case .intermediate: maxDifficulty = .intermediate
        case .advanced: maxDifficulty = .advanced
        }

        return TrainingProfileSummary(
            trainingDays: days,
            weekdays: weekdays,
            goal: goal,
            secondaryGoal: secondary,
            experience: profile.experience,
            programmingExperience: experience,
            volumeFactor: factor,
            maxDifficulty: maxDifficulty,
            supervisionNote: note,
            isReturning: returning,
            priority: goal == .mobility ? [] : Set((preferences.priorityMuscles ?? [])
                .filter { MuscleGroup.trainingGroups.contains($0) }
                .prefix(2))
        )
    }
}

enum GoalStyle {
    /// Goal weights used by volume, exercise selection and prescription.
    static func volumeFactor(_ goal: Goal) -> Double {
        switch goal {
        case .muscleDevelopment: 1.0
        case .strength: 0.9
        case .general: 0.85
        case .athleticConditioning: 0.85
        case .endurance: 0.75
        case .consistency: 0.8
        case .mobility: 0.55
        }
    }

    static func isolationShare(_ goal: Goal) -> Int {
        switch goal {
        case .muscleDevelopment: 2
        case .strength: 1
        case .general: 1
        case .athleticConditioning: 1
        case .endurance: 1
        case .consistency: 1
        case .mobility: 0
        }
    }

    static func shortLabel(_ goal: Goal) -> String { goal.shortLabel }
}

// MARK: - Stage 4: split selection

enum TrainingSplitSelector {
    /// Chooses a weekly structure from availability, experience, goal and the
    /// actual weekday pattern. It never invents sessions the user did not ask
    /// for and never assigns a split that ignores recovery spacing.
    static func select(summary: TrainingProfileSummary) -> ProgrammeSplit {
        let days = summary.trainingDays
        let beginner = summary.programmingExperience == .beginner
        let goal = summary.goal

        switch days {
        case 1:
            return ProgrammeSplit(
                identifier: "full-body-1",
                name: "Full body · 1 day",
                rationale: "One session a week works best as a whole-body session: one compound for each major movement pattern, plus core work.",
                dayKinds: [.full]
            )
        case 2:
            return ProgrammeSplit(
                identifier: "full-body-2",
                name: "Full body · 2 days",
                rationale: "With two sessions, full body beats a split: every major muscle group gets trained twice a week, which is the strongest driver of progress at this frequency.",
                dayKinds: [.full, .full]
            )
        case 3:
            return ProgrammeSplit(
                identifier: "full-body-3",
                name: "Full body · 3 days",
                rationale: "Three full-body sessions give every major muscle group three weekly exposures with at least one rest day between sessions. Isolation work is added only where the goal needs it.",
                dayKinds: [.full, .full, .full]
            )
        case 4:
            return ProgrammeSplit(
                identifier: "upper-lower-4",
                name: "Upper / lower · 4 days",
                rationale: "Upper / lower alternates regions, so each muscle group is trained twice a week with two full days of recovery built into the rotation. It also keeps sessions short enough to fit a busy week.",
                dayKinds: [.upper, .lower, .upper, .lower]
            )
        case 5:
            return ProgrammeSplit(
                identifier: "upper-lower-full-5",
                name: "Upper / lower + full body · 5 days",
                rationale: "Five days fits an upper / lower rotation plus one balanced full-body session. The full-body day adds frequency without stacking the same region on back-to-back days.",
                dayKinds: [.upper, .lower, .upper, .lower, .full]
            )
        case 6:
            if beginner {
                return ProgrammeSplit(
                    identifier: "upper-lower-6",
                    name: "Upper / lower · 6 days",
                    rationale: "Six sessions is a lot for a beginner, so the engine keeps the simpler upper / lower rotation rather than a body-part split. Each region is trained three times with lighter sessions.",
                    dayKinds: [.upper, .lower, .upper, .lower, .upper, .lower]
                )
            }
            return ProgrammeSplit(
                identifier: "push-pull-legs-6",
                name: "Push / pull / legs · 6 days",
                rationale: "Six days suits a push / pull / legs rotation run twice. Each session is smaller, every muscle group is trained twice a week, and the sequence keeps pressing away from pulling.",
                dayKinds: [.push, .pull, .legs, .push, .pull, .legs]
            )
        default:
            if goal == .mobility {
                return ProgrammeSplit(
                    identifier: "full-body-mobility-7",
                    name: "Full body + mobility · 7 days",
                    rationale: "Daily availability with a mobility goal keeps six strength sessions short and adds one mobility and recovery day.",
                    dayKinds: [.full, .upper, .lower, .full, .upper, .lower, .mobility]
                )
            }
            return ProgrammeSplit(
                identifier: "push-pull-legs-7",
                name: "Push / pull / legs + recovery · 7 days",
                rationale: "Seven available days are capped at six strength sessions plus one mobility day. Training hard every single day leaves no recovery window.",
                dayKinds: [.push, .pull, .legs, .upper, .lower, .mobility, .mobility]
            )
        }
    }
}

// MARK: - Stage 5–6: session blueprints

enum SessionBlueprints {
    static let mobilityGroups: [MuscleGroup] = [.hips, .back, .shoulders]

    static func blueprint(for kind: PlanKind, variant: Int) -> SessionBlueprint {
        switch kind {
        case .full:
            let lowerFirst = variant % 2 == 0
            var slots: [SessionSlot] = lowerFirst
                ? [
                    SessionSlot(group: .quads, pattern: .squat, role: .primaryCompound),
                    SessionSlot(group: .hamstrings, pattern: .hinge, role: .primaryCompound),
                    SessionSlot(group: .chest, pattern: .horizontalPush, role: .primaryCompound),
                    SessionSlot(group: .back, pattern: .horizontalPull, role: .secondaryCompound),
                    SessionSlot(group: .core, pattern: .antiExtension, role: .core),
                    SessionSlot(group: .shoulders, pattern: .verticalPush, role: .accessory, optional: true),
                    SessionSlot(group: .arms, pattern: nil, role: .isolation, optional: true),
                    SessionSlot(group: .calves, pattern: .plantarFlexion, role: .isolation, optional: true),
                ]
                : [
                    SessionSlot(group: .back, pattern: .verticalPull, role: .primaryCompound),
                    SessionSlot(group: .quads, pattern: .squat, role: .primaryCompound),
                    SessionSlot(group: .chest, pattern: .horizontalPush, role: .secondaryCompound),
                    SessionSlot(group: .hamstrings, pattern: .hinge, role: .secondaryCompound),
                    SessionSlot(group: .shoulders, pattern: .verticalPush, role: .accessory),
                    SessionSlot(group: .core, pattern: .antiExtension, role: .core),
                    SessionSlot(group: .arms, pattern: nil, role: .isolation, optional: true),
                    SessionSlot(group: .calves, pattern: .plantarFlexion, role: .isolation, optional: true),
                ]
            return SessionBlueprint(
                kind: .full,
                title: lowerFirst ? "Full body · Squat focus" : "Full body · Pull focus",
                focus: [.quads, .hamstrings, .chest, .back, .shoulders, .core],
                purpose: lowerFirst
                    ? "Lower-body compounds first, then push and pull, so the largest movements get your freshest sets."
                    : "A pulling compound opens the session, then a squat, a press and a hinge cover every pattern in one visit.",
                slots: slots
            )
        case .upper:
            return SessionBlueprint(
                kind: .upper,
                title: "Upper body",
                focus: [.chest, .back, .shoulders, .arms, .core],
                purpose: "Balanced pressing and pulling so the shoulders stay healthy and every upper-body muscle gets direct work.",
                slots: [
                    SessionSlot(group: .chest, pattern: .horizontalPush, role: .primaryCompound),
                    SessionSlot(group: .back, pattern: .verticalPull, role: .primaryCompound),
                    SessionSlot(group: .back, pattern: .horizontalPull, role: .secondaryCompound),
                    SessionSlot(group: .shoulders, pattern: .verticalPush, role: .accessory),
                    SessionSlot(group: .shoulders, pattern: .shoulderAbduction, role: .isolation, optional: true),
                    SessionSlot(group: .arms, pattern: nil, role: .isolation, optional: true),
                    SessionSlot(group: .core, pattern: .antiExtension, role: .core),
                ]
            )
        case .lower:
            return SessionBlueprint(
                kind: .lower,
                title: "Lower body",
                focus: [.quads, .hamstrings, .glutes, .calves, .core],
                purpose: "A squat and a hinge cover the two main lower-body patterns, then single-leg, calf and core work finish the session.",
                slots: [
                    SessionSlot(group: .quads, pattern: .squat, role: .primaryCompound),
                    SessionSlot(group: .hamstrings, pattern: .hinge, role: .primaryCompound),
                    SessionSlot(group: .glutes, pattern: .lunge, role: .accessory),
                    SessionSlot(group: .hamstrings, pattern: .kneeFlexion, role: .isolation, optional: true),
                    SessionSlot(group: .calves, pattern: .plantarFlexion, role: .isolation, optional: true),
                    SessionSlot(group: .core, pattern: .antiRotation, role: .core),
                ]
            )
        case .push:
            return SessionBlueprint(
                kind: .push,
                title: "Push",
                focus: [.chest, .shoulders, .arms, .core],
                purpose: "Horizontal and vertical pressing with direct deltoid and triceps work, and no pulling overlap from the previous day.",
                slots: [
                    SessionSlot(group: .chest, pattern: .horizontalPush, role: .primaryCompound),
                    SessionSlot(group: .shoulders, pattern: .verticalPush, role: .primaryCompound),
                    SessionSlot(group: .chest, pattern: .horizontalPush, role: .accessory, optional: true),
                    SessionSlot(group: .shoulders, pattern: .shoulderAbduction, role: .isolation, optional: true),
                    SessionSlot(group: .arms, pattern: .elbowExtension, role: .isolation),
                    SessionSlot(group: .core, pattern: .antiExtension, role: .core),
                ]
            )
        case .pull:
            return SessionBlueprint(
                kind: .pull,
                title: "Pull",
                focus: [.back, .shoulders, .arms, .core],
                purpose: "Vertical and horizontal pulling for the whole back, plus rear deltoids, biceps and core.",
                slots: [
                    SessionSlot(group: .back, pattern: .verticalPull, role: .primaryCompound),
                    SessionSlot(group: .back, pattern: .horizontalPull, role: .primaryCompound),
                    SessionSlot(group: .back, pattern: .horizontalPull, role: .secondaryCompound, optional: true),
                    SessionSlot(group: .shoulders, pattern: .shoulderAbduction, role: .isolation, optional: true),
                    SessionSlot(group: .arms, pattern: .elbowFlexion, role: .isolation),
                    SessionSlot(group: .core, pattern: .antiRotation, role: .core),
                ]
            )
        case .legs:
            return SessionBlueprint(
                kind: .legs,
                title: "Legs",
                focus: [.quads, .hamstrings, .glutes, .calves, .core],
                purpose: "A squat and hinge lead, then single-leg, hamstring, calf and core work cover the rest without repeating a pattern.",
                slots: [
                    SessionSlot(group: .quads, pattern: .squat, role: .primaryCompound),
                    SessionSlot(group: .glutes, pattern: .hinge, role: .primaryCompound),
                    SessionSlot(group: .quads, pattern: .lunge, role: .accessory),
                    SessionSlot(group: .hamstrings, pattern: .kneeFlexion, role: .isolation),
                    SessionSlot(group: .calves, pattern: .plantarFlexion, role: .isolation, optional: true),
                    SessionSlot(group: .core, pattern: .antiExtension, role: .core),
                ]
            )
        case .mobility:
            return SessionBlueprint(
                kind: .mobility,
                title: "Mobility & recovery",
                focus: [.hips, .back, .shoulders],
                purpose: "Gentle mobility and easy movement. This day supports recovery instead of adding training stress.",
                slots: [
                    SessionSlot(group: .hips, pattern: .mobility, role: .accessory),
                    SessionSlot(group: .back, pattern: .mobility, role: .accessory),
                    SessionSlot(group: .shoulders, pattern: .mobility, role: .accessory),
                    SessionSlot(group: .hamstrings, pattern: .mobility, role: .accessory, optional: true),
                ]
            )
        }
    }

    static func warmup(_ kind: PlanKind) -> [String] {
        if kind == .mobility {
            return [
                "2–3 minutes of easy walking or gentle marching",
                "Move through each mobility drill slowly; stay well below pain",
            ]
        }
        let lower = kind == .lower || kind == .legs
        let upper = kind == .upper || kind == .push || kind == .pull
        return [
            "5 minutes of easy cardio — walk, bike, or row",
            lower ? "10 leg swings each side and 10 bodyweight squats" : "10 arm circles each direction and 10 shoulder rolls",
            upper ? "One light set of your first exercise" : "10 slow hip hinges and 10 glute bridges",
        ]
    }

    static func cooldown(_ kind: PlanKind) -> [String] {
        if kind == .mobility {
            return [
                "Finish with 3 slow breaths in a comfortable seated position",
                "Drink some water and note how your body feels",
            ]
        }
        return [
            "3–5 minutes of easy walking to bring your heart rate down",
            kind == .lower || kind == .legs
                ? "Hold a gentle hamstring and hip flexor stretch for 30 seconds each side"
                : "Hold a gentle chest and lat stretch for 30 seconds each side",
            "Take a few slow breaths and note your effort for next time",
        ]
    }
}

// MARK: - Stage 7: exercise selection

struct SelectionContext {
    var summary: TrainingProfileSummary
    var profile: Profile
    var preferences: Preferences
    var catalog: [Exercise]
    var weekUsage: [String: Int]
    var recentUsage: Set<String>
    var avoided: Set<String>
    /// Weekly direct-set caps per muscle group, from the volume model. The
    /// selector stops adding work for a group that is already at its cap.
    var volumeCaps: [MuscleGroup: Double] = [:]
    var weeklySets: [MuscleGroup: Double] = [:]

    init(profile: Profile, preferences: Preferences, summary: TrainingProfileSummary, catalog: [Exercise], recentUsage: Set<String> = []) {
        self.summary = summary
        self.profile = profile
        self.preferences = preferences
        self.catalog = catalog
        self.weekUsage = [:]
        self.recentUsage = recentUsage
        var avoided = Set(preferences.avoidExercises)
        avoided.formUnion(TrainingHistoryAnalyzer.reportedUnavailable(in: profile))
        self.avoided = avoided
    }
}

enum ExerciseSelectionEngine {
    static func allowedDifficulties(_ experience: Experience) -> Set<Difficulty> {
        switch experience {
        case .beginner: [.beginner]
        case .intermediate: [.beginner, .intermediate]
        case .advanced: [.beginner, .intermediate, .advanced]
        }
    }

    /// Records whose equipment list means "any one of these".
    static let anyEquipment: Set<String> = [
        "goblet-squat", "romanian-deadlift", "face-pull", "pallof-press",
        "lat-pulldown", "seated-cable-row", "farmer-carry",
    ]
    /// Listed equipment that only adds load or comfort and is not required.
    static let optionalEquipment: [String: Set<Equipment>] = [
        "split-squat": [.dumbbells], "walking-lunge": [.dumbbells], "standing-calf-raise": [.dumbbells],
        "step-up": [.dumbbells], "hip-thrust": [.barbell], "glute-bridge": [.bench],
    ]

    static func isAvailable(_ exercise: Exercise, equipment: [Equipment]) -> Bool {
        let optional = optionalEquipment[exercise.id] ?? []
        let required = exercise.equipment.filter { $0 != .bodyweight && !optional.contains($0) }
        if anyEquipment.contains(exercise.id) {
            return required.isEmpty || required.contains { equipment.contains($0) }
        }
        return required.allSatisfy { equipment.contains($0) }
    }

    /// Exercises the record says to avoid for a stated limitation. The keyword
    /// list is deliberately small: it only removes high-risk patterns, it never
    /// diagnoses anything.
    static func describesProblem(_ text: String) -> Bool {
        ["pain", "injur", "hurt", "operat", "surgery", "sore", "discomfort", "strain", "sprain", "torn", "tear", "arthritis"]
            .contains { text.contains($0) }
    }

    static func limitationExclusions(_ limitations: String?) -> Set<MovementPattern> {
        guard let text = limitations?.lowercased(), !text.isEmpty else { return [] }
        var excluded = Set<MovementPattern>()
        let jointWords: [(String, [MovementPattern])] = [
            ("knee", [.jump]),
            ("shoulder", [.verticalPush]),
            ("ankle", [.jump, .plantarFlexion]),
        ]
        guard describesProblem(text) else { return [] }
        for (word, patterns) in jointWords where text.contains(word) {
            excluded.formUnion(patterns)
        }
        return excluded
    }

    static func pick(
        slot: SessionSlot,
        context: inout SelectionContext,
        usedToday: Set<String>,
        patternsToday: Set<MovementPattern>,
        groupsToday: [MuscleGroup: Int],
        maxExerciseCount: Int
    ) -> Exercise? {
        let allowed = allowedDifficulties(context.summary.programmingExperience)
        let excludedPatterns = limitationExclusions(context.profile.limitations)
        let category: ExerciseCategory = slot.pattern == .mobility ? .mobility : .strength
        let goal = context.summary.goal
        let group = slot.group

        func eligible(_ exercise: Exercise) -> Bool {
            guard exercise.isActive else { return false }
            guard exercise.category == category else { return false }
            guard allowed.contains(exercise.difficulty) else { return false }
            guard isAvailable(exercise, equipment: context.preferences.equipment) else { return false }
            guard !context.avoided.contains(exercise.id) else { return false }
            guard !usedToday.contains(exercise.id) else { return false }
            if let pattern = exercise.movementPattern, excludedPatterns.contains(pattern) { return false }
            if category == .mobility { return true }
            guard ExerciseShape.suits(exercise, role: slot.role) else { return false }
            // Volume guard: never stack a muscle group far past its weekly cap.
            for primary in exercise.primaryGroups {
                let projected = context.weeklySets[primary] ?? 0
                // Leave headroom for at least a two-set prescription so a single
                // pick cannot overshoot the cap.
                if projected + 2 >= (context.volumeCaps[primary] ?? .infinity) { return false }
            }
            return exercise.primaryGroups.contains(group)
                || exercise.secondaryGroups.contains(group)
                || group == .fullBody
        }

        func score(_ exercise: Exercise) -> Int {
            var value = 100
            let primaryHit = exercise.primaryGroups.contains(group)
            value += primaryHit ? 30 : 5

            if let pattern = slot.pattern {
                if exercise.movementPattern == pattern {
                    value += 25
                } else if ExerciseShape.patternFamily(exercise.movementPattern) == ExerciseShape.patternFamily(pattern) {
                    value += 10
                } else {
                    value -= 12
                }
            }

            switch slot.role {
            case .primaryCompound, .secondaryCompound:
                value += ExerciseShape.isCompound(exercise) ? 18 : -30
            case .isolation:
                value += ExerciseShape.isCompound(exercise) ? -18 : 16
            case .accessory:
                value += ExerciseShape.isCompound(exercise) ? 8 : 2
            case .core:
                value += group == .core ? 8 : 0
            }

            if exercise.supportedGoals.contains(goal) { value += 8 }
            if exercise.experienceLevel == context.profile.experience { value += 6 }
            if exercise.experienceLevel == context.summary.programmingExperience { value += 4 }
            if context.preferences.preferredExercises?.contains(exercise.id) == true { value += 20 }

            let weekCount = context.weekUsage[exercise.id] ?? 0
            value -= weekCount * 22
            // Keep the lifts already being trained so progress can be measured.
            if context.recentUsage.contains(exercise.id) { value += 18 }
            if slot.role == .primaryCompound || slot.role == .secondaryCompound,
               goal == .strength || goal == .muscleDevelopment || goal == .general,
               ExerciseShape.isLoadable(exercise) {
                value += context.summary.programmingExperience == .beginner ? 10 : 20
                if goal == .strength && exercise.equipment.contains(.barbell) { value += 8 }
            }
            if ExerciseShape.holds.contains(exercise.id) { value -= 30 }
            if let secondary = context.summary.secondaryGoal, exercise.supportedGoals.contains(secondary) { value += 4 }

            if let pattern = exercise.movementPattern, patternsToday.contains(pattern) { value -= 40 }
            if exercise.primaryGroups.contains(where: { (groupsToday[$0] ?? 0) >= 2 }) { value -= 12 }
            if exercise.primaryGroups.contains(.core) && groupsToday[.core] != nil { value -= 35 }
            if context.summary.experience == .beginner && ExerciseShape.isCompound(exercise) { value += 5 }
            return value
        }

        let candidates = context.catalog
            .filter(eligible)
            .map { (exercise: $0, score: score($0)) }
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                // Deterministic tie-break that does not depend on catalog order.
                return lhs.exercise.id < rhs.exercise.id
            }

        guard let best = candidates.first else { return nil }
        context.weekUsage[best.exercise.id, default: 0] += 1
        return best.exercise
    }

    /// Last-resort choice when no exercise matches a slot's group and pattern.
    /// It still respects equipment, difficulty, the avoid list and duplicates.
    static func fallbackPick(
        slot: SessionSlot,
        focus: [MuscleGroup],
        context: SelectionContext,
        usedToday: Set<String>,
        respectCaps: Bool
    ) -> Exercise? {
        let allowed = allowedDifficulties(context.summary.programmingExperience)
        let excluded = limitationExclusions(context.profile.limitations)
        return context.catalog
            .filter { exercise in
                exercise.isActive
                    && exercise.category == (slot.pattern == .mobility ? .mobility : .strength)
                    && (slot.pattern == .mobility || !Set(exercise.primaryGroups).isDisjoint(with: focus))
                    && ExerciseShape.suits(exercise, role: slot.role)
                    && (!respectCaps || slot.pattern == .mobility || exercise.primaryGroups.allSatisfy { group in
                        (context.weeklySets[group] ?? 0) + 2 < (context.volumeCaps[group] ?? .infinity)
                    })
                    && allowed.contains(exercise.difficulty)
                    && isAvailable(exercise, equipment: context.preferences.equipment)
                    && !context.avoided.contains(exercise.id)
                    && !usedToday.contains(exercise.id)
                    && !(exercise.movementPattern.map { excluded.contains($0) } ?? false)
            }
            .sorted { lhs, rhs in
                if ExerciseShape.isCompound(lhs) != ExerciseShape.isCompound(rhs) {
                    return ExerciseShape.isCompound(lhs)
                }
                return lhs.id < rhs.id
            }
            .first
    }

    /// Substitute an exercise while keeping the same movement pattern and
    /// primary muscle group, and while respecting equipment and the avoid list.
    static func substitute(
        for exercise: Exercise,
        context: SelectionContext,
        excluding: Set<String>
    ) -> Exercise? {
        let allowed = allowedDifficulties(context.summary.programmingExperience)
        let banned = limitationExclusions(context.profile.limitations)
        let candidates = context.catalog.filter { candidate in
            candidate.id != exercise.id
                && !excluding.contains(candidate.id)
                && !context.avoided.contains(candidate.id)
                && candidate.isActive
                && candidate.category == exercise.category
                && allowed.contains(candidate.difficulty)
                && isAvailable(candidate, equipment: context.preferences.equipment)
                && !Set(candidate.primaryGroups).isDisjoint(with: Set(exercise.primaryGroups))
                && (exercise.movementPattern == nil
                    || ExerciseShape.patternFamily(candidate.movementPattern) == ExerciseShape.patternFamily(exercise.movementPattern))
                && !(candidate.movementPattern.map { banned.contains($0) } ?? false)
        }
        return candidates.sorted { lhs, rhs in
            let lhsSame = lhs.movementPattern == exercise.movementPattern ? 1 : 0
            let rhsSame = rhs.movementPattern == exercise.movementPattern ? 1 : 0
            if lhsSame != rhsSame { return lhsSame > rhsSame }
            let lhsCompound = ExerciseShape.isCompound(lhs) == ExerciseShape.isCompound(exercise) ? 1 : 0
            let rhsCompound = ExerciseShape.isCompound(rhs) == ExerciseShape.isCompound(exercise) ? 1 : 0
            if lhsCompound != rhsCompound { return lhsCompound > rhsCompound }
            return lhs.id < rhs.id
        }.first
    }
}

// MARK: - Stage 8: prescription

enum PrescriptionRules {
    static func slotBudget(minutes: Int, experience: Experience) -> Int {
        var count: Int
        switch minutes {
        case ..<20: count = 2
        case ..<30: count = 3
        case ..<45: count = 4
        case ..<60: count = 5
        case ..<80: count = 6
        default: count = 7
        }
        count = min(count, maxExercises(experience))
        return max(2, count)
    }

    /// Weekly volume stays sustainable by capping exercises per session, not
    /// just by the clock.
    static func maxExercises(_ experience: Experience) -> Int {
        switch experience {
        case .beginner: 4
        case .intermediate: 5
        case .advanced: 6
        }
    }

    static func prescription(
        role: SlotRole,
        group: MuscleGroup,
        goal: Goal,
        experience: Experience
    ) -> ProgrammePrescription {
        var sets: Int
        var reps: (Int, Int)
        var rest: Int
        var rir: Int

        switch (goal, role) {
        case (.strength, .primaryCompound), (.strength, .secondaryCompound):
            sets = experience == .advanced ? 4 : 3
            reps = experience == .beginner ? (6, 8) : (4, 6)
            rest = 150
            rir = experience == .beginner ? 3 : 2
        case (.strength, _):
            sets = 2
            reps = (8, 12)
            rest = 90
            rir = 2
        case (.muscleDevelopment, .primaryCompound), (.muscleDevelopment, .secondaryCompound):
            sets = experience == .beginner ? 3 : 4
            reps = (6, 10)
            rest = 120
            rir = experience == .beginner ? 2 : 1
        case (.muscleDevelopment, _):
            sets = experience == .beginner ? 2 : 3
            reps = (10, 15)
            rest = 75
            rir = 1
        case (.endurance, _):
            sets = 2
            reps = (12, 20)
            rest = 45
            rir = 3
        case (.athleticConditioning, _):
            sets = experience == .beginner ? 2 : 3
            reps = (8, 15)
            rest = 60
            rir = 2
        case (.mobility, _):
            sets = 2
            reps = (5, 8)
            rest = 30
            rir = 4
        case (_, .core):
            sets = 3
            reps = (10, 15)
            rest = 45
            rir = 2
        case (_, .isolation):
            sets = experience == .beginner ? 2 : 3
            reps = (10, 15)
            rest = 60
            rir = 1
        case (_, .accessory):
            sets = 3
            reps = (8, 12)
            rest = 75
            rir = 2
        case (_, .primaryCompound), (_, .secondaryCompound):
            sets = experience == .beginner ? 3 : (experience == .advanced ? 4 : 3)
            reps = (8, 12)
            rest = 90
            rir = 2
        }

        if group.isSmallMuscle { sets = min(sets, 3) }
        if experience == .beginner { sets = min(sets, 3) }
        return ProgrammePrescription(sets: max(2, min(5, sets)), repsMin: reps.0, repsMax: reps.1, restSeconds: rest, rir: rir)
    }

    static func workSeconds(repsMax: Int) -> Int { max(20, repsMax * 3) }

    static func estimatedSeconds(exercises: [(prescription: ProgrammePrescription, role: SlotRole)]) -> Int {
        let warmup = 480
        let cooldown = 240
        let transitions = 60 * max(0, exercises.count - 1)
        let work = exercises.reduce(0) { total, item in
            let perSet = workSeconds(repsMax: item.prescription.repsMax) + item.prescription.restSeconds
            // The final set does not need a full rest before the next exercise.
            return total + item.prescription.sets * perSet - item.prescription.restSeconds
        }
        return warmup + work + transitions + cooldown
    }

    static func estimatedMinutes(exercises: [(prescription: ProgrammePrescription, role: SlotRole)]) -> Int {
        max(10, Int((Double(estimatedSeconds(exercises: exercises)) / 60.0).rounded()))
    }
}

// MARK: - Stage 9: weekly volume

enum VolumeModel {
    static func target(
        group: MuscleGroup,
        experience: Experience,
        goal: Goal,
        volumeFactor: Double,
        priority: Bool = false
    ) -> (min: Double, max: Double) {
        let base: (Double, Double)
        switch experience {
        case .beginner: base = (8, 14)
        case .intermediate: base = (10, 18)
        case .advanced: base = (12, 22)
        }
        var factor = GoalStyle.volumeFactor(goal) * volumeFactor
        if group.isSmallMuscle { factor *= 0.7 }
        if priority { factor *= 1.25 }
        let minimum = max(3, (base.0 * factor).rounded())
        let maximum = max(minimum + 4, min(26, (base.1 * factor).rounded()))
        return (minimum, maximum)
    }

    static func weeklyReport(
        days: [WorkoutDay],
        catalog: [Exercise],
        summary: TrainingProfileSummary
    ) -> WeeklyVolumeReport {
        let byID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var direct: [MuscleGroup: Double] = [:]
        var indirect: [MuscleGroup: Double] = [:]

        for day in days where !day.isRestDay {
            for item in day.exercises {
                guard let exercise = byID[item.exerciseId] else { continue }
                let sets = Double(item.sets)
                for group in Set(exercise.primaryGroups) {
                    direct[group, default: 0] += sets
                }
                // One fractional contribution per group, not per muscle within
                // the group, so a wide secondary list cannot inflate volume.
                for group in Set(exercise.secondaryMuscles.map(\.group))
                where !exercise.primaryGroups.contains(group) {
                    indirect[group, default: 0] += sets * 0.5
                }
            }
        }

        var report: [MuscleGroup: MuscleVolume] = [:]
        for group in MuscleGroup.trainingGroups {
            let target = target(
                group: group,
                experience: summary.programmingExperience,
                goal: summary.goal,
                volumeFactor: summary.volumeFactor,
                priority: summary.priority.contains(group)
            )
            report[group] = MuscleVolume(
                direct: direct[group] ?? 0,
                indirect: indirect[group] ?? 0,
                targetMin: target.min,
                targetMax: target.max
            )
        }
        return WeeklyVolumeReport(byGroup: report, notes: [])
    }

    /// Direct sets per group on one day, used by recovery checks.
    static func dayGroups(_ day: WorkoutDay, catalog: [Exercise]) -> [MuscleGroup: Double] {
        let byID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var result: [MuscleGroup: Double] = [:]
        for item in day.exercises {
            guard let exercise = byID[item.exerciseId] else { continue }
            let sets = Double(item.sets)
            for group in Set(exercise.primaryGroups) where group != .fullBody {
                result[group, default: 0] += sets
            }
            // Heavy secondary involvement on the same day counts at half weight.
            for group in Set(exercise.secondaryMuscles.map(\.group)) {
                guard group != .fullBody, !exercise.primaryGroups.contains(group) else { continue }
                result[group, default: 0] += sets * 0.5
            }
        }
        return result
    }
}

// MARK: - Stage 10: recovery

enum RecoveryModel {
    /// Only large muscle groups drive the consecutive-day rule. Core, calves
    /// and arms tolerate frequent, low-fatigue work.
    static let majorGroups: Set<MuscleGroup> = [.chest, .back, .shoulders, .quads, .hamstrings, .glutes]
    /// Weighted sets on one day that count as a demanding stimulus.
    static let heavyThreshold: Double = 12
    static let moderateThreshold: Double = 8

    struct Conflict: Equatable, Sendable {
        var group: MuscleGroup
        var firstDay: Int
        var secondDay: Int
        var firstSets: Double
        var secondSets: Double
    }

    /// Consecutive calendar days are compared. The weekly schedule repeats, so
    /// Sunday → Monday is also a consecutive pair.
    static func conflicts(days: [WorkoutDay], catalog: [Exercise]) -> [Conflict] {
        let training = days.filter { !$0.isRestDay }.sorted { $0.dayIndex < $1.dayIndex }
        guard training.count > 1 else { return [] }
        var perDay: [(Int, [MuscleGroup: Double])] = training.map { ($0.weekday ?? $0.dayIndex + 1, VolumeModel.dayGroups($0, catalog: catalog)) }

        var result: [Conflict] = []
        for index in perDay.indices {
            let next = (index + 1) % perDay.count
            let (dayA, groupsA) = perDay[index]
            let (dayB, groupsB) = perDay[next]
            guard dayB == dayA + 1 || (dayA == 7 && dayB == 1) else { continue }
            for (group, setsA) in groupsA.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
                guard majorGroups.contains(group), let setsB = groupsB[group] else { continue }
                if setsA >= moderateThreshold && setsB >= moderateThreshold {
                    result.append(Conflict(group: group, firstDay: dayA, secondDay: dayB, firstSets: setsA, secondSets: setsB))
                }
            }
        }
        return result
    }

    static func summary(_ conflicts: [Conflict]) -> [String] {
        conflicts.map {
            "\($0.group.label) is trained hard on two days in a row (day \($0.firstDay) and day \($0.secondDay))."
        }
    }
}
