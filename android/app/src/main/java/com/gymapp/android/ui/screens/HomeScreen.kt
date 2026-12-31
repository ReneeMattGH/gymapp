package com.gymapp.android.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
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
import com.gymapp.android.core.Formatters
import com.gymapp.android.domain.TrainingStats
import com.gymapp.android.domain.UnitSystem
import com.gymapp.android.domain.WorkoutDay
import com.gymapp.android.store.FormaUiState
import com.gymapp.android.store.FormaViewModel
import com.gymapp.android.ui.components.BarItem
import com.gymapp.android.ui.components.ChartEmpty
import com.gymapp.android.ui.components.ChartHeader
import com.gymapp.android.ui.components.DashboardCard
import com.gymapp.android.ui.components.DashboardSpec
import com.gymapp.android.ui.components.ErrorBanner
import com.gymapp.android.ui.components.FormaIcon
import com.gymapp.android.ui.components.GoalCard
import com.gymapp.android.ui.components.IconButton
import com.gymapp.android.ui.components.MetricCard
import com.gymapp.android.ui.components.ProfileAvatar
import com.gymapp.android.ui.components.RoundedBars
import com.gymapp.android.ui.components.SectionHeader
import com.gymapp.android.ui.components.cardEntrance
import com.gymapp.android.ui.components.formaClickable
import com.gymapp.android.ui.components.tabBarClearance
import com.gymapp.android.ui.theme.FormaTheme
import com.gymapp.android.ui.theme.Radius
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

    Column(
        Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = Spacing.xl)
            .padding(top = Spacing.md, bottom = tabBarClearance()),
        verticalArrangement = Arrangement.spacedBy(DashboardSpec.section),
    ) {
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

        Column(verticalArrangement = Arrangement.spacedBy(DashboardSpec.gap)) {
            val left = weeklyTarget - weekCount
            GoalCard(
                title = "Weekly goal",
                detail = if (left <= 0) "Target hit. Anything else is a bonus." else "$left ${if (left == 1) "workout" else "workouts"} to go",
                done = weekCount,
                target = weeklyTarget,
                streak = TrainingStats.currentStreak(state.sessions),
                modifier = Modifier.cardEntrance(0),
                onClick = onOpenProgress,
            )
            Box(Modifier.cardEntrance(1)) {
                TodayCard(
                    state = state,
                    trainedToday = trainedToday,
                    onStart = ::start,
                    onOpenDay = onOpenDay,
                    onOpenWorkouts = onOpenWorkouts,
                    onOpenRecovery = onOpenRecovery,
                )
            }
        }

        Column(Modifier.cardEntrance(2), verticalArrangement = Arrangement.spacedBy(Spacing.md)) {
            SectionHeader(title = "Recent Reports")
            WeekReport(
                week = week,
                selected = selected,
                today = today,
                hasHistory = state.completedSessions.isNotEmpty(),
                onSelect = { selected = it },
                onOpenProgress = onOpenProgress,
            )
        }

        Column(Modifier.cardEntrance(3), verticalArrangement = Arrangement.spacedBy(Spacing.md)) {
            DailyHeader(selected = selected, today = today)
            DailyMetrics(day = week.first { it.date == selected }, week = TrainingStats.total(week), units = state.units)
        }

        Column(verticalArrangement = Arrangement.spacedBy(Spacing.md)) {
            SectionHeader(title = "Recent sessions", actionLabel = "See all", onAction = onOpenProgress)
            if (state.completedSessions.isEmpty()) {
                DashboardCard { ChartEmpty("Finish your first workout and it will appear here with the sets you logged.") }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(Spacing.sm)) {
                    state.completedSessions.take(3).forEach { session ->
                        SessionRow(session.title, TrainingStats.sessionSubtitle(session)) {
                            onOpenSession(session.id)
                        }
                    }
                }
            }
        }

        Column(verticalArrangement = Arrangement.spacedBy(Spacing.md)) {
            SectionHeader(title = "Shortcuts")
            Row(horizontalArrangement = Arrangement.spacedBy(DashboardSpec.gap)) {
                QuickAction(
                    icon = "figure.strengthtraining.traditional",
                    title = "Exercise library",
                    detail = "Form guides",
                    modifier = Modifier.weight(1f),
                    onClick = onOpenLibrary,
                )
                QuickAction(
                    icon = "leaf",
                    title = "Recovery",
                    detail = "Mobility & rest",
                    modifier = Modifier.weight(1f),
                    onClick = onOpenRecovery,
                )
            }
        }

        Text(
            "Elha provides general fitness guidance, not medical advice. Stop if you feel pain, dizziness, or unusual shortness of breath.",
            style = bodyFont(10.5f),
            color = colors.textTertiary,
        )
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
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.sm)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(message, style = bodyFont(14f, FontWeight.Medium), color = colors.textSecondary)
            Text(
                "Hi, $firstName",
                style = displayFont(32f, FontWeight.Bold),
                color = colors.text,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.semantics { heading() },
            )
        }
        Box(Modifier.semantics { contentDescription = "Community notifications" }) {
            IconButton(icon = "bell", label = "Community notifications", onClick = onOpenNotifications)
        }
        Box(
            Modifier
                .size(44.dp)
                .clip(CircleShape)
                .formaClickable(onClick = onOpenProfile)
                .semantics { contentDescription = "Open your profile" },
            contentAlignment = Alignment.Center,
        ) {
            ProfileAvatar(name = name, size = 44.dp, photo = photo)
        }
    }
}

// MARK: - Today

/** One compact row for today, so starting a workout stays on the first screen. */
@Composable
private fun TodayCard(
    state: FormaUiState,
    trainedToday: Boolean,
    onStart: (WorkoutDay) -> Unit,
    onOpenDay: (String) -> Unit,
    onOpenWorkouts: () -> Unit,
    onOpenRecovery: () -> Unit,
) {
    val day = state.todayDay
    when {
        day == null -> TodayRow(
            overline = "Get started",
            title = "No plan yet",
            detail = "Build a plan and today's session shows up here.",
            icon = "plus",
            action = "Open Workouts",
            filled = true,
            onOpen = onOpenWorkouts,
            onAction = onOpenWorkouts,
        )

        day.isRestDay -> TodayRow(
            overline = "Rest day",
            title = "Recovery",
            detail = listOfNotNull(
                day.restNote ?: "Recovery is part of the programme. Keep today easy.",
                state.nextDay?.let { "Next: ${it.title}." },
            ).joinToString(" "),
            icon = "leaf",
            action = "Open recovery",
            filled = false,
            onOpen = onOpenRecovery,
            onAction = onOpenRecovery,
        )

        else -> TodayRow(
            overline = when {
                state.activeWorkout != null -> "In progress"
                trainedToday -> "Done today"
                else -> "Today's workout"
            },
            title = day.title,
            detail = "${day.exercises.size} exercises · ${day.exercises.sumOf { it.sets }} sets · ${day.estimatedMinutes} min",
            icon = "play.fill",
            action = if (state.activeWorkout != null) "Resume workout" else "Start workout",
            filled = state.activeWorkout != null || !trainedToday,
            onOpen = { onOpenDay(day.id) },
            onAction = { onStart(day) },
        )
    }
}

@Composable
private fun TodayRow(
    overline: String,
    title: String,
    detail: String,
    icon: String,
    action: String,
    filled: Boolean,
    onOpen: () -> Unit,
    onAction: () -> Unit,
) {
    val colors = FormaTheme.colors
    DashboardCard(onClick = onOpen) {
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.md), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(overline, style = bodyFont(12f, FontWeight.SemiBold), color = colors.accentText)
                Text(title, style = displayFont(20f, FontWeight.Bold), color = colors.text, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text(detail, style = bodyFont(12.5f), color = colors.textSecondary)
            }
            Box(
                Modifier
                    .size(52.dp)
                    .clip(CircleShape)
                    .background(if (filled) colors.accent else colors.accentSoft)
                    .formaClickable(onClick = onAction)
                    .semantics { contentDescription = action },
                contentAlignment = Alignment.Center,
            ) {
                FormaIcon(icon, size = 24.dp, tint = if (filled) colors.accentInk else colors.accentText)
            }
        }
    }
}

// MARK: - Reports

@Composable
private fun WeekReport(
    week: List<TrainingStats.DayActivity>,
    selected: LocalDate,
    today: LocalDate,
    hasHistory: Boolean,
    onSelect: (LocalDate) -> Unit,
    onOpenProgress: () -> Unit,
) {
    val total = TrainingStats.total(week)
    val time = Formatters.durationParts(total.seconds)
    DashboardCard {
        ChartHeader(
            icon = "chart.bar",
            title = "Activity",
            value = time.first,
            unit = time.second,
            caption = "${total.workouts} ${if (total.workouts == 1) "workout" else "workouts"} this week",
            actionLabel = "Open Progress",
            onAction = onOpenProgress,
        )
        if (!hasHistory) {
            ChartEmpty("Your training minutes fill this chart after your first workout.")
        } else {
            Spacer(Modifier.height(Spacing.lg))
            RoundedBars(
                items = weekBars(week, today) { it.seconds.toDouble() },
                selectedIndex = week.indexOfFirst { it.date == selected },
                onSelect = { onSelect(week[it].date) },
            )
        }
    }
}

/** A week of days as bars. Days that have not happened yet cannot be picked. */
internal fun weekBars(
    week: List<TrainingStats.DayActivity>,
    today: LocalDate,
    value: (TrainingStats.DayActivity) -> Double,
): List<BarItem> = week.map { day ->
    val name = day.date.dayOfWeek.getDisplayName(java.time.format.TextStyle.FULL, Locale.getDefault())
    BarItem(
        label = day.date.dayOfWeek.getDisplayName(java.time.format.TextStyle.SHORT, Locale.getDefault()),
        value = value(day),
        description = if (day.workouts == 0) "$name, no session" else "$name, ${Formatters.minutesLabel(day.seconds)}, ${day.sets} sets",
        enabled = !day.date.isAfter(today),
    )
}

@Composable
private fun DailyHeader(selected: LocalDate, today: LocalDate) {
    val colors = FormaTheme.colors
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) { SectionHeader(title = "Daily Activity") }
        Text(
            if (selected == today) "Today" else Formatters.longDate(selected),
            style = bodyFont(13f, FontWeight.Medium),
            color = colors.textSecondary,
        )
    }
}

@Composable
private fun DailyMetrics(day: TrainingStats.DayActivity, week: TrainingStats.DayActivity, units: UnitSystem) {
    val time = Formatters.durationParts(day.seconds)
    val volume = Formatters.volumeParts(day.volumeKg, units)
    Column(verticalArrangement = Arrangement.spacedBy(DashboardSpec.gap)) {
        Row(horizontalArrangement = Arrangement.spacedBy(DashboardSpec.gap)) {
            MetricCard("Workouts", "dumbbell", "${day.workouts}", "", "${week.workouts} this week", Modifier.weight(1f))
            MetricCard(
                "Duration", "timer", time.first, time.second,
                "${Formatters.joined(Formatters.durationParts(week.seconds))} this week", Modifier.weight(1f),
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(DashboardSpec.gap)) {
            MetricCard("Sets", "square.stack.3d.up", "${day.sets}", "", "${week.sets} this week", Modifier.weight(1f))
            MetricCard(
                "Volume", "scalemass", volume.first, volume.second,
                "${Formatters.joined(Formatters.volumeParts(week.volumeKg, units))} this week", Modifier.weight(1f),
            )
        }
    }
}

@Composable
private fun QuickAction(
    icon: String,
    title: String,
    detail: String,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val colors = FormaTheme.colors
    Column(
        modifier
            .clip(RoundedCornerShape(DashboardSpec.metricRadius))
            .background(colors.surface)
            .border(1.dp, colors.border, RoundedCornerShape(DashboardSpec.metricRadius))
            .formaClickable(onClick = onClick)
            .padding(Spacing.md),
        verticalArrangement = Arrangement.spacedBy(Spacing.sm),
    ) {
        Box(
            Modifier.size(36.dp).clip(RoundedCornerShape(11.dp)).background(colors.accentSoft),
            contentAlignment = Alignment.Center,
        ) {
            FormaIcon(icon, size = 15.dp, tint = colors.accentText)
        }
        Text(title, style = bodyFont(13f, FontWeight.SemiBold), color = colors.text)
        Text(detail, style = bodyFont(10.5f), color = colors.textTertiary)
    }
}

@Composable
fun SessionRow(title: String, subtitle: String, onClick: () -> Unit) {
    val colors = FormaTheme.colors
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Radius.md))
            .background(colors.surface)
            .border(1.dp, colors.border, RoundedCornerShape(Radius.md))
            .formaClickable(onClick = onClick)
            .padding(Spacing.md),
        horizontalArrangement = Arrangement.spacedBy(Spacing.md),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(38.dp).clip(RoundedCornerShape(12.dp)).background(colors.accentSoft),
            contentAlignment = Alignment.Center,
        ) {
            FormaIcon("checkmark.circle.fill", size = 16.dp, tint = colors.accentText)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = bodyFont(14f, FontWeight.SemiBold), color = colors.text)
            Text(subtitle, style = bodyFont(11f), color = colors.textTertiary)
        }
        FormaIcon("chevron.right", size = 11.dp, tint = colors.textTertiary)
    }
}
