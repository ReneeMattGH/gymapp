import XCTest
@testable import Forma

final class PlanValidatorTests: XCTestCase {
    private let squat = Exercise(
        id: "bodyweight-squat",
        name: "Bodyweight Squat",
        category: .strength,
        primaryMuscles: [.quadriceps],
        secondaryMuscles: [.glutes],
        equipment: [.bodyweight],
        difficulty: .beginner,
        instructions: [],
        cues: [],
        mistakes: [],
        alternatives: [],
        isUnilateral: false
    )

    private let pushUp = Exercise(
        id: "push-up",
        name: "Push-Up",
        category: .strength,
        primaryMuscles: [.middleChest],
        secondaryMuscles: [.triceps],
        equipment: [.bodyweight],
        difficulty: .beginner,
        instructions: [],
        cues: [],
        mistakes: [],
        alternatives: [],
        isUnilateral: false
    )

    private let cableRow = Exercise(
        id: "cable-row",
        name: "Cable Row",
        category: .strength,
        primaryMuscles: [.lats],
        secondaryMuscles: [.triceps],
        equipment: [.cable],
        difficulty: .intermediate,
        instructions: [],
        cues: [],
        mistakes: [],
        alternatives: [],
        isUnilateral: false
    )

    private var catalog: [Exercise] { [squat, pushUp, cableRow] }

    private var profile: Profile {
        Profile(
            id: "user-1",
            name: "Test",
            age: 30,
            experience: .beginner,
            environment: .home,
            goals: [.general],
            limitations: nil,
            onboardingCompleted: true,
            createdAt: Date()
        )
    }

    private func preferences(
        days: [Int] = [1, 3, 5],
        minutes: Int = 45,
        equipment: [Equipment] = [.bodyweight],
        avoid: [String] = []
    ) -> Preferences {
        Preferences(
            userId: "user-1",
            workoutDays: days,
            sessionMinutes: minutes,
            equipment: equipment,
            avoidExercises: avoid
        )
    }

    private func item(_ id: String, sets: Int = 3, reps: ClosedRange<Int> = 8...12, rest: Int = 60) -> WorkoutExercise {
        WorkoutExercise(
            id: UUID().uuidString,
            dayId: "day",
            exerciseId: id,
            position: 0,
            sets: sets,
            repsMin: reps.lowerBound,
            repsMax: reps.upperBound,
            restSeconds: rest,
            notes: nil
        )
    }

    private func plan(
        trainingDays: [Int] = [1, 3, 5],
        minutes: Int = 45,
        exercises: [WorkoutExercise]? = nil,
        restDayExercises: [WorkoutExercise] = []
    ) -> WorkoutPlan {
        let chosen = exercises ?? [item("bodyweight-squat"), item("push-up")]
        var days: [WorkoutDay] = []
        for weekday in 1...7 {
            let training = trainingDays.contains(weekday)
            days.append(WorkoutDay(
                id: "day-\(weekday)",
                planId: "plan-1",
                dayIndex: weekday - 1,
                weekday: weekday,
                title: training ? "Full body" : "Rest",
                focus: training ? [.fullBody] : [],
                estimatedMinutes: training ? minutes : 0,
                warmup: [],
                cooldown: [],
                isRestDay: !training,
                restNote: training ? nil : "Easy day",
                exercises: training ? chosen : restDayExercises
            ))
        }
        return WorkoutPlan(
            id: "plan-1",
            userId: "user-1",
            name: "Test plan",
            goal: .general,
            experience: .beginner,
            daysPerWeek: trainingDays.count,
            sessionMinutes: minutes,
            equipment: [.bodyweight],
            source: .ai,
            createdAt: Date(),
            days: days
        )
    }

    func testValidPlanHasNoErrors() {
        let issues = PlanValidator.issues(
            for: plan(),
            profile: profile,
            preferences: preferences(),
            catalog: catalog
        )
        XCTAssertNil(PlanValidator.firstError(in: issues), "Unexpected errors: \(issues)")
    }

    func testUnknownExerciseIsRejected() {
        let issues = PlanValidator.structureIssues(
            plan(exercises: [item("invented-exercise")]),
            catalog: catalog
        )
        XCTAssertEqual(issues.first { $0.severity == .error }?.severity, .error)
    }

    func testRestDayWithExercisesIsRejected() {
        let issues = PlanValidator.structureIssues(
            plan(restDayExercises: [item("push-up")]),
            catalog: catalog
        )
        XCTAssertNotNil(issues.first { $0.message.contains("rest day") })
    }

    func testDuplicateExerciseOnSameDayIsRejected() {
        let issues = PlanValidator.structureIssues(
            plan(exercises: [item("push-up"), item("push-up")]),
            catalog: catalog
        )
        XCTAssertNotNil(issues.first { $0.message.contains("twice") })
    }

    func testUnsafeRepRangeIsRejected() {
        let issues = PlanValidator.structureIssues(
            plan(exercises: [item("push-up", reps: 20...40)]),
            catalog: catalog
        )
        XCTAssertNotNil(issues.first { $0.message.contains("rep range") })
    }

    func testScheduleMismatchIsRejected() {
        let issues = PlanValidator.issues(
            for: plan(trainingDays: [1, 3]),
            profile: profile,
            preferences: preferences(days: [1, 3, 5]),
            catalog: catalog
        )
        XCTAssertNotNil(issues.first { $0.message.contains("selected training days") })
    }

    func testDurationMismatchIsRejected() {
        let issues = PlanValidator.issues(
            for: plan(minutes: 80),
            profile: profile,
            preferences: preferences(minutes: 45),
            catalog: catalog
        )
        XCTAssertNotNil(issues.first { $0.message.contains("45-minute") })
    }

    func testAvoidListIsRejected() {
        let issues = PlanValidator.issues(
            for: plan(),
            profile: profile,
            preferences: preferences(avoid: ["push-up"]),
            catalog: catalog
        )
        XCTAssertNotNil(issues.first { $0.message.contains("avoid list") })
    }

    func testUnavailableEquipmentIsRejected() {
        let issues = PlanValidator.issues(
            for: plan(exercises: [item("cable-row")]),
            profile: profile,
            preferences: preferences(),
            catalog: catalog
        )
        XCTAssertNotNil(issues.first { $0.message.contains("equipment") })
    }

    func testOutOfRangeSetsAreRejected() {
        let issues = PlanValidator.structureIssues(
            plan(exercises: [item("push-up", sets: 9)]),
            catalog: catalog
        )
        XCTAssertNotNil(issues.first { $0.message.contains("set count") })
    }
}

final class TrainingAnalyticsTests: XCTestCase {
    private func session(_ id: String, daysAgo: Int, weights: [Double?]) -> WorkoutSession {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000 - Double(daysAgo) * 86_400)
        return WorkoutSession(
            id: id, userId: "user-1", planDayId: nil, title: "Session", focus: [],
            startedAt: start, endedAt: start.addingTimeInterval(3600), durationSeconds: 3600,
            status: .completed,
            sets: weights.enumerated().map { index, weight in
                CompletedSet(
                    id: "\(id)-\(index)", sessionId: id, workoutExerciseId: nil, exerciseId: "push-up",
                    setNumber: index + 1, reps: 8, weightKg: weight, completedAt: start
                )
            },
            notes: nil
        )
    }

    func testPersonalRecordKeepsHeaviestSetAndReportsLatestChange() {
        let records = TrainingStats.personalRecords([
            session("a", daysAgo: 7, weights: [50, 40]),
            session("b", daysAgo: 0, weights: [45]),
        ])
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.weightKg, 50)
        XCTAssertEqual(records.first?.changeKg, -5)
    }

    func testSetsWithoutWeightProduceNoRecord() {
        XCTAssertTrue(TrainingStats.personalRecords([session("a", daysAgo: 0, weights: [nil])]).isEmpty)
    }

    func testWeekActivityAddsUpWhatWasLoggedEachDay() {
        let reference = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let sessions = [
            session("a", daysAgo: 0, weights: [50, 40]),
            session("b", daysAgo: 0, weights: [nil]),
            session("c", daysAgo: 14, weights: [50]),
        ]
        let week = TrainingStats.weekActivity(sessions, containing: reference)
        XCTAssertEqual(week.count, 7)
        let day = week.first { Calendar.current.isDate($0.date, inSameDayAs: reference) }
        XCTAssertEqual(day?.workouts, 2)
        XCTAssertEqual(day?.sets, 3)
        XCTAssertEqual(day?.volumeKg, 720)
        XCTAssertEqual(TrainingStats.total(week).seconds, 7200)
    }

    func testMetricPartsFormatLikeAndroid() {
        XCTAssertEqual(Formatters.joined(Formatters.durationParts(0)), "0 min")
        XCTAssertEqual(Formatters.joined(Formatters.durationParts(20)), "<1 min")
        XCTAssertEqual(Formatters.joined(Formatters.durationParts(2700)), "45 min")
        XCTAssertEqual(Formatters.joined(Formatters.durationParts(5100)), "1h 25m")
        XCTAssertEqual(Formatters.joined(Formatters.volumeParts(kilograms: 3450, units: .kg)), "3,450 kg")
        XCTAssertEqual(Formatters.joined(Formatters.volumeParts(kilograms: 100, units: .lb)), "220 lb")
    }

    func testWeekComparisonUsesTheSameNumberOfDaysOfLastWeek() {
        let calendar = Calendar.current
        let start = TrainingStats.startOfWeek(Date(timeIntervalSinceReferenceDate: 800_000_000))
        func on(_ id: String, _ offset: Int) -> WorkoutSession {
            let noon = calendar.date(byAdding: .hour, value: 12, to: calendar.date(byAdding: .day, value: offset, to: start)!)!
            return WorkoutSession(
                id: id, userId: "user-1", planDayId: nil, title: "Session", focus: [],
                startedAt: noon, endedAt: noon.addingTimeInterval(3600), durationSeconds: 3600,
                status: .completed, sets: [], notes: nil
            )
        }
        let today = calendar.date(byAdding: .day, value: 2, to: start)!
        let lastWeek = [on("a", -7), on("late", -2)]
        let thisWeek = [on("b", 0), on("c", 2)]
        XCTAssertEqual(TrainingStats.secondsAheadOfLastWeek(lastWeek + thisWeek, today: today), 3600)
        XCTAssertEqual(TrainingStats.secondsAheadOfLastWeek(lastWeek, today: today), -3600)
        XCTAssertNil(TrainingStats.secondsAheadOfLastWeek(thisWeek, today: today))
    }
}
