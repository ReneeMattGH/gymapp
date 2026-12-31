package com.gymapp.android.ui.components

import androidx.compose.animation.animateColorAsState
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.gymapp.android.ui.theme.FormaTheme
import com.gymapp.android.ui.theme.bodyFont

data class TabItem(val route: String, val icon: String, val label: String)

/** Floating pill navigation. Dimensions mirror `FormaTabBar` on iOS. */
@Composable
fun FormaTabBar(items: List<TabItem>, selected: String, onSelect: (String) -> Unit) {
    val colors = FormaTheme.colors
    val index = items.indexOfFirst { it.route == selected }.coerceAtLeast(0)
    BoxWithConstraints(
        Modifier
            .fillMaxWidth()
            // Content scrolls behind the bar, so fade it out towards the screen edge.
            .background(Brush.verticalGradient(listOf(colors.backgroundAlt.copy(alpha = 0f), colors.backgroundAlt)))
            .navigationBarsPadding()
            .padding(horizontal = 16.dp, vertical = 8.dp)
            .shadow(12.dp, CircleShape)
            .clip(CircleShape)
            .background(colors.surfaceRaised)
            .border(1.dp, colors.borderStrong, CircleShape)
            .height(DashboardSpec.tabBarHeight)
            .padding(6.dp),
    ) {
        val slot = maxWidth / items.size
        val offset by animateDpAsState(slot * index, tween(260), label = "tabIndicator")
        Box(
            Modifier
                .offset(x = offset)
                .width(slot)
                .fillMaxHeight()
                .clip(CircleShape)
                .background(colors.accent),
        )
        Row(Modifier.fillMaxWidth().fillMaxHeight().selectableGroup()) {
            items.forEachIndexed { i, item ->
                val active = i == index
                val tint by animateColorAsState(
                    if (active) colors.accentInk else colors.textSecondary,
                    tween(200),
                    label = "tabTint",
                )
                val scale by animateFloatAsState(if (active) 1.08f else 1f, tween(200), label = "tabIcon")
                Column(
                    Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .selectable(
                            selected = active,
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                            role = Role.Tab,
                            onClick = { if (!active) onSelect(item.route) },
                        ),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterVertically),
                ) {
                    Box(Modifier.scale(scale)) { FormaIcon(item.icon, size = 20.dp, tint = tint) }
                    Text(
                        item.label,
                        style = bodyFont(10f, if (active) FontWeight.SemiBold else FontWeight.Medium),
                        color = tint,
                        maxLines = 1,
                        softWrap = false,
                        autoSize = shrink(10f),
                        modifier = Modifier.padding(horizontal = 2.dp),
                    )
                }
            }
        }
    }
}
