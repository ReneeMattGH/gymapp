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
                    VStack(spacing: DashboardSpec.gap) {
                        goalCard.cardEntrance(0)
                        todayCard.cardEntrance(1)
                    }
                    VStack(alignment: .leading, spacing: Spacing.md) {
                        SectionHeader(title: "Recent Reports")
                        weekReport(week, selected: selected)
                    }
                    .cardEntrance(2)
                    VStack(alignment: .leading, spacing: Spacing.md) {
                        dailyHeader(selected)
                        if let day = week.first(where: { $0.date == selected }) {
                            dailyMetrics(day, week: TrainingStats.total(week))
                        }
                    }
                    .cardEntrance(3)
                    recentSection
                    quickActions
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
        HStack(spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(message)
                        .font(FormaFont.bodyFont(14, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                    syncBadge
                }
                Text("Hi, \(firstName)")
                    .font(FormaFont.displayFont(32, weight: .bold))
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: Spacing.xs)
            IconButton(systemImage: "bell", label: "Community notifications") {
                selection = .community
                model.pendingDeepLink = .notifications
            }
            Button {
                Haptics.light()
                selection = .profile
            } label: {
                ProfileAvatar(profile: model.profile, size: 44)
                    .contentShape(Circle())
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

    private var goalCard: some View {
        let left = weeklyTarget - weekCount
        return Button {
            Haptics.light()
            selection = .progress
        } label: {
            GoalCard(
                title: "Weekly goal",
                detail: left <= 0
                    ? "Target hit. Anything else is a bonus."
                    : "\(left) \(left == 1 ? "workout" : "workouts") to go",
                done: weekCount,
                target: weeklyTarget,
                streak: TrainingStats.currentStreak(model.sessions)
            )
        }
        .buttonStyle(PressableScaleStyle())
    }

    /// One compact row for today, so starting a workout stays on the first screen.
    @ViewBuilder
    private var todayCard: some View {
        if let day = model.todayDay {
            if day.isRestDay {
                todayRow(
                    overline: "Rest day",
                    title: "Recovery",
                    detail: [
                        day.restNote ?? "Recovery is part of the programme. Keep today easy.",
                        model.nextDay.map { "Next: \($0.title)." },
                    ].compactMap { $0 }.joined(separator: " ")
                ) {
                    RecoveryView()
                } trailing: {
                    NavigationLink {
                        RecoveryView()
                    } label: {
                        roundAction("leaf.fill", filled: false)
                    }
                    .buttonStyle(PressableScaleStyle())
                    .accessibilityLabel("Open recovery")
                }
            } else {
                let sets = day.exercises.reduce(0) { $0 + $1.sets }
                todayRow(
                    overline: model.activeWorkout != nil ? "In progress" : (trainedToday ? "Done today" : "Today's workout"),
                    title: day.title,
                    detail: "\(day.exercises.count) exercises · \(sets) sets · \(day.estimatedMinutes) min"
                ) {
                    PlanDayDetailView(day: day)
                } trailing: {
                    Button {
                        start(day)
                    } label: {
                        roundAction("play.fill", filled: model.activeWorkout != nil || !trainedToday)
                    }
                    .buttonStyle(PressableScaleStyle())
                    .accessibilityLabel(model.activeWorkout != nil ? "Resume workout" : "Start workout")
                }
            }
        } else {
            Button {
                selection = .workouts
            } label: {
                DashboardCard {
                    HStack(spacing: Spacing.md) {
                        todayText(
                            overline: "Get started",
                            title: "No plan yet",
                            detail: "Build a plan and today's session shows up here."
                        )
                        roundAction("plus", filled: true)
                    }
                }
            }
            .buttonStyle(PressableScaleStyle())
        }
    }

    /// The text opens the details; the round button acts straight away.
    private func todayRow<Destination: View, Trailing: View>(
        overline: String,
        title: String,
        detail: String,
        @ViewBuilder destination: @escaping () -> Destination,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        DashboardCard {
            HStack(spacing: Spacing.md) {
                NavigationLink(destination: destination) {
                    todayText(overline: overline, title: title, detail: detail)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableScaleStyle())
                trailing()
            }
        }
    }

    private func todayText(overline: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(overline)
                .font(FormaFont.bodyFont(12, weight: .semibold))
                .foregroundStyle(palette.accentText)
            Text(title)
                .font(FormaFont.displayFont(20, weight: .bold))
                .foregroundStyle(palette.text)
                .lineLimit(2)
            Text(detail)
                .font(FormaFont.bodyFont(12.5))
                .foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func roundAction(_ systemImage: String, filled: Bool) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(filled ? palette.accentInk : palette.accentText)
            .frame(width: 52, height: 52)
            .background(filled ? palette.accent : palette.accentSoft, in: Circle())
            .contentShape(Circle())
    }

    // MARK: - Reports

    private func weekReport(_ week: [TrainingStats.DayActivity], selected: Date) -> some View {
        let total = TrainingStats.total(week)
        let time = Formatters.durationParts(total.seconds)
        return DashboardCard {
            ChartHeader(
                systemImage: "chart.bar.fill",
                title: "Activity",
                value: time.value,
                unit: time.unit,
                caption: "\(total.workouts) \(total.workouts == 1 ? "workout" : "workouts") this week",
                action: (label: "Open Progress", action: { selection = .progress })
            )
            if model.completedSessions.isEmpty {
                ChartEmpty(message: "Your training minutes fill this chart after your first workout.")
            } else {
                RoundedBars(
                    items: BarItem.week(week, today: today) { Double($0.seconds) },
                    selectedIndex: week.firstIndex { $0.date == selected } ?? 0
                ) { selectedDay = week[$0].date }
                .padding(.top, Spacing.lg)
            }
        }
    }

    private func dailyHeader(_ selected: Date) -> some View {
        HStack(alignment: .firstTextBaseline) {
            SectionHeader(title: "Daily Activity")
            Text(selected == today ? "Today" : Formatters.longDate(selected))
                .font(FormaFont.bodyFont(13, weight: .medium))
                .foregroundStyle(palette.textSecondary)
        }
    }

    private func dailyMetrics(_ day: TrainingStats.DayActivity, week: TrainingStats.DayActivity) -> some View {
        let time = Formatters.durationParts(day.seconds)
        let volume = Formatters.volumeParts(kilograms: day.volumeKg, units: model.units)
        let weekTime = Formatters.joined(Formatters.durationParts(week.seconds))
        let weekVolume = Formatters.joined(Formatters.volumeParts(kilograms: week.volumeKg, units: model.units))
        return VStack(spacing: DashboardSpec.gap) {
            HStack(spacing: DashboardSpec.gap) {
                MetricCard(title: "Workouts", systemImage: "dumbbell.fill", value: "\(day.workouts)", unit: "", caption: "\(week.workouts) this week")
                MetricCard(title: "Duration", systemImage: "timer", value: time.value, unit: time.unit, caption: "\(weekTime) this week")
            }
            HStack(spacing: DashboardSpec.gap) {
                MetricCard(title: "Sets", systemImage: "square.stack.3d.up.fill", value: "\(day.sets)", unit: "", caption: "\(week.sets) this week")
                MetricCard(title: "Volume", systemImage: "scalemass.fill", value: volume.value, unit: volume.unit, caption: "\(weekVolume) this week")
            }
        }
    }

    // MARK: - Recent

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            SectionHeader(title: "Recent sessions", action: (label: "See all", action: { selection = .progress }))
            if model.completedSessions.isEmpty {
                DashboardCard {
                    ChartEmpty(message: "Finish your first workout and it will appear here with the sets you logged.")
                }
            } else {
                VStack(spacing: Spacing.sm) {
                    ForEach(model.completedSessions.prefix(3)) { session in
                        SessionLink(session: session)
                    }
                }
            }
        }
    }

    // MARK: - Quick actions

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            SectionHeader(title: "Shortcuts")
            quickActionRow
        }
    }

    private var quickActionRow: some View {
        HStack(spacing: DashboardSpec.gap) {
            NavigationLink {
                ExerciseLibraryView()
            } label: {
                quickAction(icon: "figure.strengthtraining.traditional", title: "Exercise library", detail: "Form guides")
            }
            .buttonStyle(PressableScaleStyle())
            NavigationLink {
                RecoveryView()
            } label: {
                quickAction(icon: "leaf", title: "Recovery", detail: "Mobility & rest")
            }
            .buttonStyle(PressableScaleStyle())
        }
    }

    private func quickAction(icon: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(palette.accentText)
                .frame(width: 36, height: 36)
                .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            Text(title)
                .font(FormaFont.bodyFont(13, weight: .semibold))
                .foregroundStyle(palette.text)
            Text(detail)
                .font(FormaFont.bodyFont(10.5))
                .foregroundStyle(palette.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: DashboardSpec.metricRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: DashboardSpec.metricRadius, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        }
    }

    // MARK: - Apple Health (optional)

    private var performanceSection: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            if model.healthOptIn && model.healthAvailable {
                SectionHeader(
                    title: "Apple Health",
                    action: (label: "Refresh", action: { Task { await model.loadTodayHealth(force: true) } })
                )
            } else {
                SectionHeader(title: "Apple Health")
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
        value: (TrainingStats.DayActivity) -> Double
    ) -> [BarItem] {
        days.map { day in
            let name = day.date.formatted(.dateTime.weekday(.wide))
            return BarItem(
                label: day.date.formatted(.dateTime.weekday(.abbreviated)),
                value: value(day),
                description: day.workouts == 0
                    ? "\(name), no session"
                    : "\(name), \(Formatters.minutesLabel(day.seconds)), \(day.sets) sets",
                enabled: day.date <= today
            )
        }
    }
}

/// A finished session that opens its details. Shared by Home and Progress.
struct SessionLink: View {
    var session: WorkoutSession
    @Environment(\.formaPalette) private var palette

    var body: some View {
        NavigationLink {
            SessionDetailView(session: session)
        } label: {
            label
        }
        .buttonStyle(PressableScaleStyle())
    }

    private var label: some View {
        HStack(spacing: Spacing.md) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(palette.accentText)
                .frame(width: 38, height: 38)
                .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(session.title)
                    .font(FormaFont.bodyFont(14, weight: .semibold))
                    .foregroundStyle(palette.text)
                Text(TrainingStats.sessionSubtitle(session))
                    .font(FormaFont.bodyFont(11))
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
}
