import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.formaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selection: AppTab
    @State private var startError: String?
    @State private var appeared = false
    @State private var progressShown = 0.0
    @State private var chartShown = false
    @State private var selectedDay: Date?
    @State private var screenWidth: CGFloat = 393

    // MARK: - Derived data (real Elha data only)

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

    private var weeklyProgress: Double {
        Double(weekCount) / Double(weeklyTarget)
    }

    private var weeklyPercent: Int {
        Int((weeklyProgress * 100).rounded())
    }

    private var weekRange: (start: Date, end: Date) {
        let start = TrainingStats.startOfWeek()
        let end = Calendar.current.date(byAdding: .day, value: 7, to: start) ?? Date()
        return (start, end)
    }

    private var weekTrainingMinutes: Int {
        let range = weekRange
        return TrainingStats.completedSessions(model.sessions)
            .filter { $0.startedAt >= range.start && $0.startedAt < range.end }
            .reduce(0) { $0 + $1.durationSeconds } / 60
    }

    private var weekSets: Int {
        let range = weekRange
        return TrainingStats.completedSessions(model.sessions)
            .filter { $0.startedAt >= range.start && $0.startedAt < range.end }
            .reduce(0) { $0 + $1.sets.count }
    }

    private var totalReps: Int {
        model.completedSessions.reduce(0) { $0 + TrainingStats.sessionReps($1) }
    }

    private var streak: Int {
        TrainingStats.currentStreak(model.sessions)
    }

    private var motivatingLine: String {
        if weekCount >= weeklyTarget { return "Goal hit — keep going" }
        if model.todayDay?.isRestDay == true { return "Rest and reset today" }
        if model.completedSessions.isEmpty { return "Start strong today" }
        return "Keep the momentum"
    }

    private var last7Days: [TrainingStats.DayCount] {
        TrainingStats.lastDaysCounts(model.sessions, days: 7)
    }

    private var last7Sessions: [WorkoutSession] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let start = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? Date()
        return model.completedSessions.filter { $0.startedAt >= start && $0.startedAt < end }
    }

    private var selectedReportDay: TrainingStats.DayCount? {
        let days = last7Days
        if let selectedDay,
           let match = days.first(where: { Calendar.current.isDate($0.start, inSameDayAs: selectedDay) }) {
            return match
        }
        return days.last
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomeDesign.sectionSpacing) {
                        header
                            .homeEntrance(index: 0, appeared: appeared, reduceMotion: reduceMotion)
                        if let startError {
                            ErrorBanner(message: startError)
                                .homeEntrance(index: 0, appeared: appeared, reduceMotion: reduceMotion)
                        }
                        goalCard
                            .homeEntrance(index: 1, appeared: appeared, reduceMotion: reduceMotion)
                        todaySection
                            .homeEntrance(index: 2, appeared: appeared, reduceMotion: reduceMotion)
                        recentReportsSection
                            .homeEntrance(index: 3, appeared: appeared, reduceMotion: reduceMotion)
                        dailyActivitySection
                            .homeEntrance(index: 4, appeared: appeared, reduceMotion: reduceMotion)
                        recentSection
                            .homeEntrance(index: 5, appeared: appeared, reduceMotion: reduceMotion)
                        quickActionsSection
                            .homeEntrance(index: 6, appeared: appeared, reduceMotion: reduceMotion)
                        performanceSection
                            .homeEntrance(index: 7, appeared: appeared, reduceMotion: reduceMotion)
                        Text("Elha provides general fitness guidance, not medical advice. Stop if you feel pain, dizziness, or unusual shortness of breath.")
                            .font(FormaFont.bodyFont(10.5))
                            .foregroundStyle(palette.textTertiary)
                            .padding(.top, Spacing.sm)
                            .homeEntrance(index: 8, appeared: appeared, reduceMotion: reduceMotion)
                    }
                    .padding(.horizontal, HomeDesign.pageMargin(for: screenWidth))
                    .padding(.top, HomeDesign.topPadding)
                    .padding(.bottom, HomeDesign.scrollBottomClearance)
                    .frame(maxWidth: HomeDesign.contentMaxWidth)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: HomeWidthKey.self, value: proxy.size.width)
                    }
                }
                .onPreferenceChange(HomeWidthKey.self) { next in
                    if next > 0 && abs(next - screenWidth) > 0.5 { screenWidth = next }
                }
            .background(FormaBackground())
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: model.pendingDeepLink, initial: true) { _, link in
                handleDeepLink(link)
            }
            .onChange(of: weeklyProgress) { _, next in
                if reduceMotion {
                    progressShown = next
                } else {
                    withAnimation(HomeDesign.progressAnimation) {
                        progressShown = next
                    }
                }
            }
            .task { await model.loadTodayHealth() }
            .onAppear { startEntrance() }
        }
    }

    private func startEntrance() {
        guard !appeared else { return }
        if reduceMotion {
            appeared = true
            progressShown = weeklyProgress
            chartShown = true
        } else {
            appeared = true
            withAnimation(HomeDesign.progressAnimation.delay(0.12)) {
                progressShown = weeklyProgress
            }
            chartShown = true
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

    private var header: some View {
        HStack(alignment: .center, spacing: HomeDesign.cardSpacing) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(motivatingLine.uppercased())
                        .font(FormaFont.bodyFont(HomeDesign.greetingEyebrow, weight: .semibold))
                        .tracking(1.4)
                        .foregroundStyle(palette.accentText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    syncBadge
                }
                Text("\(Formatters.greeting()), \(firstName).")
                    .font(FormaFont.displayFont(HomeDesign.greetingTitle, weight: .bold))
                    .foregroundStyle(palette.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Spacing.sm)
            HStack(spacing: Spacing.sm) {
                IconButton(systemImage: "bell", label: "Community notifications") {
                    selection = .community
                    model.pendingDeepLink = .notifications
                }
                Button {
                    Haptics.light()
                    selection = .profile
                } label: {
                    ProfileAvatar(profile: model.profile, size: HomeDesign.headerAvatarSize)
                        .frame(width: HomeDesign.headerButtonSize, height: HomeDesign.headerButtonSize)
                        .contentShape(Circle())
                }
                .buttonStyle(PressableScaleStyle())
                .accessibilityLabel("Open your profile")
            }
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

    // MARK: - Weekly goal progress card

    private var goalExplanation: String {
        if weekCount >= weeklyTarget { return "Target hit — anything else is a bonus." }
        let remaining = max(0, weeklyTarget - weekCount)
        return "Keep going — \(remaining) session\(remaining == 1 ? "" : "s") to go."
    }

    private var goalCard: some View {
        VStack(alignment: .leading, spacing: HomeDesign.cardSpacing) {
            HStack(alignment: .center, spacing: Spacing.sm) {
                Overline(text: "Weekly goal")
                Spacer(minLength: Spacing.sm)
                if let plan = model.plan {
                    TagLabel(text: plan.source.label)
                } else {
                    TagLabel(text: "Local", color: palette.textSecondary)
                }
            }

            HStack(alignment: .center, spacing: HomeDesign.cardSpacing) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(weeklyPercent)%")
                        .font(FormaFont.displayFont(HomeDesign.heroValue, weight: .bold))
                        .foregroundStyle(palette.text)
                        .contentTransition(.numericText())
                    Text("\(weekCount) of \(weeklyTarget) session\(weeklyTarget == 1 ? "" : "s") done")
                        .font(FormaFont.bodyFont(HomeDesign.cardDetail, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                }
                Spacer(minLength: Spacing.sm)
                ZStack {
                    RoundedRectangle(cornerRadius: HomeDesign.heroBadgeRadius, style: .continuous)
                        .fill(palette.surface)
                        .overlay {
                            RoundedRectangle(cornerRadius: HomeDesign.heroBadgeRadius, style: .continuous)
                                .strokeBorder(palette.accentBorder, lineWidth: HomeDesign.borderWidth)
                        }
                    Image(systemName: "target")
                        .font(.system(size: HomeDesign.heroIconSize, weight: .semibold))
                        .foregroundStyle(palette.accentText)
                }
                .frame(width: HomeDesign.heroBadgeSize, height: HomeDesign.heroBadgeSize)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.surfaceRaised)
                    Capsule()
                        .fill(palette.accent)
                        .frame(width: max(0, geo.size.width * CGFloat(min(1, max(0, progressShown)))))
                }
            }
            .frame(height: HomeDesign.progressBarHeight)
            .clipShape(Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Weekly goal progress")
            .accessibilityValue("\(weeklyPercent) percent, \(weekCount) of \(weeklyTarget) sessions")

            Text(goalExplanation)
                .font(FormaFont.bodyFont(HomeDesign.caption, weight: .medium))
                .foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Rectangle()
                .fill(palette.accentBorder.opacity(0.55))
                .frame(height: 1)

            HStack(spacing: 0) {
                goalStat(value: "\(streak)", label: "day streak")
                goalStat(value: "\(model.completedSessions.count)", label: "total")
                goalStat(value: "\(totalReps)", label: "reps")
            }
        }
        .homeCard(accent: true, radius: HomeDesign.heroRadius)
    }

    private func goalStat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(FormaFont.displayFont(17, weight: .semibold))
                .foregroundStyle(palette.text)
                .contentTransition(.numericText())
            Text(label)
                .font(FormaFont.bodyFont(10))
                .foregroundStyle(palette.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Today

    @ViewBuilder
    private var todaySection: some View {
        if let day = model.todayDay {
            if day.isRestDay {
                restCard(day)
            } else {
                workoutCard(day)
            }
        } else {
            VStack(alignment: .leading, spacing: HomeDesign.cardSpacing) {
                Overline(text: "Get started")
                Text("No plan yet")
                    .font(FormaFont.displayFont(22, weight: .bold))
                    .foregroundStyle(palette.text)
                Text("Build a plan in Workouts, then today's session will show up here.")
                    .font(FormaFont.bodyFont(13))
                    .foregroundStyle(palette.textSecondary)
                SecondaryButton(title: "Open Workouts", systemImage: "dumbbell") {
                    selection = .workouts
                }
                .padding(.top, Spacing.xs)
            }
            .homeCard()
        }
    }

    private func workoutCard(_ day: WorkoutDay) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Overline(text: model.activeWorkout != nil ? "In progress" : "Today's session")
                Spacer()
                if let plan = model.plan {
                    TagLabel(text: plan.source.label)
                }
            }
            Text(day.title)
                .font(FormaFont.displayFont(24, weight: .bold))
                .foregroundStyle(palette.text)
                .fixedSize(horizontal: false, vertical: true)
            if !day.focus.isEmpty {
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    ForEach(day.focus, id: \.self) { muscle in
                        Text(muscle.label)
                            .font(FormaFont.bodyFont(10.5, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(palette.surfaceRaised, in: Capsule())
                    }
                }
            }
            HStack(spacing: Spacing.xl) {
                todayStat(value: "\(day.exercises.count)", label: "exercises")
                todayStat(value: "\(day.exercises.reduce(0) { $0 + $1.sets })", label: "sets")
                todayStat(value: "\(day.estimatedMinutes)", label: "minutes")
            }
            .padding(.top, 2)
            PrimaryButton(
                title: model.activeWorkout != nil ? "Resume workout" : "Start workout",
                systemImage: "play.fill"
            ) {
                start(day)
            }
            .padding(.top, Spacing.xs)
        }
        .homeCard()
    }

    private func restCard(_ day: WorkoutDay) -> some View {
        VStack(alignment: .leading, spacing: HomeDesign.cardSpacing) {
            Overline(text: "Recovery")
            HStack(spacing: Spacing.md) {
                Image(systemName: "moon.stars")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(palette.accentText)
                    .frame(width: 42, height: 42)
                    .background(palette.accentSoft, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Rest day")
                        .font(FormaFont.displayFont(22, weight: .bold))
                        .foregroundStyle(palette.text)
                    Text(day.restNote ?? "Recovery is part of the programme. Keep today easy.")
                        .font(FormaFont.bodyFont(12.5))
                        .foregroundStyle(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: Spacing.sm) {
                NavigationLink {
                    RecoveryView()
                } label: {
                    Text("Open recovery")
                        .font(FormaFont.bodyFont(13, weight: .semibold))
                        .foregroundStyle(palette.accentInk)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(palette.accent, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                }
                .buttonStyle(PressableScaleStyle())
                if let next = model.nextDay {
                    Button {
                        selection = .workouts
                    } label: {
                        Text("Next: \(next.title)")
                            .font(FormaFont.bodyFont(13, weight: .medium))
                            .foregroundStyle(palette.text)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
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
        .homeCard()
    }

    private func todayStat(value: String, label: String) -> some View {
        HStack(spacing: 5) {
            Text(value)
                .font(FormaFont.displayFont(17, weight: .semibold))
                .foregroundStyle(palette.text)
            Text(label)
                .font(FormaFont.bodyFont(11))
                .foregroundStyle(palette.textTertiary)
        }
    }

    // MARK: - Recent Reports

    private static func weekdayShort(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated))
    }

    private func reportDetail(for day: TrainingStats.DayCount) -> String {
        let sessions = TrainingStats.sessionsOnDay(model.sessions, date: day.start)
        let base = "\(Self.weekdayShort(day.start)), \(Formatters.shortDate(day.start))"
        guard !sessions.isEmpty else { return "\(base) · No session" }
        let minutes = sessions.reduce(0) { $0 + $1.durationSeconds } / 60
        let count = sessions.count
        return "\(base) · \(count) session\(count == 1 ? "" : "s") · \(minutes) min"
    }

    private var recentReportsSection: some View {
        let days = last7Days
        let recent = last7Sessions
        let reportCount = recent.count
        let reportMinutes = recent.reduce(0) { $0 + $1.durationSeconds } / 60
        let reportSets = recent.reduce(0) { $0 + $1.sets.count }
        return VStack(alignment: .leading, spacing: HomeDesign.cardSpacing) {
            HStack(alignment: .center, spacing: Spacing.sm) {
                Text("Recent Reports")
                    .font(FormaFont.displayFont(HomeDesign.cardTitle, weight: .semibold))
                    .foregroundStyle(palette.text)
                Spacer(minLength: Spacing.sm)
                Button {
                    Haptics.light()
                    selection = .progress
                } label: {
                    HStack(spacing: 2) {
                        Text("See all")
                            .font(FormaFont.bodyFont(HomeDesign.cardDetail, weight: .medium))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(palette.accentText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open progress reports")
            }

            if model.completedSessions.isEmpty {
                reportsEmptyState
            } else {
                HStack(spacing: 0) {
                    reportStat(value: "\(reportCount)", label: "Sessions")
                    reportStat(value: "\(reportMinutes)", label: "Minutes")
                    reportStat(value: "\(reportSets)", label: "Sets")
                }
                reportChart(days: days)
                if let chosen = selectedReportDay {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(palette.accent)
                            .frame(width: 6, height: 6)
                        Text(reportDetail(for: chosen))
                            .font(FormaFont.bodyFont(HomeDesign.chartDetail, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
        }
        .homeCard()
    }

    private var reportsEmptyState: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(palette.accentSoft)
                    .frame(width: 52, height: 52)
                Image(systemName: "chart.bar")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(palette.accentText)
            }
            Text("No reports yet")
                .font(FormaFont.displayFont(17, weight: .semibold))
                .foregroundStyle(palette.text)
            Text("Finish a session and your weekly activity will appear here.")
                .font(FormaFont.bodyFont(HomeDesign.body))
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }

    private func reportStat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(FormaFont.displayFont(HomeDesign.reportValue, weight: .bold))
                .foregroundStyle(palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            Text(label.uppercased())
                .font(FormaFont.bodyFont(9.5, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(palette.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func reportChart(days: [TrainingStats.DayCount]) -> some View {
        let maxValue = max(1, days.map(\.value).max() ?? 0)
        let selected = selectedReportDay
        return HStack(alignment: .bottom, spacing: HomeDesign.chartColumnSpacing) {
            ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                let active = selected.map { Calendar.current.isDate($0.start, inSameDayAs: day.start) } ?? false
                let fraction: CGFloat = chartShown ? CGFloat(day.value) / CGFloat(maxValue) : 0
                Button {
                    Haptics.selection()
                    withAnimation(reduceMotion ? nil : HomeDesign.daySelectAnimation) {
                        selectedDay = day.start
                    }
                } label: {
                    VStack(spacing: HomeDesign.chartLabelGap) {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: HomeDesign.chartBarRadius, style: .continuous)
                                .fill(palette.surfaceRaised.opacity(0.85))
                                .frame(width: HomeDesign.chartBarMaxWidth, height: HomeDesign.chartHeight)
                            if day.value > 0 {
                                RoundedRectangle(cornerRadius: HomeDesign.chartBarRadius, style: .continuous)
                                    .fill(active ? palette.accent : palette.accentText.opacity(0.55))
                                    .frame(
                                        width: HomeDesign.chartBarMaxWidth,
                                        height: HomeDesign.chartHeight * fraction
                                    )
                            }
                        }
                        .frame(height: HomeDesign.chartHeight, alignment: .bottom)
                        .animation(
                            reduceMotion ? nil : HomeDesign.chartAnimation.delay(Double(index) * HomeDesign.chartStagger),
                            value: chartShown
                        )
                        .animation(
                            reduceMotion ? nil : HomeDesign.chartAnimation.delay(Double(index) * HomeDesign.chartStagger),
                            value: day.value
                        )

                        Text(Self.weekdayShort(day.start).uppercased())
                            .font(FormaFont.bodyFont(HomeDesign.chartDayLabel, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? palette.accentText : palette.textTertiary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, HomeDesign.chartColumnPadding)
                    .background {
                        if active {
                            RoundedRectangle(cornerRadius: HomeDesign.chartColumnRadius, style: .continuous)
                                .fill(palette.accentSoft)
                                .overlay {
                                    RoundedRectangle(cornerRadius: HomeDesign.chartColumnRadius, style: .continuous)
                                        .strokeBorder(palette.accentBorder, lineWidth: 1)
                                }
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: HomeDesign.chartColumnRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(Self.weekdayShort(day.start)): \(day.value) session\(day.value == 1 ? "" : "s")")
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }

    // MARK: - Daily Activity

    private var dailyActivitySection: some View {
        VStack(alignment: .leading, spacing: HomeDesign.cardSpacing) {
            HStack(alignment: .firstTextBaseline) {
                Text("Daily Activity")
                    .font(FormaFont.displayFont(HomeDesign.sectionTitle, weight: .semibold))
                    .foregroundStyle(palette.text)
                Spacer()
                Text("This week")
                    .font(FormaFont.bodyFont(HomeDesign.caption, weight: .medium))
                    .foregroundStyle(palette.textSecondary)
            }
            HStack(spacing: HomeDesign.cardSpacing) {
                metricCard(title: "Workouts", value: "\(weekCount)", detail: "this week", icon: "figure.run")
                metricCard(title: "Time trained", value: "\(weekTrainingMinutes)", detail: "minutes this week", icon: "clock")
            }
            HStack(spacing: HomeDesign.cardSpacing) {
                metricCard(title: "Sets completed", value: "\(weekSets)", detail: "sets this week", icon: "list.number")
                metricCard(title: "Consistency", value: "\(streak)", detail: "day streak", icon: "flame")
            }
        }
    }

    private func metricCard(title: String, value: String, detail: String, icon: String) -> some View {
        Button {
            Haptics.light()
            selection = .progress
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    ZStack {
                        RoundedRectangle(cornerRadius: HomeDesign.metricBadgeRadius, style: .continuous)
                            .fill(palette.accentSoft)
                        Image(systemName: icon)
                            .font(.system(size: HomeDesign.metricIconSize, weight: .semibold))
                            .foregroundStyle(palette.accentText)
                    }
                    .frame(width: HomeDesign.metricBadgeSize, height: HomeDesign.metricBadgeSize)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: HomeDesign.chevronSize, weight: .semibold))
                        .foregroundStyle(palette.textTertiary)
                }
                Spacer(minLength: 10)
                Text(value)
                    .font(FormaFont.displayFont(HomeDesign.metricValue, weight: .bold))
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.numericText())
                Text(title)
                    .font(FormaFont.bodyFont(HomeDesign.metricTitle, weight: .semibold))
                    .foregroundStyle(palette.text)
                    .padding(.top, 4)
                Text(detail)
                    .font(FormaFont.bodyFont(HomeDesign.metricDetail))
                    .foregroundStyle(palette.textTertiary)
                    .padding(.top, 1)
            }
            .padding(HomeDesign.metricPadding)
            .frame(maxWidth: .infinity, minHeight: HomeDesign.metricMinHeight, alignment: .topLeading)
            .background {
                RoundedRectangle(cornerRadius: HomeDesign.metricRadius, style: .continuous)
                    .fill(palette.surface)
            }
            .overlay {
                RoundedRectangle(cornerRadius: HomeDesign.metricRadius, style: .continuous)
                    .strokeBorder(palette.border, lineWidth: HomeDesign.borderWidth)
            }
            .shadow(color: palette.borderStrong.opacity(0.10), radius: 10, x: 0, y: 5)
        }
        .buttonStyle(PressableScaleStyle())
        .accessibilityLabel("\(title): \(value), \(detail)")
        .accessibilityHint("Opens progress")
    }

    // MARK: - Quick actions

    private var quickActionsSection: some View {
        VStack(alignment: .leading, spacing: HomeDesign.cardSpacing) {
            SectionHeader(title: "Shortcuts")
            HStack(spacing: HomeDesign.cardSpacing) {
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
        .background(palette.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        }
        .shadow(color: palette.borderStrong.opacity(0.08), radius: 6, x: 0, y: 3)
    }

    // MARK: - Recent sessions

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: HomeDesign.cardSpacing) {
            SectionHeader(title: "Recent sessions", action: (label: "See all", action: { selection = .progress }))
            if model.completedSessions.isEmpty {
                FormaEmptyState(
                    systemImage: "calendar.badge.clock",
                    title: "No sessions yet",
                    message: "Finish your first workout and it will appear here with the sets you actually logged."
                )
            } else {
                VStack(spacing: Spacing.sm) {
                    ForEach(model.completedSessions.prefix(3)) { session in
                        NavigationLink {
                            SessionDetailView(session: session)
                        } label: {
                            sessionRow(session)
                        }
                        .buttonStyle(PressableScaleStyle())
                    }
                }
            }
        }
    }

    private func sessionRow(_ session: WorkoutSession) -> some View {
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
        .shadow(color: palette.borderStrong.opacity(0.08), radius: 6, x: 0, y: 3)
    }

    // MARK: - Today's activity (Apple Health, optional — iOS only capability, preserved)

    private var performanceSection: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            if model.healthOptIn && model.healthAvailable {
                SectionHeader(
                    title: "Today's activity",
                    action: (label: "Refresh", action: { Task { await model.loadTodayHealth(force: true) } })
                )
            } else {
                SectionHeader(title: "Today's activity")
            }
            performanceContent
        }
    }

    @ViewBuilder
    private var performanceContent: some View {
        if !model.healthAvailable {
            FormaCard {
                performanceMessage(
                    icon: "heart.slash",
                    title: "Apple Health is unavailable",
                    detail: "This device cannot read Health records, so there is no activity data to show here."
                )
            }
        } else if !model.healthOptIn {
            FormaCard {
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
            FormaCard {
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
            FormaCard {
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
            FormaCard {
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
        return FormaCard {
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

// MARK: - Shared Home surface + entrance motion

private struct HomeWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct HomeCardSurface: ViewModifier {
    var accent = false
    var radius: CGFloat = HomeDesign.cardRadius
    var padding: CGFloat = HomeDesign.cardPadding
    @Environment(\.formaPalette) private var palette

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(palette.surface)
                    if accent {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(palette.accentSoft)
                    }
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        accent ? palette.accentBorder : palette.border,
                        lineWidth: HomeDesign.borderWidth
                    )
            }
            .shadow(
                color: palette.borderStrong.opacity(accent ? 0.18 : 0.10),
                radius: accent ? 14 : 10,
                x: 0,
                y: accent ? 7 : 5
            )
    }
}

private struct HomeEntranceModifier: ViewModifier {
    let index: Int
    let appeared: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion || appeared ? 1 : 0)
            .offset(y: reduceMotion || appeared ? 0 : HomeDesign.entranceOffset)
            .animation(
                reduceMotion ? nil : HomeDesign.entranceAnimation.delay(Double(index) * HomeDesign.entranceStagger),
                value: appeared
            )
    }
}

private extension View {
    func homeCard(
        accent: Bool = false,
        radius: CGFloat = HomeDesign.cardRadius,
        padding: CGFloat = HomeDesign.cardPadding
    ) -> some View {
        modifier(HomeCardSurface(accent: accent, radius: radius, padding: padding))
    }

    func homeEntrance(index: Int, appeared: Bool, reduceMotion: Bool) -> some View {
        modifier(HomeEntranceModifier(index: index, appeared: appeared, reduceMotion: reduceMotion))
    }
}
