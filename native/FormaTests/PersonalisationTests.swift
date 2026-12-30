import XCTest
@testable import Forma

/// Runs the real engine over the shared synthetic profiles. The Kotlin suite
/// reads the same fixtures and must produce the same golden output.
final class PersonalisationTests: XCTestCase {
    private struct Fixtures: Decodable {
        struct Sets: Decodable { var exercise: String; var reps: Int; var kg: Double; var count: Int }
        struct Past: Decodable { var daysAgo: Int; var sets: [Sets] }
        struct Person: Decodable {
            var key: String
            var experience: Experience
            var age: Int
            var goals: [Goal]
            var secondaryGoals: [Goal]
            var weekdays: [Int]
            var minutes: Int
            var equipment: [Equipment]
            var avoid: [String]
            var limitations: String?
            var history: [Past]
            var priority: [MuscleGroup]
            var returningDaysAgo: Int?
        }
        var now: Double
        var profiles: [Person]
    }

    private var sharedURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("shared")
    }

    private func render() throws -> [String: [String]] {
        let fixtures = try JSONDecoder().decode(
            Fixtures.self, from: Data(contentsOf: sharedURL.appendingPathComponent("personalisation-profiles.json")))
        let now = Date(timeIntervalSince1970: fixtures.now)
        var output: [String: [String]] = [:]
        for person in fixtures.profiles {
            let profile = Profile(
                id: "fixture-\(person.key)", name: person.key, age: person.age, experience: person.experience,
                environment: .gym, goals: person.goals, secondaryGoals: person.secondaryGoals,
                limitations: person.limitations, onboardingCompleted: true, createdAt: now)
            let preferences = Preferences(
                userId: profile.id, workoutDays: person.weekdays, sessionMinutes: person.minutes,
                equipment: person.equipment, avoidExercises: person.avoid, priorityMuscles: person.priority,
                returningSince: person.returningDaysAgo.map { now.addingTimeInterval(-Double($0) * 86_400) })
            let sessions = person.history.enumerated().map { index, past -> WorkoutSession in
                let start = now.addingTimeInterval(-Double(past.daysAgo) * 86_400)
                var sets: [CompletedSet] = []
                for entry in past.sets {
                    for number in 1...entry.count {
                        sets.append(CompletedSet(
                            id: "s\(index)-\(entry.exercise)-\(number)", sessionId: "s\(index)", exerciseId: entry.exercise,
                            setNumber: number, reps: entry.reps, weightKg: entry.kg, completedAt: start))
                    }
                }
                return WorkoutSession(
                    id: "s\(index)", userId: profile.id, title: "Past", focus: [], startedAt: start,
                    endedAt: start.addingTimeInterval(3600), durationSeconds: 3600, status: .completed, sets: sets)
            }
            guard let built = ProgrammeEngine.build(
                userId: profile.id, profile: profile, preferences: preferences, sessions: sessions, now: now
            ) else {
                output[person.key] = ["NO PROGRAMME"]
                continue
            }
            var lines = ["split \(built.split.identifier)"]
            for day in built.plan.days where !day.isRestDay {
                lines.append("day \(day.weekday ?? 0) \(day.title) | \(day.estimatedMinutes) min")
                for item in day.exercises {
                    let rir = item.notes?.range(of: "Target ").map { String(item.notes![$0.upperBound...].prefix(1)) } ?? "-"
                    lines.append("  \(item.exerciseId) \(item.sets)x\(item.repsMin)-\(item.repsMax) rest \(item.restSeconds) rir \(rir)")
                }
            }
            for issue in built.issues.map({ "\($0.severity) \($0.message)" }).sorted() { lines.append("issue \(issue)") }
            output[person.key] = lines
        }
        return output
    }

    func testLoadOnlyRisesWhenEverySetReachesTheTopOfTheRange() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func session(daysAgo: Int, reps: Int, sets: Int) -> WorkoutSession {
            let start = now.addingTimeInterval(-Double(daysAgo) * 86_400)
            return WorkoutSession(
                id: "p", userId: "u", title: "Past", focus: [], startedAt: start, endedAt: start,
                durationSeconds: 1, status: .completed,
                sets: (1...sets).map {
                    CompletedSet(id: "p\($0)", sessionId: "p", exerciseId: "leg-press", setNumber: $0,
                                 reps: reps, weightKg: 100, completedAt: start)
                })
        }
        func advise(_ sessions: [WorkoutSession]) -> ProgressionAdvisor.Advice? {
            ProgressionAdvisor.advice(exerciseId: "leg-press", sets: 3, repsMin: 8, repsMax: 12,
                                      sessions: sessions, incrementKg: 2.5, now: now)
        }
        XCTAssertEqual(advise([session(daysAgo: 2, reps: 12, sets: 3)]), .init(kind: .increase, weightKg: 102.5))
        XCTAssertEqual(advise([session(daysAgo: 2, reps: 12, sets: 2)]), .init(kind: .addReps, weightKg: 100))
        XCTAssertEqual(advise([session(daysAgo: 2, reps: 6, sets: 3)]), .init(kind: .hold, weightKg: 100))
        XCTAssertEqual(advise([session(daysAgo: 40, reps: 12, sets: 3)]), .init(kind: .returning, weightKg: 90))
        XCTAssertNil(advise([]))
    }

    private func build(
        _ experience: Experience, _ goal: Goal, days: [Int], minutes: Int = 60,
        priority: [MuscleGroup] = [], returningSince: Date? = nil
    ) -> GeneratedProgramme? {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let profile = Profile(
            id: "u", name: "u", age: 30, experience: experience, environment: .gym, goals: [goal],
            limitations: nil, onboardingCompleted: true, createdAt: now)
        let preferences = Preferences(
            userId: "u", workoutDays: days, sessionMinutes: minutes, equipment: Equipment.allCases,
            priorityMuscles: priority, returningSince: returningSince)
        return ProgrammeEngine.build(userId: "u", profile: profile, preferences: preferences, now: now)
    }

    func testNoPriorityPairBreaksAProgramme() {
        let groups = MuscleGroup.trainingGroups
        var failures: [String] = []
        for experience in Experience.allCases {
            for goal in [Goal.muscleDevelopment, .strength, .general, .endurance] {
                for days in [[1, 3, 5], [1, 2, 4, 5], [1, 2, 3, 4, 5, 6]] {
                    for (i, first) in groups.enumerated() {
                        for second in groups.dropFirst(i + 1) {
                            let built = build(experience, goal, days: days, priority: [first, second])
                            if built == nil || built?.errors.isEmpty == false {
                                failures.append("\(experience) \(goal) \(days.count)d \(first)+\(second)")
                            }
                        }
                    }
                }
            }
        }
        XCTAssertEqual(failures, [])
    }

    func testDeclaredReturnLastsFourWeeks() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func sets(_ daysAgo: Double?) -> Int {
            let built = build(.advanced, .muscleDevelopment, days: [1, 3, 5],
                              returningSince: daysAgo.map { now.addingTimeInterval(-$0 * 86_400) })
            return built?.plan.days.flatMap(\.exercises).map(\.sets).max() ?? 0
        }
        XCTAssertEqual(sets(1), 3)
        XCTAssertEqual(sets(27), 3)
        XCTAssertEqual(sets(29), sets(nil))
        XCTAssertGreaterThan(sets(nil), 3)
    }

    func testProgrammesMatchTheSharedGoldenOutput() throws {
        let actual = try render()
        let url = sharedURL.appendingPathComponent("personalisation-golden.json")
        if ProcessInfo.processInfo.environment["REGENERATE_GOLDEN"] == "1" {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try encoder.encode(actual).write(to: url)
            return
        }
        let expected = try JSONDecoder().decode([String: [String]].self, from: Data(contentsOf: url))
        for key in expected.keys.sorted() {
            XCTAssertEqual(actual[key], expected[key], "Profile \(key) differs from the golden output")
        }
        XCTAssertEqual(actual.count, expected.count)
    }
}
