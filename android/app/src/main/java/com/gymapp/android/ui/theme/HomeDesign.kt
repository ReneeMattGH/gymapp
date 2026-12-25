package com.gymapp.android.ui.theme

import android.provider.Settings
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.Easing
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp

/**
 * Canonical Home dashboard and floating tab bar tokens.
 * Mirrors `shared/home-design-spec.json`. Change both together.
 */
object HomeDesign {
    // Layout
    val pageMargin = 20.dp
    val compactPageMargin = 16.dp
    const val compactWidthThresholdDp = 360
    val contentMaxWidth = 620.dp
    val topPadding = 12.dp
    val sectionSpacing = 20.dp
    val cardSpacing = 12.dp
    val scrollBottomClearance = 32.dp

    // Typography (sp values)
    const val greetingEyebrow = 11f
    const val greetingTitle = 30f
    const val cardTitle = 19f
    const val sectionTitle = 17f
    const val heroValue = 34f
    const val metricValue = 26f
    const val reportValue = 22f
    const val body = 12.5f
    const val cardDetail = 12f
    const val caption = 11f
    const val metricTitle = 12f
    const val metricDetail = 10.5f
    const val chartDayLabel = 10f
    const val chartDetail = 11.5f
    const val navLabel = 10f

    // Cards
    val cardRadius = 24.dp
    val heroRadius = 26.dp
    val metricRadius = 20.dp
    val cardPadding = 18.dp
    val metricPadding = 14.dp
    val metricMinHeight = 128.dp
    val borderWidth = 1.dp

    // Icons
    val heroBadgeSize = 48.dp
    val heroBadgeRadius = 14.dp
    val heroIconSize = 22.dp
    val metricBadgeSize = 34.dp
    val metricBadgeRadius = 10.dp
    val metricIconSize = 16.dp
    val headerButtonSize = 44.dp
    val headerAvatarSize = 36.dp
    val chevronSize = 11.dp
    val navIconSize = 20.dp

    // Progress & chart
    val progressBarHeight = 8.dp
    val progressBarRadius = 4.dp
    val chartHeight = 120.dp
    val chartBarMaxWidth = 18.dp
    val chartBarRadius = 6.dp
    val chartColumnSpacing = 4.dp
    val chartColumnPadding = 8.dp
    val chartColumnRadius = 14.dp
    val chartLabelGap = 8.dp

    // Floating navigation
    val navHorizontalMargin = 16.dp
    val navHeight = 68.dp
    val navCornerRadius = 34.dp
    val navActivePillHeight = 56.dp
    val navActivePillRadius = 28.dp
    val navOuterPadding = 6.dp
    val navBottomGap = 8.dp
    val navBorderWidth = 1.dp
    val navLabelSpacing = 3.dp
    val navReservedHeight = 76.dp

    // Motion
    const val entranceDurationMs = 420
    const val entranceStaggerMs = 55
    val entranceOffset = 14.dp
    const val progressDurationMs = 700
    const val chartDurationMs = 520
    const val chartStaggerMs = 45
    const val navDurationMs = 280
    const val daySelectDurationMs = 180
    const val pressScale = 0.98f

    fun pageMargin(widthDp: Int) =
        if (widthDp < compactWidthThresholdDp) compactPageMargin else pageMargin
}

object HomeEasing {
    val entrance: Easing = CubicBezierEasing(0f, 0f, 0.58f, 1f)
    val progress: Easing = CubicBezierEasing(0.33f, 1f, 0.68f, 1f)
    val chart: Easing = CubicBezierEasing(0.33f, 1f, 0.68f, 1f)
    val nav: Easing = CubicBezierEasing(0.22f, 1f, 0.36f, 1f)
    val daySelect: Easing = CubicBezierEasing(0f, 0f, 0.58f, 1f)
}

/** True when the system animator scale is off (Android's reduce-motion setting). */
@Composable
fun rememberReduceMotion(): Boolean {
    val context = LocalContext.current
    return remember {
        runCatching {
            Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
        }.getOrDefault(false)
    }
}
