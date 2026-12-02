package com.chessgamekiller.app.game

import androidx.activity.compose.BackHandler
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateFloat
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.automirrored.filled.Undo
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.SwapVert
import androidx.compose.material.icons.filled.ViewInAr
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.text.style.TextAlign
import com.chessgamekiller.app.ui.Edge
import com.chessgamekiller.app.ui.polishedEdge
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

    var flipped by remember { mutableStateOf(!playWhite) }
    var coachOpen by remember { mutableStateOf(false) }
    var menuOpen by remember { mutableStateOf(false) }
    val lead = rivalLead(position, playWhite)

    // The game as on the iPhone (ContentView): Home, the game's title and ••• in the bar; the
    // rival's card above a board that runs edge to edge; the moves on glass under it beside the
    // Tilted / Flat switch; and a floating glass dock with your line, Leo's orb and Undo and Flip.
    Box(Modifier.fillMaxSize().background(Palette.night)) {
        Column(Modifier.fillMaxSize().statusBarsPadding()) {
            Row(
                Modifier.fillMaxWidth().height(54.dp).padding(horizontal = 16.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                BarButton(Modifier.testTag("game-back"), onClick = { rivalJob?.cancel(); onExit() }) {
                    Icon(Icons.Outlined.Home, contentDescription = "Home", tint = Palette.ink, modifier = Modifier.size(22.dp))
                }
                Text(
                    when {
                        over -> "Game over"
                        game.moves.isEmpty() -> "New game"
                        else -> "Move ${game.moves.size / 2 + 1}"
                    },
                    style = Type.button.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Palette.ink, fontFeatureSettings = "tnum"),
                    textAlign = TextAlign.Center,
                    modifier = Modifier.weight(1f).testTag("game-title"),
                )
                Box {
                    BarButton(Modifier.testTag("game-more"), onClick = { menuOpen = true }) {
                        Icon(Icons.Filled.MoreHoriz, contentDescription = "More", tint = Palette.ink, modifier = Modifier.size(22.dp))
                    }
                    DropdownMenu(menuOpen, onDismissRequest = { menuOpen = false }, containerColor = Palette.cardHigh) {
                        // Resign comes first and is there from the start of the game (iPhone, 2026-11-12).
                        DropdownMenuItem(
                            text = { Text("Resign", style = Type.body.copy(color = Palette.bad)) },
                            leadingIcon = { Icon(Icons.Filled.Flag, null, tint = Palette.bad) },
                            enabled = !over && game.moves.isNotEmpty(),
                            onClick = { menuOpen = false; confirmResign = true },
                            modifier = Modifier.testTag("resign"),
                        )
                        DropdownMenuItem(
                            text = { Text("Analyze this position", style = Type.body) },
                            leadingIcon = { Icon(Icons.Filled.Search, null, tint = Palette.ink) },
                            onClick = { menuOpen = false; onAnalyze(game.position.fen) },
                            modifier = Modifier.testTag("game-analyze"),
                        )
                        DropdownMenuItem(
                            text = { Text("New game", style = Type.body) },
                            leadingIcon = { Icon(Icons.Filled.Add, null, tint = Palette.ink) },
                            onClick = { menuOpen = false; newGame() },
                            modifier = Modifier.testTag("game-new"),
                        )
                    }
                }
            }

            Column(
                Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically),
            ) {
                RivalCard(
                    rival = rival,
                    line = RivalTaunts.line(rival, gameNumber, game.moves.size, RivalMood.of(lead)),
                    taken = takenBy(position, rivalWhite = !playWhite),
                    active = thinking,
                    modifier = Modifier.padding(horizontal = 16.dp),
                )
                com.chessgamekiller.app.ui.GameBoard(
                    position = position,
                    flipped = flipped,
                    lastMove = game.lastMove,
                    arrows = leoReply?.arrows ?: emptyList(),
                    highlights = leoReply?.squares ?: emptySet(),
                    interactive = playerToMove && !thinking && !over,
                    onMove = ::play,
                )
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 16.dp).height(44.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(Modifier.weight(1f).fillMaxHeight().glass(CircleShape).padding(horizontal = 14.dp), contentAlignment = Alignment.CenterStart) {
                        MoveRibbon(game.moves.map { it.san })
                    }
                    TiltSwitch()
                }
                if (over) {
                    GoldButton("Play again", modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp).testTag("play-again")) { newGame() }
                }
            }

            // The dock, as the iPhone's board style draws it: Home's glass sheet across the foot
            // of the screen with your line, Leo's orb, Undo and Flip. The orb opens Leo in it.
            val dockShape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)
            Column(
                Modifier
                    .padding(top = 8.dp)
                    .fillMaxWidth()
                    .glass(dockShape)
                    .navigationBarsPadding()
                    .animateContentSize(),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Box(Modifier.padding(top = 7.dp).size(36.dp, 5.dp).clip(CircleShape).background(Palette.ink.copy(alpha = 0.22f)))
                if (coachOpen && !over) {
                    LeoPanel(
                        reply = leoReply,
                        busy = leoBusy,
                        modifier = Modifier.padding(start = 8.dp, end = 8.dp, top = 8.dp),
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
                }
                Row(Modifier.fillMaxWidth().height(80.dp).padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                    // Your line: "Your move" in bold green, and what you have taken.
                    Column(Modifier.weight(1f).padding(start = 10.dp, end = 2.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        val green = if (Palette.dark) Color(0xFF5CCB94) else Color(0xFF1C7A4E)
                        val words = when {
                            over -> statusText(game.status, resigned, playWhite, game.whiteWon)
                            thinking -> "${rival.title} is thinking"
                            playerToMove && position.inCheck -> "Check. Your move"
                            playerToMove -> "Your move"
                            else -> ""
                        }
                        Text(
                            words,
                            style = Type.button.copy(fontSize = 15.sp, fontWeight = FontWeight.Bold, color = if (playerToMove && !over) green else green.copy(alpha = 0.6f)),
                            maxLines = 2,
                            modifier = Modifier.testTag("game-status"),
                        )
                        Taken(takenBy(position, rivalWhite = playWhite), lead = -lead)
                    }
                    CoachOrb(
                        rival = rival,
                        thinking = thinking,
                        over = over,
                        won = game.whiteWon?.let { it == playWhite } ?: (if (resigned) false else null),
                        share = (0.5f - lead * 0.04f).coerceIn(0.05f, 0.95f),
                        open = coachOpen,
                        onClick = { coachOpen = !coachOpen },
                        modifier = Modifier.padding(horizontal = 6.dp),
                    )
                    Row(Modifier.weight(1f), horizontalArrangement = Arrangement.SpaceEvenly) {
                        DockButton("Undo", Icons.AutoMirrored.Filled.Undo, enabled = game.moves.isNotEmpty() && !over, modifier = Modifier.testTag("take-back")) { takeBack() }
                        DockButton("Flip", Icons.Filled.SwapVert, modifier = Modifier.testTag("game-flip")) { flipped = !flipped }
                    }
                }
            }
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

/** The pieces the side took, from what is missing on the board: the rival's or yours. */
private fun takenBy(position: com.chessgamekiller.chess.Position, rivalWhite: Boolean): List<Char> {
    val start = mapOf('p' to 8, 'n' to 2, 'b' to 2, 'r' to 2, 'q' to 1)
    val left = HashMap<Char, Int>()
    for (sq in 0..63) {
        val c = position[sq]
        if (c == '.') continue
        // The pieces of the other side are the ones this side takes.
        if (c.isUpperCase() != rivalWhite) left[c.lowercaseChar()] = (left[c.lowercaseChar()] ?: 0) + 1
    }
    return listOf('q', 'r', 'b', 'n', 'p').flatMap { k ->
        val gone = (start.getValue(k) - (left[k] ?: 0)).coerceAtLeast(0)
        List(gone) { if (rivalWhite) k else k.uppercaseChar() }
    }
}

/** A side's taken pieces, small, and its lead in pawns. */
@Composable
private fun Taken(pieces: List<Char>, lead: Int, modifier: Modifier = Modifier) {
    if (pieces.isEmpty() && lead <= 0) return
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy((-4).dp)) {
        for (c in pieces) Image(painterResource(com.chessgamekiller.app.ui.pieceDrawable(c)), null, modifier = Modifier.size(15.dp))
        if (lead > 0) Text("  +$lead", style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Palette.inkSoft))
    }
}

/** The iPhone's glass pane: a frosted body and the gilded edge every pane wears. */
private fun Modifier.glass(shape: androidx.compose.ui.graphics.Shape, edge: Edge = Edge.GLASS): Modifier =
    this
        .shadow(if (Palette.dark) 0.dp else 10.dp, shape, ambientColor = Color.Black.copy(alpha = 0.12f), spotColor = Color.Black.copy(alpha = 0.12f))
        .clip(shape)
        .background(if (Palette.dark) Color(0xCC1C1612) else Color(0xE6FFFFFF))
        .polishedEdge(shape, edge)

/** A round glass button in the bar. */
@Composable
private fun BarButton(modifier: Modifier = Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    Box(
        modifier.size(44.dp).glass(CircleShape).clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) { content() }
}

/**
 * The rival's card above the board (ExecutivePlate): its coin, its name with what it has taken,
 * and its words under it in its own letters. On the dark looks its film and weather show behind
 * it; while it thinks it wears the bright gold edge.
 */
@Composable
private fun RivalCard(rival: Rival, line: String, taken: List<Char>, active: Boolean, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(22.dp)
    Box(
        modifier
            .fillMaxWidth()
            .defaultMinSize(minHeight = 76.dp)
            .glass(shape, if (active) Edge.LIT else Edge.GLASS)
            .testTag("rival-card"),
    ) {
        if (Palette.dark) com.chessgamekiller.app.show.RivalCardBackdrop(rival, Modifier.matchParentSize())
        Row(Modifier.padding(horizontal = 12.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            // Its bronze coin, as on the iPhone's card.
            Image(painterResource(rival.portrait), null, modifier = Modifier.size(40.dp))
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        rival.title,
                        style = Type.button.copy(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = if (Palette.dark) Color.White else Palette.ink),
                        maxLines = 1,
                    )
                    Spacer(Modifier.width(8.dp))
                    Taken(taken, lead = 0)
                }
                RivalWords(line, rival)
            }
        }
    }
}

/** A dock control: its icon with its name under it. */
@Composable
private fun DockButton(title: String, icon: androidx.compose.ui.graphics.vector.ImageVector, modifier: Modifier = Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    val ink = if (enabled) Palette.ink else Palette.inkFaint.copy(alpha = 0.35f)
    Column(
        modifier
            .clip(RoundedCornerShape(14.dp))
            .clickable(enabled = enabled, onClick = onClick)
            .defaultMinSize(minWidth = 52.dp, minHeight = 56.dp)
            .padding(horizontal = 4.dp, vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Icon(icon, contentDescription = null, tint = ink, modifier = Modifier.size(24.dp))
        Spacer(Modifier.height(4.dp))
        Text(title, style = Type.small.copy(fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = ink), maxLines = 1)
    }
}

/**
 * Leo's orb in the dock (CoachOrb): a gauge round it with your share of the game in gold, the
 * rival's in grey, meeting at the tick at the top when it is even; inside, sparkles, the rival's
 * coin breathing while it thinks, or the result once the game is over. A tap opens Leo.
 */
@Composable
private fun CoachOrb(
    rival: Rival, thinking: Boolean, over: Boolean, won: Boolean?, share: Float, open: Boolean,
    onClick: () -> Unit, modifier: Modifier = Modifier,
) {
    val accent = Palette.gold
    val shown by androidx.compose.animation.core.animateFloatAsState(if (over) (if (won == true) 1f else if (won == false) 0f else 0.5f) else share, label = "share")
    val breath = androidx.compose.animation.core.rememberInfiniteTransition(label = "breath")
    val pulse by breath.animateFloat(
        0.92f, 1.06f,
        androidx.compose.animation.core.infiniteRepeatable(androidx.compose.animation.core.tween(1100), androidx.compose.animation.core.RepeatMode.Reverse),
        label = "pulse",
    )
    val faint = Palette.ink
    Box(
        modifier
            .size(68.dp)
            .clip(CircleShape)
            .background(faint.copy(alpha = if (Palette.dark) 0.055f else 0.04f))
            .border(0.75.dp, Brush.linearGradient(listOf(accent.copy(alpha = if (open) 0.8f else 0.35f), faint.copy(alpha = 0.08f))), CircleShape)
            .clickable(onClick = onClick)
            .testTag("coach-orb"),
        contentAlignment = Alignment.Center,
    ) {
        androidx.compose.foundation.Canvas(Modifier.fillMaxSize().padding(1.75.dp)) {
            val stroke = 3.5.dp.toPx()
            val inset = stroke / 2
            val arc = androidx.compose.ui.geometry.Size(size.width - stroke, size.height - stroke)
            drawCircle(faint.copy(alpha = 0.3f), radius = size.minDimension / 2 - inset, style = androidx.compose.ui.graphics.drawscope.Stroke(stroke))
            // Yours fills from the bottom, clockwise.
            drawArc(accent, 90f, 360f * shown, false, Offset(inset, inset), arc, style = androidx.compose.ui.graphics.drawscope.Stroke(stroke))
            drawLine(faint.copy(alpha = 0.8f), Offset(size.width / 2, -1.5f), Offset(size.width / 2, stroke + 1.5f), 1.dp.toPx())
        }
        when {
            thinking -> Box(Modifier.size(36.dp).graphicsLayer { scaleX = pulse; scaleY = pulse }) { RivalFrame(rival, 36.dp) }
            over && won == true -> Text("♛", style = Type.title.copy(fontSize = 24.sp, color = accent))
            over && won == false -> Icon(Icons.Filled.Flag, null, tint = Palette.ink.copy(alpha = 0.85f), modifier = Modifier.size(22.dp))
            over -> Text("½", style = Type.title.copy(fontSize = 24.sp, fontWeight = FontWeight.Bold, color = Palette.inkSoft))
            else -> Icon(Icons.Filled.AutoAwesome, null, tint = accent, modifier = Modifier.size(22.dp))
        }
    }
}

/** Tilted / Flat beside the moves, as on the iPhone (BoardViewSwitch): the one in use sits in a gilded capsule. */
@Composable
private fun TiltSwitch() {
    val shape = CircleShape
    Row(Modifier.fillMaxHeight().glass(shape).padding(3.dp), verticalAlignment = Alignment.CenterVertically) {
        for ((label, tilted) in listOf("Tilted" to true, "Flat" to false)) {
            val on = Progress.tilted == tilted
            Row(
                Modifier
                    .fillMaxHeight()
                    .clip(shape)
                    .then(if (on) Modifier.background(Palette.ink.copy(alpha = if (Palette.dark) 0.08f else 0.05f)).polishedEdge(shape, Edge.PILL) else Modifier)
                    .clickable { Progress.chooseTilted(tilted) }
                    .padding(horizontal = 10.dp)
                    .testTag(if (tilted) "game-tilted" else "game-flat"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(if (tilted) Icons.Filled.ViewInAr else Icons.Filled.GridView, null, tint = if (on) Palette.ink else Palette.inkSoft, modifier = Modifier.size(13.dp))
                Spacer(Modifier.width(4.dp))
                Text(label, style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = if (on) Palette.ink else Palette.inkSoft))
            }
        }
    }
}
