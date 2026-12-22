package com.gymapp.android.ui.screens

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.gymapp.android.ui.components.FormaCard
import com.gymapp.android.ui.components.PageHeading
import com.gymapp.android.ui.theme.Spacing
import com.gymapp.android.ui.theme.bodyFont
import com.gymapp.android.ui.theme.displayFont
import com.gymapp.android.ui.theme.FormaTheme

@Composable
fun HelpScreen(onBack: () -> Unit) {
    val colors = FormaTheme.colors
    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = Spacing.xl)
            .padding(top = Spacing.md, bottom = Spacing.xxxl),
        verticalArrangement = Arrangement.spacedBy(Spacing.xl),
    ) {
        PageHeading(
            eyebrow = "Help",
            title = "How Forma works",
            subtitle = "Every number comes from your plan, your equipment, and the sets you log. Nothing is filler data.",
        )
        helpCard("Your plan", "Forma builds a weekly plan from your goals, training days, session length, equipment, and movement limits. Review the draft before you save it. Rebuild it any time your schedule or equipment changes.")
        helpCard("Today's session", "Home shows the workout planned for today and its estimated minutes. Tap Start workout to begin. Rest days are part of the plan, not gaps in it.")
        helpCard("Logging sets", "During a workout, enter reps and weight for each set, then tap Log set. Use Replace if a movement is unavailable, Skip if you cannot do it today, and Finish & save when you are done.")
        helpCard("Why a workout was chosen", "Open any training day to read its purpose and the muscles it targets. The plan card on Workouts also shows the split, weekly volume, and progression block.")
        helpCard("Progress and recovery", "Progress shows sessions you actually logged. Recovery offers mobility and rest-day guidance. Neither screen invents sessions or measurements.")
        helpCard("Exercise library", "The library lists verified movements with muscle groups and form cues. Search by name or muscle. Use it to understand an exercise before you perform it.")
        helpCard("Form check", "Camera form check analyses squat, push-up, lunge, and jumping jack on this device. It does not send video to a server.")
        helpCard("Community", "Community features need a signed-in account and network access. Gym listings and posts come from the server; if they are unavailable, the screen says so instead of showing sample data.")
        helpCard("Data and privacy", "Forma stores your real training data and syncs it when you are online. If you are offline, it shows cached data and says so. It does not create demo workouts or fake success messages.")
    }
}

@Composable
private fun helpCard(title: String, body: String) {
    FormaCard {
        androidx.compose.material3.Text(
            text = title,
            style = bodyFont(15f, androidx.compose.ui.text.font.FontWeight.SemiBold),
            color = FormaTheme.colors.text,
        )
        androidx.compose.material3.Text(
            text = body,
            style = bodyFont(12.5f),
            color = FormaTheme.colors.textSecondary,
        )
    }
}
