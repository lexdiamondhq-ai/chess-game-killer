package com.chessgamekiller.app.game

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.ui.Edge
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.pieceDrawable
import com.chessgamekiller.app.ui.polishedEdge
import com.chessgamekiller.chess.GameStatus

/** How a game against a rival ended, in the words of the iPhone's scoreboard (Views/CoachOrb.swift). */
data class GameResult(val title: String, val detail: String, val whiteWon: Boolean?) {
    val scoreline: String get() = when (whiteWon) { true -> "1 – 0"; false -> "0 – 1"; null -> "½ – ½" }

    companion object {
        fun of(rival: Rival, playWhite: Boolean, status: GameStatus, resigned: Boolean, whiteWon: Boolean?, lastSan: String?, firstWin: Boolean, helped: Boolean = false): GameResult {
            val name = rival.title
            if (resigned) return GameResult("You resigned", "$name takes this one.", !playWhite)
            return when (status) {
                GameStatus.CHECKMATE -> {
                    val won = whiteWon == playWhite
                    val mate = lastSan?.let { "Checkmate with $it." } ?: "Checkmate."
                    GameResult(
                        if (won) "You win" else "$name wins",
                        // A hint was played: said gently, and he is not beaten yet, so no "first win".
                        if (won && helped) "$mate ${com.chessgamekiller.app.FairPlay.HELPED_LINE}"
                        else if (won && firstWin) "$name falls. Your first win against him." else mate,
                        whiteWon,
                    )
                }
                GameStatus.STALEMATE -> GameResult("Draw", "Stalemate: no move left, and no check.", null)
                GameStatus.REPETITION -> GameResult("Draw", "The same position came up three times.", null)
                GameStatus.FIFTY_MOVES -> GameResult("Draw", "Fifty moves without a capture or a pawn move.", null)
                GameStatus.INSUFFICIENT_MATERIAL -> GameResult("Draw", "Nobody can checkmate with what's left.", null)
                GameStatus.ONGOING -> GameResult("", "", null)
            }
        }
    }
}

/**
 * The end of a game as a scoreboard, as on the iPhone (Alex's pick A, 2026-11-24): White's side,
 * the score carved in Cinzel, Black's side, one quiet line on how it ended, the game's numbers on
 * one row between gold hairlines, a slim pink pill for the positions to practice, one gold
 * Rematch, and Home and Review game as plain words.
 */
@Composable
fun GameEndSheet(
    rival: Rival,
    playWhite: Boolean,
    result: GameResult,
    verdicts: List<Verdict>,
    /** The last moves are still being read. */
    reading: Boolean,
    /** The army's Piece of the Match, and any piece that reached a new rank in this game. */
    hero: com.chessgamekiller.app.army.MatchHero? = null,
    news: List<com.chessgamekiller.app.army.ArmyNews> = emptyList(),
    onRematch: () -> Unit,
    onHome: () -> Unit,
    onReview: () -> Unit,
    onPractice: () -> Unit,
    onDismiss: () -> Unit,
    /** ☆ Save: whether this game is kept for Analyze › Your games, and the tap that flips it. Null: no star. */
    saved: Boolean? = null,
    onSave: () -> Unit = {},
    /** Leo's short story of the game, when it has moments for one. */
    onHighlights: (() -> Unit)? = null,
) {
    val quiet = remember { MutableInteractionSource() }
    Box(Modifier.fillMaxSize()) {
        // The board stays in view above the sheet; a tap on it puts the sheet away.
        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.28f)).clickable(quiet, null, onClick = onDismiss).testTag("end-scrim"))
        val shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)
        Column(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .clip(shape)
                // Solid, so the dock under it doesn't show through the numbers.
                .background(Palette.sheet.copy(alpha = 1f))
                .polishedEdge(shape, Edge.GLASS)
                // Taps on the sheet stop here (they don't reach the scrim), without turning the
                // whole sheet into one button for TalkBack.
                .pointerInput(Unit) { detectTapGestures { } }
                .navigationBarsPadding()
                .padding(horizontal = 20.dp)
                .padding(bottom = 14.dp)
                .testTag("end-sheet"),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Box(Modifier.padding(top = 7.dp, bottom = 14.dp).size(36.dp, 5.dp).clip(CircleShape).background(Palette.ink.copy(alpha = 0.22f)))

            val won = result.whiteWon?.let { it == playWhite }
            Row(
                Modifier.semantics(mergeDescendants = true) { contentDescription = "${result.title}. ${result.detail}" },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(20.dp),
            ) {
                Side(rival, white = true, playWhite)
                Text(
                    result.scoreline,
                    style = TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 42.sp, color = Palette.gold),
                    maxLines = 1,
                    modifier = Modifier.testTag("end-score"),
                )
                Side(rival, white = false, playWhite)
            }
            Text(
                buildAnnotatedString {
                    withStyle(SpanStyle(color = when (won) { true -> Palette.gold; false -> Palette.ink; null -> Palette.inkSoft })) { append(result.title + ". ") }
                    withStyle(SpanStyle(color = Palette.inkSoft)) { append(result.detail) }
                },
                style = TextStyle(fontFamily = Fonts.display, fontStyle = FontStyle.Italic, fontSize = 16.sp, lineHeight = 21.sp),
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 10.dp).fillMaxWidth().testTag("end-line"),
            )

            if (verdicts.isNotEmpty() || reading) {
                val count = { g: Grade -> verdicts.count { it.grade == g } }
                Row(Modifier.padding(top = 16.dp).fillMaxWidth().height(54.dp).testTag("end-stats"), verticalAlignment = Alignment.CenterVertically) {
                    val accuracy = Judge.accuracy(verdicts)
                    Number(if (reading || accuracy == null) "…" else "$accuracy%", "Accuracy", Palette.ink)
                    Hairline()
                    Number("${count(Grade.BEST) + count(Grade.CHECKMATE)}", "Best", Palette.good)
                    Hairline()
                    // A clean game's "0" is plain, not in the warning colors.
                    Number("${count(Grade.MISTAKE)}", "Mistakes", if (count(Grade.MISTAKE) == 0) Palette.ink else Color(0xFFE39A4A))
                    Hairline()
                    Number("${count(Grade.BLUNDER)}", "Blunders", if (count(Grade.BLUNDER) == 0) Palette.ink else Palette.bad)
                }
            }

            val practice = verdicts.count { (it.grade == Grade.MISTAKE || it.grade == Grade.BLUNDER) && it.bestUci != null }
            if (practice > 0) {
                val pill = RoundedCornerShape(50)
                Row(
                    Modifier
                        .padding(top = 14.dp)
                        .clip(pill)
                        .background(Palette.rose.copy(alpha = 0.14f))
                        .border(0.75.dp, Palette.rose.copy(alpha = 0.55f), pill)
                        .clickable(onClick = onPractice)
                        .defaultMinSize(minHeight = 36.dp)
                        .padding(horizontal = 16.dp, vertical = 8.dp)
                        .testTag("end-practice"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        if (practice == 1) "1 position to practice" else "$practice positions to practice",
                        style = Type.button.copy(fontSize = 14.sp, color = Palette.rose),
                    )
                    Text("  ›", style = Type.button.copy(fontSize = 16.sp, color = Palette.rose))
                }
            }

            if (hero != null || news.isNotEmpty()) ArmyLine(hero, news, playWhite)

            GoldButton("Rematch", modifier = Modifier.padding(top = 18.dp).fillMaxWidth().testTag("end-play-again"), onClick = onRematch)

            Row(Modifier.padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                val tight = saved != null
                Link("Home", "end-home", tight, onHome)
                Text("·", style = Type.small.copy(color = Palette.inkFaint))
                Link("Review game", "end-review", tight, onReview)
                if (saved != null) {
                    Text("·", style = Type.small.copy(color = Palette.inkFaint))
                    Link(if (saved) "★ Saved" else "☆ Save", "end-save", tight, onSave)
                }
            }
            if (onHighlights != null) Link("▶  Highlights", "end-highlights", false, onHighlights)
        }
    }
}

/** One side of the scoreboard: the rival's coin, or your king, and the name. */
@Composable
private fun Side(rival: Rival, white: Boolean, playWhite: Boolean) {
    val isRival = white != playWhite
    Column(Modifier.width(84.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Box(
            Modifier.size(44.dp).clip(CircleShape)
                .background(if (isRival) Color.Transparent else Palette.ink.copy(alpha = if (Palette.dark) 0.07f else 0.05f))
                .border(1.dp, Palette.gold.copy(alpha = 0.5f), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            if (isRival) Image(painterResource(rival.portrait), null, modifier = Modifier.size(44.dp))
            else Image(painterResource(pieceDrawable(if (white) 'K' else 'k')), null, modifier = Modifier.size(30.dp))
        }
        Text(if (isRival) rival.title else "You", style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold), maxLines = 1)
    }
}

@Composable
private fun androidx.compose.foundation.layout.RowScope.Number(value: String, label: String, color: Color) {
    Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = Type.title.copy(fontSize = 24.sp, fontWeight = FontWeight.Normal, color = color, fontFeatureSettings = "tnum"), maxLines = 1)
        Text(label.uppercase(), style = Type.small.copy(fontSize = 9.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = Palette.inkFaint), maxLines = 1)
    }
}

@Composable
private fun Hairline() {
    Spacer(Modifier.width(0.7.dp).height(30.dp).background(Palette.gold.copy(alpha = 0.4f)))
}

@Composable
private fun Link(text: String, tag: String, tight: Boolean = false, onClick: () -> Unit) {
    Box(
        // Three links share the row once ☆ Save is there, so each gives up a little room.
        Modifier.clip(RoundedCornerShape(12.dp)).clickable(onClick = onClick).defaultMinSize(minWidth = if (tight) 48.dp else 64.dp, minHeight = 44.dp)
            .padding(horizontal = if (tight) 8.dp else 14.dp).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = Type.button.copy(fontSize = 15.sp, fontWeight = FontWeight.Medium, color = Palette.inkSoft))
    }
}

/**
 * What the game earned your army, as on the iPhone's scoreboard: the Piece of the Match with what
 * it did, and a gold line for a piece that earned a name, a scar or its gold.
 */
@Composable
private fun ArmyLine(hero: com.chessgamekiller.app.army.MatchHero?, news: List<com.chessgamekiller.app.army.ArmyNews>, playWhite: Boolean) {
    val shape = RoundedCornerShape(16.dp)
    Row(
        Modifier
            .padding(top = 14.dp)
            .fillMaxWidth()
            .clip(shape)
            .background(Palette.gold.copy(alpha = if (Palette.dark) 0.08f else 0.1f))
            .border(0.75.dp, Palette.gold.copy(alpha = 0.4f), shape)
            .padding(horizontal = 12.dp, vertical = 10.dp)
            .testTag("end-army"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val slot = hero?.slot ?: news.first().slot
        Image(painterResource(pieceDrawable(slot.piece(playWhite))), null, modifier = Modifier.size(30.dp))
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            if (hero != null) {
                Text("PIECE OF THE MATCH · +${hero.xp} XP", style = Type.small.copy(fontSize = 9.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, color = Palette.gold), maxLines = 1)
                Text(hero.line, style = Type.small.copy(fontSize = 12.5.sp, color = Palette.ink), maxLines = 2)
            }
            for (item in news.take(2)) {
                Text("${item.label} · ${item.headline}", style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Palette.gold), maxLines = 2)
            }
        }
    }
}
