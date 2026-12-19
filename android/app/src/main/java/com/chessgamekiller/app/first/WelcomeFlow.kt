package com.chessgamekiller.app.first

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Appearance
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.learn.Segments
import com.chessgamekiller.app.ui.ChessBoard
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.TiltedBoard
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.chess.Position

/**
 * The first run (Onboarding/WelcomeFlow.swift): four short pages. What the app is, how much chess
 * you've played, how you like your board, and the rules that cost something. The last page starts
 * the first game. Under a minute, and Skip is always there.
 *
 * [canStartGame] is false when the pages are replayed from How it works with nothing to start.
 * [finish] is called once, after the answers are saved: true to start the first game now, and the
 * rival to start it against.
 */
@Composable
fun WelcomeFlow(canStartGame: Boolean = true, finish: (play: Boolean, rival: Rival) -> Unit) {
    // The answer a replay (Settings › How it works) started from; null the first time.
    val firstRun = remember { !Progress.welcomeSeen }
    val replaying = remember { if (Progress.welcomeSeen) Experience.named(Progress.experience) else null }
    /** A level was tapped on these pages. */
    var touched by rememberSaveable { mutableStateOf(false) }
    var page by rememberSaveable { mutableStateOf(0) }
    var forward by remember { mutableStateOf(true) }
    var answer by rememberSaveable { mutableStateOf(replaying ?: Experience.NEW) }
    val last = page == Welcome.PAGES - 1

    fun done(play: Boolean) {
        Welcome.finish(answer, replaying, firstRun, touched)
        finish(play, answer.rival)
    }
    // Back steps a page back. On the first page of the very first open it is left to Android
    // (the app closes and the welcome shows again next time): it never skips the welcome for good.
    BackHandler(enabled = page > 0 || !firstRun) { if (page > 0) { forward = false; page -= 1 } else done(play = false) }

    Column(
        Modifier.fillMaxSize().background(Palette.night).pointerInput(Unit) { detectTapGestures { } }
            .statusBarsPadding().navigationBarsPadding().padding(horizontal = 24.dp).padding(bottom = 12.dp).testTag("welcome-flow"),
    ) {
        // Back on the left once there is a page behind; Skip on the right until the last page.
        Row(Modifier.fillMaxWidth().height(48.dp), verticalAlignment = Alignment.CenterVertically) {
            if (page > 0) {
                Box(
                    Modifier.size(44.dp).clip(CircleShape).clickable(onClickLabel = "Back") { forward = false; page -= 1 }.testTag("welcome-back"),
                    contentAlignment = Alignment.Center,
                ) { Text("‹", style = Type.title.copy(fontSize = 26.sp, color = Palette.inkSoft)) }
            }
            Spacer(Modifier.weight(1f))
            if (!last) {
                Box(
                    Modifier.clip(RoundedCornerShape(12.dp)).clickable { done(play = false) }.padding(horizontal = 10.dp, vertical = 12.dp).testTag("welcome-skip"),
                ) { Text("Skip", style = Type.button.copy(fontSize = 15.sp, color = Palette.inkSoft)) }
            }
        }

        AnimatedContent(
            targetState = page,
            // Pages come in from the side you are heading to: Back slides the way you came.
            transitionSpec = {
                val way = if (forward) 1 else -1
                (slideInHorizontally { it / 3 * way } + fadeIn()) togetherWith (slideOutHorizontally { -it / 3 * way } + fadeOut())
            },
            modifier = Modifier.weight(1f).fillMaxWidth(),
            label = "welcome",
        ) { shown ->
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.Center) {
                when (shown) {
                    0 -> Hello()
                    1 -> ExperiencePage(answer) { answer = it; touched = true }
                    2 -> LookPage()
                    else -> RulesPage()
                }
            }
        }

        Row(
            Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 18.dp).testTag("welcome-dots"),
            horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically,
        ) {
            for (index in 0 until Welcome.PAGES) {
                Box(
                    Modifier.padding(horizontal = 3.5.dp).size(width = if (index == page) 18.dp else 6.dp, height = 6.dp).clip(CircleShape)
                        .background(if (index == page) Palette.gold else Palette.ink.copy(alpha = 0.22f)),
                )
            }
        }
        GoldButton(
            when {
                !last -> "Continue"
                canStartGame -> "Play ${answer.rival.title.replaceFirstChar { it.lowercase() }}"
                else -> "Done"
            },
            modifier = Modifier.fillMaxWidth().testTag("welcome-next"),
        ) {
            if (last) done(play = canStartGame) else { forward = true; page += 1 }
        }
        if (last && canStartGame) {
            Box(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable { done(play = false) }.padding(vertical = 12.dp).testTag("welcome-look-around"),
                contentAlignment = Alignment.Center,
            ) { Text("Look around first", style = Type.button.copy(fontSize = 14.sp, color = Palette.inkSoft)) }
        }
    }
}

@Composable
private fun Heading(title: String, subtitle: String? = null) {
    Column(Modifier.fillMaxWidth().padding(bottom = 22.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, style = Type.title.copy(fontSize = 30.sp, lineHeight = 36.sp), modifier = Modifier.testTag("welcome-title"))
        if (subtitle != null) Text(subtitle, style = Type.body.copy(fontSize = 15.sp, lineHeight = 21.sp, color = Palette.inkSoft))
    }
}

@Composable
private fun Hello() {
    Heading("Chess, with a coach beside you")
    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
        HelloRow("♞", "Play", "Six computer rivals, from first moves to grandmaster.")
        HelloRow("✦", "Learn", "Leo grades every move and shows you a better one.")
        HelloRow("♜", "Grow", "Your pieces remember every game, earn experience and get names.")
    }
}

@Composable
private fun HelloRow(mark: String, title: String, text: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier.size(46.dp).clip(CircleShape).background(Palette.gold.copy(alpha = 0.16f)).border(0.75.dp, Palette.gold.copy(alpha = 0.5f), CircleShape),
            contentAlignment = Alignment.Center,
        ) { Text(mark, fontSize = 21.sp, color = Palette.gold) }
        Column(Modifier.padding(start = 14.dp).weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = Type.heading.copy(fontSize = 18.sp))
            Text(text, style = Type.body.copy(fontSize = 14.5.sp, lineHeight = 20.sp, color = Palette.inkSoft))
        }
    }
}

@Composable
private fun ExperiencePage(answer: Experience, pick: (Experience) -> Unit) {
    Heading("How much chess have you played?", "This picks your first rival. You can change it before any game.")
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        for (level in Experience.entries) {
            val on = level == answer
            val shape = RoundedCornerShape(18.dp)
            Row(
                Modifier.fillMaxWidth().clip(shape).background(if (on) Palette.gold.copy(alpha = 0.14f) else Palette.card)
                    .border(if (on) 1.5.dp else 0.75.dp, if (on) Palette.gold else Palette.line, shape)
                    .clickable { pick(level) }.padding(horizontal = 16.dp, vertical = 13.dp).testTag("welcome-level-${level.name.lowercase()}"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(level.title, style = Type.heading.copy(fontSize = 17.sp))
                    Text(level.detail, style = Type.small.copy(fontSize = 13.sp, lineHeight = 18.sp))
                }
                Text(if (on) "●" else "○", fontSize = 18.sp, color = if (on) Palette.gold else Palette.inkFaint, modifier = Modifier.padding(start = 10.dp))
            }
        }
    }
}

/**
 * The iPhone picks one of three board looks here. This phone has one stone board in two lights
 * and two views, so the page picks those: the board shown is the one every game will be played on.
 */
@Composable
private fun LookPage() {
    Heading("Pick your board", "Pieces and more wait in Settings.")
    val start = remember { Position.start() }
    // Each board keeps its own shape: the flat one square, the 3D one as its picture was drawn.
    val board = Modifier.clip(RoundedCornerShape(12.dp))
    Box(Modifier.fillMaxWidth().testTag("welcome-board")) {
        if (Progress.tilted) TiltedBoard(start, board, interactive = false)
        else ChessBoard(start, board, interactive = false, tagged = false)
    }
    Spacer(Modifier.height(16.dp))
    Segments(listOf(true to "3D", false to "Flat"), Progress.tilted, "welcome-view", key = { if (it) "3d" else "flat" }) { Progress.chooseTilted(it) }
    Spacer(Modifier.height(10.dp))
    Segments(
        listOf(Appearance.DARK to "Dark", Appearance.LIGHT to "Light", Appearance.SYSTEM to "Automatic"), Progress.appearance, "welcome-tone",
        key = { it.name.lowercase() },
    ) { Progress.chooseAppearance(it) }
}

@Composable
private fun RulesPage() {
    Heading("Two things to know", "Before they cost you anything.")
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        for (rule in HouseRule.entries) RuleRow(rule)
    }
    Text(
        "All of this is in Settings under How it works.", style = Type.small.copy(fontSize = 13.sp),
        modifier = Modifier.padding(top = 18.dp),
    )
}

/** One rule on a card: its mark, its name and what it costs. Shared with How it works. */
@Composable
fun RuleRow(rule: HouseRule, modifier: Modifier = Modifier) {
    Row(modifier.fillMaxWidth().card(padding = 16.dp, radius = 18.dp).testTag("rule-${rule.name.lowercase()}"), verticalAlignment = Alignment.Top) {
        Text(rule.mark, fontSize = 20.sp, color = Palette.gold, modifier = Modifier.width(30.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(rule.title, style = Type.body.copy(fontSize = 16.sp, fontWeight = FontWeight.SemiBold))
            Text(rule.text, style = Type.small.copy(fontSize = 13.5.sp, lineHeight = 19.sp))
        }
    }
}
