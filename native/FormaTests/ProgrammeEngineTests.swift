import XCTest
@testable import Forma

/// Scenario tests for the workout programming engine. Inputs are fixed; no
/// random values are used anywhere. The parity fixtures are shared with the
/// Android suite so both platforms produce the same structure.
final class ProgrammeEngineTests: XCTestCase {
    // MARK: Helpers

    private func profile(
        experience: Experience = .beginner,
        goals: [Goal] = [.general],
        secondary: [Goal]? = nil,
        age: Int? = 30,
        limitations: String? = nil
    ) -> Profile {
        Profile(
            id: "user-1",
            name: "Test",
            age: age,
            experience: experience,
            environment: .gym,
            goals: goals,
            secondaryGoals: secondary,
            limitations: limitations,
            onboardingCompleted: true,
            createdAt: Date(timeIntervalSince1970: 0)
        )
    }

    private func preferences(
        days: [Int] = [1, 3, 5],
        minutes: Int = 45,
        equipment: [Equipment] = [.bodyweight, .dumbbells, .bench],
        avoid: [String] = []
    ) -> Preferences {
        Preferences(userId: "user-1", workoutDays: days, sessionMinutes: minutes, equipment: equipment, avoidExercises: avoid)
    }

    private var fullGym: [Equipment] {
        [.bodyweight, .dumbbells, .barbell, .kettlebell, .resistanceBand, .cable, .machine, .bench, .pullUpBar, .jumpRope]
    }

    private func build(
        _ profile: Profile,
        _ preferences: Preferences,
        catalog: [Exercise] = ExerciseCatalog.all,
        sessions: [WorkoutSession] = [],
        now: Date = Date(timeIntervalSince1970: 1_797_000_000)
    ) -> GeneratedProgramme? {
        ProgrammeEngine.build(
            userId: profile.id,
            profile: profile,
            preferences: preferences,
            catalog: catalog,
            sessions: sessions,
            now: now
        )
    }

    private func completedSession(
        id: String,
        daysAgo: Int,
        exerciseId: String,
        sets: [(reps: Int, weight: Double?)],
        now: Date = Date(timeIntervalSince1970: 1_797_000_000)
    ) -> WorkoutSession {
        let date = now.addingTimeInterval(-Double(daysAgo) * 86_400)
        return WorkoutSession(
            id: id,
            userId: "user-1",
            planDayId: nil,
            title: "Test session",
            focus: [],
            startedAt: date,
            endedAt: date.addingTimeInterval(2_400),
            durationSeconds: 2_400,
            status: .completed,
            sets: sets.enumerated().map { index, set in
                CompletedSet(
                    id: "\(id)-set-\(index)",
                    sessionId: id,
                    workoutExerciseId: nil,
                    exerciseId: exerciseId,
                    setNumber: index + 1,
                    reps: set.reps,
                    weightKg: set.weight,
                    completedAt: date.addingTimeInterval(Double(index) * 120),
                    rir: 2,
                    isWarmup: false
                )
            },
            notes: nil
        )
    }

    private func plan(
        trainingWeekdays: [Int],
        exercisesPerDay: [WorkoutExercise],
        catalog: [Exercise],
        durations: [Int]
    ) -> WorkoutPlan {
        let days = (1...7).map { weekday -> WorkoutDay in
            guard let index = trainingWeekdays.firstIndex(of: weekday) else {
                return WorkoutDay(
                    id: "day-\(weekday)", planId: "plan-1", dayIndex: weekday - 1, weekday: weekday,
                    title: "Recovery", focus: [], estimatedMinutes: 0, warmup: [], cooldown: [],
                    isRestDay: true, restNote: "Rest", exercises: []
                )
            }
            return WorkoutDay(
                id: "day-\(weekday)", planId: "plan-1", dayIndex: weekday - 1, weekday: weekday,
                title: "Training", focus: [], estimatedMinutes: durations[min(index, durations.count - 1)],
                warmup: [], cooldown: [], isRestDay: false, restNote: nil, exercises: exercisesPerDay
            )
        }
        return WorkoutPlan(
            id: "plan-1", userId: "user-1", name: "Test", goal: .general, experience: .beginner,
            daysPerWeek: trainingWeekdays.count, sessionMinutes: 45,
            equipment: [.bodyweight], source: .onDevice, createdAt: Date(), days: days
        )
    }

    // MARK: Parity fixtures

    private struct FixtureScenario: Decodable {
        var name: String
        var experience: String
        var goals: [String]
        var weekdays: [Int]
        var minutes: Int
        var equipment: [String]
        var expectedSplit: String
        var expectedDayKinds: [String]
    }

    private struct FixtureFile: Decodable {
        var algorithmVersion: Int
        var scenarios: [FixtureScenario]
    }

    private func loadFixtures() throws -> FixtureFile {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("../../shared/programming-parity.json")
            .standardizedFileURL
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(FixtureFile.self, from: data)
    }

    private func experience(_ raw: String) -> Experience {
        Experience(rawValue: raw) ?? .beginner
    }

    private func equipment(_ raw: String) -> Equipment {
        Equipment(rawValue: raw) ?? .bodyweight
    }

    func testSharedParityFixturesProduceTheSameStructureOnBothPlatforms() throws {
        let fixtures = try loadFixtures()
        XCTAssertEqual(fixtures.algorithmVersion, ProgrammeEngine.algorithmVersion)
        XCTAssertFalse(fixtures.scenarios.isEmpty)

        for scenario in fixtures.scenarios {
            let userProfile = profile(
                experience: experience(scenario.experience),
                goals: scenario.goals.compactMap { Goal(rawValue: $0) }
            )
            let prefs = preferences(
                days: scenario.weekdays,
                minutes: scenario.minutes,
                equipment: scenario.equipment.map { equipment($0) }
            )
            guard let programme = build(userProfile, prefs) else {
                XCTFail("\(scenario.name): the engine returned no programme")
                continue
            }
            XCTAssertTrue(
                programme.errors.isEmpty,
                "\(scenario.name): \(programme.errors.map(\.message))"
            )
            XCTAssertEqual(programme.split.identifier, scenario.expectedSplit, scenario.name)
            XCTAssertEqual(
                programme.split.dayKinds.map(\.rawValue),
                scenario.expectedDayKinds,
                scenario.name
            )
            XCTAssertEqual(
                programme.plan.trainingDays.compactMap(\.weekday),
                scenario.weekdays.sorted(),
                "\(scenario.name): the plan must use the selected weekdays exactly"
            )
        }
    }

    // MARK: Split selection

    func testSplitSelectionFollowsAvailabilityAndExperience() {
        func splitID(days: [Int], experience: Experience) -> String {
            let prefs = preferences(days: days)
            return build(profile(experience: experience), prefs)?.split.identifier ?? "none"
        }

        XCTAssertEqual(splitID(days: [1, 4], experience: .beginner), "full-body-2")
        XCTAssertEqual(splitID(days: [1, 3, 5], experience: .beginner), "full-body-3")
        XCTAssertEqual(splitID(days: [1, 2, 4, 5], experience: .intermediate), "upper-lower-4")
        XCTAssertEqual(splitID(days: [1, 2, 4, 5, 6], experience: .advanced), "upper-lower-full-5")
        XCTAssertEqual(splitID(days: [1, 2, 3, 4, 5, 6], experience: .beginner), "upper-lower-6")
        XCTAssertEqual(splitID(days: [1, 2, 3, 4, 5, 6], experience: .advanced), "push-pull-legs-6")
        XCTAssertEqual(splitID(days: [1, 2, 3, 4, 5, 6, 7], experience: .advanced), "push-pull-legs-7")
    }

    func testEverySplitExplainsItself() {
        for days in 1...7 {
            let weekdays = Array(1...days)
            guard let programme = build(profile(), preferences(days: weekdays, minutes: 45)) else {
                XCTFail("No programme for \(days) days")
                continue
            }
            XCTAssertFalse(programme.split.rationale.isEmpty, "\(days) days")
            XCTAssertFalse(programme.split.name.isEmpty)
            XCTAssertEqual(programme.split.dayKinds.count, programme.plan.trainingDays.count)
        }
    }

    func testSelectedWeekdaysAreNeverInventedOrDropped() {
        let odd = [3, 6, 7]
        guard let programme = build(profile(), preferences(days: odd)) else {
            return XCTFail("No programme")
        }
        XCTAssertEqual(programme.plan.trainingDays.compactMap(\.weekday), odd)
        XCTAssertEqual(programme.plan.days.filter(\.isRestDay).count, 4)
        XCTAssertEqual(programme.plan.daysPerWeek, 3)
    }

    func testTwoConsecutiveTrainingDaysDoNotOverloadTheSameMuscles() {
        // Tuesday and Wednesday are back to back. The engine must not schedule
        // the same heavy muscle groups on both days.
        guard let programme = build(profile(experience: .intermediate), preferences(days: [2, 3], minutes: 60)) else {
            return XCTFail("No programme")
        }
        XCTAssertFalse(
            programme.issues.contains { $0.message.contains("consecutive days") && $0.severity == .error },
            "\(programme.issues.map(\.message))"
        )
        let first = programme.plan.trainingDays[0]
        let second = programme.plan.trainingDays[1]
        XCTAssertNotEqual(first.title, second.title, "Back-to-back days must not repeat the same session")
    }

    // MARK: Exercises

    func testBeginnerProgrammesNeverUseAdvancedOrUnavailableExercises() {
        let prefs = preferences(days: [1, 3, 5], minutes: 60, equipment: [.bodyweight, .dumbbells])
        guard let programme = build(profile(experience: .beginner), prefs) else {
            return XCTFail("No programme")
        }
        for day in programme.plan.trainingDays {
            for item in day.exercises {
                guard let exercise = ExerciseCatalog.exercise(item.exerciseId) else {
                    XCTFail("Unknown exercise \(item.exerciseId)")
                    continue
                }
                XCTAssertEqual(exercise.difficulty, .beginner)
                XCTAssertTrue(PlanGenerator.equipmentAvailable(exercise, equipment: prefs.equipment))
            }
        }
    }

    func testEquipmentConstraintAppliesAcrossTheWholeWeek() {
        let prefs = preferences(days: [1, 2, 4, 5], minutes: 60, equipment: [.bodyweight])
        guard let programme = build(profile(experience: .intermediate), prefs) else {
            return XCTFail("No programme")
        }
        for day in programme.plan.trainingDays {
            for item in day.exercises {
                let exercise = ExerciseCatalog.exercise(item.exerciseId)
                XCTAssertTrue(
                    PlanGenerator.equipmentAvailable(exercise!, equipment: [.bodyweight]),
                    "\(exercise?.name ?? "") needs equipment the user does not have"
                )
            }
        }
    }

    func testAvoidedExercisesAreNeverScheduled() {
        let prefs = preferences(days: [1, 3, 5], minutes: 45, avoid: ["push-up", "bodyweight-squat", "plank"])
        guard let programme = build(profile(), prefs) else { return XCTFail("No programme") }
        let scheduled = Set(programme.plan.trainingDays.flatMap { $0.exercises.map(\.exerciseId) })
        XCTAssertTrue(scheduled.isDisjoint(with: Set(prefs.avoidExercises)))
    }

    func testSessionOrderPutsCompoundsBeforeIsolation() {
        let prefs = preferences(days: [1, 2, 4, 5], minutes: 60, equipment: fullGym)
        guard let programme = build(profile(experience: .advanced, goals: [.muscleDevelopment]), prefs) else {
            return XCTFail("No programme")
        }
        for day in programme.plan.trainingDays {
            var sawIsolation = false
            for item in day.exercises {
                let exercise = ExerciseCatalog.exercise(item.exerciseId)!
                if ExerciseShape.isCompound(exercise) {
                    XCTAssertFalse(sawIsolation, "\(day.title) puts a compound after isolation work")
                } else {
                    sawIsolation = true
                }
            }
        }
    }

    func testExerciseSelectionIsDeterministicAndCatalogOrderIndependent() {
        let prefs = preferences(days: [1, 2, 4, 5], minutes: 60, equipment: fullGym)
        let userProfile = profile(experience: .intermediate, goals: [.muscleDevelopment])
        guard let first = build(userProfile, prefs), let second = build(userProfile, prefs, catalog: ExerciseCatalog.all.reversed()) else {
            return XCTFail("No programme")
        }
        let firstIDs = first.plan.trainingDays.map { $0.exercises.map(\.exerciseId) }
        let secondIDs = second.plan.trainingDays.map { $0.exercises.map(\.exerciseId) }
        XCTAssertEqual(firstIDs, secondIDs)
    }

    func testSubstitutionKeepsTheTrainingStimulus() {
        guard let programme = build(profile(experience: .intermediate, goals: [.muscleDevelopment]), preferences(days: [1, 3, 5], minutes: 60, equipment: fullGym)) else {
            return XCTFail("No programme")
        }
        let item = programme.plan.trainingDays[0].exercises[0]
        let original = ExerciseCatalog.exercise(item.exerciseId)!
        var context = SelectionContext(
            profile: profile(experience: .intermediate),
            preferences: preferences(days: [1, 3, 5], minutes: 60, equipment: fullGym),
            summary: TrainingProfileSummary.make(
                profile: profile(experience: .intermediate),
                preferences: preferences(minutes: 60, equipment: fullGym)
            ),
            catalog: ExerciseCatalog.all
        )
        context.weekUsage = [:]
        guard let replacement = ExerciseSelectionEngine.substitute(for: original, context: context, excluding: [original.id]) else {
            return XCTFail("No substitution available")
        }
        XCTAssertFalse(Set(replacement.primaryGroups).isDisjoint(with: Set(original.primaryGroups)))
        XCTAssertEqual(
            ExerciseShape.patternFamily(replacement.movementPattern),
            ExerciseShape.patternFamily(original.movementPattern)
        )
        XCTAssertEqual(replacement.category, original.category)
    }

    // MARK: Prescription and volume

    func testPrescriptionsDifferByGoalAndRole() {
        func prescription(goal: Goal, role: SlotRole) -> ProgrammePrescription {
            PrescriptionRules.prescription(role: role, group: .chest, goal: goal, experience: .intermediate)
        }
        let strengthCompound = prescription(goal: .strength, role: .primaryCompound)
        let muscleCompound = prescription(goal: .muscleDevelopment, role: .primaryCompound)
        let muscleIsolation = prescription(goal: .muscleDevelopment, role: .isolation)
        let endurance = prescription(goal: .endurance, role: .primaryCompound)

        XCTAssertLessThan(strengthCompound.repsMax, muscleCompound.repsMax)
        XCTAssertGreaterThan(strengthCompound.restSeconds, muscleIsolation.restSeconds)
        XCTAssertGreaterThanOrEqual(muscleCompound.sets, muscleIsolation.sets)
        XCTAssertGreaterThan(endurance.repsMax, muscleCompound.repsMax)
        XCTAssertLessThan(strengthCompound.rir, endurance.rir)
        for item in [strengthCompound, muscleCompound, muscleIsolation, endurance] {
            XCTAssertTrue((1...6).contains(item.sets))
            XCTAssertTrue(item.repsMin < item.repsMax)
            XCTAssertTrue((15...300).contains(item.restSeconds))
        }
    }

    func testEverySessionFitsTheSelectedDuration() {
        for minutes in [20, 30, 45, 60, 90] {
            let prefs = preferences(days: [1, 2, 4, 5], minutes: minutes, equipment: fullGym)
            guard let programme = build(profile(experience: .intermediate), prefs) else {
                XCTFail("No programme for \(minutes) minutes")
                continue
            }
            for day in programme.plan.trainingDays {
                XCTAssertLessThanOrEqual(
                    day.estimatedMinutes, minutes + 15,
                    "\(minutes)-minute session estimated \(day.estimatedMinutes)"
                )
                XCTAssertGreaterThanOrEqual(day.estimatedMinutes, 10)
                XCTAssertGreaterThanOrEqual(day.exercises.count, 2)
            }
        }
    }

    func testWeeklyVolumeIsReportedAndMainGroupsAreTrained() {
        let prefs = preferences(days: [1, 3, 5], minutes: 60, equipment: fullGym)
        guard let programme = build(profile(experience: .intermediate, goals: [.muscleDevelopment]), prefs) else {
            return XCTFail("No programme")
        }
        let volume = programme.volume
        for group in [MuscleGroup.chest, .back, .quads, .hamstrings, .glutes] {
            let entry = volume.byGroup[group]
            XCTAssertNotNil(entry, "\(group) missing from the volume report")
            XCTAssertGreaterThan(entry?.total ?? 0, 0, "\(group) gets no weekly work")
        }
        XCTAssertFalse(volume.byGroup[.chest]?.targetMin == 0)
        XCTAssertTrue(programme.plan.trainingDays.allSatisfy { !$0.exercises.isEmpty })
    }

    func testSecondaryMusclesReceiveFractionalVolumeOnly() {
        // A push-up trains the triceps indirectly; that must never count as a
        // full direct working set.
        let pushUp = Exercise(
            id: "push-up", name: "Push-up", category: .strength,
            primaryMuscles: [.middleChest], secondaryMuscles: [.triceps],
            equipment: [.bodyweight], difficulty: .beginner,
            instructions: [], cues: [], mistakes: [], alternatives: [], isUnilateral: false
        )
        let day = WorkoutDay(
            id: "day-1", planId: "plan", dayIndex: 0, weekday: 1, title: "Full body",
            focus: [.chest], estimatedMinutes: 30, warmup: [], cooldown: [], isRestDay: false, restNote: nil,
            exercises: [
                WorkoutExercise(
                    id: "item", dayId: "day-1", exerciseId: pushUp.id, position: 0,
                    sets: 4, repsMin: 8, repsMax: 12, restSeconds: 90, notes: nil
                ),
            ]
        )
        let report = VolumeModel.weeklyReport(
            days: [day],
            catalog: [pushUp],
            summary: TrainingProfileSummary.make(profile: profile(), preferences: preferences())
        )
        XCTAssertEqual(report.byGroup[.chest]?.direct, 4)
        XCTAssertEqual(report.byGroup[.arms]?.indirect, 2)
        XCTAssertEqual(report.byGroup[.arms]?.direct, 0)
    }

    // MARK: Progression

    func testProgrammeBlockProgressionAndDeloadRules() {
        let beginner = ProgressionPlanner.block(goal: .general, experience: .beginner)
        XCTAssertEqual(beginner.weeks, 8)
        XCTAssertNil(beginner.deloadWeek, "A beginner is not forced into a deload")
        XCTAssertEqual(beginner.weeks_.count, 8)
        XCTAssertFalse(beginner.rationale.isEmpty)

        let advanced = ProgressionPlanner.block(goal: .strength, experience: .advanced)
        XCTAssertEqual(advanced.weeks, 12)
        XCTAssertEqual(advanced.deloadWeek, 12)
        XCTAssertEqual(advanced.weeks_.last?.setAdjustment, -1)

        // Reps and sets move inside safe bounds and never jump every week.
        let adjustments = beginner.weeks_.map { $0.setAdjustment }
        XCTAssertTrue(adjustments.allSatisfy { $0 >= -1 && $0 <= 1 })
        XCTAssertTrue(beginner.weeks_.allSatisfy { $0.repAdjustment >= 0 && $0.repAdjustment <= 2 })
    }

    // MARK: Adaptation

    func testMissedSessionsAreNotStacked() {
        guard let programme = build(profile(), preferences(days: [1, 2, 4], minutes: 45)) else {
            return XCTFail("No programme")
        }
        // Thursday 10 Dec 2026: Monday and Tuesday are in the past with no sessions.
        let thursday = Date(timeIntervalSince1970: 1_796_923_200)
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        let adaptation = TrainingHistoryAnalyzer.adaptation(
            sessions: [],
            plan: programme.plan,
            profile: profile(),
            now: thursday
        )
        XCTAssertGreaterThanOrEqual(adaptation.signals.missedThisWeek, 2)
        XCTAssertTrue(adaptation.recommendations.contains { $0.kind == .skipMissed })
        XCTAssertFalse(adaptation.recommendations.isEmpty)
    }

    func testPerformanceProgressesAndStallsFromRecordedSetsOnly() {
        guard let programme = build(profile(experience: .intermediate), preferences(days: [1, 2, 4, 5], minutes: 60, equipment: fullGym)) else {
            return XCTFail("No programme")
        }
        let item = programme.plan.trainingDays
            .flatMap(\.exercises)
            .first { $0.repsMax <= 12 }!
        let topSet = completedSession(
            id: "s1", daysAgo: 6, exerciseId: item.exerciseId,
            sets: Array(repeating: (reps: item.repsMax, weight: 40), count: 4),
            now: Date(timeIntervalSince1970: 1_797_000_000)
        )
        let second = completedSession(
            id: "s2", daysAgo: 3, exerciseId: item.exerciseId,
            sets: Array(repeating: (reps: item.repsMax, weight: 42), count: 4),
            now: Date(timeIntervalSince1970: 1_797_000_000)
        )
        let signals = TrainingHistoryAnalyzer.signals(
            sessions: [topSet, second],
            plan: programme.plan,
            profile: profile(experience: .intermediate),
            now: Date(timeIntervalSince1970: 1_797_000_000)
        )
        XCTAssertTrue(signals.progressingExercises.contains(item.exerciseId))

        let stalled = completedSession(
            id: "s3", daysAgo: 9, exerciseId: item.exerciseId,
            sets: Array(repeating: (reps: 2, weight: 30), count: 4),
            now: Date(timeIntervalSince1970: 1_797_000_000)
        )
        let stalledSignals = TrainingHistoryAnalyzer.signals(
            sessions: [stalled],
            plan: programme.plan,
            profile: profile(experience: .intermediate),
            now: Date(timeIntervalSince1970: 1_797_000_000)
        )
        XCTAssertTrue(stalledSignals.stallingExercises.contains(item.exerciseId))
        XCTAssertFalse(stalledSignals.progressingExercises.contains(item.exerciseId))
    }

    func testEmptyHistoryProducesNoInventedSignals() {
        let signals = TrainingHistoryAnalyzer.signals(
            sessions: [],
            plan: nil,
            profile: profile(),
            now: Date()
        )
        XCTAssertEqual(signals, .empty)
        let adaptation = TrainingHistoryAnalyzer.adaptation(sessions: [], plan: nil, profile: profile(), now: Date())
        XCTAssertTrue(adaptation.recommendations.isEmpty)
    }

    // MARK: Validation

    func testValidatorRejectsConsecutiveHeavyTrainingOfTheSameMuscle() {
        let pushUp = Exercise(
            id: "push-up", name: "Push-up", category: .strength,
            primaryMuscles: [.middleChest], secondaryMuscles: [.triceps],
            equipment: [.bodyweight], difficulty: .beginner,
            instructions: [], cues: [], mistakes: [], alternatives: [], isUnilateral: false
        )
        let item = WorkoutExercise(
            id: "item", dayId: "day", exerciseId: pushUp.id, position: 0,
            sets: 4, repsMin: 8, repsMax: 12, restSeconds: 90, notes: nil
        )
        let item2 = WorkoutExercise(
            id: "item2", dayId: "day", exerciseId: pushUp.id, position: 1,
            sets: 4, repsMin: 8, repsMax: 12, restSeconds: 90, notes: nil
        )
        let plan = self.plan(
            trainingWeekdays: [1, 2],
            exercisesPerDay: [item, item2],
            catalog: [pushUp],
            durations: [45, 45]
        )
        let issues = ProgrammeValidator.issues(
            plan: plan,
            profile: profile(),
            preferences: preferences(days: [1, 2]),
            catalog: [pushUp]
        )
        XCTAssertTrue(
            issues.contains { $0.message.contains("consecutive days") },
            "\(issues.map(\.message))"
        )
    }

    func testEngineNeverEmitsAnInvalidPlanForRealisticProfiles() {
        let goals: [Goal] = [.general, .muscleDevelopment, .strength, .endurance, .athleticConditioning, .mobility]
        let levels: [Experience] = [.beginner, .intermediate, .advanced]
        let equipmentSets: [[Equipment]] = [
            [.bodyweight],
            [.bodyweight, .dumbbells, .bench],
            [.bodyweight, .dumbbells, .resistanceBand],
            fullGym,
        ]
        let dayPatterns: [[Int]] = [[1, 4], [1, 3, 5], [1, 2, 4], [1, 2, 4, 5], [1, 2, 4, 5, 6], [1, 2, 3, 4, 5, 6], [6, 7]]
        var failures: [String] = []

        for goal in goals {
            for level in levels {
                for equipment in equipmentSets {
                    for days in dayPatterns {
                        let prefs = preferences(days: days, minutes: 45, equipment: equipment)
                        let userProfile = profile(experience: level, goals: [goal])
                        guard let programme = build(userProfile, prefs) else {
                            failures.append("\(goal)-\(level)-\(days.count)d no plan")
                            continue
                        }
                        if !programme.errors.isEmpty {
                            failures.append("\(goal)-\(level)-\(days.count)d: \(programme.errors.map(\.message))")
                        }
                    }
                }
            }
        }
        XCTAssertTrue(failures.isEmpty, "\(failures.prefix(8))")
    }

    // MARK: Narrative

    func testNarrativeMatchesTheStoredPlan() {
        guard let programme = build(profile(experience: .intermediate), preferences(days: [1, 2, 4, 5], minutes: 60, equipment: fullGym)) else {
            return XCTFail("No programme")
        }
        for day in programme.plan.trainingDays {
            let text = ProgrammeNarrative.dayPurpose(day: day, catalog: ExerciseCatalog.all, splitName: programme.split.name)
            XCTAssertFalse(text.isEmpty)
            XCTAssertTrue(text.contains("\(day.estimatedMinutes) minutes"))
        }
        let split = ProgrammeNarrative.splitSummary(
            profile: profile(experience: .intermediate),
            preferences: preferences(days: [1, 2, 4, 5])
        )
        XCTAssertEqual(split.identifier, programme.split.identifier)
    }
}
