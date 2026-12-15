package com.chessgamekiller.app.first

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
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
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.show.UnderTest
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.Type
import kotlinx.coroutines.delay

/** A one-line tip, shown once, the first time a hidden gesture or a rule would help (Onboarding/Tips.swift). */
enum class Tip(val mark: String, val text: String) {
    /** After your first move: what the circle is. */
    COACH("◎", "Tap the circle for your coach: grades, better moves and undo."),
    /** Right after the first Undo in a game against a rival. */
    UNDO("✋", "Undo counts as help: this game now earns your pieces half the XP."),
    /** On Home, once a game has been played: the bar's two gold buttons. */
    SHORTCUTS("♞", "Tap Analyze to scan a board. Tap the gold knight for Training and more."),
}

/** Which tips have been shown. Each is shown once; How it works can bring them all back. */
object TipBook {
    private var prefs: SharedPreferences? = null

    var seen by mutableStateOf(setOf<String>())
        private set

    /** The tap tests show no tips unless they pose one. */
    var posed by mutableStateOf<Tip?>(null)
        private set

    fun load(context: Context) {
        val store = context.applicationContext.getSharedPreferences("tips", Context.MODE_PRIVATE)
        prefs = store
        seen = store.getStringSet("seen", emptySet()).orEmpty().toSet()
    }

    fun pose(tip: Tip?) { posed = tip }

    fun canShow(tip: Tip): Boolean = !UnderTest.on && tip.name !in seen

    fun markSeen(tip: Tip) {
        seen = seen + tip.name
        prefs?.edit()?.putStringSet("seen", seen)?.apply()
    }

    fun resetAll() {
        seen = emptySet()
        prefs?.edit()?.remove("seen")?.apply()
    }

    /** The tip a moment in a game calls for, if any: the rule first, then the gesture. */
    fun next(playerMoves: Int, justUndid: Boolean): Tip? = next(playerMoves, justUndid, ::canShow)

    /** The same choice with the "may it show" question handed in, so it can be tested without a phone. */
    fun next(playerMoves: Int, justUndid: Boolean, canShow: (Tip) -> Boolean): Tip? =
        listOfNotNull(Tip.UNDO.takeIf { justUndid }, Tip.COACH.takeIf { playerMoves >= 1 }).firstOrNull(canShow)
}

/** One tip on a slim line: its mark in gold, one sentence, and a close mark. Tap it anywhere to put it away. */
@Composable
fun TipBanner(tip: Tip, modifier: Modifier = Modifier, close: () -> Unit) {
    val shape = RoundedCornerShape(18.dp)
    Row(
        modifier.fillMaxWidth().clip(shape).background(Palette.card).border(0.75.dp, Palette.gold.copy(alpha = 0.45f), shape)
            .clickable(onClickLabel = "Dismisses the tip", onClick = close)
            .padding(horizontal = 14.dp, vertical = 11.dp)
            .semantics { contentDescription = "Tip. ${tip.text}" }
            .testTag("tip-${tip.name.lowercase()}"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(tip.mark, fontSize = 16.sp, color = Palette.gold, modifier = Modifier.width(24.dp))
        Text(tip.text, style = Type.small.copy(fontSize = 13.sp, lineHeight = 18.sp, fontWeight = FontWeight.SemiBold, color = Palette.ink), modifier = Modifier.weight(1f))
        Spacer(Modifier.width(8.dp))
        Text("✕", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Palette.inkSoft)
    }
}

/**
 * The game screen's tips: at most one at a time, the first time each would help. Each goes after
 * seven seconds, or when tapped, and never comes back (TipBanner.swift, GameTips).
 *
 * [playerMoves] is how many moves you have made in this game, [undos] how many times you took one
 * back, and [blocked] is true while something else has the spot (the open coach, a finished game).
 */
@Composable
fun GameTips(playerMoves: Int, undos: Int, blocked: Boolean, modifier: Modifier = Modifier) {
    var shown by remember { mutableStateOf<Tip?>(null) }
    var toldUndos by remember { mutableStateOf(undos) }
    LaunchedEffect(playerMoves, undos, blocked) {
        if (shown != null || blocked) return@LaunchedEffect
        val justUndid = undos > toldUndos
        toldUndos = undos
        val tip = TipBook.next(playerMoves, justUndid) ?: return@LaunchedEffect
        TipBook.markSeen(tip)
        shown = tip
    }
    LaunchedEffect(shown) {
        if (shown == null) return@LaunchedEffect
        delay(7000)
        shown = null
    }
    val tip = TipBook.posed ?: shown
    AnimatedVisibility(
        tip != null && !blocked, modifier = modifier,
        enter = fadeIn() + expandVertically(), exit = fadeOut() + shrinkVertically(),
    ) {
        // The last tip stays drawn while it folds away.
        val drawn = remember { mutableStateOf(tip) }
        if (tip != null) drawn.value = tip
        drawn.value?.let { TipBanner(it, Modifier.padding(horizontal = 14.dp).padding(top = 10.dp)) { TipBook.pose(null); shown = null } }
    }
}

/** Home's one tip, once a game has been played: what the bar's two gold buttons do. */
@Composable
fun HomeTip(games: Int, modifier: Modifier = Modifier) {
    var shown by remember { mutableStateOf(false) }
    LaunchedEffect(games) {
        if (games < 1 || !TipBook.canShow(Tip.SHORTCUTS)) return@LaunchedEffect
        TipBook.markSeen(Tip.SHORTCUTS)
        shown = true
        delay(7000)
        shown = false
    }
    AnimatedVisibility(shown || TipBook.posed == Tip.SHORTCUTS, modifier = modifier, enter = fadeIn(), exit = fadeOut()) {
        TipBanner(Tip.SHORTCUTS, Modifier.padding(horizontal = 14.dp)) { TipBook.pose(null); shown = false }
    }
}
