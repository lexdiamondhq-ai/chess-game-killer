package com.chessgamekiller.app

import android.content.Context
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.window.DialogProperties
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.Type

/**
 * The one-time notice before something of the player's goes to an AI company: a board photo (the
 * scan), what they tell Leo (Talk it through), or a whole game (Leo's review). It says in plain
 * words what is sent, to whom and why, and waits for Agree. The yes is remembered per feature on
 * this phone; "Not now" leaves the feature unused, and the notice comes back the next time.
 * The same words as the iPhone's (Privacy/AINotice.swift).
 */
enum class AiNotice(val key: String, val title: String, val message: String) {
    SCAN(
        "scan", "Before your first scan",
        "Your board picture is sent to our server and on to Anthropic, an AI company, to read the pieces from it. " +
            "Where it was taken is removed first. The picture is not stored, and it is not used to train AI.",
    ),
    TALK(
        "talk", "Before you talk it through",
        "What you say or type, and the position on the board, are sent to our server and on to Anthropic, an AI company, to write Leo's answer. " +
            "It is not used to train AI. Leo's answer (not your words) goes to ElevenLabs to be spoken aloud.",
    ),
    REVIEW(
        "review", "Before your first review",
        "This game's moves and ratings are sent to our server and on to Anthropic, an AI company, to write the review. " +
            "No person's name is sent, and nothing is used to train AI. The review's words go to ElevenLabs to be spoken in Leo's voice.",
    ),
}

/** Where each yes is remembered. Read straight from the phone each time, so nothing needs loading first. */
object AiNotices {
    private fun prefs(context: Context) = context.getSharedPreferences("aiNotice", Context.MODE_PRIVATE)

    fun isAgreed(context: Context, notice: AiNotice): Boolean = prefs(context).getBoolean(notice.key, false)

    fun agree(context: Context, notice: AiNotice) {
        prefs(context).edit().putBoolean(notice.key, true).apply()
    }
}

/** The notice itself. It can't be tapped away: the answer is Agree (remembered) or Not now. */
@Composable
fun AiNoticeDialog(notice: AiNotice, onAgree: () -> Unit, onNotNow: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    AlertDialog(
        onDismissRequest = onNotNow,
        properties = DialogProperties(dismissOnBackPress = true, dismissOnClickOutside = false),
        containerColor = Palette.card,
        title = { Text(notice.title, style = Type.heading) },
        text = { Text(notice.message + "\n\nThe privacy policy in Settings has the details.", style = Type.body, modifier = Modifier.testTag("ai-notice-${notice.key}")) },
        confirmButton = {
            GoldButton("Agree", modifier = Modifier.testTag("ai-notice-agree")) {
                AiNotices.agree(context, notice)
                onAgree()
            }
        },
        dismissButton = { QuietButton("Not now", modifier = Modifier.testTag("ai-notice-not-now")) { onNotNow() } },
    )
}
