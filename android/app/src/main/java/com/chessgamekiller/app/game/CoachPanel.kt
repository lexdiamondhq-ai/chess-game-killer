package com.chessgamekiller.app.game

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.Forum
import androidx.compose.material.icons.filled.Lightbulb
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.filled.ThumbUp
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.engine.Eval
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.RivalFrame
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.chess.Move

/** One of Leo's picks for your move: the move, how it is written, and its score for you. */
data class Pick(val move: Move, val san: String, val eval: Eval)

/** The sentence the open coach says about a move, as the iPhone words it (MoveReview.detail). */
val Verdict.detail: String get() {
    val better = best ?: "another move"
    return when (grade) {
        Grade.CHECKMATE -> "$played ends it."
        Grade.BEST -> "$played is the engine's first choice."
        Grade.EXCELLENT -> "$played is nearly as strong as $better."
        Grade.GOOD -> "$played is fine. $better was a little stronger."
        Grade.INACCURACY -> "$played gives a little back. $better was better."
        Grade.MISTAKE -> "$played loses ground. $better was much better."
        Grade.BLUNDER -> "$played gives away a lot. $better was the move."
    }
}

/** A grade's mark, as the iPhone draws it: a crown, a star, a thumb, a tick, or ?!, ? and ??. */
@Composable
fun GradeMark(grade: Grade, tint: Color, size: Int = 22) {
    val icon: ImageVector? = when (grade) {
        Grade.BEST -> Icons.Filled.Star
        Grade.EXCELLENT -> Icons.Filled.ThumbUp
        Grade.GOOD -> Icons.Filled.Check
        else -> null
    }
    if (icon != null) Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(size.dp))
    else Text(
        when (grade) { Grade.CHECKMATE -> "♛"; Grade.INACCURACY -> "?!"; Grade.MISTAKE -> "?"; else -> "??" },
        style = Type.title.copy(fontSize = size.sp, fontWeight = FontWeight.Black, color = tint),
        maxLines = 1,
    )
}

/**
 * The coach, open in the dock (the iPhone's CoachOrb, expanded): what Leo thinks of your last
 * move and the score, Leo's picks for this one behind a button, and Talk it through, Analyze and
 * Resign. The talk box itself is [talk], shown once Talk it through is pressed.
 */
@Composable
fun CoachPanel(
    rival: Rival,
    thinking: Boolean,
    /** Your newest move is still being read. */
    reading: Boolean,
    last: Verdict?,
    /** The score for you, when the engine has one. */
    score: Eval?,
    picksOn: Boolean,
    /** Null while the engine is still looking. */
    picks: List<Pick>?,
    talking: Boolean,
    canResign: Boolean,
    onPeek: (Verdict) -> Unit,
    onShowPicks: () -> Unit,
    onPoint: (Pick) -> Unit,
    onPlay: (Pick) -> Unit,
    onTalk: () -> Unit,
    onAnalyze: () -> Unit,
    onResign: () -> Unit,
    modifier: Modifier = Modifier,
    talk: @Composable () -> Unit,
) {
    Column(modifier.fillMaxWidth().testTag("coach-panel"), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        // What Leo has to say right now.
        Row(Modifier.fillMaxWidth().defaultMinSize(minHeight = 44.dp), verticalAlignment = Alignment.CenterVertically) {
            when {
                thinking -> {
                    RivalFrame(rival, 40.dp)
                    Words("${rival.title} is thinking", if (reading) "Your grade comes right after the reply." else null, Palette.ink)
                }
                reading -> {
                    LeoBadge()
                    Words("Leo", "Your grade is on its way.", Palette.ink)
                }
                last != null -> {
                    val color = gradeColor(last.grade)
                    Box(Modifier.size(38.dp).clip(CircleShape).background(color), contentAlignment = Alignment.Center) {
                        GradeMark(last.grade, Color.Black.copy(alpha = 0.8f), size = 17)
                    }
                    Words(last.grade.title, last.detail, color)
                    if (last.grade.isSlip && last.bestUci != null) {
                        Box(
                            Modifier.size(40.dp).clip(CircleShape).clickable(onClickLabel = "Show the better move") { onPeek(last) }.testTag("coach-peek"),
                            contentAlignment = Alignment.Center,
                        ) { Icon(Icons.Filled.Visibility, contentDescription = "Show the better move", tint = Palette.ink.copy(alpha = 0.6f), modifier = Modifier.size(19.dp)) }
                    }
                }
                else -> {
                    LeoBadge()
                    Words("Leo", "Play a move and I'll tell you how it was.", Palette.ink)
                }
            }
            if (score != null && !thinking) {
                val color = last?.takeIf { !reading }?.let { gradeColor(it.grade) } ?: Palette.gold
                Text(
                    score.label(),
                    style = Type.button.copy(fontSize = 14.sp, fontWeight = FontWeight.Bold, color = color, fontFeatureSettings = "tnum"),
                    maxLines = 1,
                    modifier = Modifier
                        .padding(start = 6.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .background(color.copy(alpha = 0.18f))
                        .padding(horizontal = 10.dp, vertical = 5.dp)
                        .semantics { contentDescription = "Score ${score.label()} for you" }
                        .testTag("coach-score"),
                )
            }
        }

        // Leo's picks: asked for, never pushed. The Ashen King allows none.
        if (rival.allowsHelp) {
            if (!picksOn) {
                Row(
                    Modifier
                        .clip(RoundedCornerShape(10.dp))
                        .clickable(onClick = onShowPicks)
                        .defaultMinSize(minHeight = 40.dp)
                        .padding(horizontal = 4.dp)
                        .testTag("coach-show-picks"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Filled.Lightbulb, contentDescription = null, tint = Palette.gold, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("Show Leo's picks", style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Palette.gold))
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.testTag("coach-picks")) {
                    Text("Leo's picks", style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Palette.inkSoft))
                    when {
                        picks == null -> Text(
                            if (thinking) "Waiting for ${rival.title}…" else "Thinking…",
                            style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Palette.inkSoft),
                            modifier = Modifier.defaultMinSize(minHeight = 36.dp).padding(top = 8.dp),
                        )
                        picks.isEmpty() -> Text(
                            "No picks right now.",
                            style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Palette.inkSoft),
                            modifier = Modifier.defaultMinSize(minHeight = 36.dp).padding(top = 8.dp),
                        )
                        // Runner-up in the coach (You > Settings): off, only the best move is listed.
                        else -> picks.take(if (com.chessgamekiller.app.Progress.runnerUp) picks.size else 1).forEachIndexed { rank, pick -> PickRow(pick, rank, onPoint = { onPoint(pick) }, onPlay = { onPlay(pick) }) }
                    }
                }
            }
        }

        if (talking && rival.allowsHelp) talk()

        Row(Modifier.fillMaxWidth().padding(top = 2.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            // The Ashen King allows no help of any kind: no Talk it through either.
            if (rival.allowsHelp) PanelAction("Talk it through", Icons.Filled.Forum, on = talking, modifier = Modifier.weight(1f).testTag("coach-talk"), onClick = onTalk)
            PanelAction("Analyze", Icons.Filled.Search, modifier = Modifier.weight(1f).testTag("coach-analyze"), enabled = rival.allowsHelp, onClick = onAnalyze)
            PanelAction("Resign", Icons.Filled.Flag, modifier = Modifier.weight(1f).testTag("coach-resign"), enabled = canResign, onClick = onResign)
        }
    }
}

@Composable
private fun LeoBadge() {
    Box(
        Modifier.size(40.dp).clip(CircleShape).background(Palette.gold.copy(alpha = 0.16f)),
        contentAlignment = Alignment.Center,
    ) { Icon(Icons.Filled.AutoAwesome, contentDescription = null, tint = Palette.gold, modifier = Modifier.size(20.dp)) }
}

@Composable
private fun androidx.compose.foundation.layout.RowScope.Words(title: String, detail: String?, color: Color) {
    Column(Modifier.weight(1f).padding(start = 12.dp, end = 4.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(title, style = Type.button.copy(fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = color), maxLines = 1, modifier = Modifier.testTag("coach-title"))
        if (detail != null) Text(detail, style = Type.small.copy(fontSize = 13.5.sp, lineHeight = 18.sp, color = Palette.inkSoft), modifier = Modifier.testTag("coach-detail"))
    }
}

/**
 * One of Leo's picks: the move, Best or Runner-up, its score for you, and a button that plays
 * it. A tap on the row itself only points at the move on the board.
 */
@Composable
private fun PickRow(pick: Pick, rank: Int, onPoint: () -> Unit, onPlay: () -> Unit) {
    val best = rank == 0
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(13.dp))
            .background(Palette.ink.copy(alpha = if (Palette.dark) 0.05f else 0.04f))
            .padding(end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier.weight(1f).clickable(onClickLabel = "Show ${pick.san}", onClick = onPoint).defaultMinSize(minHeight = 42.dp).padding(start = 12.dp).testTag("coach-pick-$rank"),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(10.dp).clip(CircleShape).background(if (best) Palette.gold else Palette.inkFaint))
            Spacer(Modifier.width(10.dp))
            Text(pick.san, style = Type.body.copy(fontWeight = FontWeight.Bold, color = Palette.ink), maxLines = 1, modifier = Modifier.defaultMinSize(minWidth = 46.dp))
            Spacer(Modifier.width(8.dp))
            Text(if (best) "Best" else "Runner-up", style = Type.small.copy(fontSize = 13.sp, color = Palette.inkSoft), maxLines = 1)
            Spacer(Modifier.weight(1f))
            Text(
                pick.eval.label(),
                style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.Bold, color = if (best) Palette.gold else Palette.inkSoft, fontFeatureSettings = "tnum"),
                maxLines = 1,
            )
            Spacer(Modifier.width(6.dp))
        }
        Box(
            Modifier.size(42.dp).clip(CircleShape).clickable(onClickLabel = "Play ${pick.san} for me", onClick = onPlay).testTag("coach-play-$rank"),
            contentAlignment = Alignment.Center,
        ) {
            Box(Modifier.size(30.dp).clip(CircleShape).background(Palette.gold.copy(alpha = 0.16f)), contentAlignment = Alignment.Center) {
                Icon(Icons.Filled.PlayArrow, contentDescription = "Play ${pick.san} for me", tint = Palette.gold, modifier = Modifier.size(17.dp))
            }
        }
    }
}

/** One of the open coach's buttons: an icon over its name on a soft plate. */
@Composable
private fun PanelAction(
    title: String, icon: ImageVector, modifier: Modifier = Modifier,
    enabled: Boolean = true, on: Boolean = false, onClick: () -> Unit,
) {
    val ink = when {
        !enabled -> Palette.inkFaint.copy(alpha = 0.35f)
        on -> Palette.gold
        else -> Palette.ink
    }
    Column(
        modifier
            .clip(RoundedCornerShape(14.dp))
            .background(Palette.ink.copy(alpha = if (Palette.dark) 0.05f else 0.04f))
            .clickable(enabled = enabled, onClick = onClick)
            .height(58.dp)
            .padding(horizontal = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Icon(icon, contentDescription = null, tint = ink, modifier = Modifier.size(21.dp))
        Spacer(Modifier.height(4.dp))
        Text(title, style = Type.small.copy(fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, color = ink), maxLines = 1)
    }
}
