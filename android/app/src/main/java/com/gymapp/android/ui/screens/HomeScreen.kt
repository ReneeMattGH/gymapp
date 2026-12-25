package com.gymapp.android.ui.screens

import android.graphics.Bitmap
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.gymapp.android.core.FormaDate
import com.gymapp.android.core.Formatters
import com.gymapp.android.core.ProfilePhotoStore
import com.gymapp.android.domain.TrainingStats
import com.gymapp.android.domain.WorkoutDay
import com.gymapp.android.domain.WorkoutSession
import com.gymapp.android.store.FormaUiState
import com.gymapp.android.store.FormaViewModel
import com.gymapp.android.ui.components.ErrorBanner
import com.gymapp.android.ui.components.FormaEmptyState
import com.gymapp.android.ui.components.FormaIcon
import com.gymapp.android.ui.components.IconButton
import com.gymapp.android.ui.components.Overline
import com.gymapp.android.ui.components.PrimaryButton
import com.gymapp.android.ui.components.ProfileAvatar
import com.gymapp.android.ui.components.SecondaryButton
import com.gymapp.android.ui.components.SectionHeader
import com.gymapp.android.ui.components.TagLabel
import com.gymapp.android.ui.components.formaClickable
import com.gymapp.android.ui.theme.FormaTheme
import com.gymapp.android.ui.theme.HomeDesign
import com.gymapp.android.ui.theme.HomeEasing
import com.gymapp.android.ui.theme.bodyFont
import com.gymapp.android.ui.theme.displayFont
import com.gymapp.android.ui.theme.rememberReduceMotion
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale

@Composable
fun HomeScreen(
    model: FormaViewModel,
    state: FormaUiState,
    startRequest: Int,
    onOpenWorkouts: () -> Unit,
    onOpenProgress: () -> Unit,
    onOpenProfile: () -> Unit,
    onOpenCommunity: () -> Unit,
    onOpenLibrary: () -> Unit,
    onOpenRecovery: () -> Unit,
    onOpenSession: (String) -> Unit,
) {
    val colors = FormaTheme.colors
    val reduceMotion = rememberReduceMotion()
    val margin = HomeDesign.pageMargin(LocalConfiguration.current.screenWidthDp)
    var startError by remember { mutableStateOf<String?>(null) }
    var entered by remember { mutableStateOf(false) }
    var selectedDay by remember { mutableStateOf<LocalDate?>(null) }

    // Real Elha data only — no placeholders or invented values.
    val firstName = state.profile?.name?.trim()?.split(" ")?.firstOrNull()?.takeIf { it.isNotEmpty() } ?: "there"
    val completed = state.completedSessions
    val weekCount = TrainingStats.currentWeekCount(state.sessions)
    val weeklyTarget = maxOf(1, state.plan?.daysPerWeek ?: state.preferences?.workoutDays?.size ?: 3)
    val weeklyRatio = (weekCount.toDouble() / weeklyTarget.toDouble()).coerceIn(0.0, 1.0).toFloat()
    val weeklyPercent = Math.round(weekCount.toDouble() / weeklyTarget.toDouble() * 100.0).toInt()
    val weekStart = TrainingStats.startOfWeek()
    val weekEnd = weekStart.plusDays(7)
    val weekSessions = completed.filter {
        val day = FormaDate.date(it.startedAt)
        !day.isBefore(weekStart) && day.isBefore(weekEnd)
    }
    val weekMinutes = weekSessions.sumOf { it.durationSeconds } / 60
    val weekSets = weekSessions.sumOf { it.sets.size }
    val totalReps = completed.sumOf { TrainingStats.sessionReps(it) }
    val streak = TrainingStats.currentStreak(state.sessions)
    val days = TrainingStats.lastDaysCounts(state.sessions, 7)
    val today = LocalDate.now()
    val last7Start = today.minusDays(6)
    val recentSessions = completed.filter {
        val day = FormaDate.date(it.startedAt)
        !day.isBefore(last7Start) && !day.isAfter(today)
    }
    val reportCount = recentSessions.size
    val reportMinutes = recentSessions.sumOf { it.durationSeconds } / 60
    val reportSets = recentSessions.sumOf { it.sets.size }
    val selectedReportDay = days.firstOrNull { it.start == selectedDay } ?: days.lastOrNull()
    val reportDetail = selectedReportDay?.let { reportDetailFor(it, state.sessions) }.orEmpty()

    val motivatingLine = when {
        weekCount >= weeklyTarget -> "Goal hit — keep going"
        state.todayDay?.isRestDay == true -> "Rest and reset today"
        completed.isEmpty() -> "Start strong today"
        else -> "Keep the momentum"
    }
    val goalExplanation = if (weekCount >= weeklyTarget) {
        "Target hit — anything else is a bonus."
    } else {
        val remaining = maxOf(0, weeklyTarget - weekCount)
        "Keep going — $remaining session${if (remaining == 1) "" else "s"} to go."
    }

    LaunchedEffect(Unit) { entered = true }

    val animatedProgress by animateFloatAsState(
        targetValue = if (entered) weeklyRatio else 0f,
        animationSpec = if (reduceMotion) snap() else tween(
            durationMillis = HomeDesign.progressDurationMs,
            delayMillis = 120,
            easing = HomeEasing.progress,
        ),
        label = "goalProgress",
    )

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
        if (TrainingStats.sessionsOnDay(state.sessions, LocalDate.now()).isNotEmpty()) {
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
            .padding(horizontal = margin)
            .padding(top = HomeDesign.topPadding, bottom = HomeDesign.scrollBottomClearance + HomeDesign.navReservedHeight),
        verticalArrangement = Arrangement.spacedBy(HomeDesign.sectionSpacing),
    ) {
        Entrance(index = 0, entered = entered, reduceMotion = reduceMotion) {
            HomeHeader(
                firstName = firstName,
                profileName = state.profile?.name.orEmpty(),
                photoPath = state.profile?.photoPath,
                motivatingLine = motivatingLine,
                onOpenCommunity = onOpenCommunity,
                onOpenProfile = onOpenProfile,
            )
        }

        startError?.let { message ->
            Entrance(index = 0, entered = entered, reduceMotion = reduceMotion) {
                ErrorBanner(message = message)
            }
        }

        Entrance(index = 1, entered = entered, reduceMotion = reduceMotion) {
            GoalCard(
                percent = weeklyPercent,
                weekCount = weekCount,
                weeklyTarget = weeklyTarget,
                animatedProgress = animatedProgress,
                streak = streak,
                totalSessions = completed.size,
                totalReps = totalReps,
                explanation = goalExplanation,
                planLabel = state.plan?.source?.label,
            )
        }

        Entrance(index = 2, entered = entered, reduceMotion = reduceMotion) {
            TodaySection(
                state = state,
                onStart = ::start,
                onOpenWorkouts = onOpenWorkouts,
                onOpenRecovery = onOpenRecovery,
            )
        }

        Entrance(index = 3, entered = entered, reduceMotion = reduceMotion) {
            RecentReportsCard(
                hasHistory = completed.isNotEmpty(),
                reportCount = reportCount,
                reportMinutes = reportMinutes,
                reportSets = reportSets,
                days = days,
                selected = selectedReportDay,
                reportDetail = reportDetail,
                reduceMotion = reduceMotion,
                onSelectDay = { selectedDay = it },
                onOpenProgress = onOpenProgress,
            )
        }

        Entrance(index = 4, entered = entered, reduceMotion = reduceMotion) {
            DailyActivitySection(
                weekCount = weekCount,
                weekMinutes = weekMinutes,
                weekSets = weekSets,
                streak = streak,
                onOpenProgress = onOpenProgress,
            )
        }

        Entrance(index = 5, entered = entered, reduceMotion = reduceMotion) {
            RecentSessionsSection(
                sessions = completed,
                onOpenProgress = onOpenProgress,
                onOpenSession = onOpenSession,
            )
        }

        Entrance(index = 6, entered = entered, reduceMotion = reduceMotion) {
            QuickActionsSection(
                onOpenLibrary = onOpenLibrary,
                onOpenRecovery = onOpenRecovery,
            )
        }

        Text(
            "Elha provides general fitness guidance, not medical advice. Stop if you feel pain, dizziness, or unusual shortness of breath.",
            style = bodyFont(10.5f),
            color = colors.textTertiary,
            modifier = Modifier
                .padding(top = 8.dp)
                .homeEntrance(index = 7, entered = entered, reduceMotion = reduceMotion),
        )
    }
}

// MARK: - Header

@Composable
private fun HomeHeader(
    firstName: String,
    profileName: String,
    photoPath: String?,
    motivatingLine: String,
    onOpenCommunity: () -> Unit,
    onOpenProfile: () -> Unit,
) {
    val colors = FormaTheme.colors
    val context = LocalContext.current
    val photo by produceState<Bitmap?>(initialValue = null, photoPath) {
        value = withContext(Dispatchers.IO) {
            ProfilePhotoStore.load(context, photoPath)
        }
    }
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(HomeDesign.cardSpacing),
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text(
                    motivatingLine.uppercase(),
                    style = bodyFont(HomeDesign.greetingEyebrow, FontWeight.SemiBold).copy(letterSpacing = 1.4.sp),
                    color = colors.accentText,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                SyncBadge()
            }
            Text(
                "${Formatters.greeting()}, $firstName.",
                style = displayFont(HomeDesign.greetingTitle, FontWeight.Bold),
                color = colors.text,
            )
        }
        Row(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(icon = "bell", label = "Community notifications", onClick = onOpenCommunity)
            Box(
                Modifier
                    .size(HomeDesign.headerButtonSize)
                    .clip(CircleShape)
                    .formaClickable(onClick = onOpenProfile),
                contentAlignment = Alignment.Center,
            ) {
                ProfileAvatar(name = profileName, size = HomeDesign.headerAvatarSize, photo = photo)
            }
        }
    }
}

@Composable
private fun SyncBadge() {
    val colors = FormaTheme.colors
    Row(
        Modifier
            .clip(CircleShape)
            .background(colors.surfaceRaised)
            .padding(horizontal = 6.dp, vertical = 2.5.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Box(Modifier.size(5.dp).clip(CircleShape).background(colors.textTertiary))
        Text(
            "LOCAL",
            style = bodyFont(8.5f, FontWeight.SemiBold).copy(letterSpacing = 0.8.sp),
            color = colors.textTertiary,
        )
    }
}

// MARK: - Weekly goal card

@Composable
private fun GoalCard(
    percent: Int,
    weekCount: Int,
    weeklyTarget: Int,
    animatedProgress: Float,
    streak: Int,
    totalSessions: Int,
    totalReps: Int,
    explanation: String,
    planLabel: String?,
) {
    val colors = FormaTheme.colors
    Column(
        Modifier.homeCard(accent = true, radius = HomeDesign.heroRadius),
        verticalArrangement = Arrangement.spacedBy(HomeDesign.cardSpacing),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Overline("Weekly goal")
            Spacer(Modifier.weight(1f))
            if (planLabel != null) {
                TagLabel(planLabel)
            } else {
                TagLabel("Local", color = colors.textSecondary)
            }
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(HomeDesign.cardSpacing),
        ) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(
                    "$percent%",
                    style = displayFont(HomeDesign.heroValue, FontWeight.Bold),
                    color = colors.text,
                )
                Text(
                    "$weekCount of $weeklyTarget session${if (weeklyTarget == 1) "" else "s"} done",
                    style = bodyFont(HomeDesign.cardDetail, FontWeight.Medium),
                    color = colors.textSecondary,
                )
            }
            Box(
                Modifier
                    .size(HomeDesign.heroBadgeSize)
                    .clip(RoundedCornerShape(HomeDesign.heroBadgeRadius))
                    .background(colors.surface)
                    .border(1.dp, colors.accentBorder, RoundedCornerShape(HomeDesign.heroBadgeRadius)),
                contentAlignment = Alignment.Center,
            ) {
                FormaIcon("target", size = HomeDesign.heroIconSize, tint = colors.accentText)
            }
        }
        Box(
            Modifier
                .fillMaxWidth()
                .height(HomeDesign.progressBarHeight)
                .clip(RoundedCornerShape(HomeDesign.progressBarRadius))
                .background(colors.surfaceRaised),
        ) {
            Box(
                Modifier
                    .fillMaxWidth(animatedProgress.coerceIn(0f, 1f))
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(HomeDesign.progressBarRadius))
                    .background(colors.accent),
            )
        }
        Text(
            explanation,
            style = bodyFont(HomeDesign.caption, FontWeight.Medium),
            color = colors.textSecondary,
        )
        Box(
            Modifier
                .fillMaxWidth()
                .height(1.dp)
                .background(colors.accentBorder.copy(alpha = 0.55f)),
        )
        Row(Modifier.fillMaxWidth()) {
            GoalStat("$streak", "day streak", Modifier.weight(1f))
            GoalStat("$totalSessions", "total", Modifier.weight(1f))
            GoalStat("$totalReps", "reps", Modifier.weight(1f))
        }
    }
}

@Composable
private fun GoalStat(value: String, label: String, modifier: Modifier = Modifier) {
    val colors = FormaTheme.colors
    Column(modifier, verticalArrangement = Arrangement.spacedBy(1.dp)) {
        Text(value, style = displayFont(17f, FontWeight.SemiBold), color = colors.text)
        Text(label, style = bodyFont(10f), color = colors.textTertiary)
    }
}

// MARK: - Today

@Composable
private fun TodaySection(
    state: FormaUiState,
    onStart: (WorkoutDay) -> Unit,
    onOpenWorkouts: () -> Unit,
    onOpenRecovery: () -> Unit,
) {
    val colors = FormaTheme.colors
    val day = state.todayDay
    when {
        day == null -> Column(
            Modifier.homeCard(),
            verticalArrangement = Arrangement.spacedBy(HomeDesign.cardSpacing),
        ) {
            Overline("Get started")
            Text("No plan yet", style = displayFont(22f, FontWeight.Bold), color = colors.text)
            Text(
                "Build a plan in Workouts, then today's session will show up here.",
                style = bodyFont(13f),
                color = colors.textSecondary,
            )
            SecondaryButton(title = "Open Workouts", icon = "dumbbell", onClick = onOpenWorkouts)
        }

        day.isRestDay -> RestCard(
            day = day,
            state = state,
            onOpenWorkouts = onOpenWorkouts,
            onOpenRecovery = onOpenRecovery,
        )

        else -> WorkoutCard(day = day, state = state, onStart = { onStart(day) })
    }
}

@Composable
private fun WorkoutCard(day: WorkoutDay, state: FormaUiState, onStart: () -> Unit) {
    val colors = FormaTheme.colors
    Column(
        Modifier.homeCard(),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Overline(if (state.activeWorkout != null) "In progress" else "Today's session")
            Spacer(Modifier.weight(1f))
            state.plan?.let { TagLabel(it.source.label) }
        }
        Text(day.title, style = displayFont(24f, FontWeight.Bold), color = colors.text)
        if (day.focus.isNotEmpty()) {
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                day.focus.forEach { muscle ->
                    Text(
                        muscle.label,
                        style = bodyFont(10.5f, FontWeight.Medium),
                        color = colors.textSecondary,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(colors.surfaceRaised)
                            .padding(horizontal = 8.dp, vertical = 4.dp),
                    )
                }
            }
        }
        Row(
            modifier = Modifier.padding(top = 2.dp),
            horizontalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            TodayStat("${day.exercises.size}", "exercises")
            TodayStat("${day.exercises.sumOf { it.sets }}", "sets")
            TodayStat("${day.estimatedMinutes}", "minutes")
        }
        PrimaryButton(
            title = if (state.activeWorkout != null) "Resume workout" else "Start workout",
            icon = "play.fill",
            onClick = onStart,
            modifier = Modifier.padding(top = 4.dp),
        )
    }
}

@Composable
private fun RestCard(
    day: WorkoutDay,
    state: FormaUiState,
    onOpenWorkouts: () -> Unit,
    onOpenRecovery: () -> Unit,
) {
    val colors = FormaTheme.colors
    Column(
        Modifier.homeCard(),
        verticalArrangement = Arrangement.spacedBy(HomeDesign.cardSpacing),
    ) {
        Overline("Recovery")
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(
                Modifier.size(42.dp).clip(RoundedCornerShape(13.dp)).background(colors.accentSoft),
                contentAlignment = Alignment.Center,
            ) {
                FormaIcon("moon.stars", size = 19.dp, tint = colors.accentText)
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text("Rest day", style = displayFont(22f, FontWeight.Bold), color = colors.text)
                Text(
                    day.restNote ?: "Recovery is part of the programme. Keep today easy.",
                    style = bodyFont(12.5f),
                    color = colors.textSecondary,
                )
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                "Open recovery",
                style = bodyFont(13f, FontWeight.SemiBold),
                color = colors.accentInk,
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(14.dp))
                    .background(colors.accent)
                    .formaClickable(onClick = onOpenRecovery)
                    .padding(vertical = 13.dp),
                textAlign = TextAlign.Center,
            )
            state.nextDay?.let { next ->
                Text(
                    "Next: ${next.title}",
                    style = bodyFont(13f, FontWeight.Medium),
                    color = colors.text,
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(14.dp))
                        .background(colors.surfaceRaised)
                        .formaClickable(onClick = onOpenWorkouts)
                        .padding(vertical = 13.dp),
                    textAlign = TextAlign.Center,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun TodayStat(value: String, label: String) {
    val colors = FormaTheme.colors
    Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.Bottom) {
        Text(value, style = displayFont(17f, FontWeight.SemiBold), color = colors.text)
        Text(label, style = bodyFont(11f), color = colors.textTertiary)
    }
}

// MARK: - Recent Reports

private fun weekdayShort(date: LocalDate): String =
    date.dayOfWeek.getDisplayName(TextStyle.SHORT, Locale.getDefault())

private fun reportDetailFor(day: TrainingStats.DayCount, sessions: List<WorkoutSession>): String {
    val daySessions = TrainingStats.sessionsOnDay(sessions, day.start)
    val base = "${weekdayShort(day.start)}, ${Formatters.shortDate(day.start)}"
    if (daySessions.isEmpty()) return "$base · No session"
    val minutes = daySessions.sumOf { it.durationSeconds } / 60
    val count = daySessions.size
    return "$base · $count session${if (count == 1) "" else "s"} · $minutes min"
}

@Composable
private fun RecentReportsCard(
    hasHistory: Boolean,
    reportCount: Int,
    reportMinutes: Int,
    reportSets: Int,
    days: List<TrainingStats.DayCount>,
    selected: TrainingStats.DayCount?,
    reportDetail: String,
    reduceMotion: Boolean,
    onSelectDay: (LocalDate) -> Unit,
    onOpenProgress: () -> Unit,
) {
    val colors = FormaTheme.colors
    Column(
        Modifier.homeCard(),
        verticalArrangement = Arrangement.spacedBy(HomeDesign.cardSpacing),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                "Recent Reports",
                style = displayFont(HomeDesign.cardTitle, FontWeight.SemiBold),
                color = colors.text,
                modifier = Modifier.weight(1f),
            )
            Row(
                modifier = Modifier
                    .clip(CircleShape)
                    .formaClickable(onClick = onOpenProgress)
                    .padding(start = 8.dp, top = 4.dp, bottom = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                Text("See all", style = bodyFont(HomeDesign.cardDetail, FontWeight.Medium), color = colors.accentText)
                FormaIcon("chevron.right", size = 10.dp, tint = colors.accentText)
            }
        }
        if (!hasHistory) {
            ReportsEmptyState()
        } else {
            Row(Modifier.fillMaxWidth()) {
                ReportStat("$reportCount", "Sessions", Modifier.weight(1f))
                ReportStat("$reportMinutes", "Minutes", Modifier.weight(1f))
                ReportStat("$reportSets", "Sets", Modifier.weight(1f))
            }
            WeeklyReportChart(
                days = days,
                selected = selected,
                reduceMotion = reduceMotion,
                onSelectDay = onSelectDay,
            )
            if (selected != null) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Box(Modifier.size(6.dp).clip(CircleShape).background(colors.accent))
                    Text(
                        reportDetail,
                        style = bodyFont(HomeDesign.chartDetail, FontWeight.Medium),
                        color = colors.textSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

@Composable
private fun ReportStat(value: String, label: String, modifier: Modifier = Modifier) {
    val colors = FormaTheme.colors
    Column(modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(
            value,
            style = displayFont(HomeDesign.reportValue, FontWeight.Bold),
            color = colors.text,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            label.uppercase(),
            style = bodyFont(9.5f, FontWeight.SemiBold).copy(letterSpacing = 0.8.sp),
            color = colors.textTertiary,
        )
    }
}

@Composable
private fun ReportsEmptyState() {
    val colors = FormaTheme.colors
    Column(
        Modifier.fillMaxWidth().padding(vertical = 18.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Box(
            Modifier.size(52.dp).clip(CircleShape).background(colors.accentSoft),
            contentAlignment = Alignment.Center,
        ) {
            FormaIcon("chart.bar", size = 20.dp, tint = colors.accentText)
        }
        Text("No reports yet", style = displayFont(17f, FontWeight.SemiBold), color = colors.text)
        Text(
            "Finish a session and your weekly activity will appear here.",
            style = bodyFont(HomeDesign.body),
            color = colors.textSecondary,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun WeeklyReportChart(
    days: List<TrainingStats.DayCount>,
    selected: TrainingStats.DayCount?,
    reduceMotion: Boolean,
    onSelectDay: (LocalDate) -> Unit,
) {
    val colors = FormaTheme.colors
    val haptics = LocalHapticFeedback.current
    val maxValue = maxOf(1, days.maxOfOrNull { it.value } ?: 0)
    var shown by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { shown = true }
    Row(
        Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(HomeDesign.chartColumnSpacing),
        verticalAlignment = Alignment.Bottom,
    ) {
        days.forEachIndexed { index, day ->
            val active = selected?.start == day.start
            val target = if (shown || reduceMotion) day.value.toFloat() / maxValue.toFloat() else 0f
            val fraction by animateFloatAsState(
                targetValue = target,
                animationSpec = if (reduceMotion) snap() else tween(
                    durationMillis = HomeDesign.chartDurationMs,
                    delayMillis = index * HomeDesign.chartStaggerMs,
                    easing = HomeEasing.chart,
                ),
                label = "reportBar",
            )
            val shape = RoundedCornerShape(HomeDesign.chartColumnRadius)
            Column(
                Modifier
                    .weight(1f)
                    .clip(shape)
                    .background(if (active) colors.accentSoft else Color.Transparent)
                    .then(if (active) Modifier.border(1.dp, colors.accentBorder, shape) else Modifier)
                    .formaClickable {
                        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                        onSelectDay(day.start)
                    }
                    .padding(vertical = HomeDesign.chartColumnPadding),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(HomeDesign.chartLabelGap),
            ) {
                Box(
                    Modifier
                        .width(HomeDesign.chartBarMaxWidth)
                        .height(HomeDesign.chartHeight),
                    contentAlignment = Alignment.BottomCenter,
                ) {
                    Box(
                        Modifier
                            .fillMaxSize()
                            .clip(RoundedCornerShape(HomeDesign.chartBarRadius))
                            .background(colors.surfaceRaised.copy(alpha = 0.85f)),
                    )
                    if (day.value > 0) {
                        Box(
                            Modifier
                                .fillMaxWidth()
                                .height(HomeDesign.chartHeight * fraction)
                                .clip(RoundedCornerShape(HomeDesign.chartBarRadius))
                                .background(if (active) colors.accent else colors.accentText.copy(alpha = 0.55f)),
                        )
                    }
                }
                Text(
                    weekdayShort(day.start).uppercase(),
                    style = bodyFont(
                        HomeDesign.chartDayLabel,
                        if (active) FontWeight.SemiBold else FontWeight.Medium,
                    ),
                    color = if (active) colors.accentText else colors.textTertiary,
                    maxLines = 1,
                    overflow = TextOverflow.Clip,
                )
            }
        }
    }
}

// MARK: - Daily Activity

@Composable
private fun DailyActivitySection(
    weekCount: Int,
    weekMinutes: Int,
    weekSets: Int,
    streak: Int,
    onOpenProgress: () -> Unit,
) {
    val colors = FormaTheme.colors
    Column(verticalArrangement = Arrangement.spacedBy(HomeDesign.cardSpacing)) {
        Row(verticalAlignment = Alignment.Bottom) {
            Text("Daily Activity", style = displayFont(HomeDesign.sectionTitle, FontWeight.SemiBold), color = colors.text)
            Spacer(Modifier.weight(1f))
            Text("This week", style = bodyFont(HomeDesign.caption, FontWeight.Medium), color = colors.textSecondary)
        }
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(HomeDesign.cardSpacing),
        ) {
            MetricCard(
                title = "Workouts",
                value = "$weekCount",
                detail = "this week",
                icon = "figure.run",
                modifier = Modifier.weight(1f),
                onClick = onOpenProgress,
            )
            MetricCard(
                title = "Time trained",
                value = "$weekMinutes",
                detail = "minutes this week",
                icon = "clock",
                modifier = Modifier.weight(1f),
                onClick = onOpenProgress,
            )
        }
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(HomeDesign.cardSpacing),
        ) {
            MetricCard(
                title = "Sets completed",
                value = "$weekSets",
                detail = "sets this week",
                icon = "list.number",
                modifier = Modifier.weight(1f),
                onClick = onOpenProgress,
            )
            MetricCard(
                title = "Consistency",
                value = "$streak",
                detail = "day streak",
                icon = "flame",
                modifier = Modifier.weight(1f),
                onClick = onOpenProgress,
            )
        }
    }
}

@Composable
private fun MetricCard(
    title: String,
    value: String,
    detail: String,
    icon: String,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val colors = FormaTheme.colors
    val shape = RoundedCornerShape(HomeDesign.metricRadius)
    Column(
        modifier
            .heightIn(min = HomeDesign.metricMinHeight)
            .shadow(elevation = 3.dp, shape = shape, clip = false)
            .clip(shape)
            .background(colors.surface)
            .border(1.dp, colors.border, shape)
            .formaClickable(onClick = onClick)
            .padding(HomeDesign.metricPadding),
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Box(
                Modifier
                    .size(HomeDesign.metricBadgeSize)
                    .clip(RoundedCornerShape(HomeDesign.metricBadgeRadius))
                    .background(colors.accentSoft),
                contentAlignment = Alignment.Center,
            ) {
                FormaIcon(icon, size = HomeDesign.metricIconSize, tint = colors.accentText)
            }
            Spacer(Modifier.weight(1f))
            FormaIcon("chevron.right", size = HomeDesign.chevronSize, tint = colors.textTertiary)
        }
        Spacer(Modifier.height(10.dp))
        Text(
            value,
            style = displayFont(HomeDesign.metricValue, FontWeight.Bold),
            color = colors.text,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Spacer(Modifier.height(4.dp))
        Text(title, style = bodyFont(HomeDesign.metricTitle, FontWeight.SemiBold), color = colors.text, maxLines = 1)
        Spacer(Modifier.height(1.dp))
        Text(detail, style = bodyFont(HomeDesign.metricDetail), color = colors.textTertiary, maxLines = 1)
    }
}

// MARK: - Recent sessions

@Composable
private fun RecentSessionsSection(
    sessions: List<WorkoutSession>,
    onOpenProgress: () -> Unit,
    onOpenSession: (String) -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(HomeDesign.cardSpacing)) {
        SectionHeader(title = "Recent sessions", actionLabel = "See all", onAction = onOpenProgress)
        if (sessions.isEmpty()) {
            FormaEmptyState(
                icon = "calendar.badge.clock",
                title = "No sessions yet",
                message = "Finish your first workout and it will appear here with the sets you actually logged.",
            )
        } else {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                sessions.take(3).forEach { session ->
                    SessionRow(session.title, TrainingStats.sessionSubtitle(session)) {
                        onOpenSession(session.id)
                    }
                }
            }
        }
    }
}

@Composable
fun SessionRow(title: String, subtitle: String, onClick: () -> Unit) {
    val colors = FormaTheme.colors
    Row(
        Modifier
            .fillMaxWidth()
            .shadow(elevation = 2.dp, shape = RoundedCornerShape(14.dp))
            .clip(RoundedCornerShape(14.dp))
            .background(colors.surface)
            .formaClickable(onClick = onClick)
            .padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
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

// MARK: - Shortcuts

@Composable
private fun QuickActionsSection(onOpenLibrary: () -> Unit, onOpenRecovery: () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(HomeDesign.cardSpacing)) {
        SectionHeader(title = "Shortcuts")
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(HomeDesign.cardSpacing),
        ) {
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
    val shape = RoundedCornerShape(20.dp)
    Column(
        modifier
            .shadow(elevation = 2.dp, shape = shape, clip = false)
            .clip(shape)
            .background(colors.surface)
            .border(1.dp, colors.border, shape)
            .formaClickable(onClick = onClick)
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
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

// MARK: - Shared Home surface + entrance motion

@Composable
private fun Modifier.homeCard(
    accent: Boolean = false,
    radius: Dp = HomeDesign.cardRadius,
    padding: Dp = HomeDesign.cardPadding,
): Modifier {
    val colors = FormaTheme.colors
    val shape = RoundedCornerShape(radius)
    return this
        .fillMaxWidth()
        .shadow(elevation = if (accent) 8.dp else 3.dp, shape = shape, clip = false)
        .clip(shape)
        .background(colors.surface)
        .then(if (accent) Modifier.background(colors.accentSoft) else Modifier)
        .border(1.dp, if (accent) colors.accentBorder else colors.border, shape)
        .padding(padding)
}

@Composable
private fun Modifier.homeEntrance(index: Int, entered: Boolean, reduceMotion: Boolean): Modifier {
    val active = entered || reduceMotion
    val delay = if (reduceMotion) 0 else index * HomeDesign.entranceStaggerMs
    val alpha by animateFloatAsState(
        targetValue = if (active) 1f else 0f,
        animationSpec = if (reduceMotion) snap() else tween(
            durationMillis = HomeDesign.entranceDurationMs,
            delayMillis = delay,
            easing = HomeEasing.entrance,
        ),
        label = "entranceAlpha",
    )
    val offset by androidx.compose.animation.core.animateDpAsState(
        targetValue = if (active) 0.dp else HomeDesign.entranceOffset,
        animationSpec = if (reduceMotion) snap() else tween(
            durationMillis = HomeDesign.entranceDurationMs,
            delayMillis = delay,
            easing = HomeEasing.entrance,
        ),
        label = "entranceOffset",
    )
    return this.graphicsLayer {
        this.alpha = alpha
        translationY = offset.toPx()
    }
}

@Composable
private fun Entrance(
    index: Int,
    entered: Boolean,
    reduceMotion: Boolean,
    content: @Composable () -> Unit,
) {
    Box(Modifier.fillMaxWidth().homeEntrance(index = index, entered = entered, reduceMotion = reduceMotion)) {
        content()
    }
}
