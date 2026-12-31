package com.gymapp.android.ui.components

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.Text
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.gymapp.android.ui.theme.FormaTheme
import com.gymapp.android.ui.theme.Spacing
import com.gymapp.android.ui.theme.bodyFont
import com.gymapp.android.ui.theme.displayFont
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.roundToInt

/** Shared measurements. `DashboardSpec` in `Dashboard.swift` holds the same values. */
object DashboardSpec {
    val cardRadius = 26.dp
    val metricRadius = 22.dp
    val cardPadding = 18.dp
    val gap = 12.dp
    val section = 26.dp
    val badge = 34.dp
    val goalBar = 12.dp
    val chartHeight = 136.dp
    val barWidth = 28.dp
    val dateWidth = 50.dp
    val dateHeight = 74.dp
    val trendHeight = 132.dp
    val tabBarHeight = 68.dp
    const val FAST = 220
    const val CHART = 450
    const val GOAL = 700
}

/** Bottom space a tab screen needs so its last card clears the floating navigation. */
@Composable
fun tabBarClearance(extra: Dp = Spacing.xxl): Dp =
    DashboardSpec.tabBarHeight + Spacing.lg + extra +
        WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()

/** Short fade and rise, played once. Follows the system animator scale. */
@Composable
fun Modifier.cardEntrance(index: Int): Modifier {
    var played by rememberSaveable { mutableStateOf(false) }
    val progress = remember { Animatable(if (played) 1f else 0f) }
    LaunchedEffect(Unit) {
        if (!played) {
            played = true
            progress.animateTo(1f, tween(320, delayMillis = index * 45, easing = FastOutSlowInEasing))
        }
    }
    return graphicsLayer {
        alpha = progress.value
        translationY = (1f - progress.value) * 10.dp.toPx()
    }
}

/** One-line text gets smaller on narrow phones instead of being cut off. */
internal fun shrink(size: Float): TextAutoSize =
    TextAutoSize.StepBased(minFontSize = (size * 0.7f).sp, maxFontSize = size.sp, stepSize = 0.5.sp)

@Composable
fun DashboardCard(
    modifier: Modifier = Modifier,
    highlighted: Boolean = false,
    radius: Dp = DashboardSpec.cardRadius,
    padding: Dp = DashboardSpec.cardPadding,
    onClick: (() -> Unit)? = null,
    content: @Composable () -> Unit,
) {
    val colors = FormaTheme.colors
    val shape = RoundedCornerShape(radius)
    Column(
        modifier
            .fillMaxWidth()
            .then(if (onClick != null) Modifier.formaClickable(onClick = onClick) else Modifier)
            .clip(shape)
            .background(colors.surface)
            .then(if (highlighted) Modifier.background(colors.accentSoft) else Modifier)
            .border(1.dp, if (highlighted) colors.accentBorder else colors.border, shape)
            .padding(padding),
    ) { content() }
}

@Composable
fun IconBadge(icon: String, filled: Boolean = false, size: Dp = DashboardSpec.badge) {
    val colors = FormaTheme.colors
    Box(
        Modifier.size(size).clip(CircleShape).background(if (filled) colors.accent else colors.accentSoft),
        contentAlignment = Alignment.Center,
    ) {
        FormaIcon(icon, size = size * 0.5f, tint = if (filled) colors.accentInk else colors.accentText)
    }
}

// MARK: - Goal

@Composable
fun GoalCard(
    title: String,
    detail: String,
    done: Int,
    target: Int,
    streak: Int,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val colors = FormaTheme.colors
    val fraction = (done.toFloat() / target).coerceIn(0f, 1f)
    var goal by remember { mutableStateOf(0f) }
    LaunchedEffect(fraction) { goal = fraction }
    val shown by animateFloatAsState(goal, tween(DashboardSpec.GOAL, easing = FastOutSlowInEasing), label = "goal")
    DashboardCard(modifier, highlighted = true, onClick = onClick) {
        Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(Spacing.lg)) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.md), verticalAlignment = Alignment.CenterVertically) {
                IconBadge("target", filled = true, size = 42.dp)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(title, style = displayFont(17f, FontWeight.SemiBold), color = colors.text)
                    Text(detail, style = bodyFont(12.5f), color = colors.textSecondary)
                }
                Text(
                    "${(fraction * 100).roundToInt()}%",
                    style = displayFont(30f, FontWeight.Bold),
                    color = colors.accentText,
                )
            }
            Box(Modifier.fillMaxWidth().height(DashboardSpec.goalBar).clip(CircleShape).background(colors.surfaceRaised)) {
                Box(Modifier.fillMaxWidth(shown).fillMaxHeight().clip(CircleShape).background(colors.accentText))
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    "$done of $target workouts",
                    style = bodyFont(12.5f, FontWeight.SemiBold),
                    color = colors.text,
                    modifier = Modifier.weight(1f),
                )
                FormaIcon("flame", size = 14.dp, tint = if (streak > 0) colors.accentText else colors.textTertiary)
                Spacer(Modifier.width(5.dp))
                Text("$streak day streak", style = bodyFont(12.5f), color = colors.textSecondary)
            }
        }
    }
}

// MARK: - Metrics

@Composable
fun MetricCard(
    title: String,
    icon: String,
    value: String,
    unit: String,
    caption: String,
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
) {
    val colors = FormaTheme.colors
    DashboardCard(modifier, radius = DashboardSpec.metricRadius, padding = Spacing.lg, onClick = onClick) {
        Column(Modifier.semantics(mergeDescendants = true) {}) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    title,
                    style = bodyFont(13f, FontWeight.Medium),
                    color = colors.textSecondary,
                    maxLines = 1,
                    modifier = Modifier.weight(1f),
                )
                IconBadge(icon)
            }
            Spacer(Modifier.height(Spacing.lg))
            Row {
                Text(
                    value,
                    style = displayFont(if (value.length > 6) 23f else 28f, FontWeight.Bold, lineHeight = 33f),
                    color = colors.text,
                    maxLines = 1,
                    modifier = Modifier.alignByBaseline(),
                )
                if (unit.isNotEmpty()) {
                    Spacer(Modifier.width(4.dp))
                    Text(unit, style = bodyFont(13f, FontWeight.Medium), color = colors.textSecondary, modifier = Modifier.alignByBaseline())
                }
            }
            Text(caption, style = bodyFont(11.5f), color = colors.textSecondary, maxLines = 1, autoSize = shrink(11.5f))
        }
    }
}

/** Equal cells under a chart. The selected one decides what the chart shows. */
@Composable
fun MetricTabs(items: List<Pair<String, String>>, selectedIndex: Int, onSelect: (Int) -> Unit) {
    val colors = FormaTheme.colors
    val shape = RoundedCornerShape(16.dp)
    Row(Modifier.fillMaxWidth().selectableGroup(), horizontalArrangement = Arrangement.spacedBy(Spacing.sm)) {
        items.forEachIndexed { index, (label, value) ->
            val active = index == selectedIndex
            val fill by animateColorAsState(if (active) colors.accentSoft else colors.surfaceRaised, tween(DashboardSpec.FAST), label = "metricTab")
            Column(
                Modifier
                    .weight(1f)
                    .clip(shape)
                    .background(fill)
                    .border(1.dp, if (active) colors.accentBorder else colors.border, shape)
                    .selectable(
                        selected = active,
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                        role = Role.Tab,
                        onClick = { onSelect(index) },
                    )
                    .padding(horizontal = 10.dp, vertical = 10.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                Text(label, style = bodyFont(11f, FontWeight.Medium), color = colors.textSecondary, maxLines = 1, autoSize = shrink(11f))
                Text(
                    value,
                    style = displayFont(14f, FontWeight.SemiBold),
                    color = if (active) colors.accentText else colors.text,
                    maxLines = 1,
                    autoSize = shrink(14f),
                )
            }
        }
    }
}

// MARK: - Charts

data class BarItem(val label: String, val value: Double, val description: String, val enabled: Boolean = true)

/** Rounded bars on full-height tracks. The selected bar is the only one in full accent. */
@Composable
fun RoundedBars(items: List<BarItem>, selectedIndex: Int, onSelect: (Int) -> Unit) {
    val colors = FormaTheme.colors
    val top = items.maxOfOrNull { it.value }?.takeIf { it > 0 } ?: 1.0
    val step = ceil(items.size / 7.0).toInt().coerceAtLeast(1)
    Row(Modifier.fillMaxWidth().selectableGroup()) {
        items.forEachIndexed { index, item ->
            val active = index == selectedIndex
            var goal by remember { mutableStateOf(0f) }
            val fraction = (item.value / top).toFloat()
            LaunchedEffect(fraction) { goal = fraction }
            val height by animateFloatAsState(goal, tween(DashboardSpec.CHART, delayMillis = index * 20, easing = FastOutSlowInEasing), label = "bar")
            val fill by animateColorAsState(if (active) colors.accentText else colors.accentBorder, tween(DashboardSpec.FAST), label = "barFill")
            Column(
                Modifier
                    .weight(1f)
                    .selectable(
                        selected = active,
                        enabled = item.enabled,
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                        role = Role.Tab,
                        onClick = { onSelect(index) },
                    )
                    .semantics(mergeDescendants = true) { contentDescription = item.description },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(Spacing.sm),
            ) {
                Box(
                    Modifier
                        .padding(horizontal = 3.dp)
                        .widthIn(max = DashboardSpec.barWidth)
                        .fillMaxWidth()
                        .height(DashboardSpec.chartHeight)
                        .clip(CircleShape)
                        .background(colors.surfaceRaised),
                    contentAlignment = Alignment.BottomCenter,
                ) {
                    if (item.value > 0) {
                        Box(
                            Modifier
                                .fillMaxWidth()
                                .heightIn(min = DashboardSpec.barWidth)
                                .fillMaxHeight(height)
                                .clip(CircleShape)
                                .background(fill),
                        )
                    }
                }
                // Long ranges label every few bars, counted back from the newest.
                val labelled = (items.lastIndex - index) % step == 0
                Text(
                    if (labelled) item.label else "",
                    style = bodyFont(11f, if (active) FontWeight.SemiBold else FontWeight.Medium),
                    color = if (active) colors.accentText else if (item.enabled) colors.textSecondary else colors.textTertiary,
                    maxLines = 1,
                    softWrap = false,
                    overflow = TextOverflow.Visible,
                )
            }
        }
    }
}

/** Smooth line with a soft fill. Tapping picks the nearest point. */
@Composable
fun TrendLine(values: List<Double>, selectedIndex: Int, description: String, includeZero: Boolean = true, onSelect: (Int) -> Unit) {
    val colors = FormaTheme.colors
    val reveal = remember(values) { Animatable(0f) }
    LaunchedEffect(values) { reveal.animateTo(1f, tween(DashboardSpec.CHART + 150, easing = FastOutSlowInEasing)) }
    val top = values.maxOrNull() ?: 1.0
    val floor = if (includeZero) 0.0 else values.minOrNull() ?: 0.0
    val span = (top - floor).takeIf { it > 0 } ?: 1.0
    Canvas(
        Modifier
            .fillMaxWidth()
            .height(DashboardSpec.trendHeight)
            .semantics { contentDescription = description }
            .pointerInput(values) {
                detectTapGestures { tap ->
                    if (values.isEmpty()) return@detectTapGestures
                    val inset = 7.dp.toPx()
                    val slot = (size.width - inset * 2) / maxOf(1, values.lastIndex)
                    onSelect(((tap.x - inset) / slot).roundToInt().coerceIn(0, values.lastIndex))
                }
            },
    ) {
        val inset = 7.dp.toPx()
        val drawable = size.height - inset * 2
        repeat(4) { row ->
            val y = inset + drawable * row / 3
            drawLine(colors.border, Offset(0f, y), Offset(size.width, y), strokeWidth = 1.dp.toPx())
        }
        if (values.isEmpty()) return@Canvas
        val points = values.mapIndexed { index, value ->
            Offset(
                x = if (values.size == 1) size.width / 2 else inset + (size.width - inset * 2) * index / values.lastIndex,
                y = inset + drawable * (1f - ((value - floor) / span).toFloat()),
            )
        }
        fun curve() = Path().apply {
            moveTo(points[0].x, points[0].y)
            points.zipWithNext { a, b ->
                val middle = (a.x + b.x) / 2
                cubicTo(middle, a.y, middle, b.y, b.x, b.y)
            }
        }
        clipRect(right = size.width * reveal.value) {
            if (points.size > 1) {
                val area = curve().apply {
                    lineTo(points.last().x, size.height)
                    lineTo(points.first().x, size.height)
                    close()
                }
                drawPath(area, Brush.verticalGradient(listOf(colors.accentText.copy(alpha = 0.22f), colors.accentText.copy(alpha = 0f))))
                drawPath(curve(), colors.accentText, style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round))
            }
            val point = points[selectedIndex.coerceIn(0, points.lastIndex)]
            drawLine(colors.accentBorder, Offset(point.x, point.y), Offset(point.x, size.height), strokeWidth = 1.dp.toPx())
            drawCircle(colors.surface, 7.dp.toPx(), point)
            drawCircle(colors.accentText, 4.5.dp.toPx(), point)
        }
    }
}

/** Icon, title and current value above a chart. */
@Composable
fun ChartHeader(
    icon: String,
    title: String,
    value: String,
    unit: String,
    caption: String,
    actionLabel: String? = null,
    onAction: (() -> Unit)? = null,
) {
    val colors = FormaTheme.colors
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.md)) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            IconBadge(icon)
            Text(
                title,
                style = displayFont(16f, FontWeight.SemiBold),
                color = colors.text,
                modifier = Modifier.weight(1f),
            )
            if (actionLabel != null && onAction != null) {
                Box(
                    Modifier
                        .size(44.dp)
                        .formaClickable(onClick = onAction)
                        .semantics { contentDescription = actionLabel },
                    contentAlignment = Alignment.CenterEnd,
                ) {
                    Box(
                        Modifier.size(DashboardSpec.badge).clip(CircleShape).background(colors.surfaceRaised).border(1.dp, colors.border, CircleShape),
                        contentAlignment = Alignment.Center,
                    ) { FormaIcon("arrow.up.right", size = 15.dp, tint = colors.text) }
                }
            }
        }
        Row(Modifier.semantics(mergeDescendants = true) {}) {
            Text(value, style = displayFont(32f, FontWeight.Bold), color = colors.text, maxLines = 1, modifier = Modifier.alignByBaseline())
            if (unit.isNotEmpty()) {
                Spacer(Modifier.width(5.dp))
                Text(unit, style = bodyFont(14f, FontWeight.Medium), color = colors.textSecondary, modifier = Modifier.alignByBaseline())
            }
            Spacer(Modifier.width(Spacing.sm))
            Text(
                caption,
                style = bodyFont(12.5f),
                color = colors.textSecondary,
                maxLines = 1,
                autoSize = shrink(12.5f),
                textAlign = androidx.compose.ui.text.style.TextAlign.End,
                modifier = Modifier.weight(1f).alignByBaseline(),
            )
        }
    }
}

@Composable
fun ChartEmpty(message: String) {
    val colors = FormaTheme.colors
    Column(
        Modifier.fillMaxWidth().padding(vertical = Spacing.xxl),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        IconBadge("chart.bar", size = 46.dp)
        Text(
            message,
            style = bodyFont(13f),
            color = colors.textSecondary,
            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
        )
    }
}

// MARK: - Dates

/** Horizontal days, newest last. Trained days carry a dot. */
@Composable
fun DateStrip(days: List<LocalDate>, selected: LocalDate, trained: Set<LocalDate>, onSelect: (LocalDate) -> Unit) {
    val colors = FormaTheme.colors
    val index = days.indexOf(selected).coerceAtLeast(0)
    val list = rememberLazyListState(initialFirstVisibleItemIndex = (index - 5).coerceAtLeast(0))
    LaunchedEffect(index) {
        val visible = list.layoutInfo.visibleItemsInfo
        val info = list.layoutInfo
        val item = visible.firstOrNull { it.index == index }
        val fullyVisible = item != null && item.offset >= 0 && item.offset + item.size <= info.viewportEndOffset - info.afterContentPadding
        if (!fullyVisible) list.animateScrollToItem((index - 3).coerceAtLeast(0))
    }
    LazyRow(
        state = list,
        modifier = Modifier.fillMaxWidth().selectableGroup(),
        contentPadding = PaddingValues(horizontal = Spacing.xl),
        horizontalArrangement = Arrangement.spacedBy(Spacing.sm),
    ) {
        itemsIndexed(days, key = { _, day -> day.toEpochDay() }) { _, day ->
            val active = day == selected
            val fill by animateColorAsState(if (active) colors.accent else colors.surface, tween(DashboardSpec.FAST), label = "date")
            val main by animateColorAsState(if (active) colors.accentInk else colors.text, tween(DashboardSpec.FAST), label = "dateText")
            Column(
                Modifier
                    .width(DashboardSpec.dateWidth)
                    .height(DashboardSpec.dateHeight)
                    .clip(CircleShape)
                    .background(fill)
                    .border(1.dp, if (active) colors.accent else colors.border, CircleShape)
                    .selectable(
                        selected = active,
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                        role = Role.Tab,
                        onClick = { onSelect(day) },
                    )
                    .semantics(mergeDescendants = true) {
                        contentDescription = day.format(DateTimeFormatter.ofPattern("EEEE d MMMM", Locale.getDefault())) +
                            if (day in trained) ", trained" else ""
                    },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterVertically),
            ) {
                Text(
                    day.dayOfWeek.getDisplayName(TextStyle.SHORT, Locale.getDefault()),
                    style = bodyFont(11f, FontWeight.Medium),
                    color = if (active) colors.accentInk else colors.textSecondary,
                    maxLines = 1,
                )
                Text("${day.dayOfMonth}", style = displayFont(18f, FontWeight.Bold), color = main)
                Box(
                    Modifier.size(5.dp).clip(CircleShape).background(
                        when {
                            day !in trained -> androidx.compose.ui.graphics.Color.Transparent
                            active -> colors.accentInk
                            else -> colors.accentText
                        },
                    ),
                )
            }
        }
    }
}
