package com.gymapp.android.ui.components

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.gymapp.android.ui.theme.FormaTheme
import com.gymapp.android.ui.theme.bodyFont
import kotlin.math.abs

data class TabItem(val route: String, val icon: ElhaIcon, val label: String)

/**
 * Elha's floating navigation. The current tab opens into a lit pill with its name; the others
 * rest as icons. One animated position drives the pill and every width, so nothing drifts apart.
 * Dimensions mirror `FormaTabBar` on iOS.
 */
@Composable
fun FormaTabBar(items: List<TabItem>, selected: String, onSelect: (String) -> Unit) {
    val colors = FormaTheme.colors
    val haptics = LocalHapticFeedback.current
    val index = items.indexOfFirst { it.route == selected }.coerceAtLeast(0)
    val position by animateFloatAsState(index.toFloat(), tween(300, easing = FastOutSlowInEasing), label = "tab")
    BoxWithConstraints(
        Modifier
            .fillMaxWidth()
            // Content scrolls behind the bar, so fade it out towards the screen edge.
            .background(Brush.verticalGradient(listOf(colors.backgroundAlt.copy(alpha = 0f), colors.backgroundAlt)))
            .navigationBarsPadding()
            .padding(horizontal = 20.dp, vertical = 8.dp)
            .shadow(16.dp, CircleShape)
            .clip(CircleShape)
            .background(colors.surfaceRaised)
            .border(1.dp, Brush.verticalGradient(listOf(colors.borderStrong, colors.border)), CircleShape)
            .height(DashboardSpec.tabBarHeight)
            .padding(7.dp),
    ) {
        // Narrow phones give the resting tabs more room to tap.
        val open = minOf(DashboardSpec.tabActiveWidth, maxWidth * 0.38f)
        val closed = (maxWidth - open) / (items.size - 1)
        Box(
            Modifier
                .offset(x = closed * position)
                .width(open)
                .fillMaxHeight()
                .clip(CircleShape)
                .background(colors.accent),
        )
        Row(Modifier.fillMaxWidth().fillMaxHeight().selectableGroup()) {
            items.forEachIndexed { i, item ->
                val active = i == index
                val share = (1f - abs(position - i)).coerceIn(0f, 1f)
                val interaction = remember { MutableInteractionSource() }
                val pressed by interaction.collectIsPressedAsState()
                val press by animateFloatAsState(if (pressed) 0.9f else 1f, tween(120), label = "tabPress")
                Row(
                    Modifier
                        .width(closed + (open - closed) * share)
                        .fillMaxHeight()
                        .clip(CircleShape)
                        .selectable(
                            selected = active,
                            interactionSource = interaction,
                            indication = null,
                            role = Role.Tab,
                            onClick = {
                                if (!active) {
                                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                    onSelect(item.route)
                                }
                            },
                        )
                        .semantics(mergeDescendants = true) { contentDescription = item.label }
                        .scale(press),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    ElhaGlyph(
                        item.icon,
                        size = 23.dp,
                        tint = lerp(colors.textSecondary, colors.accentInk, share),
                        active = active,
                    )
                    // Only the tab being opened shows its name, so passing over a tab stays calm.
                    if (active && share > 0.4f) {
                        Text(
                            item.label,
                            style = bodyFont(13.5f, FontWeight.SemiBold),
                            color = colors.accentInk,
                            maxLines = 1,
                            softWrap = false,
                            autoSize = shrink(13.5f),
                            modifier = Modifier.padding(start = 7.dp).alpha(((share - 0.4f) / 0.6f).coerceIn(0f, 1f)),
                        )
                    }
                }
            }
        }
    }
}
