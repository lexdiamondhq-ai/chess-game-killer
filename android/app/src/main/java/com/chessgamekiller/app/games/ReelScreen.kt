package com.chessgamekiller.app.games

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.game.Grade
import com.chessgamekiller.app.game.gradeColor
import com.chessgamekiller.app.ui.BoardArrow
import com.chessgamekiller.app.ui.ChessBoard
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position

/**
 * The highlight reel (Reel/HighlightReelView.swift): Leo's short story of a finished game. The
 * opening card, then each moment (the move's arrow, then the move itself and what it did to the
 * game), then how it ended. It plays by itself; the buttons close it or play it again.
 */
@Composable
fun ReelScreen(reel: GameReel, onClose: () -> Unit) {
    BackHandler(onBack = onClose)
    var run by remember { mutableStateOf(0) }
    var time by remember { mutableStateOf(0.0) }
    LaunchedEffect(run) {
        time = 0.0
        val start = withFrameNanos { it }
        while (time < reel.length) {
            val now = withFrameNanos { it }
            time = ((now - start) / 1e9).coerceIn(0.0, reel.length)
        }
    }
    val scene = reel.scene(time)

    // Solid and touch-tight: the finished game sits underneath.
    Column(Modifier.fillMaxSize().background(Palette.night).pointerInput(Unit) { detectTapGestures { } }.statusBarsPadding().navigationBarsPadding().testTag("reel")) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            RoundIcon("✕", "Close", "reel-close", onClose)
            Text(
                "BEAUTY OF CHESS", style = Type.label.copy(fontSize = 12.sp), textAlign = TextAlign.Center, maxLines = 1,
                modifier = Modifier.weight(1f),
            )
            RoundIcon("↻", "Play again", "reel-again") { run += 1 }
        }
        // How far along the reel is.
        Box(Modifier.fillMaxWidth().padding(horizontal = 20.dp).height(3.dp).clip(CircleShape).background(Palette.line)) {
            Box(Modifier.fillMaxWidth((time / reel.length).toFloat().coerceIn(0f, 1f)).fillMaxHeight().background(Palette.gold))
        }
        Box(Modifier.weight(1f).fillMaxWidth().padding(horizontal = 20.dp), contentAlignment = Alignment.Center) {
            when (scene) {
                is ReelScene.Intro -> Intro(reel, scene.progress)
                is ReelScene.Highlight -> Highlight(reel, reel.highlights[scene.index], scene.time)
                is ReelScene.Outro -> Outro(reel, scene.progress)
            }
        }
    }
}

@Composable
private fun RoundIcon(glyph: String, label: String, tag: String, onClick: () -> Unit) {
    Box(
        Modifier.size(48.dp).clip(CircleShape).clickable(onClickLabel = label, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) { Text(glyph, fontSize = 19.sp, color = Palette.inkSoft) }
}

@Composable
private fun Intro(reel: GameReel, progress: Double) {
    val shown = (progress * 3).coerceIn(0.0, 1.0).toFloat()
    Column(
        Modifier.fillMaxWidth().graphicsLayer { alpha = shown; scaleX = 0.92f + 0.08f * shown; scaleY = 0.92f + 0.08f * shown }.testTag("reel-intro"),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        Text("${reel.player} vs ${reel.opponent}", style = Type.title.copy(fontSize = 32.sp, lineHeight = 38.sp), textAlign = TextAlign.Center)
        ResultBadge(reel.result)
        Row(horizontalArrangement = Arrangement.spacedBy(22.dp)) {
            reel.accuracy?.let { Stat("$it%", "accuracy") }
            // A zero says nothing, so it isn't shown.
            if (reel.moveCount > 0) Stat("${reel.moveCount}", if (reel.moveCount == 1) "move" else "moves")
            if (reel.highlights.isNotEmpty()) Stat("${reel.highlights.size}", if (reel.highlights.size == 1) "highlight" else "highlights")
        }
    }
}

@Composable
private fun Highlight(reel: GameReel, highlight: ReelHighlight, t: Double) {
    val moment = highlight.moment
    val landed = t >= GameReel.MOVE_LANDS_AT
    val ink = gradeColor(moment.grade)
    val move = remember(moment.uci) { Move.fromUci(moment.uci) }
    val position = remember(moment.ply, landed) { Position.fromFen(if (landed) moment.fenAfter else moment.fenBefore) ?: Position.start() }
    Column(
        Modifier.fillMaxWidth().graphicsLayer { alpha = (t / 0.35).coerceIn(0.0, 1.0).toFloat() }.testTag("reel-highlight"),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                highlight.kind.title.uppercase(), maxLines = 1,
                style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.5.sp, color = ink),
                modifier = Modifier.clip(CircleShape).background(ink.copy(alpha = 0.22f)).padding(horizontal = 12.dp, vertical = 6.dp).testTag("reel-kind"),
            )
            Spacer(Modifier.weight(1f))
            Text("Move ${(moment.ply + 1) / 2}", style = Type.small.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold), maxLines = 1)
        }
        ChessBoard(
            position, Modifier.fillMaxWidth().aspectRatio(1f).clip(RoundedCornerShape(10.dp)), flipped = !reel.playerIsWhite,
            lastMove = if (landed) move else null,
            // First the arrow says what is coming, then the move lands.
            arrows = if (!landed && move != null) listOf(BoardArrow(move.from, move.to, if (moment.isSlip) BoardArrow.Tone.BAD else BoardArrow.Tone.GOOD)) else emptyList(),
            interactive = false, coordinates = false, tagged = false,
        )
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                moment.san + glyph(moment.grade), maxLines = 1, overflow = TextOverflow.Ellipsis,
                style = Type.title.copy(fontSize = 36.sp, fontWeight = FontWeight.Bold, color = if (landed) ink else Palette.ink),
                modifier = Modifier.weight(1f).testTag("reel-move"),
            )
            ChancesBar(if (landed) moment.after else moment.before, Modifier.width(120.dp).height(10.dp))
        }
        Text(
            highlight.kind.line, style = Type.body.copy(fontSize = 18.sp, lineHeight = 24.sp, fontWeight = FontWeight.SemiBold),
            textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().testTag("reel-line"),
        )
        if (highlight.kind == ReelKind.BLUNDER && moment.best != null && landed) {
            Text(
                "${moment.best} was the move.", style = Type.small.copy(fontSize = 15.sp), textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().testTag("reel-best"),
            )
        }
    }
}

@Composable
private fun Outro(reel: GameReel, progress: Double) {
    val position = remember(reel.finalFen) { Position.fromFen(reel.finalFen) ?: Position.start() }
    Column(
        Modifier.fillMaxWidth().graphicsLayer { alpha = (progress * 4).coerceIn(0.0, 1.0).toFloat() }.testTag("reel-outro"),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        ChessBoard(
            position, Modifier.size(260.dp).clip(RoundedCornerShape(10.dp)), flipped = !reel.playerIsWhite,
            interactive = false, coordinates = false, tagged = false,
        )
        ResultBadge(reel.result)
        Text(reel.endLine, style = Type.body.copy(fontSize = 19.sp, lineHeight = 25.sp, fontWeight = FontWeight.SemiBold), textAlign = TextAlign.Center, modifier = Modifier.testTag("reel-end-line"))
        Text("Coached by Leo · Beauty of Chess", style = Type.small.copy(fontSize = 14.sp))
    }
}

/** The result as it is for you: gold for a win, quiet otherwise. */
@Composable
private fun ResultBadge(result: GameResult) {
    val (text, color) = when (result) {
        GameResult.WIN -> "WIN" to Palette.gold
        GameResult.LOSS -> "LOSS" to Palette.inkSoft
        else -> "DRAW" to Palette.inkSoft
    }
    Text(
        text, style = Type.button.copy(fontSize = 21.sp, fontWeight = FontWeight.Black, letterSpacing = 4.sp, color = color), maxLines = 1,
        modifier = Modifier.clip(CircleShape).background(color.copy(alpha = 0.2f)).border(1.5.dp, color.copy(alpha = 0.7f), CircleShape)
            .padding(horizontal = 22.dp, vertical = 8.dp).testTag("reel-result"),
    )
}

@Composable
private fun Stat(value: String, label: String) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(value, style = Type.heading.copy(fontSize = 25.sp, fontWeight = FontWeight.Bold), maxLines = 1)
        Text(label, style = Type.small.copy(fontSize = 13.sp), maxLines = 1)
    }
}

/** Winning chances for you, -1 to 1, as a short bar: gold is your share. */
@Composable
private fun ChancesBar(chances: Double, modifier: Modifier = Modifier) {
    val share = ((chances + 1) / 2).coerceIn(0.04, 0.96).toFloat()
    Box(modifier.clip(CircleShape).background(Palette.ink.copy(alpha = 0.16f))) {
        Box(Modifier.fillMaxWidth(share).fillMaxHeight().background(Palette.gold))
    }
}

private fun glyph(grade: Grade): String = when (grade) {
    Grade.BEST, Grade.CHECKMATE, Grade.EXCELLENT -> "!"
    Grade.INACCURACY -> "?!"
    Grade.MISTAKE -> "?"
    Grade.BLUNDER -> "??"
    Grade.GOOD -> ""
}
