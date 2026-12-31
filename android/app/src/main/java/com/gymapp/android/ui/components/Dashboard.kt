package com.gymapp.android.ui.components

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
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
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.gymapp.android.ui.theme.FormaTheme
import com.gymapp.android.ui.theme.Spacing
import com.gymapp.android.ui.theme.bodyFont
import com.gymapp.android.ui.theme.displayFont
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** Shared measurements. `DashboardSpec` in `Dashboard.swift` holds the same values. */
object DashboardSpec {
    val featureRadius = 28.dp
    val cardRadius = 24.dp
    val metricRadius = 22.dp
    val cardPadding = 20.dp
    val gap = 10.dp
    val section = 34.dp
    val goalPlate = 10.dp
    val chartHeight = 124.dp
    val barWidth = 14.dp
    val barRadius = 5.dp
    val dateWidth = 48.dp
    val dateHeight = 72.dp
    val trendHeight = 150.dp
    val tabBarHeight = 66.dp
    val tabActiveWidth = 124.dp
    const val FAST = 200
    const val CHART = 420
    const val GOAL = 480
}

/** Type roles for the dashboard. Large numbers are set tight, small text is never under 12. */
object DashboardType {
    val hero = displayFont(68f, FontWeight.Bold, 68f).copy(letterSpacing = (-0.05).em)
    val value = displayFont(38f, FontWeight.SemiBold, 42f).copy(letterSpacing = (-0.035).em)
    val metric = displayFont(32f, FontWeight.SemiBold, 36f).copy(letterSpacing = (-0.03).em)
    val page = displayFont(32f, FontWeight.SemiBold, 38f).copy(letterSpacing = (-0.03).em)
    val section = displayFont(20f, FontWeight.SemiBold, 26f).copy(letterSpacing = (-0.015).em)
    val title = bodyFont(15f, FontWeight.SemiBold)
    val label = bodyFont(13f, FontWeight.Medium)
    val caption = bodyFont(12.5f)
    val axis = bodyFont(12f, FontWeight.Medium)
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
            progress.animateTo(1f, tween(320, delayMillis = index * 50, easing = FastOutSlowInEasing))
        }
    }
    return graphicsLayer {
        alpha = progress.value
        translationY = (1f - progress.value) * 12.dp.toPx()
    }
}

/** One-line text gets smaller on narrow phones instead of being cut off. */
internal fun shrink(size: Float): TextAutoSize =
    TextAutoSize.StepBased(minFontSize = (size * 0.7f).sp, maxFontSize = size.sp, stepSize = 0.5.sp)

// MARK: - Surfaces

/** Three levels: the one feature card, quiet metric tiles, and outlined analytics panels. */
enum class Surface { FEATURE, METRIC, ANALYTICS }

@Composable
fun DashboardCard(
    modifier: Modifier = Modifier,
    surface: Surface = Surface.ANALYTICS,
    padding: Dp = DashboardSpec.cardPadding,
    onClick: (() -> Unit)? = null,
    content: @Composable () -> Unit,
) {
    val colors = FormaTheme.colors
    val shape = RoundedCornerShape(
        when (surface) {
            Surface.FEATURE -> DashboardSpec.featureRadius
            Surface.METRIC -> DashboardSpec.metricRadius
            Surface.ANALYTICS -> DashboardSpec.cardRadius
        },
    )
    val fill = if (surface == Surface.ANALYTICS || !colors.isDark) colors.surface else colors.surfaceRaised
    // The feature card catches light on its top edge.
    val edge = when (surface) {
        Surface.FEATURE -> Brush.verticalGradient(listOf(colors.borderStrong, colors.border))
        else -> Brush.verticalGradient(listOf(colors.border, colors.border))
    }
    Column(
        modifier
            .fillMaxWidth()
            .then(if (onClick != null) Modifier.formaClickable(onClick = onClick) else Modifier)
            .clip(shape)
            .background(fill)
            .then(if (surface == Surface.METRIC) Modifier else Modifier.border(1.dp, edge, shape))
            .padding(padding),
    ) { content() }
}

@Composable
fun SectionTitle(title: String, trailing: String? = null, actionLabel: String? = null, onAction: (() -> Unit)? = null) {
    val colors = FormaTheme.colors
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = DashboardType.section, color = colors.text, modifier = Modifier.weight(1f).semantics { heading() })
        if (trailing != null) Text(trailing, style = DashboardType.label, color = colors.textSecondary)
        if (actionLabel != null && onAction != null) {
            Text(
                actionLabel,
                style = DashboardType.label,
                color = colors.accentText,
                modifier = Modifier.formaClickable(onClick = onAction).padding(start = Spacing.md, top = 6.dp, bottom = 6.dp),
            )
        }
    }
}

/** A number and its unit on one baseline. The number cross-fades when it changes. */
@Composable
fun ValueText(value: String, unit: String, style: TextStyle, modifier: Modifier = Modifier) {
    val colors = FormaTheme.colors
    val fitted = if (value.length > 6) style.copy(fontSize = style.fontSize * 0.82f) else style
    AnimatedContent(
        value to unit,
        transitionSpec = { fadeIn(tween(DashboardSpec.FAST)) togetherWith fadeOut(tween(90)) },
        label = "value",
        modifier = modifier,
    ) { (number, suffix) ->
        Row {
            Text(number, style = fitted, color = colors.text, maxLines = 1, modifier = Modifier.alignByBaseline())
            if (suffix.isNotEmpty()) {
                Spacer(Modifier.width(4.dp))
                Text(suffix, style = bodyFont(14f, FontWeight.Medium), color = colors.textSecondary, softWrap = false, modifier = Modifier.alignByBaseline())
            }
        }
    }
}

// MARK: - Goal

/** One plate per planned workout. Filled plates are done, the outlined one is next. */
@Composable
fun PlateBar(done: Int, target: Int, modifier: Modifier = Modifier) {
    val colors = FormaTheme.colors
    var filled by remember { mutableStateOf(0f) }
    LaunchedEffect(done, target) { filled = min(done, target).toFloat() }
    val shown by animateFloatAsState(
        filled,
        tween(DashboardSpec.GOAL + 60 * min(done, target), easing = FastOutSlowInEasing),
        label = "plates",
    )
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        repeat(target) { index ->
            val shape = RoundedCornerShape(4.dp)
            Box(
                Modifier
                    .weight(1f)
                    .height(DashboardSpec.goalPlate)
                    .clip(shape)
                    .background(if (colors.isDark) colors.border else colors.surfaceRaised)
                    .then(if (index == done) Modifier.border(1.25.dp, colors.accentText, shape) else Modifier),
            ) {
                Box(Modifier.fillMaxWidth((shown - index).coerceIn(0f, 1f)).fillMaxHeight().background(colors.accentText))
            }
        }
    }
}

@Composable
fun GoalSummary(done: Int, target: Int, streak: Int, modifier: Modifier = Modifier) {
    val colors = FormaTheme.colors
    val percent = (done * 100f / target).coerceIn(0f, 100f)
    var goal by remember { mutableStateOf(0f) }
    LaunchedEffect(percent) { goal = percent }
    val counted by animateFloatAsState(goal, tween(DashboardSpec.GOAL + 60 * min(done, target), easing = FastOutSlowInEasing), label = "percent")
    val left = target - done
    Column(modifier.semantics(mergeDescendants = true) {}) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Weekly goal", style = DashboardType.title, color = colors.text, modifier = Modifier.weight(1f))
            ElhaGlyph(ElhaIcon.FLAME, size = 16.dp, tint = if (streak > 0) colors.accentText else colors.textTertiary)
            Spacer(Modifier.width(5.dp))
            Text("$streak day streak", style = DashboardType.label, color = colors.textSecondary)
        }
        Spacer(Modifier.height(Spacing.lg))
        Row {
            Text("${counted.roundToInt()}", style = DashboardType.hero, color = colors.text, modifier = Modifier.alignByBaseline())
            Text(
                "%",
                style = displayFont(28f, FontWeight.Medium),
                color = colors.textSecondary,
                modifier = Modifier.alignByBaseline(),
            )
            Spacer(Modifier.weight(1f))
            Column(Modifier.align(Alignment.Bottom).padding(bottom = 10.dp), horizontalAlignment = Alignment.End) {
                Text("$done of $target workouts", style = DashboardType.title, color = colors.text)
                Text(
                    if (left <= 0) "Target hit" else "$left to go",
                    style = DashboardType.caption,
                    color = if (left <= 0) colors.accentText else colors.textSecondary,
                )
            }
        }
        Spacer(Modifier.height(Spacing.lg))
        PlateBar(done, target)
    }
}

// MARK: - Metrics

/** Label, number, context. The ticks are the seven days of the week, with the shown day lit. */
@Composable
fun MetricCard(
    title: String,
    icon: ElhaIcon,
    value: String,
    unit: String,
    caption: String,
    modifier: Modifier = Modifier,
    ticks: List<Double> = emptyList(),
    selectedTick: Int = -1,
) {
    val colors = FormaTheme.colors
    DashboardCard(modifier.semantics(mergeDescendants = true) {}, surface = Surface.METRIC, padding = Spacing.lg) {
        BoxWithConstraints {
            // Small phones keep the words and the number; the ticks give way.
            val narrow = maxWidth < 126.dp
            Column {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                    ElhaGlyph(icon, size = 17.dp, tint = colors.accentText)
                    Text(title, style = DashboardType.label, color = colors.textSecondary, maxLines = 1, modifier = Modifier.weight(1f))
                    if (ticks.isNotEmpty() && !narrow) Ticks(ticks, selectedTick)
                }
                Spacer(Modifier.height(18.dp))
                ValueText(value, unit, if (narrow) DashboardType.metric.copy(fontSize = 27.sp) else DashboardType.metric)
            }
        }
        Spacer(Modifier.height(2.dp))
        Text(caption, style = DashboardType.caption, color = colors.textSecondary, maxLines = 1, autoSize = shrink(12.5f))
    }
}

@Composable
private fun Ticks(values: List<Double>, selected: Int) {
    val colors = FormaTheme.colors
    val top = values.max().takeIf { it > 0 } ?: 1.0
    Canvas(Modifier.size(width = 34.dp, height = 16.dp)) {
        val width = 3.dp.toPx()
        val step = (size.width - width) / (values.size - 1)
        values.forEachIndexed { index, value ->
            val height = max(width, size.height * (value / top).toFloat())
            drawRoundRect(
                if (index == selected) colors.accentText else colors.textTertiary.copy(alpha = if (value > 0) 0.7f else 0.35f),
                Offset(index * step, size.height - height),
                Size(width, height),
                CornerRadius(width / 2),
            )
        }
    }
}

/** Text tabs with totals. A rule marks the one the chart shows. */
@Composable
fun MetricTabs(items: List<Pair<String, String>>, selectedIndex: Int, onSelect: (Int) -> Unit) {
    val colors = FormaTheme.colors
    val haptics = LocalHapticFeedback.current
    val position by animateFloatAsState(selectedIndex.toFloat(), tween(DashboardSpec.FAST + 60, easing = FastOutSlowInEasing), label = "metricTab")
    Column {
        Canvas(Modifier.fillMaxWidth().height(2.dp)) {
            val slot = size.width / items.size
            drawLine(colors.border, Offset(0f, size.height / 2), Offset(size.width, size.height / 2), 1.dp.toPx())
            drawLine(
                colors.accentText,
                Offset(slot * position, size.height / 2),
                Offset(slot * position + 28.dp.toPx(), size.height / 2),
                2.dp.toPx(),
                StrokeCap.Round,
            )
        }
        Row(Modifier.fillMaxWidth().selectableGroup()) {
            items.forEachIndexed { index, (label, value) ->
                val active = index == selectedIndex
                val tint by animateColorAsState(if (active) colors.text else colors.textSecondary, tween(DashboardSpec.FAST), label = "metricText")
                Column(
                    Modifier
                        .weight(1f)
                        .selectable(
                            selected = active,
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                            role = Role.Tab,
                            onClick = {
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onSelect(index)
                            },
                        )
                        .padding(top = 14.dp, end = Spacing.sm),
                ) {
                    Text(label, style = DashboardType.axis, color = colors.textSecondary, maxLines = 1, autoSize = shrink(12f))
                    Text(value, style = displayFont(17f, FontWeight.SemiBold), color = tint, maxLines = 1, autoSize = shrink(17f))
                }
            }
        }
    }
}

// MARK: - Charts

data class BarItem(
    val label: String,
    val value: Double,
    val description: String,
    val valueLabel: String = "",
    val enabled: Boolean = true,
)

/** Slim bars on a shared baseline. Only the selected bar is lit, and only it carries a number. */
@Composable
fun RoundedBars(items: List<BarItem>, selectedIndex: Int, onSelect: (Int) -> Unit) {
    val colors = FormaTheme.colors
    val haptics = LocalHapticFeedback.current
    val top = items.maxOfOrNull { it.value }?.takeIf { it > 0 } ?: 1.0
    val step = ceil(items.size / 7.0).toInt().coerceAtLeast(1)
    val quiet = colors.textTertiary.copy(alpha = if (colors.isDark) 0.55f else 0.45f)
    val labelSpace = 22.dp
    Box {
        Canvas(Modifier.fillMaxWidth().height(DashboardSpec.chartHeight + labelSpace)) {
            val dash = PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(), 4.dp.toPx()))
            listOf(0f, 0.5f).forEach { row ->
                val y = labelSpace.toPx() + DashboardSpec.chartHeight.toPx() * row
                drawLine(colors.border, Offset(0f, y), Offset(size.width, y), 1.dp.toPx(), pathEffect = dash)
            }
            drawLine(colors.borderStrong, Offset(0f, size.height), Offset(size.width, size.height), 1.dp.toPx())
        }
        Row(Modifier.fillMaxWidth().selectableGroup()) {
            items.forEachIndexed { index, item ->
                val active = index == selectedIndex
                var goal by remember { mutableStateOf(0f) }
                val fraction = (item.value / top).toFloat()
                LaunchedEffect(fraction) { goal = fraction }
                val grown by animateFloatAsState(
                    goal,
                    tween(DashboardSpec.CHART, delayMillis = min(index, 7) * 25, easing = FastOutSlowInEasing),
                    label = "bar",
                )
                val fill by animateColorAsState(if (active) colors.accentText else quiet, tween(DashboardSpec.FAST), label = "barFill")
                Column(
                    Modifier
                        .weight(1f)
                        .selectable(
                            selected = active,
                            enabled = item.enabled,
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                            role = Role.Tab,
                            onClick = {
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onSelect(index)
                            },
                        )
                        .semantics(mergeDescendants = true) { contentDescription = item.description },
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Box(Modifier.height(DashboardSpec.chartHeight + labelSpace).fillMaxWidth(), contentAlignment = Alignment.BottomCenter) {
                        if (item.value > 0) {
                            Box(
                                Modifier
                                    .width(if (items.size > 8) DashboardSpec.barWidth * 0.75f else DashboardSpec.barWidth)
                                    .height(max(6f, DashboardSpec.chartHeight.value * grown).dp)
                                    .clip(RoundedCornerShape(topStart = DashboardSpec.barRadius, topEnd = DashboardSpec.barRadius))
                                    .background(fill),
                            )
                        }
                        if (active && item.valueLabel.isNotEmpty()) {
                            Text(
                                item.valueLabel,
                                style = DashboardType.axis.copy(fontWeight = FontWeight.SemiBold),
                                color = colors.accentText,
                                maxLines = 1,
                                softWrap = false,
                                overflow = TextOverflow.Visible,
                                modifier = Modifier.offset(y = -(DashboardSpec.chartHeight * grown + 4.dp)),
                            )
                        }
                    }
                    Spacer(Modifier.height(10.dp))
                    // Long ranges label every few bars, counted back from the newest.
                    val labelled = (items.lastIndex - index) % step == 0
                    Text(
                        if (labelled) item.label else "",
                        style = DashboardType.axis,
                        color = if (active) colors.text else if (item.enabled) colors.textSecondary else colors.textTertiary,
                        maxLines = 1,
                        softWrap = false,
                        overflow = TextOverflow.Visible,
                    )
                }
            }
        }
    }
}

/** One plate per session, the same language as the weekly goal. */
@Composable
fun PlateStacks(items: List<BarItem>, selectedIndex: Int, onSelect: (Int) -> Unit) {
    val colors = FormaTheme.colors
    val haptics = LocalHapticFeedback.current
    val top = max(4, items.maxOfOrNull { it.value.toInt() } ?: 0)
    val step = ceil(items.size / 6.0).toInt().coerceAtLeast(1)
    val quiet = colors.textTertiary.copy(alpha = if (colors.isDark) 0.55f else 0.45f)
    Row(Modifier.fillMaxWidth().selectableGroup(), horizontalArrangement = Arrangement.spacedBy(if (items.size > 6) 5.dp else 12.dp)) {
        items.forEachIndexed { index, item ->
            val active = index == selectedIndex
            val fill by animateColorAsState(if (active) colors.accentText else quiet, tween(DashboardSpec.FAST), label = "stack")
            Column(
                Modifier
                    .weight(1f)
                    .selectable(
                        selected = active,
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                        role = Role.Tab,
                        onClick = {
                            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onSelect(index)
                        },
                    )
                    .semantics(mergeDescendants = true) { contentDescription = item.description },
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    repeat(top) { row ->
                        val on = top - row <= item.value.toInt()
                        Box(
                            Modifier.fillMaxWidth().height(10.dp).clip(RoundedCornerShape(3.5.dp))
                                .background(if (on) fill else colors.border.copy(alpha = colors.border.alpha * 0.6f)),
                        )
                    }
                }
                Spacer(Modifier.height(10.dp))
                Text(
                    if ((items.lastIndex - index) % step == 0) item.label else "",
                    style = DashboardType.axis,
                    color = if (active) colors.text else colors.textSecondary,
                    maxLines = 1,
                    softWrap = false,
                    overflow = TextOverflow.Visible,
                )
            }
        }
    }
}

/** The value range of a trend chart, with room under the lowest point. */
internal fun trendFloor(values: List<Double>): Double {
    val low = values.minOrNull() ?: return 0.0
    val high = values.max()
    val spread = if (high > low) high - low else high * 0.2
    return max(0.0, low - spread * 0.35)
}

/** Slopes for a curve that never overshoots its points (Fritsch-Carlson). */
internal fun monotoneSlopes(points: List<Offset>): List<Float> {
    if (points.size < 2) return points.map { 0f }
    val secants = points.zipWithNext { a, b -> (b.y - a.y) / (b.x - a.x) }
    return points.indices.map { i ->
        when (i) {
            0 -> secants.first()
            points.lastIndex -> secants.last()
            else -> {
                val a = secants[i - 1]
                val b = secants[i]
                if (a * b <= 0f) 0f else 2f * a * b / (a + b)
            }
        }
    }
}

/** Fine line, dashed average, labelled range. Tapping picks the nearest point. */
@Composable
fun TrendLine(
    values: List<Double>,
    selectedIndex: Int,
    description: String,
    format: (Double) -> String,
    showAverage: Boolean = true,
    onSelect: (Int) -> Unit,
) {
    val colors = FormaTheme.colors
    val haptics = LocalHapticFeedback.current
    val reveal = remember(values) { Animatable(0f) }
    LaunchedEffect(values) { reveal.animateTo(1f, tween(DashboardSpec.CHART + 180, easing = FastOutSlowInEasing)) }
    val top = values.maxOrNull() ?: 1.0
    val floor = trendFloor(values)
    val span = (top - floor).takeIf { it > 0 } ?: 1.0
    Row(Modifier.fillMaxWidth().height(DashboardSpec.trendHeight).semantics { contentDescription = description }) {
        Canvas(
            Modifier
                .weight(1f)
                .fillMaxHeight()
                .pointerInput(values) {
                    detectTapGestures { tap ->
                        if (values.isEmpty()) return@detectTapGestures
                        val inset = 8.dp.toPx()
                        val slot = (size.width - inset * 2) / max(1, values.lastIndex)
                        haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        onSelect(((tap.x - inset) / slot).roundToInt().coerceIn(0, values.lastIndex))
                    }
                },
        ) {
            val inset = 8.dp.toPx()
            val drawable = size.height - inset * 2
            fun y(value: Double) = inset + drawable * (1f - ((value - floor) / span).toFloat())
            val hair = 1.dp.toPx()
            drawLine(colors.border, Offset(0f, inset), Offset(size.width, inset), hair)
            drawLine(colors.borderStrong, Offset(0f, size.height - inset), Offset(size.width, size.height - inset), hair)
            if (values.isEmpty()) return@Canvas
            if (showAverage && values.size > 1) {
                val average = y(values.average())
                drawLine(
                    colors.textTertiary,
                    Offset(0f, average),
                    Offset(size.width, average),
                    hair,
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 4.dp.toPx())),
                )
            }
            val points = values.mapIndexed { index, value ->
                Offset(if (values.size == 1) size.width / 2 else inset + (size.width - inset * 2) * index / values.lastIndex, y(value))
            }
            val slopes = monotoneSlopes(points)
            fun curve() = Path().apply {
                moveTo(points[0].x, points[0].y)
                for (i in 0 until points.lastIndex) {
                    val a = points[i]
                    val b = points[i + 1]
                    val third = (b.x - a.x) / 3
                    cubicTo(a.x + third, a.y + slopes[i] * third, b.x - third, b.y - slopes[i + 1] * third, b.x, b.y)
                }
            }
            clipRect(right = size.width * reveal.value) {
                if (points.size > 1) {
                    val area = curve().apply {
                        lineTo(points.last().x, size.height - inset)
                        lineTo(points.first().x, size.height - inset)
                        close()
                    }
                    drawPath(area, Brush.verticalGradient(listOf(colors.accentText.copy(alpha = 0.13f), colors.accentText.copy(alpha = 0f))))
                    drawPath(curve(), colors.accentText, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round))
                }
                val point = points[selectedIndex.coerceIn(0, points.lastIndex)]
                drawLine(colors.accentText.copy(alpha = 0.5f), point, Offset(point.x, size.height - inset), hair)
                drawCircle(colors.surface, 7.5.dp.toPx(), point)
                drawCircle(colors.accentText, 5.dp.toPx(), point)
                drawCircle(colors.surface, 2.dp.toPx(), point)
            }
        }
        // The scale stays readable without a grid of numbers.
        Column(Modifier.fillMaxHeight().padding(start = Spacing.sm), verticalArrangement = Arrangement.SpaceBetween, horizontalAlignment = Alignment.End) {
            Text(format(top), style = DashboardType.axis, color = colors.textSecondary, maxLines = 1)
            Text(format(floor), style = DashboardType.axis, color = colors.textSecondary, maxLines = 1)
        }
    }
}

/** Title and context, then the number the chart is about. */
@Composable
fun ChartHeader(
    title: String,
    value: String,
    unit: String,
    caption: String,
    trailing: String? = null,
    actionLabel: String? = null,
    onAction: (() -> Unit)? = null,
) {
    val colors = FormaTheme.colors
    Column {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(title, style = DashboardType.label, color = colors.textSecondary, modifier = Modifier.weight(1f))
            if (trailing != null) Text(trailing, style = DashboardType.label, color = colors.textSecondary)
            if (actionLabel != null && onAction != null) {
                Box(
                    Modifier
                        .size(width = 32.dp, height = 24.dp)
                        .formaClickable(onClick = onAction)
                        .semantics { contentDescription = actionLabel },
                    contentAlignment = Alignment.CenterEnd,
                ) { ElhaGlyph(ElhaIcon.OPEN, size = 20.dp, tint = colors.text) }
            }
        }
        Spacer(Modifier.height(4.dp))
        ValueText(value, unit, DashboardType.value)
        if (caption.isNotEmpty()) Text(caption, style = DashboardType.caption, color = colors.textSecondary)
    }
}

@Composable
fun ChartEmpty(message: String, icon: ElhaIcon = ElhaIcon.PROGRESS) {
    val colors = FormaTheme.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 72.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        ElhaGlyph(icon, size = 26.dp, tint = colors.textTertiary)
        Text(message, style = bodyFont(14f), color = colors.textSecondary, modifier = Modifier.weight(1f))
    }
}

/** Label, bar and count on one line. */
@Composable
fun ShareRow(label: String, value: String, fraction: Float, lead: Boolean) {
    val colors = FormaTheme.colors
    var goal by remember { mutableStateOf(0f) }
    LaunchedEffect(fraction) { goal = fraction.coerceIn(0f, 1f) }
    val width by animateFloatAsState(goal, tween(DashboardSpec.CHART, easing = FastOutSlowInEasing), label = "share")
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = DashboardType.label, color = colors.text, maxLines = 1, modifier = Modifier.width(96.dp))
        Box(Modifier.weight(1f).height(6.dp)) {
            Box(
                Modifier
                    .fillMaxWidth(width)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(3.dp))
                    .background(if (lead) colors.accentText else colors.textTertiary.copy(alpha = 0.75f)),
            )
        }
        Text(
            value,
            style = DashboardType.label,
            color = colors.textSecondary,
            textAlign = androidx.compose.ui.text.style.TextAlign.End,
            modifier = Modifier.width(56.dp),
        )
    }
}

/** Quiet period switch: lime stays with the data. */
@Composable
fun RangeTabs(options: List<String>, selectedIndex: Int, onSelect: (Int) -> Unit) {
    val colors = FormaTheme.colors
    val haptics = LocalHapticFeedback.current
    val position by animateFloatAsState(selectedIndex.toFloat(), tween(DashboardSpec.FAST + 40, easing = FastOutSlowInEasing), label = "range")
    val thumb = RoundedCornerShape(12.dp)
    BoxWithConstraints(
        Modifier
            .fillMaxWidth()
            .height(44.dp)
            .clip(RoundedCornerShape(15.dp))
            .background(if (colors.isDark) colors.surface else colors.backgroundAlt)
            .padding(3.dp),
    ) {
        val slot = maxWidth / options.size
        Box(
            Modifier
                .offset(x = slot * position)
                .width(slot)
                .fillMaxHeight()
                .clip(thumb)
                .background(if (colors.isDark) colors.surfaceRaised else colors.surface)
                .border(1.dp, colors.borderStrong, thumb),
        )
        Row(Modifier.fillMaxWidth().fillMaxHeight().selectableGroup()) {
            options.forEachIndexed { index, label ->
                val active = index == selectedIndex
                Box(
                    Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .selectable(
                            selected = active,
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                            role = Role.Tab,
                            onClick = {
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onSelect(index)
                            },
                        ),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        label,
                        style = bodyFont(14f, if (active) FontWeight.SemiBold else FontWeight.Medium),
                        color = if (active) colors.text else colors.textSecondary,
                    )
                }
            }
        }
    }
}

/** Scrolls edge to edge and fades out under the status bar instead of being cut off. */
@Composable
fun DashboardScroll(spacing: Dp, content: @Composable ColumnScope.() -> Unit) {
    val colors = FormaTheme.colors
    val top = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    Box(Modifier.fillMaxSize()) {
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(top = top + Spacing.md, bottom = tabBarClearance()),
            verticalArrangement = Arrangement.spacedBy(spacing),
            content = content,
        )
        Box(
            Modifier
                .fillMaxWidth()
                .height(top + Spacing.lg)
                .background(Brush.verticalGradient(0f to colors.background, 0.55f to colors.background.copy(alpha = 0.92f), 1f to colors.background.copy(alpha = 0f))),
        )
    }
}

// MARK: - Dates

/** Plain dates with one lit pill. Trained days carry a dot. */
@Composable
fun DateStrip(days: List<LocalDate>, selected: LocalDate, trained: Set<LocalDate>, onSelect: (LocalDate) -> Unit) {
    val colors = FormaTheme.colors
    val haptics = LocalHapticFeedback.current
    val index = days.indexOf(selected).coerceAtLeast(0)
    val list = rememberLazyListState(initialFirstVisibleItemIndex = (index - 5).coerceAtLeast(0))
    LaunchedEffect(index) {
        val info = list.layoutInfo
        val item = info.visibleItemsInfo.firstOrNull { it.index == index }
        val fullyVisible = item != null && item.offset >= 0 && item.offset + item.size <= info.viewportEndOffset - info.afterContentPadding
        if (!fullyVisible) list.animateScrollToItem((index - 3).coerceAtLeast(0))
    }
    LazyRow(
        state = list,
        modifier = Modifier.fillMaxWidth().selectableGroup(),
        contentPadding = PaddingValues(horizontal = Spacing.xl),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        itemsIndexed(days, key = { _, day -> day.toEpochDay() }) { _, day ->
            val active = day == selected
            val interaction = remember { MutableInteractionSource() }
            val pressed by interaction.collectIsPressedAsState()
            val press by animateFloatAsState(if (pressed) 0.94f else 1f, tween(120), label = "datePress")
            val lit by animateFloatAsState(if (active) 1f else 0f, tween(DashboardSpec.FAST, easing = FastOutSlowInEasing), label = "date")
            Box(
                Modifier
                    .width(DashboardSpec.dateWidth)
                    .height(DashboardSpec.dateHeight)
                    .scale(press)
                    .selectable(
                        selected = active,
                        interactionSource = interaction,
                        indication = null,
                        role = Role.Tab,
                        onClick = {
                            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onSelect(day)
                        },
                    )
                    .semantics(mergeDescendants = true) {
                        contentDescription = day.format(DateTimeFormatter.ofPattern("EEEE d MMMM", Locale.getDefault())) +
                            if (day in trained) ", trained" else ""
                    },
                contentAlignment = Alignment.Center,
            ) {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .fillMaxHeight()
                        .graphicsLayer {
                            alpha = lit
                            scaleX = 0.86f + 0.14f * lit
                            scaleY = 0.86f + 0.14f * lit
                        }
                        .clip(RoundedCornerShape(18.dp))
                        .background(colors.accent),
                )
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(
                        day.dayOfWeek.getDisplayName(java.time.format.TextStyle.SHORT, Locale.getDefault()),
                        style = DashboardType.axis,
                        color = if (active) colors.accentInk else colors.textSecondary,
                        maxLines = 1,
                    )
                    Text(
                        "${day.dayOfMonth}",
                        style = displayFont(20f, FontWeight.SemiBold, 22f),
                        color = if (active) colors.accentInk else colors.text,
                    )
                    Box(
                        Modifier.size(5.dp).clip(CircleShape).background(
                            when {
                                day !in trained -> Color.Transparent
                                active -> colors.accentInk
                                else -> colors.accentText
                            },
                        ),
                    )
                }
            }
        }
    }
}

/** How far this week is from the same point last week, in words. */
@Composable
fun WeekComparison(seconds: Int?) {
    val colors = FormaTheme.colors
    if (seconds == null) return
    val minutes = (abs(seconds) / 60.0).roundToInt()
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.semantics(mergeDescendants = true) {}) {
        if (minutes > 0) {
            ElhaGlyph(if (seconds > 0) ElhaIcon.UP else ElhaIcon.DOWN, size = 14.dp, tint = if (seconds > 0) colors.accentText else colors.textSecondary, weight = 2.2f)
            Spacer(Modifier.width(4.dp))
        }
        Text(
            if (minutes == 0) "Level with this point last week" else "$minutes min ${if (seconds > 0) "ahead of" else "behind"} this point last week",
            style = DashboardType.caption,
            color = colors.textSecondary,
        )
    }
}
