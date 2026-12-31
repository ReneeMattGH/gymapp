import SwiftUI

struct ProgressScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.formaPalette) private var palette
    @State private var showCheckIn = false
    @State private var showAllHistory = false
    @State private var pickedDate: Date?
    @State private var range: Range = .month
    @State private var dayMetric: DayMetric = .time
    @State private var pickedTrend: TrendMetric?
    @State private var trendIndex: Int?
    @State private var bucketIndex: Int?
    @State private var weightIndex: Int?

    private static let historyPreview = 5

    private enum Range: String, CaseIterable, Identifiable {
        case week, month, threeMonths, year

        var id: String { rawValue }

        var label: String {
            switch self {
            case .week: "1W"
            case .month: "1M"
            case .threeMonths: "3M"
            case .year: "1Y"
            }
        }

        var title: String {
            switch self {
            case .week: "Sessions per day"
            case .month, .threeMonths: "Sessions per week"
            case .year: "Sessions per month"
            }
        }

        var subtitle: String {
            switch self {
            case .week: "Seven days"
            case .month: "Four weeks"
            case .threeMonths: "Thirteen weeks"
            case .year: "Twelve months"
            }
        }

        var days: Int {
            switch self {
            case .week: 7
            case .month: 28
            case .threeMonths: 91
            case .year: 365
            }
        }
    }

    private struct ChartBucket {
        let label: String
        let value: Int
    }

    private enum DayMetric: String, CaseIterable {
        case time = "Time", sets = "Sets", volume = "Volume"

        func value(_ day: TrainingStats.DayActivity) -> Double {
            switch self {
            case .time: Double(day.seconds)
            case .sets: Double(day.sets)
            case .volume: day.volumeKg
            }
        }

        func parts(_ value: Double, units: UnitSystem) -> (value: String, unit: String) {
            switch self {
            case .time: Formatters.durationParts(Int(value))
            case .sets: ("\(Int(value))", Int(value) == 1 ? "set" : "sets")
            case .volume: Formatters.volumeParts(kilograms: value, units: units)
            }
        }
    }

    private enum TrendMetric: String, CaseIterable {
        case volume, reps, time

        var title: String {
            switch self {
            case .volume: "Training volume"
            case .reps: "Reps per session"
            case .time: "Session length"
            }
        }

        func value(_ session: WorkoutSession) -> Double {
            switch self {
            case .volume: TrainingStats.sessionVolume(session)
            case .reps: Double(TrainingStats.sessionReps(session))
            case .time: Double(session.durationSeconds)
            }
        }

        func parts(_ value: Double, units: UnitSystem) -> (value: String, unit: String) {
            switch self {
            case .volume: Formatters.volumeParts(kilograms: value, units: units)
            case .reps: ("\(Int(value.rounded()))", "reps")
            case .time: Formatters.durationParts(Int(value))
            }
        }
    }

    // MARK: - Period

    private var calendar: Calendar { .current }
    private var today: Date { calendar.startOfDay(for: Date()) }
    private var date: Date { pickedDate ?? today }
    private var trained: Set<Date> { TrainingStats.activeDayKeys(model.sessions) }

    /// The reporting period ends with the selected date.
    private var until: Date { calendar.date(byAdding: .day, value: 1, to: date) ?? .distantFuture }
    private var since: Date { calendar.date(byAdding: .day, value: 1 - range.days, to: date) ?? .distantPast }

    /// Reaches back to the first session, at least four weeks and at most a year.
    private var days: [Date] {
        let fourWeeks = calendar.date(byAdding: .day, value: -27, to: today) ?? today
        let year = calendar.date(byAdding: .day, value: -364, to: today) ?? today
        let first = max(min(trained.min() ?? today, fourWeeks), year)
        let count = calendar.dateComponents([.day], from: first, to: today).day ?? 0
        return (0...max(0, count)).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: first).map { calendar.startOfDay(for: $0) }
        }
    }

    private var sessionPoints: [WorkoutSession] {
        Array(
            model.completedSessions
                .filter { $0.startedAt >= since && $0.startedAt < until }
                .sorted { $0.startedAt < $1.startedAt }
                .suffix(40)
        )
    }

    private var weightRecords: [ProgressRecord] {
        model.progressRecords
            .filter { $0.bodyweightKg != nil }
            .sorted { $0.recordedAt < $1.recordedAt }
    }

    private func select(_ day: Date) {
        pickedDate = day == today ? nil : day
        trendIndex = nil
        bucketIndex = nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    header.padding(.horizontal, Spacing.xl)
                    DateStrip(days: days, selected: date, trained: trained, onSelect: select)
                    VStack(alignment: .leading, spacing: DashboardSpec.section) {
                        daySection
                        trendSection
                        recordsSection
                        allTimeSection
                        checkInSection
                        historySection
                    }
                    .padding(.horizontal, Spacing.xl)
                }
                .padding(.top, Spacing.md)
                .padding(.bottom, Spacing.xxl)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .background(FormaBackground())
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showCheckIn) {
            CheckInView()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(palette.background)
        }
    }

    private var header: some View {
        HStack {
            Text("Progress")
                .font(FormaFont.displayFont(30, weight: .bold))
                .foregroundStyle(palette.text)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.sm)
            if date != today {
                Button {
                    Haptics.selection()
                    select(today)
                } label: {
                    Text("Today")
                        .font(FormaFont.bodyFont(13, weight: .semibold))
                        .foregroundStyle(palette.accentText)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(palette.accentSoft, in: Capsule())
                }
                .buttonStyle(PressableScaleStyle())
            } else {
                Text(date.formatted(.dateTime.month(.wide).year()))
                    .font(FormaFont.bodyFont(13, weight: .medium))
                    .foregroundStyle(palette.textSecondary)
            }
        }
        .frame(minHeight: 44)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(FormaFont.displayFont(18, weight: .semibold))
            .foregroundStyle(palette.text)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Selected day

    private var daySection: some View {
        let week = TrainingStats.weekActivity(model.sessions, containing: date)
        let day = week.first { $0.date == date } ?? TrainingStats.DayActivity(date: date)
        let total = TrainingStats.total(week)
        let weekWord = week.contains { $0.date == today } ? "this week" : "that week"
        let time = Formatters.durationParts(day.seconds)
        let volume = Formatters.volumeParts(kilograms: day.volumeKg, units: model.units)
        let weekTime = Formatters.joined(Formatters.durationParts(total.seconds))
        let weekVolume = Formatters.joined(Formatters.volumeParts(kilograms: total.volumeKg, units: model.units))
        return VStack(alignment: .leading, spacing: DashboardSpec.gap) {
            sectionTitle(date == today ? "Today" : Formatters.longDate(date))
            HStack(spacing: DashboardSpec.gap) {
                MetricCard(title: "Duration", systemImage: "timer", value: time.value, unit: time.unit, caption: "\(weekTime) \(weekWord)")
                MetricCard(title: "Volume", systemImage: "scalemass.fill", value: volume.value, unit: volume.unit, caption: "\(weekVolume) \(weekWord)")
            }
            .cardEntrance(0)
            weekCard(week, day: day, total: total)
                .cardEntrance(1)
            ForEach(TrainingStats.sessionsOnDay(model.sessions, date: date)) { session in
                SessionLink(session: session)
            }
        }
    }

    /// The week around the selected date. Picking a bar moves the date.
    private func weekCard(_ week: [TrainingStats.DayActivity], day: TrainingStats.DayActivity, total: TrainingStats.DayActivity) -> some View {
        let parts = dayMetric.parts(dayMetric.value(day), units: model.units)
        return DashboardCard {
            ChartHeader(
                systemImage: "chart.bar.fill",
                title: "Activity",
                value: parts.value,
                unit: parts.unit,
                caption: "\(Formatters.shortDate(week.first?.date ?? date)) – \(Formatters.shortDate(week.last?.date ?? date))"
            )
            if trained.isEmpty {
                ChartEmpty(message: "Finish a workout to start this chart.")
            } else {
                RoundedBars(
                    items: BarItem.week(week, today: today) { dayMetric.value($0) },
                    selectedIndex: week.firstIndex { $0.date == date } ?? 0
                ) { select(week[$0].date) }
                .padding(.top, Spacing.lg)
                MetricTabs(
                    items: DayMetric.allCases.map { metric in
                        (label: metric.rawValue, value: Formatters.joined(metric.parts(metric.value(total), units: model.units)))
                    },
                    selectedIndex: DayMetric.allCases.firstIndex(of: dayMetric) ?? 0
                ) { dayMetric = DayMetric.allCases[$0] }
                .padding(.top, Spacing.lg)
            }
        }
    }

    // MARK: - Trends

    private var trendSection: some View {
        VStack(alignment: .leading, spacing: DashboardSpec.gap) {
            sectionTitle(date == today ? "Trends" : "Trends to \(Formatters.shortDate(date))")
            SegmentedControl(
                options: Range.allCases.map(\.label),
                selectedIndex: Range.allCases.firstIndex(of: range) ?? 0,
                accessibilityLabels: Range.allCases.map(Self.accessibilityLabel(for:))
            ) { index in
                range = Range.allCases[index]
                trendIndex = nil
                bucketIndex = nil
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Chart time range")
            trendCard
            // One week is already the chart above.
            if range != .week { sessionsCard }
            muscleBalance
        }
    }

    private static func accessibilityLabel(for range: Range) -> String {
        switch range {
        case .week: "One week"
        case .month: "One month"
        case .threeMonths: "Three months"
        case .year: "One year"
        }
    }

    private var trendCard: some View {
        let sessions = sessionPoints
        let weighted = sessions.contains { TrainingStats.sessionVolume($0) > 0 }
        // Bodyweight-only training has no volume, so lead with reps there.
        let metric = pickedTrend ?? (weighted || sessions.isEmpty ? .volume : .reps)
        let values = sessions.map { metric.value($0) }
        let index = min(max(0, values.count - 1), trendIndex ?? values.count - 1)
        let empty = values.isEmpty || (metric == .volume && !weighted)
        let parts = metric.parts(empty ? 0 : values[index], units: model.units)
        return DashboardCard {
            ChartHeader(
                systemImage: "chart.line.uptrend.xyaxis",
                title: metric.title,
                value: empty ? "–" : parts.value,
                unit: empty ? "" : parts.unit,
                caption: empty ? range.subtitle : Formatters.shortDate(sessions[index].startedAt)
            )
            if values.isEmpty {
                ChartEmpty(message: "No sessions in this period.")
            } else {
                if empty {
                    ChartEmpty(message: "Log a weight with your sets to see volume here.")
                } else {
                    TrendLine(
                        values: values,
                        selectedIndex: index,
                        description: "\(metric.title), \(values.count) sessions, latest \(Formatters.joined(metric.parts(values.last ?? 0, units: model.units)))"
                    ) { trendIndex = $0 }
                    .padding(.top, Spacing.md)
                    if let first = sessions.first, let last = sessions.last, sessions.count > 1 {
                        HStack {
                            Text(Formatters.shortDate(first.startedAt))
                            Spacer()
                            Text(Formatters.shortDate(last.startedAt))
                        }
                        .font(FormaFont.bodyFont(11, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                    }
                }
                MetricTabs(
                    items: TrendMetric.allCases.map { option in
                        let average = sessions.reduce(0) { $0 + option.value($1) } / Double(max(1, sessions.count))
                        let text = option == .volume && !weighted ? "–" : Formatters.joined(option.parts(average, units: model.units))
                        return (label: "Avg \(option.rawValue)", value: text)
                    },
                    selectedIndex: TrendMetric.allCases.firstIndex(of: metric) ?? 0
                ) { pickedTrend = TrendMetric.allCases[$0] }
                .padding(.top, empty ? 0 : Spacing.lg)
            }
        }
    }

    private var sessionsCard: some View {
        let buckets: [ChartBucket] = range == .year
            ? TrainingStats.lastMonthsCounts(model.sessions, months: 12, reference: date).map { ChartBucket(label: $0.label, value: $0.value) }
            : TrainingStats.lastWeeksCounts(model.sessions, weeks: range == .month ? 4 : 13, reference: date).map { ChartBucket(label: $0.label, value: $0.value) }
        let index = min(buckets.count - 1, bucketIndex ?? buckets.count - 1)
        let bucket = buckets[index]
        return DashboardCard {
            ChartHeader(
                systemImage: "calendar",
                title: range.title,
                value: "\(bucket.value)",
                unit: bucket.value == 1 ? "session" : "sessions",
                caption: range == .year ? bucket.label : "Week of \(bucket.label)"
            )
            if buckets.allSatisfy({ $0.value == 0 }) {
                ChartEmpty(message: "No sessions in this period.")
            } else {
                RoundedBars(
                    items: buckets.map { BarItem(label: $0.label, value: Double($0.value), description: "\($0.label), \($0.value) sessions") },
                    selectedIndex: index
                ) { bucketIndex = $0 }
                .padding(.top, Spacing.lg)
            }
        }
    }

    private func chartCard<Content: View>(
        title: String,
        subtitle: String,
        empty: Bool,
        emptyMessage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        DashboardCard {
            HStack(spacing: 10) {
                IconBadge(systemImage: "dumbbell.fill")
                Text(title)
                    .font(FormaFont.displayFont(16, weight: .semibold))
                    .foregroundStyle(palette.text)
                Spacer(minLength: Spacing.sm)
                Text(subtitle)
                    .font(FormaFont.bodyFont(12.5))
                    .foregroundStyle(palette.textSecondary)
            }
            if empty {
                ChartEmpty(message: emptyMessage)
            } else {
                VStack(spacing: Spacing.md) { content() }
                    .padding(.top, Spacing.lg)
            }
        }
    }

    // MARK: - Muscle balance and records

    private var muscleBalance: some View {
        let rows = TrainingStats.muscleSets(model.sessions, catalog: model.exercises, since: since, until: until)
        let top = rows.map(\.sets).max() ?? 1
        return chartCard(
            title: "Muscle balance",
            subtitle: range.subtitle,
            empty: rows.isEmpty,
            emptyMessage: "Log sets to see which muscles you train."
        ) {
            ForEach(rows) { row in
                BarRow(
                    label: row.group.label,
                    value: "\(row.sets) \(row.sets == 1 ? "set" : "sets")",
                    fraction: Double(row.sets) / Double(top)
                )
            }
        }
    }

    private var recordsSection: some View {
        let records = Array(TrainingStats.personalRecords(model.sessions).prefix(5))
        return VStack(alignment: .leading, spacing: Spacing.md) {
            SectionHeader(title: "Personal records")
            if records.isEmpty {
                DashboardCard {
                    ChartEmpty(message: "Log a weight with your sets and your heaviest lifts appear here.")
                }
            } else {
                GroupCard {
                    ForEach(Array(records.enumerated()), id: \.element.id) { index, record in
                        recordRow(record)
                        if index != records.count - 1 { FormaDivider() }
                    }
                }
            }
        }
    }

    private func recordRow(_ record: TrainingStats.PersonalRecord) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.exerciseName(record.exerciseId))
                    .font(FormaFont.bodyFont(14, weight: .semibold))
                    .foregroundStyle(palette.text)
                Text(Formatters.shortDate(record.achievedAt))
                    .font(FormaFont.bodyFont(11))
                    .foregroundStyle(palette.textTertiary)
            }
            Spacer(minLength: Spacing.sm)
            VStack(alignment: .trailing, spacing: 0) {
                Text("\(Formatters.weight(kilograms: record.weightKg, units: model.units)) × \(record.reps)")
                    .font(FormaFont.displayFont(17, weight: .bold))
                    .foregroundStyle(palette.text)
                if let change = record.changeKg, abs(change) >= 0.1 {
                    Text("\(change > 0 ? "+" : "−")\(Formatters.weight(kilograms: abs(change), units: model.units)) last session")
                        .font(FormaFont.bodyFont(11, weight: .medium))
                        .foregroundStyle(change > 0 ? palette.accentText : palette.textSecondary)
                }
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    // MARK: - All time

    private var allTimeSection: some View {
        let sessions = model.completedSessions
        let streak = TrainingStats.currentStreak(model.sessions)
        let reps = sessions.reduce(0) { $0 + TrainingStats.sessionReps($1) }
        let rows: [(label: String, value: String)] = [
            ("Workouts", "\(sessions.count)"),
            ("Time trained", Formatters.joined(Formatters.durationParts(sessions.reduce(0) { $0 + $1.durationSeconds }))),
            ("Reps logged", reps.formatted(.number.locale(Locale(identifier: "en_US")))),
            ("Current streak", "\(streak) \(streak == 1 ? "day" : "days")"),
        ]
        return VStack(alignment: .leading, spacing: Spacing.md) {
            SectionHeader(title: "All time")
            GroupCard {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { FormaDivider() }
                    KeyValueRow(label: row.label, value: row.value)
                        .padding(.vertical, 13)
                }
            }
        }
    }

    // MARK: - Check-ins

    private var checkInSection: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            SectionHeader(title: "Check-ins", action: (label: "Log check-in", action: { showCheckIn = true }))
            DashboardCard {
                if let latest = model.latestCheckIn {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(latest.bodyweightKg.map { Formatters.bodyWeight(kilograms: $0, units: model.units) } ?? "No weight logged")
                                .font(FormaFont.displayFont(28, weight: .bold))
                                .foregroundStyle(palette.text)
                            Text(Formatters.longDate(latest.recordedAt))
                                .font(FormaFont.bodyFont(11.5))
                                .foregroundStyle(palette.textSecondary)
                        }
                        Spacer()
                        if let change = weightChange {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(change)
                                    .font(FormaFont.bodyFont(13, weight: .semibold))
                                    .foregroundStyle(palette.accentText)
                                Text("since first")
                                    .font(FormaFont.bodyFont(11))
                                    .foregroundStyle(palette.textSecondary)
                            }
                        }
                    }
                    if let notes = latest.notes, !notes.isEmpty {
                        Text(notes)
                            .font(FormaFont.bodyFont(12.5))
                            .foregroundStyle(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, Spacing.sm)
                    }
                    if weightRecords.count >= 2 {
                        checkInChart
                    }
                } else {
                    ChartEmpty(message: "Log bodyweight and a short note whenever you want a reference point. This is optional.")
                }
            }
        }
    }

    private var weightChange: String? {
        guard let first = weightRecords.first?.bodyweightKg,
              let latest = weightRecords.last?.bodyweightKg,
              first > 0, weightRecords.count >= 2 else { return nil }
        let delta = latest - first
        guard abs(delta) >= 0.1 else { return "No change" }
        let sign = delta > 0 ? "+" : "−"
        if model.units == .kg {
            return "\(sign)\(String(format: "%.1f", abs(delta))) kg"
        }
        return "\(sign)\(String(format: "%.1f", abs(delta) * 2.2046226218)) lb"
    }

    private var checkInChart: some View {
        let recent = Array(weightRecords.suffix(12))
        let index = min(recent.count - 1, weightIndex ?? recent.count - 1)
        let record = recent[index]
        return VStack(alignment: .leading, spacing: 0) {
            TrendLine(
                values: recent.map { $0.bodyweightKg ?? 0 },
                selectedIndex: index,
                description: "Bodyweight, \(recent.count) check-ins",
                includeZero: false
            ) { weightIndex = $0 }
            Text("\(Formatters.shortDate(record.recordedAt)): \(Formatters.bodyWeight(kilograms: record.bodyweightKg, units: model.units))")
                .font(FormaFont.bodyFont(12, weight: .medium))
                .foregroundStyle(palette.textSecondary)
        }
        .padding(.top, Spacing.lg)
    }

    // MARK: - History

    private var historySection: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            SectionHeader(
                title: "Session history",
                action: model.completedSessions.count > Self.historyPreview
                    ? (label: showAllHistory ? "Show less" : "Show all", action: { showAllHistory.toggle() })
                    : nil
            )
            if model.completedSessions.isEmpty {
                DashboardCard {
                    ChartEmpty(message: "Completed workouts appear here with the sets you recorded.")
                }
            } else {
                VStack(spacing: Spacing.sm) {
                    ForEach(model.completedSessions.prefix(showAllHistory ? .max : Self.historyPreview)) { session in
                        NavigationLink {
                            SessionDetailView(session: session)
                        } label: {
                            HStack(spacing: Spacing.md) {
                                VStack(spacing: 1) {
                                    Text(session.startedAt.formatted(.dateTime.day()))
                                        .font(FormaFont.displayFont(17, weight: .bold))
                                        .foregroundStyle(palette.text)
                                    Text(session.startedAt.formatted(.dateTime.month(.abbreviated)).uppercased())
                                        .font(FormaFont.bodyFont(8.5, weight: .semibold))
                                        .foregroundStyle(palette.textTertiary)
                                }
                                .frame(width: 42, height: 42)
                                .background(palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(session.title)
                                        .font(FormaFont.bodyFont(14, weight: .semibold))
                                        .foregroundStyle(palette.text)
                                    Text(TrainingStats.sessionSubtitle(session))
                                        .font(FormaFont.bodyFont(10.5))
                                        .foregroundStyle(palette.textTertiary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(palette.textTertiary)
                            }
                            .padding(Spacing.md)
                            .background(palette.surface, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                                    .strokeBorder(palette.border, lineWidth: 1)
                            }
                        }
                        .buttonStyle(PressableScaleStyle())
                    }
                }
            }
        }
    }
}

// MARK: - Check-in

struct CheckInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.formaPalette) private var palette
    @State private var weight = ""
    @State private var notes = ""
    @State private var error: String?
    @State private var saving = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeading(
                title: "Log check-in",
                subtitle: "Optional. Bodyweight is a reference point, not a score.",
                onClose: { dismiss() }
            )
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.xl)

            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    if let error {
                        ErrorBanner(message: error)
                    }
                    FormaTextField(
                        label: "Bodyweight (\(model.units.abbreviation))",
                        placeholder: "Optional",
                        text: $weight,
                        keyboard: .decimalPad,
                        suffix: model.units.abbreviation
                    )
                    FormaTextEditor(
                        label: "Notes (optional)",
                        placeholder: "Energy, sleep, appetite, anything worth remembering",
                        text: $notes
                    )
                    NoticeBanner(
                        message: "Elha does not give diet plans or weight-loss targets. If bodyweight is complicated for you, skip this and focus on how you feel and perform.",
                        systemImage: "info.circle"
                    )
                }
                .padding(Spacing.xl)
            }
            .scrollIndicators(.hidden)

            PrimaryButton(title: "Save check-in", systemImage: "checkmark", isLoading: saving) {
                save()
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.bottom, Spacing.lg)
        }
        .background(FormaBackground())
        .onAppear {
            if weight.isEmpty, let latest = model.latestCheckIn?.bodyweightKg {
                let value = model.units == .kg ? latest : latest * 2.2046226218
                weight = String(format: "%.1f", value)
            }
        }
    }

    private func save() {
        error = nil
        var kilograms: Double?
        let trimmed = weight.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        if !trimmed.isEmpty {
            guard let entered = Double(trimmed), entered > 20, entered < 400 else {
                error = "Enter a bodyweight in \(model.units.abbreviation) or leave it blank."
                return
            }
            kilograms = model.units == .kg ? entered : entered / 2.2046226218
        }
        saving = true
        Task { @MainActor in
            do {
                _ = try await model.addCheckIn(weightKg: kilograms, notes: notes)
                Haptics.success()
                saving = false
                dismiss()
            } catch {
                self.error = error.localizedDescription
                saving = false
            }
        }
    }
}

// MARK: - Session detail

struct SessionDetailView: View {
    let session: WorkoutSession
    @Environment(AppModel.self) private var model
    @Environment(\.formaPalette) private var palette

    private var grouped: [(exerciseId: String, sets: [CompletedSet])] {
        var order: [String] = []
        var dict: [String: [CompletedSet]] = [:]
        for set in session.sets {
            if dict[set.exerciseId] == nil { order.append(set.exerciseId) }
            dict[set.exerciseId, default: []].append(set)
        }
        return order.map { ($0, dict[$0]?.sorted { $0.setNumber < $1.setNumber } ?? []) }
    }

    private var totalVolume: Double? {
        let values = session.sets.compactMap { set in
            set.weightKg.map { $0 * Double(set.reps) }
        }
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                PageHeading(
                    eyebrow: Formatters.longDate(session.startedAt),
                    title: session.title,
                    subtitle: endedLabel
                )
                HStack(spacing: Spacing.sm) {
                    StatTile(value: Formatters.minutesLabel(session.durationSeconds), label: "Duration")
                    if let form = session.formAnalysis {
                        StatTile(value: form.repCount.map(String.init) ?? "—", label: "Reps", detail: "validated")
                        StatTile(value: "\(form.trackingInterruptions)", label: "Gaps")
                    } else {
                        StatTile(value: "\(session.sets.count)", label: "Sets")
                        StatTile(value: "\(TrainingStats.sessionReps(session))", label: "Reps")
                    }
                }
                formAnalysisCard
                if let totalVolume {
                    FormaCard(style: .raised) {
                        KeyValueRow(
                            label: "Logged volume",
                            value: Formatters.weight(kilograms: totalVolume, units: model.units).replacingOccurrences(of: " kg", with: " kg total").replacingOccurrences(of: " lb", with: " lb total"),
                            valueColor: palette.accentText
                        )
                        Text("Only sets with a recorded weight are counted.")
                            .font(FormaFont.bodyFont(10.5))
                            .foregroundStyle(palette.textTertiary)
                    }
                }
                if grouped.isEmpty, session.formAnalysis == nil {
                    FormaEmptyState(
                        systemImage: "list.bullet.clipboard",
                        title: "No sets recorded",
                        message: "This session was saved without completed sets."
                    )
                } else if !grouped.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.md) {
                        SectionHeader(title: "Exercises")
                        ForEach(grouped, id: \.exerciseId) { group in
                            VStack(alignment: .leading, spacing: Spacing.sm) {
                                Text(model.exerciseName(group.exerciseId))
                                    .font(FormaFont.bodyFont(14, weight: .semibold))
                                    .foregroundStyle(palette.text)
                                ForEach(group.sets) { set in
                                    HStack {
                                        Text("Set \(set.setNumber)")
                                            .font(FormaFont.bodyFont(12))
                                            .foregroundStyle(palette.textTertiary)
                                            .frame(width: 56, alignment: .leading)
                                        Text("\(set.reps) reps")
                                            .font(FormaFont.bodyFont(12, weight: .medium))
                                            .foregroundStyle(palette.text)
                                        Spacer()
                                        if let weightKg = set.weightKg {
                                            Text(Formatters.weight(kilograms: weightKg, units: model.units))
                                                .font(FormaFont.bodyFont(12))
                                                .foregroundStyle(palette.textSecondary)
                                        } else {
                                            Text("—")
                                                .font(FormaFont.bodyFont(12))
                                                .foregroundStyle(palette.textTertiary)
                                        }
                                    }
                                    .padding(.vertical, 5)
                                }
                            }
                            .padding(Spacing.md)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.surface, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                                    .strokeBorder(palette.border, lineWidth: 1)
                            }
                        }
                    }
                }
                if let notes = session.notes, !notes.isEmpty {
                    FormaCard {
                        Overline(text: "Notes")
                        Text(notes)
                            .font(FormaFont.bodyFont(13))
                            .foregroundStyle(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.xxxl)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(FormaBackground())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    private var formAnalysisCard: some View {
        if let form = session.formAnalysis {
            FormaCard(style: .raised) {
                HStack {
                    Overline(text: "Camera form check")
                    Spacer()
                    Text(form.availability.label.uppercased())
                        .font(FormaFont.bodyFont(9, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(form.availability == .reliable ? palette.accentText : palette.warning)
                }

                KeyValueRow(label: "Exercise", value: form.exercise.title)
                KeyValueRow(label: "Analysis quality", value: form.availability.label)
                if let coverage = form.coverage {
                    KeyValueRow(label: "Reliable frames", value: "\(Int((coverage * 100).rounded()))%")
                }
                KeyValueRow(label: "Tracking gaps", value: "\(form.trackingInterruptions)")
                KeyValueRow(
                    label: "Validated reps",
                    value: form.repCount.map(String.init) ?? "Unavailable"
                )

                if model.isFormSessionPending(session.id) {
                    NoticeBanner(
                        message: "Not synced yet. This record is saved on this iPhone and will retry automatically.",
                        systemImage: "wifi.slash"
                    )
                }

                if !form.observations.isEmpty {
                    Text("Measured observations")
                        .font(FormaFont.bodyFont(12, weight: .semibold))
                        .foregroundStyle(palette.text)
                        .padding(.top, Spacing.xs)
                    VStack(spacing: Spacing.sm) {
                        ForEach(form.observations, id: \.id) { stored in
                            FormAnalysisObservationRow(observation: stored.formObservation)
                        }
                    }
                }

                if !form.limitations.isEmpty {
                    Text("Not assessed")
                        .font(FormaFont.bodyFont(12, weight: .semibold))
                        .foregroundStyle(palette.text)
                        .padding(.top, Spacing.xs)
                    ForEach(form.limitations, id: \.self) { limitation in
                        HStack(alignment: .top, spacing: Spacing.sm) {
                            Image(systemName: "minus.circle")
                                .font(.system(size: 9))
                                .foregroundStyle(palette.textTertiary)
                                .padding(.top, 3)
                            Text(limitation)
                                .font(FormaFont.bodyFont(11))
                                .foregroundStyle(palette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                Text("No video, frames or joint coordinates were stored with this session.")
                    .font(FormaFont.bodyFont(10.5))
                    .foregroundStyle(palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var endedLabel: String {
        let start = Formatters.time(session.startedAt)
        guard let endedAt = session.endedAt else { return start }
        return "\(start) – \(Formatters.time(endedAt))"
    }
}
