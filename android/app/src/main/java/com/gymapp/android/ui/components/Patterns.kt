package com.gymapp.android.ui.components

import com.gymapp.android.domain.programming.ProgrammeGroups
import com.gymapp.android.domain.MuscleGroup
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.gymapp.android.ui.theme.FormaTheme
import com.gymapp.android.ui.theme.Radius
import com.gymapp.android.ui.theme.Spacing
import com.gymapp.android.ui.theme.bodyFont
import com.gymapp.android.ui.theme.displayFont

// Dimensions mirror the matching views in `native/Forma/UI/Components.swift`.

@Composable
fun SegmentedControl(options: List<String>, selectedIndex: Int, onSelect: (Int) -> Unit) {
    val colors = FormaTheme.colors
    BoxWithConstraints(
        Modifier
            .fillMaxWidth()
            .height(48.dp)
            .clip(CircleShape)
            .background(colors.surface)
            .border(1.dp, colors.border, CircleShape)
            .padding(4.dp),
    ) {
        val slot = maxWidth / options.size
        val offset by animateDpAsState(slot * selectedIndex, tween(220), label = "segment")
        Box(Modifier.offset(x = offset).width(slot).fillMaxHeight().clip(CircleShape).background(colors.accent))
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
                            onClick = { if (!active) onSelect(index) },
                        ),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        label,
                        style = bodyFont(12.5f, FontWeight.SemiBold),
                        color = if (active) colors.accentInk else colors.textSecondary,
                        maxLines = 1,
                        softWrap = false,
                    )
                }
            }
        }
    }
}

/** Equal columns of value over label inside one card. */
@Composable
fun StatStrip(items: List<Pair<String, String>>) {
    val colors = FormaTheme.colors
    FormaCard {
        Row(Modifier.fillMaxWidth()) {
            items.forEach { (value, label) ->
                Column(
                    Modifier.weight(1f).semantics(mergeDescendants = true) {},
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Text(value, style = displayFont(24f, FontWeight.Bold), color = colors.text, maxLines = 1)
                    Text(label, style = bodyFont(11f), color = colors.textSecondary)
                }
            }
        }
    }
}

/** One card holding several rows; separate them with [FormaDivider]. */
@Composable
fun GroupCard(content: @Composable () -> Unit) {
    val colors = FormaTheme.colors
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Radius.lg))
            .background(colors.surface)
            .border(1.dp, colors.border, RoundedCornerShape(Radius.lg))
            .padding(horizontal = Spacing.md, vertical = Spacing.xs),
    ) { content() }
}

@Composable
fun BarRow(label: String, value: String, fraction: Float) {
    val colors = FormaTheme.colors
    var target by remember { mutableStateOf(0f) }
    LaunchedEffect(fraction) { target = fraction.coerceIn(0f, 1f) }
    val width by animateFloatAsState(target, tween(500), label = "bar")
    Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(Modifier.fillMaxWidth()) {
            Text(
                label,
                style = bodyFont(13f, FontWeight.Medium),
                color = colors.text,
                modifier = Modifier.weight(1f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(value, style = bodyFont(12f), color = colors.textSecondary)
        }
        Box(Modifier.fillMaxWidth().height(8.dp).clip(CircleShape).background(colors.surfaceRaised)) {
            Box(Modifier.fillMaxWidth(width).fillMaxHeight().clip(CircleShape).background(colors.accentText))
        }
    }
}

/** Up to two muscle groups that get extra weekly work. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun MuscleFocusPicker(selected: List<MuscleGroup>, onChange: (List<MuscleGroup>) -> Unit) {
    val colors = FormaTheme.colors
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.sm)) {
        Text("Muscle focus · up to two", style = bodyFont(14f, FontWeight.SemiBold), color = colors.text)
        Text("Optional. These get extra weekly sets.", style = bodyFont(12f), color = colors.textSecondary)
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(Spacing.sm),
            verticalArrangement = Arrangement.spacedBy(Spacing.sm),
        ) {
            ProgrammeGroups.training.forEach { group ->
                val on = group in selected
                FormaChip(label = group.label, selected = on, disabled = !on && selected.size >= 2) {
                    onChange(if (on) selected - group else selected + group)
                }
            }
        }
    }
}

@Composable
fun ReturningToggle(checked: Boolean, onChange: (Boolean) -> Unit) {
    val colors = FormaTheme.colors
    Row(
        Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(Spacing.md),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text("Coming back after a break", style = bodyFont(14f, FontWeight.SemiBold), color = colors.text)
            Text(
                "Starts with fewer sets and easier effort for four weeks.",
                style = bodyFont(12f),
                color = colors.textSecondary,
            )
        }
        FormaToggle(
            checked = checked,
            onCheckedChange = onChange,
            modifier = Modifier.semantics { contentDescription = "Coming back after a break" },
        )
    }
}
