import Foundation

// MARK: - IDs

enum IDs {
    static func uuid() -> String {
        UUID().uuidString.lowercased()
    }
}

// MARK: - Dates

enum FormaDate {
    private static let withFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let withoutFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static func parse(_ value: String) -> Date? {
        if let date = withFractional.date(from: value) { return date }
        if let date = withoutFractional.date(from: value) { return date }
        // Backends can return timezone offsets without a colon (e.g. +0000).
        let normalised = value.replacingOccurrences(of: " ", with: "T")
        if let date = withFractional.date(from: normalised) { return date }
        if let date = withoutFractional.date(from: normalised) { return date }
        return nil
    }

    static func string(_ date: Date) -> String {
        withFractional.string(from: date)
    }
}

extension JSONDecoder {
    static var forma: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            guard let date = FormaDate.parse(raw) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Unrecognised date: \(raw)"
                )
            }
            return date
        }
        return decoder
    }
}

extension JSONEncoder {
    static var forma: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(FormaDate.string(date))
        }
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

// MARK: - Display

enum Formatters {
    static func clock(_ seconds: Int) -> String {
        let safe = max(0, seconds)
        let hours = safe / 3600
        let minutes = (safe % 3600) / 60
        let secs = safe % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    static func minutesLabel(_ seconds: Int) -> String {
        let minutes = Int((Double(seconds) / 60).rounded())
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) hr" : "\(hours) hr \(rest) min"
    }

    static func duration(minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) hr" : "\(hours) hr \(rest) min"
    }

    static func longDate(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated))
    }

    static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    static func timeOfDay(_ value: String) -> String {
        let parts = value.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { return value }
        let suffix = hour >= 12 ? "PM" : "AM"
        let display = hour % 12 == 0 ? 12 : hour % 12
        return "\(display):\(String(format: "%02d", minute)) \(suffix)"
    }

    /// Converts a "HH:mm" reminder time into an hour/minute pair.
    static func hourMinute(_ value: String) -> (hour: Int, minute: Int) {
        let parts = value.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else {
            return (18, 0)
        }
        return (min(max(hour, 0), 23), min(max(minute, 0), 59))
    }

    static func weekdayFull(_ weekday: Int) -> String {
        let calendar = Calendar.current
        let symbols = calendar.weekdaySymbols
        guard (1...7).contains(weekday) else { return "—" }
        // Calendar weekday symbols start on Sunday; reminders use ISO weekdays.
        let index = weekday == 7 ? 0 : weekday
        return symbols[index]
    }

    /// Weight shown in the user's preferred units. Stored values are always kilograms.
    static func weight(kilograms: Double, units: UnitSystem) -> String {
        if units == .kg {
            let rounded = (kilograms * 10).rounded() / 10
            return rounded == rounded.rounded() ? "\(Int(rounded)) kg" : String(format: "%.1f kg", rounded)
        }
        let pounds = kilograms * 2.2046226218
        let rounded = (pounds * 10).rounded() / 10
        return rounded == rounded.rounded() ? "\(Int(rounded)) lb" : String(format: "%.1f lb", rounded)
    }

    /// A value and its unit, set at different sizes on metric cards.
    static func durationParts(_ seconds: Int) -> (value: String, unit: String) {
        let minutes = Int((Double(seconds) / 60).rounded())
        if (1..<60).contains(seconds) { return ("<1", "min") }
        if minutes < 60 { return ("\(minutes)", "min") }
        return ("\(minutes / 60)h \(minutes % 60)m", "")
    }

    static func volumeParts(kilograms: Double, units: UnitSystem) -> (value: String, unit: String) {
        let value = units == .kg ? kilograms : kilograms * 2.2046226218
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        formatter.roundingMode = .halfUp
        return (formatter.string(from: NSNumber(value: value)) ?? "\(Int(value.rounded()))", units.abbreviation)
    }

    static func joined(_ parts: (value: String, unit: String)) -> String {
        parts.unit.isEmpty ? parts.value : "\(parts.value) \(parts.unit)"
    }

    static func bodyWeight(kilograms: Double?, units: UnitSystem) -> String {
        guard let kilograms, kilograms > 0 else { return "—" }
        return weight(kilograms: kilograms, units: units)
    }
}

// MARK: - Training analytics

enum TrainingStats {
    static func startOfWeek(_ reference: Date = Date(), calendar: Calendar = .current) -> Date {
        let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: reference)
        return calendar.date(from: components) ?? reference
    }

    static func dateKey(_ date: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: date)
    }

    static func completedSessions(_ sessions: [WorkoutSession]) -> [WorkoutSession] {
        sessions.filter { $0.status == .completed && $0.endedAt != nil }
    }

    static func sessionsOnDay(_ sessions: [WorkoutSession], date: Date, calendar: Calendar = .current) -> [WorkoutSession] {
        completedSessions(sessions).filter { calendar.isDate($0.startedAt, inSameDayAs: date) }
    }

    static func activeDayKeys(_ sessions: [WorkoutSession], calendar: Calendar = .current) -> Set<Date> {
        Set(completedSessions(sessions).map { calendar.startOfDay(for: $0.startedAt) })
    }

    static func currentWeekCount(_ sessions: [WorkoutSession], reference: Date = Date(), calendar: Calendar = .current) -> Int {
        let start = startOfWeek(reference, calendar: calendar)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? reference
        return completedSessions(sessions).filter { $0.startedAt >= start && $0.startedAt < end }.count
    }

    struct WeekCount: Identifiable {
        let start: Date
        let value: Int
        var id: Date { start }
        var label: String { start.formatted(.dateTime.day().month(.abbreviated)) }
    }

    static func lastWeeksCounts(_ sessions: [WorkoutSession], weeks: Int, reference: Date = Date(), calendar: Calendar = .current) -> [WeekCount] {
        let currentStart = startOfWeek(reference, calendar: calendar)
        return (0..<weeks).map { index in
            let start = calendar.date(byAdding: .weekOfYear, value: -(weeks - 1 - index), to: currentStart) ?? currentStart
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let value = completedSessions(sessions).filter { $0.startedAt >= start && $0.startedAt < end }.count
            return WeekCount(start: start, value: value)
        }
    }

    struct DayCount: Identifiable {
        let start: Date
        let value: Int
        var id: Date { start }
        var label: String { start.formatted(.dateTime.weekday(.narrow)) }
    }

    static func lastDaysCounts(_ sessions: [WorkoutSession], days: Int, reference: Date = Date(), calendar: Calendar = .current) -> [DayCount] {
        let today = calendar.startOfDay(for: reference)
        return (0..<days).map { index in
            let start = calendar.date(byAdding: .day, value: -(days - 1 - index), to: today) ?? today
            let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
            let value = completedSessions(sessions).filter { $0.startedAt >= start && $0.startedAt < end }.count
            return DayCount(start: start, value: value)
        }
    }

    /// What was actually logged on one calendar day.
    struct DayActivity: Identifiable, Equatable {
        let date: Date
        var workouts = 0
        var seconds = 0
        var sets = 0
        var reps = 0
        var volumeKg = 0.0
        var id: Date { date }

        static func + (a: DayActivity, b: DayActivity) -> DayActivity {
            DayActivity(
                date: a.date,
                workouts: a.workouts + b.workouts,
                seconds: a.seconds + b.seconds,
                sets: a.sets + b.sets,
                reps: a.reps + b.reps,
                volumeKg: a.volumeKg + b.volumeKg
            )
        }
    }

    /// Weight times reps over every set logged with a weight.
    static func sessionVolume(_ session: WorkoutSession) -> Double {
        session.sets.reduce(0) { $0 + ($1.weightKg ?? 0) * Double($1.reps) }
    }

    /// One entry per day, oldest first, including days without training.
    static func activity(_ sessions: [WorkoutSession], from start: Date, days: Int, calendar: Calendar = .current) -> [DayActivity] {
        let byDay = Dictionary(grouping: completedSessions(sessions)) { calendar.startOfDay(for: $0.startedAt) }
        let first = calendar.startOfDay(for: start)
        return (0..<days).map { offset in
            let moved = calendar.date(byAdding: .day, value: offset, to: first) ?? first
            let date = calendar.startOfDay(for: moved)
            return (byDay[date] ?? []).reduce(DayActivity(date: date)) { total, session in
                total + DayActivity(
                    date: date,
                    workouts: 1,
                    seconds: session.durationSeconds,
                    sets: session.sets.count,
                    reps: sessionReps(session),
                    volumeKg: sessionVolume(session)
                )
            }
        }
    }

    static func weekActivity(_ sessions: [WorkoutSession], containing date: Date, calendar: Calendar = .current) -> [DayActivity] {
        activity(sessions, from: startOfWeek(date, calendar: calendar), days: 7, calendar: calendar)
    }

    /// This week so far minus the same number of days of last week, in seconds.
    /// Nil when last week had no training, because there is nothing to compare with.
    static func secondsAheadOfLastWeek(_ sessions: [WorkoutSession], today: Date, calendar: Calendar = .current) -> Int? {
        let start = startOfWeek(today, calendar: calendar)
        let elapsed = (calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: today)).day ?? 0) + 1
        guard let previous = calendar.date(byAdding: .day, value: -7, to: start) else { return nil }
        let lastWeek = activity(sessions, from: previous, days: 7, calendar: calendar)
        guard total(lastWeek).workouts > 0 else { return nil }
        let soFar = total(activity(sessions, from: start, days: elapsed, calendar: calendar)).seconds
        return soFar - total(Array(lastWeek.prefix(elapsed))).seconds
    }

    static func total(_ days: [DayActivity]) -> DayActivity {
        days.dropFirst().reduce(days.first ?? DayActivity(date: Date())) { $0 + $1 }
    }

    struct MuscleSets: Identifiable, Equatable {
        let group: MuscleGroup
        let sets: Int
        var id: String { group.rawValue }
    }

    /// Logged working sets per primary muscle group for sessions started from `since` and before `until`.
    static func muscleSets(_ sessions: [WorkoutSession], catalog: [Exercise], since: Date, until: Date = .distantFuture) -> [MuscleSets] {
        let byID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var counts: [MuscleGroup: Int] = [:]
        for session in completedSessions(sessions) where session.startedAt >= since && session.startedAt < until {
            for set in session.sets where !set.isWarmupSet {
                for group in byID[set.exerciseId]?.primaryGroups ?? [] {
                    counts[group, default: 0] += 1
                }
            }
        }
        return counts.map { MuscleSets(group: $0.key, sets: $0.value) }
            .sorted { $0.sets != $1.sets ? $0.sets > $1.sets : $0.group.rawValue < $1.group.rawValue }
    }

    struct PersonalRecord: Identifiable, Equatable {
        let exerciseId: String
        let weightKg: Double
        let reps: Int
        let achievedAt: Date
        /// Top weight of the latest session minus the one before it; nil with one session.
        let changeKg: Double?
        var id: String { exerciseId }
    }

    /// Heaviest logged set per exercise, most recently achieved first.
    static func personalRecords(_ sessions: [WorkoutSession]) -> [PersonalRecord] {
        var perExercise: [String: [CompletedSet]] = [:]
        var tops: [String: [Double]] = [:]
        for session in completedSessions(sessions).sorted(by: { $0.startedAt < $1.startedAt }) {
            let weighted = session.sets.filter { !$0.isWarmupSet && ($0.weightKg ?? 0) > 0 && $0.reps > 0 }
            for (id, sets) in Dictionary(grouping: weighted, by: \.exerciseId) {
                perExercise[id, default: []] += sets
                tops[id, default: []].append(sets.compactMap(\.weightKg).max() ?? 0)
            }
        }
        return perExercise.compactMap { id, sets in
            let best = sets.min { a, b in
                let (x, y) = (a.weightKg ?? 0, b.weightKg ?? 0)
                if x != y { return x > y }
                if a.reps != b.reps { return a.reps > b.reps }
                return a.completedAt < b.completedAt
            }
            guard let best, let weight = best.weightKg else { return nil }
            let history = tops[id] ?? []
            let change = history.count > 1 ? history[history.count - 1] - history[history.count - 2] : nil
            return PersonalRecord(exerciseId: id, weightKg: weight, reps: best.reps, achievedAt: best.completedAt, changeKg: change)
        }
        .sorted { $0.achievedAt > $1.achievedAt }
    }

    struct MonthCount: Identifiable {
        let start: Date
        let value: Int
        var id: Date { start }
        var label: String { start.formatted(.dateTime.month(.abbreviated)) }
    }

    static func lastMonthsCounts(_ sessions: [WorkoutSession], months: Int, reference: Date = Date(), calendar: Calendar = .current) -> [MonthCount] {
        let components = calendar.dateComponents([.year, .month], from: reference)
        let currentStart = calendar.date(from: components) ?? reference
        return (0..<months).map { index in
            let start = calendar.date(byAdding: .month, value: -(months - 1 - index), to: currentStart) ?? currentStart
            let end = calendar.date(byAdding: .month, value: 1, to: start) ?? start
            let value = completedSessions(sessions).filter { $0.startedAt >= start && $0.startedAt < end }.count
            return MonthCount(start: start, value: value)
        }
    }

    /// Consecutive calendar days with a completed session, counting back from today or yesterday.
    static func currentStreak(_ sessions: [WorkoutSession], reference: Date = Date(), calendar: Calendar = .current) -> Int {
        let days = activeDayKeys(sessions, calendar: calendar)
        var day = calendar.startOfDay(for: reference)
        if !days.contains(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day), days.contains(yesterday) else {
                return 0
            }
            day = yesterday
        }
        var streak = 0
        while days.contains(day) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return streak
    }

    static func totalReps(_ sets: [CompletedSet]) -> Int {
        sets.reduce(0) { $0 + $1.reps }
    }

    /// Form-analysis reps are stored in the analysis record, never as completed
    /// sets, so adding them here cannot double-count.
    static func sessionReps(_ session: WorkoutSession) -> Int {
        totalReps(session.sets) + (session.formAnalysis?.repCount ?? 0)
    }

    static func sessionSubtitle(_ session: WorkoutSession) -> String {
        let base = "\(Formatters.shortDate(session.startedAt)) · \(Formatters.minutesLabel(session.durationSeconds))"
        guard let form = session.formAnalysis else {
            return "\(base) · \(session.sets.count) sets"
        }
        let reps = form.repCount.map { "\($0) reps" } ?? "reps unavailable"
        return "\(base) · \(reps) · form check"
    }
}
