import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.formaPalette) private var palette
    @Binding var selection: AppTab
    @State private var startError: String?
    @State private var selectedDay: Date?

    private var today: Date { Calendar.current.startOfDay(for: Date()) }

    private var firstName: String {
        let trimmed = model.profile?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.split(separator: " ").first.map(String.init) ?? "there"
    }

    private var weekCount: Int {
        TrainingStats.currentWeekCount(model.sessions)
    }

    private var weeklyTarget: Int {
        max(1, model.plan?.daysPerWeek ?? model.preferences?.workoutDays.count ?? 3)
    }

    private var trainedToday: Bool {
        !TrainingStats.sessionsOnDay(model.sessions, date: Date()).isEmpty
    }

    var body: some View {
        let week = TrainingStats.weekActivity(model.sessions, containing: today)
        // A selection left over from another week falls back to today.
        let selected = selectedDay.flatMap { day in week.contains { $0.date == day } ? day : nil } ?? today
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DashboardSpec.section) {
                    header
                    if let startError {
                        ErrorBanner(message: startError)
                    }
                    featureCard.cardEntrance(0)
                    VStack(alignment: .leading, spacing: DashboardSpec.titleGap) {
                        SectionTitle(title: "Recent Reports")
                        weekReport(week, selected: selected)
                    }
                    .cardEntrance(1)
                    VStack(alignment: .leading, spacing: DashboardSpec.titleGap) {
                        SectionTitle(
                            title: "Daily Activity",
                            trailing: selected == today ? "Today" : Formatters.longDate(selected)
                        )
                        dailyMetrics(week, index: week.firstIndex { $0.date == selected } ?? 0)
                    }
                    .cardEntrance(2)
                    recentSection.cardEntrance(3)
                    shortcuts
                    performanceSection
                    Text("Elha provides general fitness guidance, not medical advice. Stop if you feel pain, dizziness, or unusual shortness of breath.")
                        .font(FormaFont.bodyFont(10.5))
                        .foregroundStyle(palette.textTertiary)
                }
                .padding(.horizontal, Spacing.xl)
                .padding(.top, Spacing.md)
                .padding(.bottom, Spacing.xxl)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .overlay(alignment: .top) { TopFade() }
            .background(FormaBackground())
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: model.pendingDeepLink, initial: true) { _, link in
                handleDeepLink(link)
            }
            .task { await model.loadTodayHealth() }
        }
    }

    private func handleDeepLink(_ link: AppDeepLink?) {
        guard link == .startWorkout else { return }
        model.consumeDeepLink(.startWorkout)
        guard model.activeWorkout == nil else { return }
        guard let day = model.todayDay, !day.isRestDay, !day.exercises.isEmpty else {
            startError = "There is no workout planned for today."
            return
        }
        guard TrainingStats.sessionsOnDay(model.sessions, date: Date()).isEmpty else {
            startError = "Today's session is already complete."
            return
        }
        start(day)
    }

    // MARK: - Header

    private var message: String {
        if trainedToday { return "Nice work today!" }
        if model.todayDay?.isRestDay == true { return "Recover well today!" }
        return "Keep moving today!"
    }

    private var header: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(message)
                        .font(FormaFont.bodyFont(14, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                    syncBadge
                }
                Text("Hi, \(firstName)")
                    .style(.page)
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: Spacing.xs)
            Button {
                Haptics.light()
                selection = .community
                model.pendingDeepLink = .notifications
            } label: {
                ElhaGlyph(icon: .bell, size: 24)
                    .foregroundStyle(palette.text)
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableScaleStyle())
            .accessibilityLabel("Community notifications")
            Button {
                Haptics.light()
                selection = .profile
            } label: {
                ProfileAvatar(profile: model.profile, size: 40)
                    .frame(width: 48, height: 48, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableScaleStyle())
            .accessibilityLabel("Open your profile")
        }
    }

    private var syncBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(syncTint)
                .frame(width: 5, height: 5)
            Text(model.syncState.label.uppercased())
                .font(FormaFont.bodyFont(8.5, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(palette.textTertiary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(palette.surfaceRaised, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sync status: \(model.syncState.detail)")
    }

    private var syncTint: Color {
        switch model.syncState {
        case .live: palette.accentText
        case .syncing: palette.warning
        case .offline: palette.warning
        case .cached: palette.textTertiary
        case .local: palette.textTertiary
        }
    }

    // MARK: - Goal and today

    /// Status on top, next action underneath: the two things Home is for, in one card.
    private var featureCard: some View {
        DashboardCard(surface: .feature, padding: 0) {
            Button {
                Haptics.light()
                selection = .progress
            } label: {
                GoalSummary(done: weekCount, target: weeklyTarget, streak: TrainingStats.currentStreak(model.sessions))
                    .padding(DashboardSpec.cardPadding)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableScaleStyle())
            Hairline()
            todayRow
        }
    }

    @ViewBuilder
    private var todayRow: some View {
        if let day = model.todayDay {
            if day.isRestDay {
                actionRow {
                    NavigationLink {
                        RecoveryView()
                    } label: {
                        todayText(
                            overline: "Rest day",
                            title: "Recovery",
                            detail: [day.restNote ?? "Keep today easy.", model.nextDay.map { "Next: \($0.title)." }]
                                .compactMap { $0 }
                                .joined(separator: " "),
                            primary: false
                        )
                    }
                    .buttonStyle(PressableScaleStyle())
                    NavigationLink {
                        RecoveryView()
                    } label: {
                        actionLabel("Open", icon: nil, primary: false)
                    }
                    .buttonStyle(PressableScaleStyle())
                    .accessibilityLabel("Open recovery")
                }
            } else {
                let running = model.activeWorkout != nil
                let primary = running || !trainedToday
                actionRow {
                    NavigationLink {
                        PlanDayDetailView(day: day)
                    } label: {
                        todayText(
                            overline: running ? "In progress" : (trainedToday ? "Done today" : "Today's workout"),
                            title: day.title,
                            detail: "\(day.exercises.count) exercises · \(day.estimatedMinutes) min",
                            primary: primary
                        )
                    }
                    .buttonStyle(PressableScaleStyle())
                    Button {
                        start(day)
                    } label: {
                        actionLabel(running ? "Resume" : (trainedToday ? "Repeat" : "Start"), icon: primary ? .play : nil, primary: primary)
                    }
                    .buttonStyle(PressableScaleStyle())
                    .accessibilityLabel(running ? "Resume workout" : "Start workout")
                }
            }
        } else {
            Button {
                selection = .workouts
            } label: {
                actionRow {
                    todayText(
                        overline: "Get started",
                        title: "No plan yet",
                        detail: "Build one and today's session shows here.",
                        primary: true
                    )
                    actionLabel("Build plan", icon: .plus, primary: true)
                }
            }
            .buttonStyle(PressableScaleStyle())
        }
    }

    /// The text opens the details; the button acts straight away.
    private func actionRow<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: Spacing.md) { content() }
            .padding(.leading, DashboardSpec.cardPadding)
            .padding([.vertical, .trailing], Spacing.lg)
    }

    private func todayText(overline: String, title: String, detail: String, primary: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(overline).style(.label).foregroundStyle(primary ? palette.accentText : palette.textSecondary)
            Text(title).style(.section).foregroundStyle(palette.text).lineLimit(2)
            Text(detail)
                .style(.caption)
                .foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func actionLabel(_ title: String, icon: ElhaIcon?, primary: Bool) -> some View {
        HStack(spacing: 5) {
            if let icon { ElhaGlyph(icon: icon, size: 20, weight: 2.2) }
            Text(title).font(FormaFont.bodyFont(15, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(primary ? palette.accentInk : palette.text)
        .padding(.leading, icon == nil ? 18 : 14)
        .padding(.trailing, 18)
        .frame(height: 46)
        .background(primary ? palette.accent : Color.clear, in: Capsule())
        .overlay { if !primary { Capsule().strokeBorder(palette.borderStrong, lineWidth: 1) } }
        .contentShape(Capsule())
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Reports

    private func weekReport(_ week: [TrainingStats.DayActivity], selected: Date) -> some View {
        let time = Formatters.durationParts(TrainingStats.total(week).seconds)
        return DashboardCard {
            if model.completedSessions.isEmpty {
                ChartEmpty(message: "Finish a workout and your training time builds up here, day by day.")
            } else {
                ChartHeader(
                    title: "Training time this week",
                    value: time.value,
                    unit: time.unit,
                    action: (label: "Open Progress", action: { selection = .progress })
                )
                WeekComparison(seconds: TrainingStats.secondsAheadOfLastWeek(model.sessions, today: today))
                RoundedBars(
                    items: BarItem.week(week, today: today, value: { Double($0.seconds) }) {
                        Formatters.joined(Formatters.durationParts($0.seconds))
                    },
                    selectedIndex: week.firstIndex { $0.date == selected } ?? 0
                ) { selectedDay = week[$0].date }
                .padding(.top, Spacing.sm)
            }
        }
    }

    private func dailyMetrics(_ week: [TrainingStats.DayActivity], index: Int) -> some View {
        let day = week[index]
        let total = TrainingStats.total(week)
        let time = Formatters.durationParts(day.seconds)
        let volume = Formatters.volumeParts(kilograms: day.volumeKg, units: model.units)
        let weekTime = Formatters.joined(Formatters.durationParts(total.seconds))
        let weekVolume = Formatters.joined(Formatters.volumeParts(kilograms: total.volumeKg, units: model.units))
        return VStack(spacing: DashboardSpec.gap) {
            HStack(spacing: DashboardSpec.gap) {
                MetricCard(
                    title: "Duration", icon: .timer, value: time.value, unit: time.unit, caption: "\(weekTime) this week",
                    ticks: week.map { Double($0.seconds) }, selectedTick: index
                )
                MetricCard(
                    title: "Volume", icon: .volume, value: volume.value, unit: volume.unit, caption: "\(weekVolume) this week",
                    ticks: week.map(\.volumeKg), selectedTick: index
                )
            }
            HStack(spacing: DashboardSpec.gap) {
                MetricCard(
                    title: "Sets", icon: .sets, value: "\(day.sets)", unit: "", caption: "\(total.sets) this week",
                    ticks: week.map { Double($0.sets) }, selectedTick: index
                )
                MetricCard(
                    title: "Workouts", icon: .workouts, value: "\(day.workouts)", unit: "", caption: "\(total.workouts) this week",
                    ticks: week.map { Double($0.workouts) }, selectedTick: index
                )
            }
        }
    }

    // MARK: - Recent

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: DashboardSpec.titleGap) {
            if model.completedSessions.isEmpty {
                SectionTitle(title: "Recent sessions")
                DashboardCard { ChartEmpty(message: "Your finished workouts will be listed here.", icon: .workouts) }
            } else {
                SectionTitle(title: "Recent sessions", action: (label: "See all", action: { selection = .progress }))
                SessionList(sessions: Array(model.completedSessions.prefix(3)))
            }
        }
    }

    private var shortcuts: some View {
        VStack(alignment: .leading, spacing: DashboardSpec.titleGap) {
            SectionTitle(title: "Shortcuts")
            DashboardCard(padding: 0) {
                NavigationLink {
                    ExerciseLibraryView()
                } label: {
                    shortcut(.library, title: "Exercise library", detail: "Form guides for every movement")
                }
                .buttonStyle(PressableScaleStyle())
                Hairline()
                NavigationLink {
                    RecoveryView()
                } label: {
                    shortcut(.recovery, title: "Recovery", detail: "Mobility and rest-day ideas")
                }
                .buttonStyle(PressableScaleStyle())
            }
        }
    }

    private func shortcut(_ icon: ElhaIcon, title: String, detail: String) -> some View {
        HStack(spacing: Spacing.lg) {
            ElhaGlyph(icon: icon, size: 24).foregroundStyle(palette.accentText)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).style(.title).foregroundStyle(palette.text)
                Text(detail).style(.caption).foregroundStyle(palette.textSecondary)
            }
            Spacer(minLength: 0)
            ElhaGlyph(icon: .forward, size: 18).foregroundStyle(palette.textTertiary)
        }
        .padding(.horizontal, DashboardSpec.cardPadding)
        .padding(.vertical, 15)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: - Apple Health (optional)

    private var performanceSection: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            if model.healthOptIn && model.healthAvailable {
                SectionTitle(
                    title: "Apple Health",
                    action: (label: "Refresh", action: { Task { await model.loadTodayHealth(force: true) } })
                )
            } else {
                SectionTitle(title: "Apple Health")
            }
            performanceContent
        }
    }

    @ViewBuilder
    private var performanceContent: some View {
        if !model.healthAvailable {
            DashboardCard {
                performanceMessage(
                    icon: "heart.slash",
                    title: "Apple Health is unavailable",
                    detail: "This device cannot read Health records, so there is no activity data to show here."
                )
            }
        } else if !model.healthOptIn {
            DashboardCard {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    performanceMessage(
                        icon: "heart.text.square",
                        title: "Bring your real activity into view",
                        detail: "Today's steps, active energy and workouts can appear here. Elha reads them from Apple Health only with your permission and never uploads them."
                    )
                    if let healthError = model.healthError {
                        ErrorBanner(message: healthError)
                    }
                    PrimaryButton(title: "Connect Apple Health", systemImage: "heart", isLoading: model.healthBusy) {
                        Task { await model.requestHealthAccess() }
                    }
                }
            }
        } else if model.todayHealthBusy && model.todayHealth == nil {
            DashboardCard {
                HStack(spacing: Spacing.sm) {
                    ForEach(0..<3, id: \.self) { _ in
                        VStack(alignment: .leading, spacing: Spacing.sm) {
                            SkeletonBlock(height: 22, width: 54)
                            SkeletonBlock(height: 9, width: 38)
                        }
                        .padding(Spacing.md)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                    }
                }
            }
        } else if let healthError = model.todayHealthError {
            DashboardCard {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    ErrorBanner(message: healthError)
                    SecondaryButton(title: "Try again", systemImage: "arrow.clockwise") {
                        Task { await model.loadTodayHealth(force: true) }
                    }
                }
            }
        } else if let today = model.todayHealth, hasHealthData(today) {
            todayPerformanceCard(today)
        } else {
            DashboardCard {
                performanceMessage(
                    icon: "waveform.path.ecg",
                    title: "Nothing recorded today",
                    detail: "Apple Health has no steps, active energy or workouts for today yet. Values appear as soon as your devices record them."
                )
            }
        }
    }

    private func todayPerformanceCard(_ summary: HealthSummary) -> some View {
        let workoutSeconds = summary.workouts.reduce(0) { $0 + $1.duration }
        let workoutMinutes = Int((workoutSeconds / 60).rounded())
        let workoutValue = summary.workouts.isEmpty ? "—" : (workoutMinutes == 0 ? "<1" : "\(workoutMinutes)")
        return DashboardCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                HStack(spacing: Spacing.sm) {
                    StatTile(
                        value: summary.steps.map { $0.formatted() } ?? "—",
                        label: "Steps",
                        detail: summary.steps == nil ? "No data" : "today"
                    )
                    StatTile(
                        value: summary.activeEnergyKcal.map { "\(Int($0.rounded()))" } ?? "—",
                        label: "Energy",
                        detail: summary.activeEnergyKcal == nil ? "No data" : "kcal"
                    )
                    StatTile(
                        value: workoutValue,
                        label: "Workout",
                        detail: summary.workouts.isEmpty ? "No data" : "minutes",
                        accent: !summary.workouts.isEmpty
                    )
                }
                if let heart = summary.latestHeartRate {
                    HStack(spacing: 6) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(palette.danger)
                        Text("Latest heart rate \(Int(heart.bpm.rounded())) bpm")
                            .font(FormaFont.bodyFont(11, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                        Spacer(minLength: 0)
                        Text(heart.date.formatted(date: .omitted, time: .shortened))
                            .font(FormaFont.bodyFont(10.5))
                            .foregroundStyle(palette.textTertiary)
                    }
                }
            }
        }
    }

    private func hasHealthData(_ summary: HealthSummary) -> Bool {
        summary.steps != nil
            || summary.activeEnergyKcal != nil
            || !summary.workouts.isEmpty
            || summary.latestHeartRate != nil
    }

    private func performanceMessage(icon: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(palette.accentText)
            Text(title)
                .font(FormaFont.displayFont(17, weight: .semibold))
                .foregroundStyle(palette.text)
            Text(detail)
                .font(FormaFont.bodyFont(12.5))
                .foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Actions

    private func start(_ day: WorkoutDay) {
        startError = nil
        Task {
            if model.activeWorkout != nil { return }
            do {
                try await model.startWorkout(day: day)
            } catch {
                startError = error.localizedDescription
            }
        }
    }
}

extension BarItem {
    /// A week of days as bars. Days that have not happened yet cannot be picked.
    static func week(
        _ days: [TrainingStats.DayActivity],
        today: Date,
        value: (TrainingStats.DayActivity) -> Double,
        label: (TrainingStats.DayActivity) -> String
    ) -> [BarItem] {
        days.map { day in
            let name = day.date.formatted(.dateTime.weekday(.wide))
            return BarItem(
                label: day.date.formatted(.dateTime.weekday(.abbreviated)),
                value: value(day),
                description: day.workouts == 0
                    ? "\(name), no session"
                    : "\(name), \(Formatters.minutesLabel(day.seconds)), \(day.sets) sets",
                valueLabel: value(day) > 0 ? label(day) : "",
                enabled: day.date <= today
            )
        }
    }
}

/// Finished sessions in one panel, led by their date. Shared by Home and Progress.
struct SessionList: View {
    var sessions: [WorkoutSession]
    @Environment(\.formaPalette) private var palette

    var body: some View {
        DashboardCard(padding: 0) {
            ForEach(Array(sessions.enumerated()), id: \.element.id) { index, session in
                if index > 0 { Hairline(inset: 74) }
                NavigationLink {
                    SessionDetailView(session: session)
                } label: {
                    row(session)
                }
                .buttonStyle(PressableScaleStyle())
            }
        }
    }

    private func row(_ session: WorkoutSession) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(session.startedAt.formatted(.dateTime.day()))
                    .font(FormaFont.displayFont(22))
                    .foregroundStyle(palette.text)
                    .frame(height: 24)
                Text(session.startedAt.formatted(.dateTime.month(.abbreviated)))
                    .style(.axis)
                    .foregroundStyle(palette.textSecondary)
            }
            .frame(width: 54, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Text(session.title).style(.title).foregroundStyle(palette.text).lineLimit(1)
                Text(detail(session)).style(.caption).foregroundStyle(palette.textSecondary)
            }
            Spacer(minLength: Spacing.sm)
            ElhaGlyph(icon: .forward, size: 18).foregroundStyle(palette.textTertiary)
        }
        .padding(.horizontal, DashboardSpec.cardPadding)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// Camera form checks have reps instead of logged sets.
    private func detail(_ session: WorkoutSession) -> String {
        let time = Formatters.minutesLabel(session.durationSeconds)
        guard let form = session.formAnalysis else {
            return "\(time) · \(session.sets.count) \(session.sets.count == 1 ? "set" : "sets")"
        }
        return "\(time) · \(form.repCount.map { "\($0) reps" } ?? "reps unavailable") · form check"
    }
}
