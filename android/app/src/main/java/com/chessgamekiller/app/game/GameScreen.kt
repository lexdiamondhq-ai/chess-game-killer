package com.chessgamekiller.app.game

import androidx.activity.compose.BackHandler
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.Sounds
import com.chessgamekiller.app.ui.KnightGlyph
import com.chessgamekiller.app.ui.RivalFrame
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import com.chessgamekiller.app.engine.Engines
import com.chessgamekiller.app.leo.LeoClient
import com.chessgamekiller.app.leo.LeoPanel
import com.chessgamekiller.app.leo.LeoReply
import com.chessgamekiller.app.leo.TalkContext
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.chess.Game
import com.chessgamekiller.chess.GameStatus
import com.chessgamekiller.chess.Move
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** A game against one rival: you, the board, the rival's moves from Stockfish, and Leo to talk it through. */
@Composable
fun GameScreen(rival: Rival, playWhite: Boolean, onExit: () -> Unit, onAnalyze: (String) -> Unit) {
    val context = LocalContext.current
    val engine = remember { Engines.get(context) }
    val sounds = remember { Sounds(context) }
    val leo = remember { LeoClient(context, engine) }
    DisposableEffect(Unit) { onDispose { leo.close() } }
    val scope = rememberCoroutineScope()

    var game by remember { mutableStateOf(Game()) }
    var version by remember { mutableIntStateOf(0) }
    var thinking by remember { mutableStateOf(false) }
    var resigned by remember { mutableStateOf(false) }
    var showEnd by remember { mutableStateOf(false) }
    var confirmResign by remember { mutableStateOf(false) }
    var leoReply by remember { mutableStateOf<LeoReply?>(null) }
    var leoBusy by remember { mutableStateOf(false) }
    var rivalJob by remember { mutableStateOf<Job?>(null) }
    /** The result is counted once per game, for your rating and the rivals you've beaten. */
    var recorded by remember { mutableStateOf(false) }

    /** Which game this is, so the rival's lines start somewhere new and its theme from the top. */
    var gameNumber by remember { mutableIntStateOf((System.currentTimeMillis() / 1000 % 997).toInt()) }

    // Read version so the screen redraws after every move.
    @Suppress("UNUSED_VARIABLE") val tick = version
    val position = game.position
    val playerToMove = position.whiteToMove == playWhite
    val over = game.isOver || resigned

    fun finished() {
        if (game.isOver) {
            val won = game.whiteWon?.let { it == playWhite }
            sounds.playEnd(won)
            showEnd = true
            if (!recorded) {
                recorded = true
                val score = when (won) { true -> 1.0; false -> 0.0; null -> 0.5 }
                Progress.record(rival, score)
                // Chess DNA: Leo reads the game's moves in the background.
                com.chessgamekiller.app.learn.Dna.recordGame(context, rival.name, playWhite, game.moves.map { it.move.uci }, score)
            }
        }
    }

    fun rivalMove() {
        if (game.isOver || resigned) return
        thinking = true
        rivalJob = scope.launch {
            val started = System.currentTimeMillis()
            val fen = game.position.fen
            val uci = engine.chooseMove(fen, rival.skill, rival.depth, rival.thinkTimeMs)
                ?: engine.chooseMove(fen, rival.skill, rival.depth, rival.thinkTimeMs * 2)
            // A short pause so a reply doesn't land the instant you let go.
            val waited = System.currentTimeMillis() - started
            if (waited < 450) delay(450 - waited)
            if (uci != null && game.position.fen == fen) {
                game.playUci(uci)?.let { sounds.playMove(it.san); if (it.san.endsWith("+")) com.chessgamekiller.app.show.RivalTheme.stepBack() }
                version++
            }
            thinking = false
            finished()
        }
    }

    fun play(move: Move) {
        if (!playerToMove || thinking || over) return
        val played = runCatching { game.play(move) }.getOrNull() ?: return
        sounds.playMove(played.san)
        if (played.san.endsWith("+")) com.chessgamekiller.app.show.RivalTheme.stepBack()
        leoReply = null
        version++
        finished()
        rivalMove()
    }

    fun takeBack() {
        rivalJob?.cancel(); thinking = false
        // Back to the player's own turn: one or two moves.
        if (game.moves.isEmpty()) return
        game.undo()
        if (game.position.whiteToMove != playWhite && game.moves.isNotEmpty()) game.undo()
        if (game.position.whiteToMove != playWhite) rivalMove()
        leoReply = null
        version++
    }

    fun newGame() {
        rivalJob?.cancel(); thinking = false
        game = Game(); resigned = false; showEnd = false; leoReply = null; recorded = false
        gameNumber += 1
        version++
        if (!playWhite) rivalMove()
    }

    LaunchedEffect(Unit) { if (!playWhite) rivalMove() }
    // The rival's theme under the game, quiet, until the game ends or leaves the screen.
    val themeOn = Progress.themesOn
    LaunchedEffect(over, gameNumber, themeOn) {
        if (over || !themeOn) com.chessgamekiller.app.show.RivalTheme.rest(1500)
        else com.chessgamekiller.app.show.RivalTheme.play(context, rival, gameNumber)
    }
    DisposableEffect(Unit) { onDispose { com.chessgamekiller.app.show.RivalTheme.rest(800) } }
    BackHandler { rivalJob?.cancel(); onExit() }

    Box(Modifier.fillMaxSize().background(Palette.night)) {
        Column(
            Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
                .verticalScroll(rememberScrollState()),
        ) {
            // The rival across the board.
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IconButton(onClick = { rivalJob?.cancel(); onExit() }, modifier = Modifier.testTag("game-back")) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Palette.ink)
                }
                RivalFrame(rival, 50.dp)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(rival.title, style = Type.title.copy(fontSize = 22.sp, fontWeight = FontWeight.Normal))
                    // What the rival says under its name, as on the iPhone: dark, cocky, turning as the fight turns.
                    RivalWords(RivalTaunts.line(rival, gameNumber, game.moves.size, RivalMood.of(rivalLead(position, playWhite))), rival)
                }
            }

            com.chessgamekiller.app.ui.GameBoard(
                position = position,
                flipped = !playWhite,
                lastMove = game.lastMove,
                arrows = leoReply?.arrows ?: emptyList(),
                highlights = leoReply?.squares ?: emptySet(),
                interactive = playerToMove && !thinking && !over,
                onMove = ::play,
                modifier = Modifier.padding(horizontal = 6.dp),
            )

            // You, across the board from the rival.
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    Modifier.size(36.dp).clip(CircleShape)
                        .background(Brush.radialGradient(listOf(Palette.goldTop, Palette.goldFoot)))
                        .border(1.dp, Color.White.copy(alpha = 0.35f), CircleShape),
                    contentAlignment = Alignment.Center,
                ) { KnightGlyph(Modifier.size(18.dp, 22.dp)) }
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text("You", style = Type.heading.copy(fontSize = 18.sp))
                    Text(
                        (if (playWhite) "White" else "Black") + " · " + (Progress.rating?.let { "Rating $it" } ?: "New"),
                        style = Type.small.copy(fontSize = 12.sp),
                    )
                }
                Text(
                    when {
                        thinking -> "Thinking…"
                        over -> statusText(game.status, resigned, playWhite, game.whiteWon)
                        playerToMove -> "Your move"
                        else -> ""
                    },
                    style = Type.button.copy(fontSize = 14.sp, color = if (playerToMove && !over) Palette.gold else Palette.inkSoft),
                    modifier = Modifier.testTag("game-status"),
                )
            }

            // The moves so far.
            MoveRibbon(game.moves.map { it.san }, Modifier.padding(horizontal = 16.dp, vertical = 10.dp))

            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                QuietButton("Take back", enabled = game.moves.isNotEmpty() && !over, modifier = Modifier.weight(1f).testTag("take-back")) { takeBack() }
                QuietButton("Analyze", modifier = Modifier.weight(1f).testTag("game-analyze")) { onAnalyze(game.position.fen) }
                QuietButton("Resign", enabled = !over && game.moves.isNotEmpty(), modifier = Modifier.weight(1f).testTag("resign")) { confirmResign = true }
            }

            Spacer(Modifier.height(12.dp))
            if (!over) {
                LeoPanel(
                    reply = leoReply,
                    busy = leoBusy,
                    modifier = Modifier.padding(horizontal = 12.dp),
                    onAsk = { said, typed ->
                        if (leoBusy) return@LeoPanel
                        leoBusy = true
                        leoReply = LeoReply()
                        val fen = game.position.fen
                        scope.launch {
                            leo.talk(
                                fen = fen, said = said, typed = typed, reveal = true,
                                talkContext = TalkContext.GAME,
                                lastMove = game.lastMove?.uci, voice = true,
                            ) { leoReply = it }
                            leoBusy = false
                        }
                    },
                )
            } else {
                GoldButton("Play again", modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp).testTag("play-again")) { newGame() }
            }
            Spacer(Modifier.height(24.dp))
        }
    }

    if (confirmResign) {
        AlertDialog(
            onDismissRequest = { confirmResign = false },
            containerColor = Palette.card,
            title = { Text("Resign this game?", style = Type.heading) },
            text = { Text("${rival.title} takes the win.", style = Type.body) },
            confirmButton = {
                QuietButton("Resign", modifier = Modifier.testTag("resign-confirm")) {
                    confirmResign = false
                    rivalJob?.cancel(); thinking = false
                    resigned = true; showEnd = true
                    sounds.playEnd(false)
                    if (!recorded) {
                        recorded = true
                        Progress.record(rival, 0.0)
                        com.chessgamekiller.app.learn.Dna.recordGame(context, rival.name, playWhite, game.moves.map { it.move.uci }, 0.0)
                    }
                }
            },
            dismissButton = { QuietButton("Keep playing") { confirmResign = false } },
        )
    }

    if (showEnd) {
        val text = statusText(game.status, resigned, playWhite, game.whiteWon)
        AlertDialog(
            onDismissRequest = { showEnd = false },
            containerColor = Palette.card,
            title = { Text(text, style = Type.title.copy(fontSize = 24.sp)) },
            text = { Text(game.pgnMoves().takeLast(120), style = Type.small) },
            confirmButton = { GoldButton("Play again", modifier = Modifier.testTag("end-play-again")) { newGame() } },
            dismissButton = { QuietButton("Look at the board") { showEnd = false } },
        )
    }
}

fun statusText(status: GameStatus, resigned: Boolean, playWhite: Boolean, whiteWon: Boolean?): String = when {
    resigned -> "You resigned"
    status == GameStatus.CHECKMATE -> if (whiteWon == playWhite) "You won by checkmate" else "Checkmate. You lost"
    status == GameStatus.STALEMATE -> "Draw by stalemate"
    status == GameStatus.REPETITION -> "Draw by repetition"
    status == GameStatus.FIFTY_MOVES -> "Draw by the 50-move rule"
    status == GameStatus.INSUFFICIENT_MATERIAL -> "Draw: nobody can mate"
    else -> ""
}

/** The rival's material lead in pawns, from where the pieces stand. */
private fun rivalLead(position: com.chessgamekiller.chess.Position, playWhite: Boolean): Int {
    var white = 0; var black = 0
    for (sq in 0..63) {
        val c = position[sq]
        val v = when (c.lowercaseChar()) { 'p' -> 1; 'n', 'b' -> 3; 'r' -> 5; 'q' -> 9; else -> 0 }
        if (c.isUpperCase()) white += v else black += v
    }
    return if (playWhite) black - white else white - black
}

/**
 * The rival's words under its name (Rivals/RivalLetters.swift): the Ashen King in blood red
 * dripping letters (Creepster), the rivals below him in tarnished silver old iron script (New
 * Rocker) in heavy shadow. Two lines at most, never cut off.
 */
@Composable
private fun RivalWords(line: String, rival: Rival) {
    val blood = rival == Rival.ASHEN_KING
    val dark = Palette.dark
    val ink = if (blood) (if (dark) Color(0.88f, 0.08f, 0.11f) else Color(0.66f, 0.03f, 0.06f))
    else (if (dark) Color(0.62f, 0.64f, 0.67f) else Color(0.24f, 0.24f, 0.26f))
    val halo = if (blood) ink.copy(alpha = if (dark) 0.4f else 0.2f) else Color.Black.copy(alpha = if (dark) 0.95f else 0.25f)
    androidx.compose.animation.Crossfade(line, label = "taunt") { words ->
        Text(
            words,
            style = androidx.compose.ui.text.TextStyle(
                fontFamily = if (blood) com.chessgamekiller.app.ui.Fonts.creepster else com.chessgamekiller.app.ui.Fonts.rocker,
                fontSize = (if (blood) 20.8f else 20f).sp,
                lineHeight = 23.sp,
                color = ink,
                shadow = androidx.compose.ui.graphics.Shadow(halo, androidx.compose.ui.geometry.Offset(0f, 1f), if (blood) 10f else 16f),
            ),
            maxLines = 2,
            modifier = Modifier.testTag("rival-taunt"),
        )
    }
}

/**
 * The moves so far in one line under the board, as on the iPhone (MoveRibbon): numbers faint,
 * moves bold, the newest one bright with a fine gold line under it. A long game keeps its newest
 * move in view and the oldest fade out at the left. Before the first move it says how to begin.
 */
@Composable
private fun MoveRibbon(moves: List<String>, modifier: Modifier = Modifier) {
    if (moves.isEmpty()) {
        Text(
            "Tap a piece to see where it can go",
            style = Type.small.copy(color = Palette.inkFaint),
            maxLines = 1,
            modifier = modifier.fillMaxWidth().testTag("move-list"),
        )
        return
    }
    var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
    val scroll = rememberScrollState()
    LaunchedEffect(moves.size) { scroll.animateScrollTo(scroll.maxValue) }
    var lastStart = 0
    val text = buildAnnotatedString {
        moves.forEachIndexed { index, san ->
            if (index > 0) append(" ")
            if (index % 2 == 0) withStyle(SpanStyle(color = Palette.inkFaint, fontWeight = FontWeight.Medium)) { append("${index / 2 + 1}. ") }
            if (index == moves.lastIndex) lastStart = length
            withStyle(SpanStyle(color = if (index == moves.lastIndex) Palette.ink else Palette.inkSoft, fontWeight = FontWeight.SemiBold)) { append(san) }
        }
    }
    val end = text.length
    val start = lastStart
    Box(
        modifier
            .fillMaxWidth()
            .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
            .drawWithContent {
                drawContent()
                // A long, eased fade, so the oldest move melts away instead of reading as cut.
                if (scroll.value > 0) drawRect(
                    Brush.horizontalGradient(
                        0f to Color.Transparent, (30.dp.toPx() / size.width) to Color.Black.copy(alpha = 0.45f),
                        (64.dp.toPx() / size.width) to Color.Black,
                    ),
                    blendMode = BlendMode.DstIn,
                )
            },
    ) {
        Text(
            text,
            style = Type.small.copy(fontFeatureSettings = "tnum"),
            maxLines = 1,
            softWrap = false,
            onTextLayout = { layout = it },
            modifier = Modifier
                .horizontalScroll(scroll)
                .padding(vertical = 3.dp)
                .drawBehind {
                    val l = layout ?: return@drawBehind
                    if (end <= start || end > l.layoutInput.text.length) return@drawBehind
                    val a = l.getBoundingBox(start); val b = l.getBoundingBox(end - 1)
                    val y = a.bottom + 1.dp.toPx()
                    drawLine(Palette.gold, Offset(a.left, y), Offset(b.right, y), strokeWidth = 1.5.dp.toPx())
                }
                .testTag("move-list"),
        )
    }
}

