import Foundation

struct PlanIssue: Equatable, Sendable {
    enum Severity: Sendable, Equatable {
        case warning, error
    }

    var severity: Severity
    var message: String
}

/// Client-side guard rails for plans before they are shown or saved. The
/// backend validates AI output too; this layer catches anything that slipped
/// through or was edited on-device.
enum PlanValidator {
    static func structureIssues(_ plan: WorkoutPlan, catalog: [Exercise]) -> [PlanIssue] {
        let byID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var issues: [PlanIssue] = []
        let trainingDays = plan.days.filter { !$0.isRestDay }
        if trainingDays.isEmpty {
            issues.append(.init(severity: .error, message: "The plan has no training days."))
        }

        for day in plan.days {
            let label = day.weekday.map { "day \($0)" } ?? "day \(day.dayIndex + 1)"
            if day.isRestDay {
                if !day.exercises.isEmpty {
                    issues.append(.init(severity: .error, message: "The rest day on \(label) contains exercises."))
                }
                continue
            }
            if day.exercises.isEmpty {
                issues.append(.init(severity: .error, message: "The session on \(label) has no exercises."))
                continue
            }
            if day.exercises.count > 7 {
                issues.append(.init(severity: .error, message: "The session on \(label) has too many exercises for one visit."))
            }
            if day.estimatedMinutes < 10 || day.estimatedMinutes > 120 {
                issues.append(.init(severity: .warning, message: "The session on \(label) has an unusual estimated length."))
            }

            var seen = Set<String>()
            for item in day.exercises {
                guard let exercise = byID[item.exerciseId] else {
                    issues.append(.init(severity: .error, message: "“\(item.exerciseId)” is not in the verified library."))
                    continue
                }
                if !seen.insert(item.exerciseId).inserted {
                    issues.append(.init(severity: .error, message: "“\(exercise.name)” appears twice on \(label)."))
                }
                if item.sets < 1 || item.sets > 6 {
                    issues.append(.init(severity: .error, message: "“\(exercise.name)” has an unsafe set count."))
                }
                if item.repsMin < 1 || item.repsMax > 30 || item.repsMax < item.repsMin {
                    issues.append(.init(severity: .error, message: "“\(exercise.name)” has an invalid rep range."))
                }
                if item.restSeconds < 0 || item.restSeconds > 300 {
                    issues.append(.init(severity: .error, message: "“\(exercise.name)” has an unsafe rest period."))
                }
            }
        }
        return issues
    }

    /// Full plan validation: structure, schedule, equipment, weekly volume,
    /// recovery spacing and exercise order. `ProgrammeValidator` owns the rules
    /// so AI drafts and on-device programmes are held to the same standard.
    static func issues(
        for plan: WorkoutPlan,
        profile: Profile,
        preferences: Preferences,
        catalog: [Exercise]
    ) -> [PlanIssue] {
        ProgrammeValidator.issues(
            plan: plan,
            profile: profile,
            preferences: preferences,
            catalog: catalog
        )
    }

    static func firstError(in issues: [PlanIssue]) -> String? {
        issues.first { $0.severity == .error }?.message
    }
}
