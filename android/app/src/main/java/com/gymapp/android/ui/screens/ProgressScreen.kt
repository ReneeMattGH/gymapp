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
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.gymapp.android.core.FormaDate
import com.gymapp.android.core.Formatters
import com.gymapp.android.domain.CompletedSet
import com.gymapp.android.domain.ExerciseCatalog
import com.gymapp.android.domain.ProgressRecord
import com.gymapp.android.domain.TrainingStats
import com.gymapp.android.domain.UnitSystem
import com.gymapp.android.domain.WorkoutSession
import com.gymapp.android.store.FormaUiState
import com.gymapp.android.store.FormaViewModel
import com.gymapp.android.ui.components.BarItem
import com.gymapp.android.ui.components.BarRow
import com.gymapp.android.ui.components.CardStyle
import com.gymapp.android.ui.components.ChartEmpty
import com.gymapp.android.ui.components.ChartHeader
import com.gymapp.android.ui.components.DashboardCard
import com.gymapp.android.ui.components.DashboardSpec
import com.gymapp.android.ui.components.DateStrip
import com.gymapp.android.ui.components.ErrorBanner
import com.gymapp.android.ui.components.FormaCard
import com.gymapp.android.ui.components.FormaDivider
import com.gymapp.android.ui.components.FormaEmptyState
import com.gymapp.android.ui.components.FormaIcon
import com.gymapp.android.ui.components.FormaTextEditor
import com.gymapp.android.ui.components.FormaTextField
import com.gymapp.android.ui.components.GroupCard
import com.gymapp.android.ui.components.IconBadge
import com.gymapp.android.ui.components.KeyValueRow
import com.gymapp.android.ui.components.MetricCard
import com.gymapp.android.ui.components.MetricTabs
import com.gymapp.android.ui.components.NoticeBanner
import com.gymapp.android.ui.components.Overline
import com.gymapp.android.ui.components.PageHeading
import com.gymapp.android.ui.components.PrimaryButton
import com.gymapp.android.ui.components.RoundedBars
import com.gymapp.android.ui.components.SectionHeader
import com.gymapp.android.ui.components.SegmentedControl
import com.gymapp.android.ui.components.SheetHeading
import com.gymapp.android.ui.components.StatTile
import com.gymapp.android.ui.components.SubScreenHeader
import com.gymapp.android.ui.components.TrendLine
import com.gymapp.android.ui.components.cardEntrance
import com.gymapp.android.ui.components.formaClickable
import com.gymapp.android.ui.components.tabBarClearance
import com.gymapp.android.ui.theme.FormaTheme
import com.gymapp.android.ui.theme.Radius
import com.gymapp.android.ui.theme.Spacing
import com.gymapp.android.ui.theme.bodyFont
import com.gymapp.android.ui.theme.displayFont
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.abs

private enum class RangeOption(val label: String) {
    WEEK("1W"),
    MONTH("1M"),
    THREE_MONTHS("3M"),
    YEAR("1Y");

    val title: String
        get() = when (this) {
            WEEK -> "Sessions per day"
            MONTH, THREE_MONTHS -> "Sessions per week"
            YEAR -> "Sessions per month"
        }

    val subtitle: String
        get() = when (this) {
            WEEK -> "Seven days"
            MONTH -> "Four weeks"
            THREE_MONTHS -> "Thirteen weeks"
            YEAR -> "Twelve months"
        }

    val days: Int
        get() = when (this) {
            WEEK -> 7
            MONTH -> 28
            THREE_MONTHS -> 91
            YEAR -> 365
        }
}

private data class ChartBucket(val label: String, val value: Int)

private enum class DayMetric(val label: String, val icon: String) {
    TIME("Time", "timer"),
    SETS("Sets", "square.stack.3d.up"),
    VOLUME("Volume", "scalemass");

    fun value(day: TrainingStats.DayActivity): Double = when (this) {
        TIME -> day.seconds.toDouble()
        SETS -> day.sets.toDouble()
        VOLUME -> day.volumeKg
    }

    fun parts(value: Double, units: UnitSystem): Pair<String, String> = when (this) {
        TIME -> Formatters.durationParts(value.toInt())
        SETS -> "${value.toInt()}" to if (value.toInt() == 1) "set" else "sets"
        VOLUME -> Formatters.volumeParts(value, units)
    }
}

private enum class TrendMetric(val label: String, val title: String) {
    VOLUME("Volume", "Training volume"),
    REPS("Reps", "Reps per session"),
    TIME("Time", "Session length");

    fun value(session: WorkoutSession): Double = when (this) {
        VOLUME -> TrainingStats.sessionVolume(session)
        REPS -> TrainingStats.sessionReps(session).toDouble()
        TIME -> session.durationSeconds.toDouble()
    }

    fun parts(value: Double, units: UnitSystem): Pair<String, String> = when (this) {
        VOLUME -> Formatters.volumeParts(value, units)
        REPS -> "${Math.round(value)}" to "reps"
        TIME -> Formatters.durationParts(value.toInt())
    }
}

private const val HISTORY_PREVIEW = 5

@Composable
fun ProgressScreen(
    model: FormaViewModel,
    state: FormaUiState,
    onOpenSession: (String) -> Unit,
) {
    val colors = FormaTheme.colors
    val today = LocalDate.now()
    var date by rememberSaveable(today) { mutableStateOf(today) }
    var range by rememberSaveable { mutableStateOf(RangeOption.MONTH) }
    var dayMetric by rememberSaveable { mutableStateOf(DayMetric.TIME) }
    var showCheckIn by remember { mutableStateOf(false) }
    var showAllHistory by rememberSaveable { mutableStateOf(false) }

    val trained = remember(state.sessions) { TrainingStats.activeDayKeys(state.sessions) }
    val days = remember(trained, today) {
        // Reaches back to the first session, at least four weeks and at most a year.
        val first = maxOf(minOf(trained.minOrNull() ?: today, today.minusDays(27)), today.minusDays(364))
        generateSequence(first) { it.plusDays(1) }.takeWhile { !it.isAfter(today) }.toList()
    }
    val week = remember(state.sessions, date) { TrainingStats.weekActivity(state.sessions, date) }
    val day = week.first { it.date == date }
    val weekTotal = TrainingStats.total(week)
    val weekWord = if (week.any { it.date == today }) "this week" else "that week"
    val until = FormaDate.epoch(date.plusDays(1))
    val since = FormaDate.epoch(date.minusDays(range.days - 1L))
    val sessionPoints = remember(state.sessions, since, until) {
        state.completedSessions.filter { it.startedAt in since until until }.sortedBy { it.startedAt }.takeLast(40)
    }

    Column(
        Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .verticalScroll(rememberScrollState())
            .padding(top = Spacing.md, bottom = tabBarClearance()),
        verticalArrangement = Arrangement.spacedBy(Spacing.xl),
    ) {
        Row(Modifier.padding(horizontal = Spacing.xl).height(44.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                "Progress",
                style = displayFont(30f, FontWeight.Bold),
                color = colors.text,
                modifier = Modifier.weight(1f).semantics { heading() },
            )
            if (date != today) {
                Text(
                    "Today",
                    style = bodyFont(13f, FontWeight.SemiBold),
                    color = colors.accentText,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(colors.accentSoft)
                        .formaClickable { date = today }
                        .padding(horizontal = 14.dp, vertical = 9.dp),
                )
            } else {
                Text(
                    date.format(DateTimeFormatter.ofPattern("MMMM yyyy", Locale.getDefault())),
                    style = bodyFont(13f, FontWeight.Medium),
                    color = colors.textSecondary,
                )
            }
        }

        DateStrip(days = days, selected = date, trained = trained, onSelect = { date = it })

        Column(Modifier.padding(horizontal = Spacing.xl), verticalArrangement = Arrangement.spacedBy(DashboardSpec.section)) {
            Column(verticalArrangement = Arrangement.spacedBy(DashboardSpec.gap)) {
                Text(
                    if (date == today) "Today" else Formatters.longDate(date),
                    style = displayFont(18f, FontWeight.SemiBold),
                    color = colors.text,
                )
                Row(Modifier.cardEntrance(0), horizontalArrangement = Arrangement.spacedBy(DashboardSpec.gap)) {
                    val time = Formatters.durationParts(day.seconds)
                    MetricCard(
                        "Duration", "timer", time.first, time.second,
                        "${Formatters.joined(Formatters.durationParts(weekTotal.seconds))} $weekWord", Modifier.weight(1f),
                    )
                    val volume = Formatters.volumeParts(day.volumeKg, state.units)
                    MetricCard(
                        "Volume", "scalemass", volume.first, volume.second,
                        "${Formatters.joined(Formatters.volumeParts(weekTotal.volumeKg, state.units))} $weekWord", Modifier.weight(1f),
                    )
                }
                Box(Modifier.cardEntrance(1)) {
                    WeekCard(
                        week = week,
                        total = weekTotal,
                        selected = date,
                        today = today,
                        metric = dayMetric,
                        units = state.units,
                        hasHistory = trained.isNotEmpty(),
                        onMetric = { dayMetric = it },
                        onSelect = { date = it },
                    )
                }
                TrainingStats.sessionsOnDay(state.sessions, date).forEach { session ->
                    SessionRow(session.title, TrainingStats.sessionSubtitle(session)) { onOpenSession(session.id) }
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(DashboardSpec.gap)) {
                Text(
                    if (date == today) "Trends" else "Trends to ${Formatters.shortDate(date)}",
                    style = displayFont(18f, FontWeight.SemiBold),
                    color = colors.text,
                )
                SegmentedControl(
                    options = RangeOption.entries.map { it.label },
                    selectedIndex = range.ordinal,
                    onSelect = { range = RangeOption.entries[it] },
                )
                TrendCard(sessions = sessionPoints, units = state.units, subtitle = range.subtitle)
                // One week is already the chart above.
                if (range != RangeOption.WEEK) SessionsCard(state = state, range = range, reference = date)
                MuscleBalance(state = state, since = since, until = until, subtitle = range.subtitle)
            }

            PersonalRecords(state = state)

            AllTime(state = state)

            CheckIns(state = state, onLog = { showCheckIn = true })

            Column(verticalArrangement = Arrangement.spacedBy(Spacing.md)) {
                val extra = state.completedSessions.size > HISTORY_PREVIEW
                SectionHeader(
                    title = "Session history",
                    actionLabel = if (extra) (if (showAllHistory) "Show less" else "Show all") else null,
                    onAction = { showAllHistory = !showAllHistory },
                )
                if (state.completedSessions.isEmpty()) {
                    DashboardCard { ChartEmpty("Completed workouts appear here with the sets you recorded.") }
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(Spacing.sm)) {
                        val shown = if (showAllHistory) state.completedSessions else state.completedSessions.take(HISTORY_PREVIEW)
                        shown.forEach { session ->
                            HistoryRow(session = session, onClick = { onOpenSession(session.id) })
                        }
                    }
                }
            }
        }
    }

    if (showCheckIn) {
        CheckInSheet(
            state = state,
            onSave = { kg, notes, done ->
                model.addCheckIn(kg, notes) { error ->
                    if (error == null) showCheckIn = false
                    done(error)
                }
            },
            onDismiss = { showCheckIn = false },
        )
    }
}

/** The week around the selected date. Picking a bar moves the date. */
@Composable
private fun WeekCard(
    week: List<TrainingStats.DayActivity>,
    total: TrainingStats.DayActivity,
    selected: LocalDate,
    today: LocalDate,
    metric: DayMetric,
    units: UnitSystem,
    hasHistory: Boolean,
    onMetric: (DayMetric) -> Unit,
    onSelect: (LocalDate) -> Unit,
) {
    val index = week.indexOfFirst { it.date == selected }
    val parts = metric.parts(metric.value(week[index]), units)
    DashboardCard {
        ChartHeader(
            icon = "chart.bar",
            title = "Activity",
            value = parts.first,
            unit = parts.second,
            caption = "${Formatters.shortDate(week.first().date)} – ${Formatters.shortDate(week.last().date)}",
        )
        if (!hasHistory) {
            ChartEmpty("Finish a workout to start this chart.")
        } else {
            Spacer(Modifier.height(Spacing.lg))
            RoundedBars(
                items = weekBars(week, today) { metric.value(it) },
                selectedIndex = index,
                onSelect = { onSelect(week[it].date) },
            )
            Spacer(Modifier.height(Spacing.lg))
            MetricTabs(
                items = DayMetric.entries.map { it.label to Formatters.joined(it.parts(it.value(total), units)) },
                selectedIndex = metric.ordinal,
                onSelect = { onMetric(DayMetric.entries[it]) },
            )
        }
    }
}

@Composable
private fun TrendCard(sessions: List<WorkoutSession>, units: UnitSystem, subtitle: String) {
    val weighted = sessions.any { TrainingStats.sessionVolume(it) > 0 }
    var picked by rememberSaveable { mutableStateOf<TrendMetric?>(null) }
    // Bodyweight-only training has no volume, so lead with reps there.
    val metric = picked ?: if (weighted || sessions.isEmpty()) TrendMetric.VOLUME else TrendMetric.REPS
    val values = remember(sessions, metric) { sessions.map(metric::value) }
    var index by remember(values) { mutableStateOf(values.lastIndex) }
    val empty = values.isEmpty() || (metric == TrendMetric.VOLUME && !weighted)
    val parts = metric.parts(values.getOrElse(index) { 0.0 }, units)
    DashboardCard {
        ChartHeader(
            icon = "chart.line.uptrend.xyaxis",
            title = metric.title,
            value = if (empty) "–" else parts.first,
            unit = if (empty) "" else parts.second,
            caption = if (empty) subtitle else Formatters.shortDate(FormaDate.date(sessions[index].startedAt)),
        )
        if (values.isEmpty()) {
            ChartEmpty("No sessions in this period.")
        } else {
            if (empty) {
                ChartEmpty("Log a weight with your sets to see volume here.")
            } else {
                Spacer(Modifier.height(Spacing.md))
                TrendLine(
                    values = values,
                    selectedIndex = index,
                    description = "${metric.title}, ${values.size} sessions, latest ${Formatters.joined(metric.parts(values.last(), units))}",
                    onSelect = { index = it },
                )
                if (values.size > 1) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        listOf(sessions.first(), sessions.last()).forEach {
                            Text(
                                Formatters.shortDate(FormaDate.date(it.startedAt)),
                                style = bodyFont(11f, FontWeight.Medium),
                                color = FormaTheme.colors.textSecondary,
                            )
                        }
                    }
                }
                Spacer(Modifier.height(Spacing.lg))
            }
            MetricTabs(
                items = TrendMetric.entries.map { option ->
                    "Avg ${option.label.lowercase()}" to if (option == TrendMetric.VOLUME && !weighted) "–"
                    else Formatters.joined(option.parts(sessions.map(option::value).average(), units))
                },
                selectedIndex = metric.ordinal,
                onSelect = { picked = TrendMetric.entries[it] },
            )
        }
    }
}

@Composable
private fun SessionsCard(state: FormaUiState, range: RangeOption, reference: LocalDate) {
    val buckets = remember(range, reference, state.sessions) {
        if (range == RangeOption.YEAR) {
            TrainingStats.lastMonthsCounts(state.sessions, 12, reference).map { ChartBucket(it.label, it.value) }
        } else {
            TrainingStats.lastWeeksCounts(state.sessions, if (range == RangeOption.MONTH) 4 else 13, reference)
                .map { ChartBucket(it.label, it.value) }
        }
    }
    var index by remember(buckets) { mutableStateOf(buckets.lastIndex) }
    val count = buckets[index].value
    val total = buckets.sumOf { it.value }
    DashboardCard {
        ChartHeader(
            icon = "calendar",
            title = range.title,
            value = "$count",
            unit = if (count == 1) "session" else "sessions",
            caption = if (range == RangeOption.YEAR) buckets[index].label else "Week of ${buckets[index].label}",
        )
        if (total == 0) {
            ChartEmpty("No sessions in this period.")
        } else {
            Spacer(Modifier.height(Spacing.lg))
            RoundedBars(
                items = buckets.map { BarItem(it.label, it.value.toDouble(), "${it.label}, ${it.value} sessions") },
                selectedIndex = index,
                onSelect = { index = it },
            )
        }
    }
}

@Composable
private fun AllTime(state: FormaUiState) {
    val sessions = state.completedSessions
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.md)) {
        SectionHeader(title = "All time")
        GroupCard {
            listOf(
                "Workouts" to "${sessions.size}",
                "Time trained" to Formatters.joined(Formatters.durationParts(sessions.sumOf { it.durationSeconds })),
                "Reps logged" to String.format(Locale.US, "%,d", sessions.sumOf { TrainingStats.sessionReps(it) }),
                "Current streak" to TrainingStats.currentStreak(state.sessions).let { "$it ${if (it == 1) "day" else "days"}" },
            ).forEachIndexed { index, (label, value) ->
                if (index > 0) FormaDivider()
                Box(Modifier.padding(vertical = 13.dp)) { KeyValueRow(label, value) }
            }
        }
    }
}

@Composable
private fun CheckIns(state: FormaUiState, onLog: () -> Unit) {
    val colors = FormaTheme.colors
    val weightRecords = state.progress.filter { it.bodyweightKg != null }.sortedBy { it.recordedAt }
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.md)) {
        SectionHeader(title = "Check-ins", actionLabel = "Log check-in", onAction = onLog)
        val latest = state.latestCheckIn
        if (latest == null) {
            DashboardCard { ChartEmpty("Log bodyweight and a short note whenever you want a reference point. This is optional.") }
            return@Column
        }
        DashboardCard {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(
                        latest.bodyweightKg?.let { Formatters.bodyWeight(it, state.units) } ?: "No weight logged",
                        style = displayFont(28f, FontWeight.Bold),
                        color = colors.text,
                    )
                    Text(
                        Formatters.longDate(FormaDate.date(latest.recordedAt)),
                        style = bodyFont(11.5f),
                        color = colors.textSecondary,
                    )
                }
                weightChange(weightRecords, state.units)?.let { change ->
                    Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(change, style = bodyFont(13f, FontWeight.SemiBold), color = colors.accentText)
                        Text("since first", style = bodyFont(11f), color = colors.textSecondary)
                    }
                }
            }
            latest.notes?.takeIf { it.isNotEmpty() }?.let { notes ->
                Text(notes, style = bodyFont(12.5f), color = colors.textSecondary, modifier = Modifier.padding(top = Spacing.sm))
            }
            if (weightRecords.size >= 2) {
                val recent = weightRecords.takeLast(12)
                var index by remember(recent) { mutableStateOf(recent.lastIndex) }
                Spacer(Modifier.height(Spacing.lg))
                TrendLine(
                    values = recent.map { it.bodyweightKg ?: 0.0 },
                    selectedIndex = index,
                    description = "Bodyweight, ${recent.size} check-ins",
                    includeZero = false,
                    onSelect = { index = it },
                )
                Text(
                    "${Formatters.shortDate(FormaDate.date(recent[index].recordedAt))}: ${Formatters.bodyWeight(recent[index].bodyweightKg, state.units)}",
                    style = bodyFont(12f, FontWeight.Medium),
                    color = colors.textSecondary,
                )
            }
        }
    }
}

@Composable
private fun MuscleBalance(state: FormaUiState, since: Long, until: Long, subtitle: String) {
    val rows = TrainingStats.muscleSets(state.sessions, state.exercises, since, until)
    ChartCard(
        title = "Muscle balance",
        subtitle = subtitle,
        empty = rows.isEmpty(),
        emptyMessage = "Log sets to see which muscles you train.",
    ) {
        val top = rows.maxOf { it.sets }
        rows.forEach { row ->
            BarRow(
                label = row.group.label,
                value = "${row.sets} ${if (row.sets == 1) "set" else "sets"}",
                fraction = row.sets.toFloat() / top,
            )
        }
    }
}

@Composable
private fun PersonalRecords(state: FormaUiState) {
    val colors = FormaTheme.colors
    val records = TrainingStats.personalRecords(state.sessions).take(5)
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.md)) {
        SectionHeader(title = "Personal records")
        if (records.isEmpty()) {
            DashboardCard { ChartEmpty("Log a weight with your sets and your heaviest lifts appear here.") }
        } else {
            GroupCard {
                records.forEachIndexed { index, record ->
                    Row(Modifier.padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(
                                state.exercises.firstOrNull { it.id == record.exerciseId }?.name
                                    ?: ExerciseCatalog.name(record.exerciseId),
                                style = bodyFont(14f, FontWeight.SemiBold),
                                color = colors.text,
                            )
                            Text(
                                Formatters.shortDate(FormaDate.date(record.achievedAt)),
                                style = bodyFont(11f),
                                color = colors.textTertiary,
                            )
                        }
                        Column(horizontalAlignment = Alignment.End) {
                            Text(
                                "${Formatters.weight(record.weightKg, state.units)} × ${record.reps}",
                                style = displayFont(17f, FontWeight.Bold),
                                color = colors.text,
                            )
                            val change = record.changeKg
                            if (change != null && abs(change) >= 0.1) {
                                Text(
                                    (if (change > 0) "+" else "−") + Formatters.weight(abs(change), state.units) + " last session",
                                    style = bodyFont(11f, FontWeight.Medium),
                                    color = if (change > 0) colors.accentText else colors.textSecondary,
                                )
                            }
                        }
                    }
                    if (index != records.lastIndex) FormaDivider()
                }
            }
        }
    }
}

private fun weightChange(records: List<ProgressRecord>, units: UnitSystem): String? {
    if (records.size < 2) return null
    val first = records.first().bodyweightKg ?: return null
    val latest = records.last().bodyweightKg ?: return null
    if (first <= 0) return null
    val delta = latest - first
    if (abs(delta) < 0.1) return "No change"
    val sign = if (delta > 0) "+" else "−"
    val magnitude = if (units == UnitSystem.KG) abs(delta) else abs(delta) * 2.2046226218
    val suffix = if (units == UnitSystem.KG) "kg" else "lb"
    return "$sign${String.format(Locale.US, "%.1f", magnitude)} $suffix"
}

@Composable
private fun ChartCard(
    title: String,
    subtitle: String,
    empty: Boolean,
    emptyMessage: String,
    content: @Composable () -> Unit,
) {
    val colors = FormaTheme.colors
    DashboardCard {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            IconBadge("figure.strengthtraining.traditional")
            Text(title, style = displayFont(16f, FontWeight.SemiBold), color = colors.text, modifier = Modifier.weight(1f))
            Text(subtitle, style = bodyFont(12.5f), color = colors.textSecondary)
        }
        if (empty) {
            ChartEmpty(emptyMessage)
        } else {
            Column(Modifier.padding(top = Spacing.lg), verticalArrangement = Arrangement.spacedBy(Spacing.md)) { content() }
        }
    }
}

@Composable
private fun HistoryRow(session: WorkoutSession, onClick: () -> Unit) {
    val colors = FormaTheme.colors
    val date = FormaDate.date(session.startedAt)
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Radius.md))
            .background(colors.surface)
            .border(1.dp, colors.border, RoundedCornerShape(Radius.md))
            .formaClickable(onClick = onClick)
            .padding(Spacing.md),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.md),
    ) {
        Column(
            Modifier
                .size(42.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(colors.surfaceRaised),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            Text("${date.dayOfMonth}", style = displayFont(17f, FontWeight.Bold), color = colors.text)
            Text(
                date.format(DateTimeFormatter.ofPattern("MMM", Locale.getDefault())).uppercase(),
                style = bodyFont(8.5f, FontWeight.SemiBold),
                color = colors.textTertiary,
            )
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(session.title, style = bodyFont(14f, FontWeight.SemiBold), color = colors.text)
            Text(TrainingStats.sessionSubtitle(session), style = bodyFont(10.5f), color = colors.textTertiary)
        }
        FormaIcon("chevron.right", size = 11.dp, tint = colors.textTertiary)
    }
}

// MARK: - Check-in

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun CheckInSheet(
    state: FormaUiState,
    onSave: (Double?, String, (String?) -> Unit) -> Unit,
    onDismiss: () -> Unit,
) {
    val colors = FormaTheme.colors
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    var weight by remember { mutableStateOf("") }
    var notes by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    var saving by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        if (weight.isEmpty()) {
            val latest = state.latestCheckIn?.bodyweightKg
            if (latest != null) {
                val value = if (state.units == UnitSystem.KG) latest else latest * 2.2046226218
                weight = String.format(Locale.US, "%.1f", value)
            }
        }
    }

    fun save() {
        error = null
        var kilograms: Double? = null
        val trimmed = weight.trim().replace(",", ".")
        if (trimmed.isNotEmpty()) {
            val entered = trimmed.toDoubleOrNull()
            if (entered == null || entered <= 20 || entered >= 400) {
                error = "Enter a bodyweight in ${state.units.abbreviation} or leave it blank."
                return
            }
            kilograms = if (state.units == UnitSystem.KG) entered else entered / 2.2046226218
        }
        saving = true
        onSave(kilograms, notes) { message ->
            saving = false
            error = message
        }
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = colors.background,
        dragHandle = null,
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = Spacing.xl)
                .padding(top = Spacing.xl, bottom = Spacing.lg),
            verticalArrangement = Arrangement.spacedBy(Spacing.lg),
        ) {
            SheetHeading(
                title = "Log check-in",
                subtitle = "Optional. Bodyweight is a reference point, not a score.",
                onClose = onDismiss,
            )
            error?.let { ErrorBanner(message = it) }
            FormaTextField(
                value = weight,
                onValueChange = { weight = it.filter { ch -> ch.isDigit() || ch == '.' || ch == ',' } },
                placeholder = "Optional",
                label = "Bodyweight (${state.units.abbreviation})",
                keyboardType = KeyboardType.Decimal,
                suffix = state.units.abbreviation,
            )
            FormaTextEditor(
                value = notes,
                onValueChange = { notes = it },
                label = "Notes (optional)",
                placeholder = "Energy, sleep, appetite, anything worth remembering",
            )
            NoticeBanner(
                message = "Elha does not give diet plans or weight-loss targets. If bodyweight is complicated for you, skip this and focus on how you feel and perform.",
                icon = "info.circle",
            )
            PrimaryButton(
                title = "Save check-in",
                icon = "checkmark",
                isLoading = saving,
                onClick = ::save,
            )
        }
    }
}

// MARK: - Session detail

@Composable
fun SessionDetailScreen(
    state: FormaUiState,
    sessionId: String,
    onBack: () -> Unit,
) {
    val colors = FormaTheme.colors
    val session = state.sessions.firstOrNull { it.id == sessionId }
    if (session == null) {
        Column(Modifier.fillMaxSize()) {
            SubScreenHeader(onBack = onBack)
            FormaEmptyState(
                icon = "list.bullet.clipboard",
                title = "Session not found",
                message = "This session is no longer stored on this device.",
            )
        }
        return
    }

    val order = mutableListOf<String>()
    val grouped = mutableMapOf<String, MutableList<CompletedSet>>()
    session.sets.forEach { set ->
        if (!grouped.containsKey(set.exerciseId)) order.add(set.exerciseId)
        grouped.getOrPut(set.exerciseId) { mutableListOf() }.add(set)
    }
    val totalVolume = session.sets
        .mapNotNull { set -> set.weightKg?.let { it * set.reps } }
        .takeIf { it.isNotEmpty() }
        ?.sum()

    Column(Modifier.fillMaxSize()) {
        SubScreenHeader(onBack = onBack)
        Column(
            Modifier
                .weight(1f)
                .navigationBarsPadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Spacing.xl)
                .padding(top = Spacing.sm, bottom = Spacing.xxxl),
            verticalArrangement = Arrangement.spacedBy(Spacing.xl),
        ) {
            PageHeading(
                eyebrow = Formatters.longDate(FormaDate.date(session.startedAt)),
                title = session.title,
                subtitle = endedLabel(session),
            )
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.sm)) {
                StatTile(
                    value = Formatters.minutesLabel(session.durationSeconds),
                    label = "Duration",
                    modifier = Modifier.weight(1f),
                )
                StatTile(
                    value = "${session.sets.size}",
                    label = "Sets",
                    modifier = Modifier.weight(1f),
                )
                StatTile(
                    value = "${TrainingStats.sessionReps(session)}",
                    label = "Reps",
                    modifier = Modifier.weight(1f),
                )
            }
            if (totalVolume != null) {
                FormaCard(style = CardStyle.RAISED) {
                    KeyValueRow(
                        label = "Logged volume",
                        value = Formatters.weight(totalVolume, state.units) + " total",
                        valueColor = colors.accentText,
                    )
                    Text(
                        "Only sets with a recorded weight are counted.",
                        style = bodyFont(10.5f),
                        color = colors.textTertiary,
                    )
                }
            }
            if (order.isEmpty()) {
                FormaEmptyState(
                    icon = "list.bullet.clipboard",
                    title = "No sets recorded",
                    message = "This session was saved without completed sets.",
                )
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(Spacing.md)) {
                    SectionHeader(title = "Exercises")
                    order.forEach { exerciseId ->
                        val sets = grouped[exerciseId].orEmpty().sortedBy { it.setNumber }
                        Column(
                            Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(Radius.md))
                                .background(colors.surface)
                                .border(1.dp, colors.border, RoundedCornerShape(Radius.md))
                                .padding(Spacing.md),
                            verticalArrangement = Arrangement.spacedBy(Spacing.sm),
                        ) {
                            Text(
                                exerciseName(exerciseId, state),
                                style = bodyFont(14f, FontWeight.SemiBold),
                                color = colors.text,
                            )
                            sets.forEach { set ->
                                Row(Modifier.fillMaxWidth().padding(vertical = 5.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Text(
                                        "Set ${set.setNumber}",
                                        style = bodyFont(12f),
                                        color = colors.textTertiary,
                                        modifier = Modifier.width(56.dp),
                                    )
                                    Text("${set.reps} reps", style = bodyFont(12f, FontWeight.Medium), color = colors.text)
                                    Spacer(Modifier.weight(1f))
                                    Text(
                                        set.weightKg?.let { Formatters.weight(it, state.units) } ?: "—",
                                        style = bodyFont(12f),
                                        color = if (set.weightKg != null) colors.textSecondary else colors.textTertiary,
                                    )
                                }
                            }
                        }
                    }
                }
            }
            session.notes?.takeIf { it.isNotEmpty() }?.let { notes ->
                FormaCard {
                    Overline(text = "Notes")
                    Text(notes, style = bodyFont(13f), color = colors.textSecondary)
                }
            }
        }
    }
}

private fun endedLabel(session: WorkoutSession): String {
    val start = Formatters.time(session.startedAt)
    val ended = session.endedAt ?: return start
    return "$start – ${Formatters.time(ended)}"
}

private fun exerciseName(id: String, state: FormaUiState): String =
    state.exercises.firstOrNull { it.id == id }?.name ?: com.gymapp.android.domain.ExerciseCatalog.name(id)
