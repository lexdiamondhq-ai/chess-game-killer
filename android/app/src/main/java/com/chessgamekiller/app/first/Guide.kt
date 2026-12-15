package com.chessgamekiller.app.first

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.home.Page
import com.chessgamekiller.app.show.Show
import com.chessgamekiller.app.ui.Films
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.SectionTitle
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card

/** A gesture nothing on screen names (Onboarding/GuideView.swift). Turning the phone sideways is the iPhone's alone. */
private enum class Gesture(val mark: String, val title: String, val text: String) {
    COACH("◎", "Tap the circle for the coach", "During a game it opens Leo: the grade of your last move, better moves, Undo and Resign."),
    KNIGHT("♞", "Tap the gold knight to play", "It opens four doors: Training, Today's Move, Puzzles and A friend."),
    CARRY("☝", "Carry a piece, or tap it", "Hold a piece and slide it to its square, or tap it and then tap where it goes."),
}

/**
 * How it works: the gestures nothing on screen names, the rules that cost something, and the
 * welcome again. Opened from Settings.
 */
@Composable
fun GuidePage(onDone: () -> Unit, onReplayWelcome: () -> Unit) {
    val context = LocalContext.current
    var tipsBack by remember { mutableStateOf(false) }
    Page("How it works", "guide-page", onDone = onDone, doneTag = "guide-done") {
        SectionTitle("Gestures")
        Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 4.dp)) {
            Gesture.entries.forEachIndexed { index, gesture ->
                if (index > 0) Line()
                Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 13.dp).testTag("gesture-${gesture.name.lowercase()}"), verticalAlignment = Alignment.Top) {
                    Text(gesture.mark, fontSize = 18.sp, color = Palette.gold, modifier = Modifier.width(30.dp))
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(gesture.title, style = Type.body.copy(fontWeight = FontWeight.SemiBold))
                        Text(gesture.text, style = Type.small.copy(fontSize = 13.sp, lineHeight = 18.sp))
                    }
                }
            }
        }
        SectionTitle("The rules that cost something")
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (rule in HouseRule.entries) RuleRow(rule)
        }
        SectionTitle("Again")
        Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 4.dp)) {
            Action(if (tipsBack) "Tips will show again" else "Show tips again", "guide-tips", on = !tipsBack) { TipBook.resetAll(); tipsBack = true }
            Line()
            Action("Replay the welcome", "guide-welcome", onClick = onReplayWelcome)
            if (Films.has(context, "intro-film")) {
                Line()
                Action("Watch the intro", "guide-intro") { Show.again(context, "intro-film") }
            }
        }
    }
}

@Composable
private fun Line() = Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(0.7.dp).background(Palette.line))

@Composable
private fun Action(title: String, tag: String, on: Boolean = true, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable(enabled = on, onClick = onClick).padding(horizontal = 14.dp, vertical = 14.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, style = Type.body.copy(fontWeight = FontWeight.SemiBold, color = if (on) Palette.ink else Palette.inkSoft), modifier = Modifier.weight(1f))
        if (on) Text("›", style = Type.body.copy(color = Palette.gold, fontSize = 18.sp))
    }
}
