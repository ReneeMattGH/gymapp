import Foundation

// MARK: - Stage 11: progression

enum ProgressionPlanner {
    static func programmeWeeks(goal: Goal, experience: Experience) -> Int {
        switch goal {
        case .strength: experience == .advanced ? 12 : 8
        case .mobility: 6
        case .endurance, .athleticConditioning: 8
        case .muscleDevelopment: 8
        case .general, .consistency: 8
        }
    }

    /// Double progression: hold the exercise selection, add repetitions first,
    /// then a set, then deload only when the block is long enough to justify it.
    static func block(goal: Goal, experience: Experience) -> ProgrammeBlock {
        let weeks = programmeWeeks(goal: goal, experience: experience)
        let baseRIR = experience == .beginner ? 3 : (goal == .strength ? 2 : 1)
        let deloadWeek: Int? = (weeks >= 8 && experience != .beginner) ? weeks : nil

        var plans: [ProgrammeWeekPlan] = []
        for index in 1...weeks {
            if let deloadWeek, index == deloadWeek {
                plans.append(ProgrammeWeekPlan(
                    index: index,
                    label: "Deload",
                    setAdjustment: -1,
                    rirTarget: baseRIR + 2,
                    repAdjustment: 0,
                    note: "Reduce the working sets by one per exercise and stop every set two reps short. This week lets fatigue drop so the next block starts fresh."
                ))
                continue
            }
            let cycle = (index - 1) % 4
            let setAdjustment: Int
            let repAdjustment: Int
            let label: String
            switch cycle {
            case 0:
                setAdjustment = 0
                repAdjustment = 0
                label = index == 1 ? "Baseline" : "Reload"
            case 1:
                setAdjustment = 0
                repAdjustment = 1
                label = "Reps build"
            case 2:
                setAdjustment = 1
                repAdjustment = 0
                label = "Set added"
            default:
                setAdjustment = 0
                repAdjustment = 2
                label = "Peak reps"
            }
            plans.append(ProgrammeWeekPlan(
                index: index,
                label: label,
                setAdjustment: setAdjustment,
                rirTarget: max(1, baseRIR - (cycle == 3 ? 1 : 0)),
                repAdjustment: repAdjustment,
                note: note(label: label)
            ))
        }

        let deloadText = deloadWeek.map { " Week \($0) is a planned deload." } ?? ""
        return ProgrammeBlock(
            weeks: weeks,
            weeks_: plans,
            deloadWeek: deloadWeek,
            rationale: "Exercise selection stays stable so you can measure progress. Repetitions move first inside the prescribed range; resistance increases only when every set reaches the top of the range with the target effort.\(deloadText)"
        )
    }

    private static func note(label: String) -> String {
        switch label {
        case "Baseline":
            "Start at a load you can control for every prescribed rep. Stop each set with reps in reserve."
        case "Reps build":
            "Add one repetition per set where you can keep clean technique."
        case "Set added":
            "Add one working set to the main compound movements only."
        case "Peak reps":
            "Push repetitions toward the top of the range. Do not add load until you own the range."
        default:
            "Reset to the prescribed reps at the same load and rebuild."
        }
    }
}

/// Next-load guidance for one exercise, from the last session that included it.
/// Double progression: add weight only after every set reaches the top of the range.
enum ProgressionAdvisor {
    enum Kind: String, Sendable { case increase, addReps, hold, returning }

    struct Advice: Equatable, Sendable {
        var kind: Kind
        var weightKg: Double
    }

    static func advice(
        exerciseId: String,
        sets: Int,
        repsMin: Int,
        repsMax: Int,
        sessions: [WorkoutSession],
        incrementKg: Double,
        now: Date = Date()
    ) -> Advice? {
        let latest = sessions.filter(\.isCompleted)
            .sorted { $0.startedAt > $1.startedAt }
            .lazy
            .map { session in
                (session, session.sets.filter { $0.exerciseId == exerciseId && !$0.isWarmupSet && ($0.weightKg ?? 0) > 0 })
            }
            .first { !$0.1.isEmpty }
        guard let latest, let top = latest.1.compactMap(\.weightKg).max() else { return nil }
        if now.timeIntervalSince(latest.0.startedAt) > 28 * 86_400 {
            return Advice(kind: .returning, weightKg: max(incrementKg, (top * 0.9 / incrementKg).rounded(.down) * incrementKg))
        }
        let working = latest.1.filter { $0.weightKg == top }
        if working.contains(where: { $0.reps < repsMin }) { return Advice(kind: .hold, weightKg: top) }
        let earnedIt = working.count >= sets && working.allSatisfy { $0.reps >= repsMax && ($0.rir ?? 1) >= 1 }
        return earnedIt ? Advice(kind: .increase, weightKg: top + incrementKg) : Advice(kind: .addReps, weightKg: top)
    }
}

// MARK: - Stage 12: adaptation from real training data

struct TrainingSignals: Equatable, Sendable {
    var completedSessionsLast28: Int = 0
    var plannedSessionsLast28: Int = 0
    var completedThisWeek: Int = 0
    var missedThisWeek: Int = 0
    var extraSessionsThisWeek: Int = 0
    var consistency: Double = 1
    var progressingExercises: Set<String> = []
    var stallingExercises: Set<String> = []

    static let empty = TrainingSignals()
}

struct TrainingRecommendation: Equatable, Sendable {
    enum Kind: String, Sendable {
        case progress, hold, reduceVolume, reschedule, skipMissed, substitute, consistency
    }

    var kind: Kind
    var exerciseId: String?
    var message: String
}

struct TrainingAdaptation: Equatable, Sendable {
    var signals: TrainingSignals
    var recommendations: [TrainingRecommendation]
    var summary: String

    static let none = TrainingAdaptation(signals: .empty, recommendations: [], summary: "")
}

enum TrainingHistoryAnalyzer {
    /// Exercises left out for a recorded limitation. A deliberately small,
    /// conservative heuristic that needs expert review; it diagnoses nothing.
    static func reportedUnavailable(in profile: Profile) -> Set<String> {
        guard let text = profile.limitations?.lowercased(),
              ExerciseSelectionEngine.describesProblem(text),
              text.contains("lower back") || text.contains("back pain") || text.contains("spine") || text.contains("disc")
        else { return [] }
        return ["barbell-back-squat", "romanian-deadlift", "single-leg-rdl", "kettlebell-swing"]
    }

    private static let returnWindow: TimeInterval = 28 * 86_400

    /// A declared return counts for four weeks from the day it was set.
    static func isDeclaredReturning(since: Date?, now: Date = Date()) -> Bool {
        since.map { now.timeIntervalSince($0) < returnWindow } ?? false
    }

    /// The date to store: an active one is kept so saving again does not extend it.
    static func returningSince(previous: Date?, selected: Bool, now: Date = Date()) -> Date? {
        guard selected else { return nil }
        return isDeclaredReturning(since: previous, now: now) ? previous : now
    }

    struct History: Equatable, Sendable {
        var isReturning = false
        var isInconsistent = false
    }

    /// What recorded sessions say about readiness. No history means no signal.
    static func history(sessions: [WorkoutSession], trainingDays: Int, now: Date) -> History {
        let dates = sessions.filter(\.isCompleted).map { $0.endedAt ?? $0.startedAt }
        guard let latest = dates.max(), let earliest = dates.min() else { return History() }
        let day: TimeInterval = 86_400
        if now.timeIntervalSince(latest) > 28 * day { return History(isReturning: true) }
        let recent = dates.filter { now.timeIntervalSince($0) <= 28 * day }.count
        // Only judge consistency once there are three weeks of records.
        let inconsistent = now.timeIntervalSince(earliest) >= 21 * day && recent >= 4
            && Double(recent) / Double(trainingDays * 4) < 0.6
        return History(isInconsistent: inconsistent)
    }

    static func signals(
        sessions: [WorkoutSession],
        plan: WorkoutPlan?,
        profile: Profile,
        now: Date
    ) -> TrainingSignals {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        let completed = sessions.filter { $0.isCompleted }
        guard !completed.isEmpty || plan != nil else { return .empty }

        let monthAgo = calendar.date(byAdding: .day, value: -28, to: now) ?? now
        let recent = completed.filter { ($0.endedAt ?? $0.startedAt) >= monthAgo }
        var signals = TrainingSignals()
        signals.completedSessionsLast28 = recent.count

        let startOfWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let thisWeek = completed.filter { ($0.endedAt ?? $0.startedAt) >= startOfWeek }
        signals.completedThisWeek = thisWeek.count
        signals.extraSessionsThisWeek = thisWeek.filter { session in
            guard plan != nil else { return false }
            guard let dayId = session.planDayId else { return true }
            return plan?.days.contains { $0.id == dayId && !$0.isRestDay } == false
        }.count

        if let plan {
            let plannedDays = plan.days.filter { !$0.isRestDay }
            let weeks = max(1.0, Double(calendar.dateComponents([.day], from: monthAgo, to: now).day ?? 28) / 7.0)
            signals.plannedSessionsLast28 = Int((Double(plannedDays.count) * weeks).rounded())
            signals.missedThisWeek = plannedDays.filter { day in
                guard let weekday = day.weekday else { return false }
                guard let date = dateOfWeekday(weekday, inWeekOf: now, calendar: calendar) else { return false }
                guard date < calendar.startOfDay(for: now) else { return false }
                return !thisWeek.contains { session in
                    calendar.isDate(session.endedAt ?? session.startedAt, inSameDayAs: date)
                }
            }.count
        }

        if signals.plannedSessionsLast28 > 0 {
            signals.consistency = min(1.0, Double(signals.completedSessionsLast28) / Double(signals.plannedSessionsLast28))
        }

        // Per-exercise trends from recorded sets only.
        let byExercise = Dictionary(grouping: recent.flatMap { session in
            session.sets.filter { !$0.isWarmupSet }.map { (session, $0) }
        }, by: { $0.1.exerciseId })

        for (exerciseId, entries) in byExercise {
            let ordered = entries.sorted { $0.0.startedAt > $1.0.startedAt }
            guard ordered.count >= 4 else { continue }
            let lastEight = ordered.prefix(8)
            let averageReps = Double(lastEight.map { $0.1.reps }.reduce(0, +)) / Double(lastEight.count)
            let averageRIR = lastEight.compactMap { $0.1.rir }.average
            let planned = plan?.days.flatMap { $0.exercises }.first { $0.exerciseId == exerciseId }
            if let planned {
                let top = Double(planned.repsMax)
                let bottom = Double(planned.repsMin)
                if averageReps >= top && (averageRIR ?? 2) <= 2 {
                    signals.progressingExercises.insert(exerciseId)
                } else if averageReps < bottom {
                    signals.stallingExercises.insert(exerciseId)
                }
            }
        }
        return signals
    }

    static func adaptation(
        sessions: [WorkoutSession],
        plan: WorkoutPlan?,
        profile: Profile,
        now: Date
    ) -> TrainingAdaptation {
        let signals = signals(sessions: sessions, plan: plan, profile: profile, now: now)
        var recommendations: [TrainingRecommendation] = []

        if signals.missedThisWeek >= 2 {
            recommendations.append(TrainingRecommendation(
                kind: .skipMissed,
                message: "You missed \(signals.missedThisWeek) planned sessions this week. Do not stack them into the days that are left. Continue with the next scheduled session and let the missed ones go."
            ))
        }
        if signals.missedThisWeek >= 3 || signals.consistency < 0.6 {
            recommendations.append(TrainingRecommendation(
                kind: .reduceVolume,
                message: "Recent consistency is below plan. Future sessions keep the same movements but drop one set from accessory work until you complete two full weeks."
            ))
        }
        if signals.extraSessionsThisWeek > 0 {
            recommendations.append(TrainingRecommendation(
                kind: .hold,
                message: "You logged \(signals.extraSessionsThisWeek) extra session(s). They count as real volume, so the next planned session keeps its prescription instead of adding more."
            ))
        }
        for id in signals.progressingExercises.sorted() {
            recommendations.append(TrainingRecommendation(
                kind: .progress,
                exerciseId: id,
                message: "You reached the top of the rep range on \(PlanGenerator.exerciseName(id)) with the target effort. Add the smallest available load increase next time and build back up the range."
            ))
        }
        for id in signals.stallingExercises.sorted() {
            recommendations.append(TrainingRecommendation(
                kind: .reduceVolume,
                exerciseId: id,
                message: "Repetitions on \(PlanGenerator.exerciseName(id)) are below the prescribed range. Drop one set, check sleep and food, and rebuild before adding load."
            ))
        }

        let summary: String
        switch (signals.completedThisWeek, signals.missedThisWeek) {
        case (0, 0):
            summary = "No sessions logged this week yet."
        case (let done, 0):
            summary = "\(done) session(s) completed this week and no planned session missed."
        case (let done, let missed):
            summary = "\(done) session(s) completed and \(missed) planned session(s) missed this week."
        }
        return TrainingAdaptation(signals: signals, recommendations: recommendations, summary: summary)
    }

    /// Weeks the engine can reduce volume when the user has not been showing up.
    static func volumePenalty(_ signals: TrainingSignals) -> Double {
        guard signals.completedSessionsLast28 >= 4 else { return 1 }
        if signals.consistency < 0.6 { return 0.85 }
        return 1
    }

    private static func dateOfWeekday(_ weekday: Int, inWeekOf date: Date, calendar: Calendar) -> Date? {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else { return nil }
        return calendar.date(byAdding: .day, value: weekday - 1, to: interval.start)
    }
}

private extension Array where Element == Double {
    var average: Double? {
        isEmpty ? nil : reduce(0, +) / Double(count)
    }
}

// MARK: - Stage 13: validation

enum ProgrammeValidator {
    static func issues(
        plan: WorkoutPlan,
        profile: Profile,
        preferences: Preferences,
        catalog: [Exercise],
        summary: TrainingProfileSummary? = nil
    ) -> [PlanIssue] {
        let summary = summary ?? TrainingProfileSummary.make(profile: profile, preferences: preferences)
        var issues = PlanValidator.structureIssues(plan, catalog: catalog)
        let byID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let training = plan.days.filter { !$0.isRestDay }
        let selected = Set(preferences.workoutDays.filter { (1...7).contains($0) })

        if !selected.isEmpty {
            let scheduled = Set(training.compactMap(\.weekday))
            if scheduled != selected || training.count != selected.count {
                issues.append(.init(severity: .error, message: "The plan does not match your selected training days."))
            }
        }

        let volume = VolumeModel.weeklyReport(days: plan.days, catalog: catalog, summary: summary)
        for (group, value) in volume.byGroup.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            if value.direct == 0 && value.indirect == 0 && summary.trainingDays >= 3 && group != .core {
                issues.append(.init(severity: .warning, message: "\(group.label) is not trained at all in this week."))
            } else if value.direct > 26 {
                issues.append(.init(severity: .warning, message: "\(group.label) gets far more weekly volume than the plan needs."))
            } else if value.direct > value.targetMax * 1.6 {
                // Indirect work from compound lifts must not trigger this.
                issues.append(.init(severity: .warning, message: "\(group.label) gets more weekly volume than the target range."))
            } else if value.total < value.targetMin {
                issues.append(.init(severity: .warning, message: "\(group.label) gets less weekly volume than the target range."))
            }
        }

        for conflict in RecoveryModel.conflicts(days: plan.days, catalog: catalog) {
            let message = "\(conflict.group.label) is trained hard on consecutive days (\(conflict.firstDay) and \(conflict.secondDay))."
            if conflict.firstSets >= RecoveryModel.heavyThreshold && conflict.secondSets >= RecoveryModel.heavyThreshold {
                issues.append(.init(severity: .error, message: message))
            } else {
                issues.append(.init(severity: .warning, message: message))
            }
        }

        for day in training {
            let label = day.weekday.map { "day \($0)" } ?? "day \(day.dayIndex + 1)"
            // A session shorter than the window is safe; filler sets are never
            // invented to fill a clock. Overrunning the window is the error.
            if day.estimatedMinutes > preferences.sessionMinutes + 5 {
                issues.append(.init(severity: .error, message: "The session on \(label) does not fit your \(preferences.sessionMinutes)-minute window."))
            }
            if day.exercises.count > 7 {
                issues.append(.init(severity: .error, message: "The session on \(label) has too many exercises for one visit."))
            }

            var patterns: [MovementPattern: Int] = [:]
            var seenCompound = false
            var warnedOrder = false
            for item in day.exercises {
                guard let exercise = byID[item.exerciseId] else { continue }
                if !ExerciseSelectionEngine.isAvailable(exercise, equipment: preferences.equipment) {
                    issues.append(.init(severity: .error, message: "“\(exercise.name)” needs equipment you have not selected."))
                }
                if preferences.avoidExercises.contains(item.exerciseId) {
                    issues.append(.init(severity: .error, message: "“\(exercise.name)” is on your avoid list."))
                }
                if let pattern = exercise.movementPattern {
                    patterns[pattern, default: 0] += 1
                }
                let compound = ExerciseShape.isCompound(exercise)
                if !compound && !seenCompound && !warnedOrder && day.exercises.count > 2 {
                    warnedOrder = true
                    issues.append(.init(severity: .warning, message: "The session on \(label) starts with isolation work before a compound movement."))
                }
                if compound { seenCompound = true }
            }
            if let repeated = patterns.first(where: { $0.value > 2 }) {
                issues.append(.init(severity: .warning, message: "The session on \(label) repeats the \(repeated.key.label.lowercased()) pattern \(repeated.value) times."))
            }
        }

        return issues
    }
}

// MARK: - Narrative (AI optional; these texts work offline)

enum ProgrammeNarrative {
    static func splitSummary(profile: Profile, preferences: Preferences) -> ProgrammeSplit {
        let summary = TrainingProfileSummary.make(profile: profile, preferences: preferences)
        return TrainingSplitSelector.select(summary: summary)
    }

    static func volumeSummary(_ report: WeeklyVolumeReport) -> String {
        let parts = MuscleGroup.trainingGroups.compactMap { group -> String? in
            guard let value = report.byGroup[group], value.direct > 0 else { return nil }
            return "\(group.label) \(Int(value.direct.rounded())) sets"
        }
        return parts.joined(separator: " · ")
    }

    static func dayPurpose(day: WorkoutDay, catalog: [Exercise], splitName: String) -> String {
        guard !day.isRestDay else {
            return "A planned rest day. Recovery is where the training effect happens."
        }
        let byID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let exercises = day.exercises.compactMap { byID[$0.exerciseId] }
        let groups = Set(exercises.flatMap(\.primaryGroups)).sorted { $0.displayOrder < $1.displayOrder }
        let compounds = exercises.filter { ExerciseShape.isCompound($0) }.count
        let isolations = exercises.count - compounds
        let groupList = groups.map(\.label).joined(separator: ", ")
        var text = groups.count == 1 ? "\(groupList) is the target today. " : "\(groupList) are the target today. "
        var mix: [String] = []
        if compounds > 0 { mix.append("\(compounds) compound") }
        if isolations > 0 { mix.append("\(isolations) isolation") }
        text += "\(mix.joined(separator: " and ")) exercises keep the session within about \(day.estimatedMinutes) minutes. "
        text += "This day is part of your \(splitName) structure."
        return text
    }

    static func progressionSummary(_ block: ProgrammeBlock) -> String {
        let list = block.weeks_.map { "W\($0.index) \($0.label)" }.joined(separator: " · ")
        return "\(block.weeks)-week plan: \(list)"
    }
}
