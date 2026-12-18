package com.gymapp.android.ui.components

import android.content.Context
import android.text.format.DateFormat
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimeInput
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import com.gymapp.android.ui.theme.FormaTheme
import com.gymapp.android.ui.theme.bodyFont
import java.util.Calendar

/**
 * Material 3 time picker in a dialog. The clock face selects whole hours and
 * the text input mode lets the user type any minute (00–59). It follows the
 * device's 12-hour or 24-hour setting.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FormaTimePickerDialog(
    initialHour: Int,
    initialMinute: Int,
    title: String = "Training time",
    onDismiss: () -> Unit,
    onConfirm: (hour: Int, minute: Int) -> Unit,
) {
    val colors = FormaTheme.colors
    val is24Hour = DateFormat.is24HourFormat(LocalContext.current)
    val state = rememberTimePickerState(
        initialHour = initialHour.coerceIn(0, 23),
        initialMinute = initialMinute.coerceIn(0, 59),
        is24Hour = is24Hour,
    )
    var textInput by remember { mutableStateOf(false) }
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = colors.surfaceRaised,
        title = {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(title, style = bodyFont(16f, FontWeight.SemiBold), color = colors.text)
                TextButton(onClick = { textInput = !textInput }) {
                    Text(
                        if (textInput) "Clock" else "Enter time",
                        style = bodyFont(13f, FontWeight.Medium),
                        color = colors.accentText,
                    )
                }
            }
        },
        text = {
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                if (textInput) {
                    TimeInput(state = state, modifier = Modifier.fillMaxWidth())
                } else {
                    TimePicker(state = state)
                }
            }
        },
        confirmButton = {
            TextButton(onClick = { onConfirm(state.hour, state.minute) }) {
                Text("Set", style = bodyFont(14f, FontWeight.Medium), color = colors.accentText)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text("Cancel", style = bodyFont(14f), color = colors.textSecondary)
            }
        },
    )
}

/**
 * Formats an hour/minute pair with the device's chosen 12-hour or 24-hour
 * clock. The stored value stays "HH:mm"; only the display changes.
 */
fun formatDeviceTime(context: Context, hour: Int, minute: Int): String {
    val calendar = Calendar.getInstance().apply {
        set(Calendar.HOUR_OF_DAY, hour.coerceIn(0, 23))
        set(Calendar.MINUTE, minute.coerceIn(0, 59))
        set(Calendar.SECOND, 0)
    }
    return DateFormat.getTimeFormat(context).format(calendar.time)
}
