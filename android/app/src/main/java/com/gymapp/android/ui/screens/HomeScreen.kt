package com.gymapp.android.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.gymapp.android.core.FormaDate
import com.gymapp.android.core.Formatters
import com.gymapp.android.domain.TrainingStats
import com.gymapp.android.domain.UnitSystem
import com.gymapp.android.domain.WorkoutDay
import com.gymapp.android.domain.WorkoutSession
import com.gymapp.android.store.FormaUiState
import com.gymapp.android.store.FormaViewModel
import com.gymapp.android.ui.components.BarItem
import com.gymapp.android.ui.components.ChartEmpty
import com.gymapp.android.ui.components.ChartHeader
import com.gymapp.android.ui.components.DashboardCard
import com.gymapp.android.ui.components.DashboardScroll
import com.gymapp.android.ui.components.DashboardSpec
import com.gymapp.android.ui.components.DashboardType
import com.gymapp.android.ui.components.ElhaGlyph
import com.gymapp.android.ui.components.ElhaIcon
import com.gymapp.android.ui.components.ErrorBanner
import com.gymapp.android.ui.components.GoalSummary
import com.gymapp.android.ui.components.MetricCard
import com.gymapp.android.ui.components.ProfileAvatar
import com.gymapp.android.ui.components.RoundedBars
import com.gymapp.android.ui.components.SectionTitle
import com.gymapp.android.ui.components.Surface
import com.gymapp.android.ui.components.WeekComparison
import com.gymapp.android.ui.components.cardEntrance
import com.gymapp.android.ui.components.formaClickable
import com.gymapp.android.ui.theme.FormaTheme
import com.gymapp.android.ui.theme.Spacing
import com.gymapp.android.ui.theme.bodyFont
import com.gymapp.android.ui.theme.displayFont
import java.time.LocalDate
import java.util.Locale

@Composable
fun HomeScreen(
    model: FormaViewModel,
    state: FormaUiState,
    startRequest: Int,
    onOpenWorkouts: () -> Unit,
    onOpenProgress: () -> Unit,
    onOpenProfile: () -> Unit,
    onOpenLibrary: () -> Unit,
    onOpenRecovery: () -> Unit,
    onOpenSession: (String) -> Unit,
    onOpenDay: (String) -> Unit,
    onOpenNotifications: () -> Unit,
) {
    val colors = FormaTheme.colors
    var startError by remember { mutableStateOf<String?>(null) }

    val today = LocalDate.now()
    var selected by remember(today) { mutableStateOf(today) }
    val week = remember(state.sessions, today) { TrainingStats.weekActivity(state.sessions, today) }
    val weekCount = TrainingStats.currentWeekCount(state.sessions)
    val weeklyTarget = maxOf(1, state.plan?.daysPerWeek ?: state.preferences?.workoutDays?.size ?: 3)
    val trainedToday = TrainingStats.sessionsOnDay(state.sessions, today).isNotEmpty()

    fun start(day: WorkoutDay) {
        startError = null
        if (state.activeWorkout != null) return
        model.startWorkout(day) { startError = it }
    }

    LaunchedEffect(startRequest) {
        if (startRequest == 0) return@LaunchedEffect
        if (state.activeWorkout != null) return@LaunchedEffect
        val day = state.todayDay
        if (day == null || day.isRestDay || day.exercises.isEmpty()) {
            startError = "There is no workout planned for today."
            return@LaunchedEffect
        }
        if (trainedToday) {
            startError = "Today's session is already complete."
            return@LaunchedEffect
        }
        start(day)
    }

    DashboardScroll(DashboardSpec.section) {
        Column(Modifier.padding(horizontal = Spacing.xl), verticalArrangement = Arrangement.spacedBy(DashboardSpec.section)) {
            HomeHeader(
                message = when {
                    trainedToday -> "Nice work today!"
                    state.todayDay?.isRestDay == true -> "Recover well today!"
                    else -> "Keep moving today!"
                },
                name = state.profile?.name.orEmpty(),
                photoPath = state.profile?.photoPath,
                onOpenNotifications = onOpenNotifications,
                onOpenProfile = onOpenProfile,
            )

            startError?.let { ErrorBanner(message = it) }

            FeatureCard(
                state = state,
                weekCount = weekCount,
                weeklyTarget = weeklyTarget,
                trainedToday = trainedToday,
                onStart = ::start,
                onOpenDay = onOpenDay,
                onOpenProgress = onOpenProgress,
                onOpenWorkouts = onOpenWorkouts,
                onOpenRecovery = onOpenRecovery,
                modifier = Modifier.cardEntrance(0),
            )

            Column(Modifier.cardEntrance(1), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                SectionTitle("Recent Reports")
                WeekReport(
                    week = week,
                    selected = selected,
                    today = today,
                    ahead = remember(state.sessions, today) { TrainingStats.secondsAheadOfLastWeek(state.sessions, today) },
                    hasHistory = state.completedSessions.isNotEmpty(),
                    onSelect = { selected = it },
                    onOpenProgress = onOpenProgress,
                )
            }

            Column(Modifier.cardEntrance(2), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                SectionTitle("Daily Activity", trailing = if (selected == today) "Today" else Formatters.longDate(selected))
                DailyMetrics(week = week, index = week.indexOfFirst { it.date == selected }, units = state.units)
            }

            Column(Modifier.cardEntrance(3), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                val any = state.completedSessions.isNotEmpty()
                SectionTitle("Recent sessions", actionLabel = if (any) "See all" else null, onAction = onOpenProgress)
                if (!any) {
                    DashboardCard { ChartEmpty("Your finished workouts will be listed here.", ElhaIcon.WORKOUTS) }
                } else {
                    SessionList(state.completedSessions.take(3), onOpenSession)
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                SectionTitle("Shortcuts")
                DashboardCard(padding = 0.dp) {
                    ShortcutRow(ElhaIcon.LIBRARY, "Exercise library", "Form guides for every movement", onOpenLibrary)
                    Hairline()
                    ShortcutRow(ElhaIcon.RECOVERY, "Recovery", "Mobility and rest-day ideas", onOpenRecovery)
                }
            }

            Text(
                "Elha provides general fitness guidance, not medical advice. Stop if you feel pain, dizziness, or unusual shortness of breath.",
                style = bodyFont(10.5f),
                color = colors.textTertiary,
            )
        }
    }
}

@Composable
private fun HomeHeader(
    message: String,
    name: String,
    photoPath: String?,
    onOpenNotifications: () -> Unit,
    onOpenProfile: () -> Unit,
) {
    val colors = FormaTheme.colors
    val context = androidx.compose.ui.platform.LocalContext.current
    val photo by androidx.compose.runtime.produceState<android.graphics.Bitmap?>(initialValue = null, photoPath) {
        value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            com.gymapp.android.core.ProfilePhotoStore.load(context, photoPath)
        }
    }
    val firstName = name.trim().split(" ").firstOrNull()?.takeIf { it.isNotEmpty() } ?: "there"
    Row(verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(message, style = bodyFont(14f, FontWeight.Medium), color = colors.textSecondary)
            Text(
                "Hi, $firstName",
                style = DashboardType.page,
                color = colors.text,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.semantics { heading() },
            )
        }
        Box(
            Modifier
                .size(48.dp)
                .formaClickable(onClick = onOpenNotifications)
                .semantics { contentDescription = "Community notifications" },
            contentAlignment = Alignment.Center,
        ) { ElhaGlyph(ElhaIcon.BELL, size = 24.dp, tint = colors.text) }
        Box(
            Modifier
                .size(48.dp)
                .formaClickable(onClick = onOpenProfile)
                .semantics { contentDescription = "Open your profile" },
            contentAlignment = Alignment.CenterEnd,
        ) { ProfileAvatar(name = name, size = 40.dp, photo = photo) }
    }
}

// MARK: - Goal and today

/** Status on top, next action underneath: the two things Home is for, in one card. */
@Composable
private fun FeatureCard(
    state: FormaUiState,
    weekCount: Int,
    weeklyTarget: Int,
    trainedToday: Boolean,
    onStart: (WorkoutDay) -> Unit,
    onOpenDay: (String) -> Unit,
    onOpenProgress: () -> Unit,
    onOpenWorkouts: () -> Unit,
    onOpenRecovery: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val day = state.todayDay
    DashboardCard(modifier, surface = Surface.FEATURE, padding = 0.dp) {
        GoalSummary(
            done = weekCount,
            target = weeklyTarget,
            streak = TrainingStats.currentStreak(state.sessions),
            modifier = Modifier.formaClickable(onClick = onOpenProgress).padding(DashboardSpec.cardPadding),
        )
        Hairline()
        when {
            day == null -> TodayRow(
                overline = "Get started",
                title = "No plan yet",
                detail = "Build one and today's session shows here.",
                action = "Build plan",
                icon = ElhaIcon.PLUS,
                primary = true,
                onOpen = onOpenWorkouts,
                onAction = onOpenWorkouts,
            )

            day.isRestDay -> TodayRow(
                overline = "Rest day",
                title = "Recovery",
                detail = listOfNotNull(
                    day.restNote ?: "Keep today easy.",
                    state.nextDay?.let { "Next: ${it.title}." },
                ).joinToString(" "),
                action = "Open",
                description = "Open recovery",
                icon = null,
                primary = false,
                onOpen = onOpenRecovery,
                onAction = onOpenRecovery,
            )

            else -> {
                val running = state.activeWorkout != null
                TodayRow(
                    overline = if (running) "In progress" else if (trainedToday) "Done today" else "Today's workout",
                    title = day.title,
                    detail = "${day.exercises.size} exercises · ${day.estimatedMinutes} min",
                    action = if (running) "Resume" else if (trainedToday) "Repeat" else "Start",
                    description = if (running) "Resume workout" else "Start workout",
                    icon = ElhaIcon.PLAY.takeIf { running || !trainedToday },
                    primary = running || !trainedToday,
                    onOpen = { onOpenDay(day.id) },
                    onAction = { onStart(day) },
                )
            }
        }
    }
}

/** The text opens the details; the button acts straight away. */
@Composable
private fun TodayRow(
    overline: String,
    title: String,
    detail: String,
    action: String,
    icon: ElhaIcon?,
    primary: Boolean,
    onOpen: () -> Unit,
    onAction: () -> Unit,
    description: String = action,
) {
    val colors = FormaTheme.colors
    Row(
        Modifier.fillMaxWidth().padding(start = DashboardSpec.cardPadding, end = Spacing.lg, top = Spacing.lg, bottom = Spacing.lg),
        horizontalArrangement = Arrangement.spacedBy(Spacing.md),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f).formaClickable(onClick = onOpen)) {
            Text(overline, style = DashboardType.label, color = if (primary) colors.accentText else colors.textSecondary)
            Text(title, style = DashboardType.section, color = colors.text, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(detail, style = DashboardType.caption, color = colors.textSecondary)
        }
        Row(
            Modifier
                .height(46.dp)
                .formaClickable(onClick = onAction)
                .clip(CircleShape)
                .background(if (primary) colors.accent else androidx.compose.ui.graphics.Color.Transparent)
                .then(if (primary) Modifier else Modifier.border(1.dp, colors.borderStrong, CircleShape))
                .padding(start = if (icon != null) 14.dp else 18.dp, end = 18.dp)
                .semantics(mergeDescendants = true) { contentDescription = description },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp),
        ) {
            val tint = if (primary) colors.accentInk else colors.text
            if (icon != null) ElhaGlyph(icon, size = 20.dp, tint = tint, weight = 2.2f)
            Text(action, style = bodyFont(15f, FontWeight.SemiBold), color = tint, maxLines = 1)
        }
    }
}

// MARK: - Reports

@Composable
private fun WeekReport(
    week: List<TrainingStats.DayActivity>,
    selected: LocalDate,
    today: LocalDate,
    ahead: Int?,
    hasHistory: Boolean,
    onSelect: (LocalDate) -> Unit,
    onOpenProgress: () -> Unit,
) {
    val total = TrainingStats.total(week)
    val time = Formatters.durationParts(total.seconds)
    DashboardCard {
        if (!hasHistory) {
            ChartEmpty("Finish a workout and your training time builds up here, day by day.")
            return@DashboardCard
        }
        ChartHeader(
            title = "Training time this week",
            value = time.first,
            unit = time.second,
            caption = "",
            actionLabel = "Open Progress",
            onAction = onOpenProgress,
        )
        WeekComparison(ahead)
        Spacer(Modifier.height(Spacing.sm))
        RoundedBars(
            items = weekBars(week, today, { it.seconds.toDouble() }) { Formatters.joined(Formatters.durationParts(it.seconds)) },
            selectedIndex = week.indexOfFirst { it.date == selected },
            onSelect = { onSelect(week[it].date) },
        )
    }
}

/** A week of days as bars. Days that have not happened yet cannot be picked. */
internal fun weekBars(
    week: List<TrainingStats.DayActivity>,
    today: LocalDate,
    value: (TrainingStats.DayActivity) -> Double,
    label: (TrainingStats.DayActivity) -> String,
): List<BarItem> = week.map { day ->
    val name = day.date.dayOfWeek.getDisplayName(java.time.format.TextStyle.FULL, Locale.getDefault())
    BarItem(
        label = day.date.dayOfWeek.getDisplayName(java.time.format.TextStyle.SHORT, Locale.getDefault()),
        value = value(day),
        description = if (day.workouts == 0) "$name, no session" else "$name, ${Formatters.minutesLabel(day.seconds)}, ${day.sets} sets",
        valueLabel = if (value(day) > 0) label(day) else "",
        enabled = !day.date.isAfter(today),
    )
}

@Composable
private fun DailyMetrics(week: List<TrainingStats.DayActivity>, index: Int, units: UnitSystem) {
    val day = week[index]
    val total = TrainingStats.total(week)
    val time = Formatters.durationParts(day.seconds)
    val volume = Formatters.volumeParts(day.volumeKg, units)
    Column(verticalArrangement = Arrangement.spacedBy(DashboardSpec.gap)) {
        Row(horizontalArrangement = Arrangement.spacedBy(DashboardSpec.gap)) {
            MetricCard(
                "Duration", ElhaIcon.TIMER, time.first, time.second,
                "${Formatters.joined(Formatters.durationParts(total.seconds))} this week",
                Modifier.weight(1f), week.map { it.seconds.toDouble() }, index,
            )
            MetricCard(
                "Volume", ElhaIcon.VOLUME, volume.first, volume.second,
                "${Formatters.joined(Formatters.volumeParts(total.volumeKg, units))} this week",
                Modifier.weight(1f), week.map { it.volumeKg }, index,
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(DashboardSpec.gap)) {
            MetricCard(
                "Sets", ElhaIcon.SETS, "${day.sets}", "", "${total.sets} this week",
                Modifier.weight(1f), week.map { it.sets.toDouble() }, index,
            )
            MetricCard(
                "Workouts", ElhaIcon.WORKOUTS, "${day.workouts}", "", "${total.workouts} this week",
                Modifier.weight(1f), week.map { it.workouts.toDouble() }, index,
            )
        }
    }
}

// MARK: - Lists

@Composable
internal fun Hairline(inset: androidx.compose.ui.unit.Dp = 0.dp) {
    Box(Modifier.padding(start = inset).fillMaxWidth().height(1.dp).background(FormaTheme.colors.border))
}

@Composable
private fun ShortcutRow(icon: ElhaIcon, title: String, detail: String, onClick: () -> Unit) {
    val colors = FormaTheme.colors
    Row(
        Modifier.fillMaxWidth().formaClickable(onClick = onClick).padding(horizontal = DashboardSpec.cardPadding, vertical = 15.dp),
        horizontalArrangement = Arrangement.spacedBy(Spacing.lg),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        ElhaGlyph(icon, size = 24.dp, tint = colors.accentText)
        Column(Modifier.weight(1f)) {
            Text(title, style = DashboardType.title, color = colors.text)
            Text(detail, style = DashboardType.caption, color = colors.textSecondary)
        }
        ElhaGlyph(ElhaIcon.FORWARD, size = 18.dp, tint = colors.textTertiary)
    }
}

/** Finished sessions in one panel, led by their date. */
@Composable
internal fun SessionList(sessions: List<WorkoutSession>, onOpen: (String) -> Unit) {
    val colors = FormaTheme.colors
    DashboardCard(padding = 0.dp) {
        sessions.forEachIndexed { index, session ->
            if (index > 0) Hairline(inset = 74.dp)
            val date = FormaDate.date(session.startedAt)
            Row(
                Modifier
                    .fillMaxWidth()
                    .formaClickable { onOpen(session.id) }
                    .padding(horizontal = DashboardSpec.cardPadding, vertical = 13.dp)
                    .semantics(mergeDescendants = true) {},
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(Modifier.width(54.dp)) {
                    Text(
                        "${date.dayOfMonth}",
                        style = displayFont(22f, FontWeight.SemiBold, 24f),
                        color = colors.text,
                    )
                    Text(
                        date.format(java.time.format.DateTimeFormatter.ofPattern("MMM", Locale.getDefault())),
                        style = DashboardType.axis,
                        color = colors.textSecondary,
                    )
                }
                Column(Modifier.weight(1f)) {
                    Text(session.title, style = DashboardType.title, color = colors.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(
                        "${Formatters.minutesLabel(session.durationSeconds)} · ${session.sets.size} ${if (session.sets.size == 1) "set" else "sets"}",
                        style = DashboardType.caption,
                        color = colors.textSecondary,
                    )
                }
                ElhaGlyph(ElhaIcon.FORWARD, size = 18.dp, tint = colors.textTertiary)
            }
        }
    }
}
