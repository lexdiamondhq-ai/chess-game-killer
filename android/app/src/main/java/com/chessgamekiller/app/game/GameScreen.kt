package com.chessgamekiller.app.game

import androidx.activity.compose.BackHandler
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateFloat
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.automirrored.filled.Undo
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.Lightbulb
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.SwapVert
import androidx.compose.material.icons.filled.ViewInAr
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.automirrored.filled.ArrowForward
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
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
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
import androidx.compose.runtime.saveable.rememberSaveable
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
import com.chessgamekiller.chess.Position
import com.chessgamekiller.app.engine.EngineLine
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** A game against one rival: you, the board, the rival's moves from Stockfish, and Leo to talk it through. */
@Composable
fun GameScreen(
    rival: Rival, playWhite: Boolean, onExit: () -> Unit, onAnalyze: (String) -> Unit, onPractice: () -> Unit = {},
    /** Review game: opens the kept game in Rewind, by its id. */
    onRewind: ((String) -> Unit)? = null,
    /** Resume: the id of the game under way to pick up (KeptGames), instead of a new one. */
    resumeId: String? = null,
) {
    val context = LocalContext.current
    val engine = remember { Engines.get(context) }
    val sounds = remember { Sounds(context) }
    val leo = remember { LeoClient(context, engine) }
    DisposableEffect(Unit) { onDispose { leo.close() } }
    val scope = rememberCoroutineScope()

    /**
     * This game's place in Your games (the same game is kept again as late grades land), and its
     * name among the games under way. Saved with the screen, so when Android rebuilds it (dark
     * mode, font size, a fold) or brings the app back after ending it in the background, the
     * game is found again by this id and goes on from its last move.
     */
    var savedId by rememberSaveable { mutableStateOf(resumeId ?: java.util.UUID.randomUUID().toString()) }
    val picked = remember {
        if (GameRehearsal.on) null
        else KeptGames.byId(savedId)?.takeIf { it.rival == rival.name && it.playWhite == playWhite }
    }
    var game by remember { mutableStateOf(picked?.replay() ?: GameRehearsal.game()) }
    var version by remember { mutableIntStateOf(0) }
    var thinking by remember { mutableStateOf(false) }
    var resigned by remember { mutableStateOf(false) }
    var showEnd by remember { mutableStateOf(false) }
    /** A checkmate's ending by torchlight; the summary opens when it is over. */
    var finale by remember { mutableStateOf<TorchFinale?>(null) }
    var finaleDone by remember { mutableStateOf(false) }
    /** The highlight reel of the finished game, while it plays over the scoreboard. */
    var reel by remember { mutableStateOf<com.chessgamekiller.app.games.GameReel?>(null) }
    var confirmResign by remember { mutableStateOf(false) }
    var leoReply by remember { mutableStateOf<LeoReply?>(null) }
    var leoBusy by remember { mutableStateOf(false) }
    var rivalJob by remember { mutableStateOf<Job?>(null) }
    /** The result is counted once per game, for your rating and the rivals you've beaten. */
    var recorded by remember { mutableStateOf(false) }
    /** Undo or a hint helped in this game: the army earns half for it, as on the iPhone. */
    var helped by remember { mutableStateOf(picked?.helped ?: false) }
    /**
     * A move a hint was showing was played, or Leo played one: a win then counts for half the
     * rating and does not open the next rival (the iPhone's MatchController.playedHint).
     */
    var playedHint by remember { mutableStateOf(false) }
    val shownHints = remember { ShownHints() }
    /** How many times a move was taken back since the screen opened: the first one gets a tip. */
    var undos by remember { mutableStateOf(0) }
    /** What this game earned the army: the Piece of the Match and any new ranks, for the scoreboard. */
    var armyHero by remember { mutableStateOf<com.chessgamekiller.app.army.MatchHero?>(null) }
    var armyNews by remember { mutableStateOf<List<com.chessgamekiller.app.army.ArmyNews>>(emptyList()) }

    /** Every piece's share of the finished game goes into the army's book. */
    fun tellTheArmy(won: Boolean?) {
        if (game.moves.size < 2) return
        armyNews = com.chessgamekiller.app.army.Army.recordGame(
            game.moves, playWhite, won, endedInMate = game.status == com.chessgamekiller.chess.GameStatus.CHECKMATE, rival = rival, assisted = helped,
        )
        armyHero = com.chessgamekiller.app.army.Army.lastHero
    }

    // Your moves as the engine reads them (the iPhone's verdicts): each one's grade, shown for a
    // few seconds under your line; the game's numbers on the scoreboard come from them.
    var verdicts by remember { mutableStateOf(picked?.verdicts?.filter { v -> game.moves.getOrNull(v.ply)?.move?.uci == v.playedUci } ?: emptyList()) }
    var shownVerdict by remember { mutableStateOf<Verdict?>(null) }
    /** A tap on a Blunder, Mistake or Inaccuracy: the board steps back and shows the move you missed. */
    var peek by remember { mutableStateOf<Verdict?>(null) }
    /** How many of your moves are still being read. */
    var reading by remember { mutableIntStateOf(0) }
    /** The engine's line for the position you are looking at, started as your turn begins. */
    val ahead = remember { arrayOfNulls<Pair<String, Deferred<EngineLine?>>>(1) }
    val judging = remember { mutableListOf<Job>() }
    /** Review game: how many moves of the finished game the board shows; null while playing. */
    var review by remember { mutableStateOf<Int?>(null) }
    /** The rival had not been beaten when this game began: a win is the first. */
    var firstWin by remember { mutableStateOf(rival.name !in Progress.beaten) }
    /** Which game this is, so the rival's lines start somewhere new and its theme from the top. */
    var gameNumber by remember { mutableIntStateOf(picked?.gameNumber ?: (System.currentTimeMillis() / 1000 % 997).toInt()) }

    // Read version so the screen redraws after every move.
    @Suppress("UNUSED_VARIABLE") val tick = version
    val position = game.position
    val playerToMove = position.whiteToMove == playWhite
    val over = game.isOver || resigned

    /** Has the engine look at your position while you think, so your move is graded the moment it lands. */
    fun lookAhead() {
        if (game.isOver || resigned || game.position.whiteToMove != playWhite) return
        val fen = game.position.fen
        if (ahead[0]?.first == fen) return
        // The line before it is left to finish: the move just played may still be waiting on it.
        ahead[0] = fen to scope.async { engine.analyze(fen, Judge.DEPTH, 1, Judge.TIME_MS).firstOrNull() }
    }

    fun stopJudging() {
        judging.forEach { it.cancel() }; judging.clear()
        reading = 0; shownVerdict = null; peek = null
    }

    /** Reads the move you just played, from the position it was played in. */
    fun judge(before: Position, move: Move, ply: Int, token: Game) {
        val line = ahead[0]?.takeIf { it.first == before.fen }?.second
        reading += 1
        judging += scope.launch {
            try {
                val verdict = Judge.read(engine, ply, before, move, line?.await()) ?: return@launch
                // A take-back or a new game since: the move is no longer there to grade.
                if (game !== token || game.moves.getOrNull(ply)?.move?.uci != verdict.playedUci) return@launch
                verdicts = verdicts.filter { it.ply != ply } + verdict
                shownVerdict = verdict
                launch { delay(4000); if (shownVerdict == verdict && peek == null) shownVerdict = null }
            } finally {
                reading = (reading - 1).coerceAtLeast(0)
            }
        }
    }

    /** The slips of this game, ready to practice the moment it ends. */
    fun keepSlips() {
        com.chessgamekiller.app.learn.Dna.noteFresh(
            verdicts.filter { (it.grade == Grade.MISTAKE || it.grade == Grade.BLUNDER) && it.bestUci != null }
                .map { com.chessgamekiller.app.learn.Slip(it.fenBefore, it.playedUci, it.bestUci!!, "mistake", 0) },
        )
    }

    /** The finished game goes to Your games with every graded move, so it can be rewound. Late grades are kept as they land. */
    fun keepGame(unfinished: Boolean = false) {
        val ended = game.isOver || resigned
        if ((!ended && !unfinished) || game.moves.isEmpty() || GameRehearsal.on) return
        val won = if (resigned) false else game.whiteWon?.let { it == playWhite }
        com.chessgamekiller.app.games.Vault.record(
            com.chessgamekiller.app.games.SavedGame.build(
                id = savedId, date = System.currentTimeMillis(), opponent = rival.title, rival = rival.name, playerIsWhite = playWhite,
                result = if (!ended) com.chessgamekiller.app.games.GameResult.UNFINISHED else when (won) {
                    true -> com.chessgamekiller.app.games.GameResult.WIN
                    false -> com.chessgamekiller.app.games.GameResult.LOSS
                    null -> com.chessgamekiller.app.games.GameResult.DRAW
                },
                accuracy = Judge.accuracy(verdicts), uci = game.moves.map { it.move.uci },
                moments = verdicts.sortedBy { it.ply }.map { com.chessgamekiller.app.games.SavedMoment.of(it, playWhite) },
            ),
        )
    }

    /** ☆ Save: the game stays in Analyze › Your games for good, while it is still being played too. */
    fun toggleSaved() {
        val vault = com.chessgamekiller.app.games.Vault
        if (vault.game(savedId) == null) keepGame(unfinished = true)
        if (vault.game(savedId) != null) vault.toggleStar(savedId)
    }

    fun finished() {
        if (game.isOver) {
            val won = game.whiteWon?.let { it == playWhite }
            val torch = TorchFinale.of(game.position, game.status, playWhite)
            if (torch != null) {
                // Every checkmate: the dark, the torch on the fallen king and a war horn first.
                finale = torch; finaleDone = false
                sounds.playHorn()
            } else {
                sounds.playEnd(won)
                showEnd = true
            }
            // A rehearsed game (the tap tests' one move from mate) counts for nothing.
            if (!recorded && !GameRehearsal.on) {
                recorded = true
                val score = when (won) { true -> 1.0; false -> 0.0; null -> 0.5 }
                Progress.record(rival, score, helped = playedHint)
                // Chess DNA: Leo reads the game's moves in the background.
                com.chessgamekiller.app.learn.Dna.recordGame(context, rival.name, playWhite, game.moves.map { it.move.uci }, score)
                tellTheArmy(won)
                Progress.noteGame(rival, won, game.moves.size, Judge.accuracy(verdicts), helped = playedHint)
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
            lookAhead()
        }
    }

    /** [graded] is off for a move Leo plays for you: it was his, not yours. */
    fun play(move: Move, graded: Boolean = true) {
        if (!playerToMove || thinking || over) return
        val before = game.position
        val ply = game.moves.size
        val played = runCatching { game.play(move) }.getOrNull() ?: return
        // Leo's own move, or the very move a hint was showing.
        if (!graded || shownHints.shown(before.fen, before.normalize(played.move).uci)) playedHint = true
        if (graded) judge(before, played.move, ply, game)
        sounds.playMove(played.san)
        if (played.san.endsWith("+")) com.chessgamekiller.app.show.RivalTheme.stepBack()
        leoReply = null
        version++
        finished()
        rivalMove()
    }

    fun takeBack() {
        // The Ashen King allows no takebacks.
        if (!rival.allowsHelp) return
        rivalJob?.cancel(); thinking = false
        // Back to the player's own turn: one or two moves.
        if (game.moves.isEmpty()) return
        helped = true
        undos++
        finale = null; finaleDone = false
        stopJudging()
        game.undo()
        if (game.position.whiteToMove != playWhite && game.moves.isNotEmpty()) game.undo()
        verdicts = verdicts.filter { it.ply < game.moves.size }
        if (game.position.whiteToMove != playWhite) rivalMove() else lookAhead()
        leoReply = null
        version++
    }

    fun newGame() {
        rivalJob?.cancel(); thinking = false
        stopJudging()
        firstWin = rival.name !in Progress.beaten
        game = Game(); resigned = false; showEnd = false; leoReply = null; recorded = false; reel = null
        finale = null; finaleDone = false
        helped = false; playedHint = false; shownHints.clear(); armyHero = null; armyNews = emptyList()
        verdicts = emptyList(); review = null
        // A new game over one under way: the old one is no longer waiting to be resumed.
        KeptGames.clear(savedId)
        savedId = java.util.UUID.randomUUID().toString()
        gameNumber += 1
        version++
        if (!playWhite) rivalMove() else lookAhead()
    }

    LaunchedEffect(Unit) { if (game.position.whiteToMove != playWhite) rivalMove() else lookAhead() }
    // The torchlight stays behind the summary, and goes with it.
    LaunchedEffect(showEnd) { if (!showEnd && finaleDone) { finale = null; finaleDone = false } }
    // The board steps back for three seconds, then returns to the game.
    LaunchedEffect(peek) {
        val shown = peek ?: return@LaunchedEffect
        delay(3000)
        if (peek == shown) { peek = null; if (!over) shownVerdict = null }
    }
    LaunchedEffect(over, reading) { if (over && reading == 0) keepSlips() }
    LaunchedEffect(over, reading, verdicts.size, version) {
        if (over) keepGame()
        // A game saved while it is being played is kept up to its newest move.
        else if (com.chessgamekiller.app.games.Vault.isStarred(savedId)) keepGame(unfinished = true)
    }
    // The rival's theme under the game, quiet, until the game ends or leaves the screen.
    val themeOn = Progress.themesOn
    LaunchedEffect(over, gameNumber, themeOn) {
        if (over || !themeOn) com.chessgamekiller.app.show.RivalTheme.rest(1500)
        else com.chessgamekiller.app.show.RivalTheme.play(context, rival, gameNumber)
    }
    DisposableEffect(Unit) { onDispose { com.chessgamekiller.app.show.RivalTheme.rest(800) } }
    // The game under way is written to the phone after every move, grade and take-back, and let
    // go when it ends: leaving (Home, Back, an alert's tap, Android ending the app) loses nothing.
    LaunchedEffect(version, verdicts.size, helped, over) {
        if (GameRehearsal.on) return@LaunchedEffect
        if (over || game.moves.isEmpty()) KeptGames.clear(savedId)
        else KeptGames.keep(
            KeptGame(
                id = savedId, rival = rival.name, playWhite = playWhite, uci = game.moves.map { it.move.uci },
                helped = helped, gameNumber = gameNumber, verdicts = verdicts.sortedBy { it.ply }, at = System.currentTimeMillis(),
            ),
        )
    }

    var flipped by remember { mutableStateOf(!playWhite) }
    // Hints, as the iPhone's dock has them: off until asked for; then the engine's first choice
    // for your move is named under your line and its squares are marked on the board.
    var hintsOn by remember { mutableStateOf(false) }
    var hint by remember { mutableStateOf<Pair<String, Move>?>(null) }
    LaunchedEffect(hintsOn, version, over) {
        hint = null
        if (!hintsOn || over || game.position.whiteToMove != playWhite) return@LaunchedEffect
        helped = true
        lookAhead()
        val fen = game.position.fen
        val line = ahead[0]?.takeIf { it.first == fen }?.second?.await() ?: return@LaunchedEffect
        val here = game.position
        val move = line.moves.firstOrNull()?.let { Move.fromUci(it) }?.let { here.normalize(it) }?.takeIf { here.isLegal(it) } ?: return@LaunchedEffect
        if (here.fen == fen) { hint = fen to move; shownHints.note(fen, move.uci) }
    }
    val hinted = hint?.takeIf { it.first == position.fen && playerToMove && !thinking && !over }?.second
    var coachOpen by remember { mutableStateOf(false) }
    var menuOpen by remember { mutableStateOf(false) }
    // The open coach (the iPhone's CoachOrb, expanded): the score, Leo's picks once asked for,
    // and the talk box once Talk it through is pressed.
    var talking by remember { mutableStateOf(false) }
    // Back closes what lies open first (the menu's own dialogs close themselves): the coach,
    // Review game's steps. Then it leaves; the game waits on Home as Resume.
    BackHandler {
        when {
            coachOpen -> { coachOpen = false; talking = false }
            over && review != null -> { review = null; peek = null; showEnd = true }
            else -> { rivalJob?.cancel(); onExit() }
        }
    }
    // Move hints (You > Settings): on, the picks are ready the moment the coach opens.
    var picksOn by remember { mutableStateOf(Progress.moveHints) }
    var picks by remember { mutableStateOf<Pair<String, List<Pick>>?>(null) }
    var score by remember { mutableStateOf<Pair<String, com.chessgamekiller.app.engine.Eval>?>(null) }
    LaunchedEffect(coachOpen, version, over) {
        if (!coachOpen || over || game.position.whiteToMove != playWhite) return@LaunchedEffect
        lookAhead()
        val fen = game.position.fen
        val line = ahead[0]?.takeIf { it.first == fen }?.second?.await() ?: return@LaunchedEffect
        score = fen to line.eval
    }
    LaunchedEffect(coachOpen, picksOn, version, over) {
        if (!coachOpen || !picksOn || over || !rival.allowsHelp || game.position.whiteToMove != playWhite) return@LaunchedEffect
        val here = game.position
        if (picks?.first == here.fen) return@LaunchedEffect
        helped = true
        val found = engine.analyze(here.fen, Judge.DEPTH, 2, Judge.TIME_MS).mapNotNull { line ->
            val move = line.moves.firstOrNull()?.let { Move.fromUci(it) }?.let { here.normalize(it) }?.takeIf { here.isLegal(it) } ?: return@mapNotNull null
            Pick(move, here.san(move), line.eval)
        }
        picks = here.fen to found.distinctBy { it.move.uci }.take(2)
        // Only the picks the coach lists count as shown (Runner-up off lists the first alone).
        picks?.second?.take(if (Progress.runnerUp) 2 else 1)?.forEach { shownHints.note(here.fen, it.move.uci) }
    }
    // Your last move's grade, for the orb's face and the open coach.
    val lastMine = (game.moves.size - 1 downTo 0).firstOrNull { (it % 2 == 0) == playWhite }
    val lastVerdict = verdicts.firstOrNull { it.ply == lastMine }
    val view = androidx.compose.ui.platform.LocalView.current
    // Haptics (You > Settings): a light tick as each move lands, yours and the rival's.
    LaunchedEffect(game.moves.size) {
        if (game.moves.isNotEmpty() && Progress.hapticsOn) view.performHapticFeedback(android.view.HapticFeedbackConstants.CLOCK_TICK)
    }
    val lead = rivalLead(position, playWhite)

    // The game as on the iPhone (ContentView): Home, the game's title and ••• in the bar; the
    // rival's card above a board that runs edge to edge; the moves on glass under it beside the
    // Tilted / Flat switch; and a floating glass dock with your line, Leo's orb and Undo and Flip.
    Box(Modifier.fillMaxSize().background(Palette.night)) {
        com.chessgamekiller.app.ui.RoomLight(Modifier.fillMaxWidth().height(320.dp))
        // The dock lies over the foot of the page, as on the iPhone: opening the coach moves
        // nothing above it, so the board never shifts or redraws under your finger.
        // The bars that hold words grow with the phone's font size, so no line is cut off; the
        // room kept for the dock grows with it. At the usual size they are as they were.
        val fontScale = androidx.compose.ui.platform.LocalDensity.current.fontScale
        val dockHeight = com.chessgamekiller.app.ui.Fit.barHeight(base = 80f, words = 73f, fontScale = fontScale).dp
        val movesHeight = com.chessgamekiller.app.ui.Fit.barHeight(base = 44f, words = 18f, fontScale = fontScale).dp
        Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().padding(bottom = 20.dp + dockHeight)) {
            Row(
                Modifier.fillMaxWidth().heightIn(min = 54.dp).padding(horizontal = 16.dp),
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
                        // ☆ Save keeps the game for Analyze › Your games, while it is still being played too.
                        val starred = com.chessgamekiller.app.games.Vault.isStarred(savedId)
                        DropdownMenuItem(
                            text = { Text(if (starred) "Saved for analysis" else "Save for analysis", style = Type.body) },
                            leadingIcon = { Text(if (starred) "★" else "☆", style = Type.heading.copy(fontSize = 19.sp, color = if (starred) Palette.gold else Palette.ink)) },
                            enabled = game.moves.isNotEmpty(),
                            onClick = { menuOpen = false; toggleSaved() },
                            modifier = Modifier.testTag("game-save"),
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
                // The board shows the game; or, for a moment, the position before a move you
                // missed with the better move in gold; or the move Review game has stepped to.
                val peeked = peek?.let { v -> Position.fromFen(v.fenBefore)?.let { it to v } }
                val shownPly = review?.coerceIn(0, game.moves.size)
                val boardPosition = peeked?.first ?: shownPly?.let { if (it == 0) game.start else game.moves[it - 1].after } ?: position
                TorchStage(
                    finale = finale,
                    flipped = flipped,
                    onDone = {
                        if (!finaleDone) {
                            finaleDone = true
                            sounds.playEnd(game.whiteWon?.let { it == playWhite })
                            showEnd = true
                        }
                    },
                ) {
                    com.chessgamekiller.app.ui.GameBoard(
                        position = boardPosition,
                        flipped = flipped,
                        lastMove = when {
                            peeked != null -> null
                            shownPly != null -> game.moves.getOrNull(shownPly - 1)?.move
                            else -> game.lastMove
                        },
                        arrows = when {
                            peeked != null -> listOfNotNull(peeked.second.bestUci?.let { Move.fromUci(it) }?.let { com.chessgamekiller.app.ui.BoardArrow(it.from, it.to, com.chessgamekiller.app.ui.BoardArrow.Tone.BEST) })
                            shownPly != null -> emptyList()
                            else -> leoReply?.arrows ?: emptyList()
                        },
                        highlights = if (peeked != null || shownPly != null) emptySet() else leoReply?.squares ?: hinted?.let { setOf(it.from, it.to) } ?: emptySet(),
                        interactive = playerToMove && !thinking && !over && peeked == null,
                        onMove = ::play,
                    )
                }
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 16.dp).height(movesHeight),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    val stepped = review
                    if (stepped != null) {
                        // Review game: step through it, one move at a time.
                        BarButton(Modifier.testTag("review-prev"), onClick = { peek = null; review = (stepped - 1).coerceAtLeast(0) }) {
                            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Move back", tint = Palette.ink, modifier = Modifier.size(20.dp))
                        }
                        Box(Modifier.weight(1f).fillMaxHeight().glass(CircleShape).padding(horizontal = 14.dp), contentAlignment = Alignment.Center) {
                            val san = game.moves.getOrNull(stepped - 1)?.san
                            Text(
                                if (san == null) "The start" else "${(stepped + 1) / 2}${if (stepped % 2 == 1) "." else "..."} $san   ·   $stepped of ${game.moves.size}",
                                style = Type.small.copy(color = Palette.ink, fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"),
                                maxLines = 1,
                                modifier = Modifier.testTag("review-move"),
                            )
                        }
                        BarButton(Modifier.testTag("review-next"), onClick = { peek = null; review = (stepped + 1).coerceAtMost(game.moves.size) }) {
                            Icon(Icons.AutoMirrored.Filled.ArrowForward, contentDescription = "Move forward", tint = Palette.ink, modifier = Modifier.size(20.dp))
                        }
                    } else {
                        Box(Modifier.weight(1f).fillMaxHeight().glass(CircleShape).padding(horizontal = 14.dp), contentAlignment = Alignment.CenterStart) {
                            val seen = peek
                            if (seen != null) Text("Before ${seen.played}", style = Type.small.copy(color = Palette.gold, fontWeight = FontWeight.SemiBold), maxLines = 1, modifier = Modifier.testTag("peek-caption"))
                            else MoveRibbon(game.moves.map { it.san })
                        }
                        TiltSwitch()
                    }
                }
                if (over && review != null) {
                    com.chessgamekiller.app.ui.QuietButton("Done reviewing", modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp).testTag("review-done")) { review = null; peek = null; showEnd = true }
                } else if (over) {
                    GoldButton("Play again", modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp).testTag("play-again")) { newGame() }
                }
            }

        }
        // The dock, as the iPhone's board style draws it: Home's glass sheet across the foot
        // of the screen with your line, Leo's orb, Undo and Flip. The orb opens the coach in it.
        run {
            val dockShape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)
            // The open coach stands on the page's own color: through bare glass the board and
            // the move line showed between Leo's words.
            val backing by androidx.compose.animation.core.animateFloatAsState(if (coachOpen) 1f else 0f, androidx.compose.animation.core.tween(190), label = "coach backing")
            Column(
                Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .background(Palette.night.copy(alpha = backing), dockShape)
                    .glass(dockShape)
                    // Touches on the glass stay on the glass: nothing under the open coach moves.
                    .pointerInput(Unit) { detectTapGestures { } }
                    // The box you type to Leo in rides above the keyboard.
                    .imePadding()
                    .navigationBarsPadding()
                    .animateContentSize(androidx.compose.animation.core.tween(190, easing = androidx.compose.animation.core.FastOutSlowInEasing)),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                // A tip, once: what the circle is after your first move, what Undo costs after the first one.
                com.chessgamekiller.app.first.GameTips(
                    playerMoves = (game.moves.size + if (playWhite) 1 else 0) / 2, undos = undos, blocked = coachOpen || over,
                )
                // The grabber: a tap or a pull down closes the coach.
                Box(
                    Modifier
                        .fillMaxWidth()
                        .then(
                            if (coachOpen) Modifier
                                .clickable(
                                    interactionSource = remember { androidx.compose.foundation.interaction.MutableInteractionSource() },
                                    indication = null, onClickLabel = "Close the coach",
                                ) { coachOpen = false }
                                .pointerInput(Unit) { detectVerticalDragGestures { _, drag -> if (drag > 4f) coachOpen = false } }
                                .testTag("coach-close")
                            else Modifier,
                        )
                        .padding(top = 7.dp, bottom = if (coachOpen) 9.dp else 0.dp),
                    contentAlignment = Alignment.Center,
                ) { Box(Modifier.size(36.dp, 5.dp).clip(CircleShape).background(Palette.ink.copy(alpha = 0.22f))) }
                if (coachOpen && !over) {
                    // With the keyboard up on a small phone the coach is taller than the room left:
                    // it scrolls inside the dock, so Leo's answer and the box both stay in reach.
                    Box(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState())) {
                        CoachPanel(
                            rival = rival,
                            thinking = thinking,
                            reading = reading > 0 && lastVerdict == null,
                            last = lastVerdict,
                            score = score?.takeIf { it.first == position.fen && playerToMove }?.second,
                            picksOn = picksOn,
                            picks = picks?.takeIf { it.first == position.fen && playerToMove && !thinking }?.second,
                            talking = talking,
                            canResign = game.moves.isNotEmpty(),
                            onPeek = { coachOpen = false; shownVerdict = it; peek = it },
                            onShowPicks = { picksOn = true },
                            // Points at the move on the board and leaves the move to you.
                            onPoint = { pick -> helped = true; hint = position.fen to pick.move; shownHints.note(position.fen, pick.move.uci); coachOpen = false },
                            onPlay = { pick -> helped = true; coachOpen = false; play(pick.move, graded = false) },
                            onTalk = { talking = !talking },
                            onAnalyze = { coachOpen = false; onAnalyze(game.position.fen) },
                            onResign = { confirmResign = true },
                            modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 6.dp),
                        ) {
                            LeoPanel(
                                reply = leoReply,
                                busy = leoBusy,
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
                
                    }
                }
                Row(Modifier.fillMaxWidth().height(dockHeight).padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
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
                        // The grade of the move in view: your last one for a few seconds, or the
                        // one Review game has stepped to. A slip can be tapped to see what was missed.
                        val graded = review?.let { r -> verdicts.firstOrNull { it.ply == r - 1 } } ?: shownVerdict
                        if (graded != null && Progress.moveGrades) VerdictLine(graded, peeking = peek == graded) { peek = if (peek == graded) null else graded }
                        else if (hinted != null) Text(
                            "Hint · ${position.san(hinted)}",
                            style = Type.small.copy(fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = Palette.gold), maxLines = 1,
                            modifier = Modifier.testTag("game-hint"),
                        )
                        else if (!rival.allowsHelp && game.moves.size < 2 && !over) Text(
                            "The King allows no takebacks.",
                            style = Type.small.copy(fontSize = 11.5.sp, lineHeight = 15.sp, color = Palette.inkFaint), maxLines = 2,
                            modifier = Modifier.testTag("game-no-takebacks"),
                        )
                        else Taken(takenBy(position, rivalWhite = playWhite), lead = -lead)
                    }
                    CoachOrb(
                        rival = rival,
                        thinking = thinking,
                        over = over,
                        won = game.whiteWon?.let { it == playWhite } ?: (if (resigned) false else null),
                        share = (0.5f - lead * 0.04f).coerceIn(0.05f, 0.95f),
                        open = coachOpen,
                        // Your last move's grade on its face; while the newest waits, it steps aside.
                        grade = lastVerdict?.grade?.takeIf { reading == 0 && Progress.moveGrades },
                        onClick = {
                            if (Progress.hapticsOn) view.performHapticFeedback(android.view.HapticFeedbackConstants.KEYBOARD_TAP)
                            coachOpen = !coachOpen
                            if (!coachOpen) talking = false
                        },
                        // A hold goes straight to Talk it through, as on the iPhone.
                        // Not against the Ashen King, who allows no help: the hold only opens the coach.
                        onHold = {
                            if (Progress.hapticsOn) view.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS)
                            coachOpen = true; talking = rival.allowsHelp
                        },
                        modifier = Modifier.padding(horizontal = 6.dp),
                    )
                    Row(Modifier.weight(1f), horizontalArrangement = Arrangement.SpaceEvenly) {
                        DockButton("Undo", Icons.AutoMirrored.Filled.Undo, enabled = game.moves.isNotEmpty() && !over && rival.allowsHelp, modifier = Modifier.testTag("take-back")) { takeBack() }
                        DockButton("Hints", Icons.Filled.Lightbulb, enabled = !over && rival.allowsHelp, on = hintsOn && rival.allowsHelp, modifier = Modifier.testTag("game-hints")) { if (rival.allowsHelp) hintsOn = !hintsOn }
                        DockButton("Flip", Icons.Filled.SwapVert, modifier = Modifier.testTag("game-flip")) { flipped = !flipped }
                    }
                }
            }
        }
        if (showEnd && over) {
            val kept = com.chessgamekiller.app.games.Vault.game(savedId)
            // The reel is only offered when the game has moments for one.
            val story = kept?.let { com.chessgamekiller.app.games.GameReel.make(it) }?.takeIf { it.highlights.isNotEmpty() }
            GameEndSheet(
                rival = rival,
                playWhite = playWhite,
                result = GameResult.of(rival, playWhite, game.status, resigned, game.whiteWon, game.moves.lastOrNull()?.san, firstWin, helped = playedHint),
                verdicts = verdicts,
                reading = reading > 0,
                hero = armyHero,
                news = armyNews,
                onRematch = { newGame() },
                onHome = { rivalJob?.cancel(); onExit() },
                // Review game is Rewind, as on the iPhone; a game that was not kept steps through its moves here.
                onReview = { if (kept != null && onRewind != null) onRewind(savedId) else { showEnd = false; review = game.moves.size } },
                onPractice = { keepSlips(); onPractice() },
                onDismiss = { showEnd = false },
                saved = if (game.moves.isEmpty()) null else com.chessgamekiller.app.games.Vault.isStarred(savedId),
                onSave = { toggleSaved() },
                onHighlights = story?.let { r -> { reel = r } },
            )
        }
        reel?.let { playing -> com.chessgamekiller.app.games.ReelScreen(playing) { reel = null } }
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
                        tellTheArmy(false)
                        Progress.noteGame(rival, false, game.moves.size, Judge.accuracy(verdicts))
                    }
                }
            },
            dismissButton = { QuietButton("Keep playing") { confirmResign = false } },
        )
    }

}

/** Each grade's color: gold and green for the good ones, amber to red as they cost more. */
fun gradeColor(grade: Grade): Color = when (grade) {
    Grade.CHECKMATE, Grade.BEST -> Palette.gold
    Grade.EXCELLENT, Grade.GOOD -> Palette.good
    Grade.INACCURACY -> Color(0xFFE0B84A)
    Grade.MISTAKE -> Color(0xFFE39A4A)
    Grade.BLUNDER -> Palette.bad
}

/**
 * A move's grade under your line, as the iPhone's dock words it: "Blunder · Rxe6 was the move."
 * A slip carries a small eye and can be tapped: the board steps back and shows the better move.
 */
@Composable
private fun VerdictLine(verdict: Verdict, peeking: Boolean, onPeek: () -> Unit) {
    val canPeek = verdict.grade.isSlip && verdict.bestUci != null
    Row(
        Modifier
            .clip(RoundedCornerShape(8.dp))
            .then(if (canPeek) Modifier.clickable(onClickLabel = "See the move you missed", onClick = onPeek) else Modifier)
            .testTag("verdict"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            buildAnnotatedString {
                withStyle(SpanStyle(color = gradeColor(verdict.grade), fontWeight = FontWeight.Bold)) { append(verdict.grade.title) }
                withStyle(SpanStyle(color = Palette.inkSoft)) { append(" · " + verdict.line) }
            },
            style = Type.small.copy(fontSize = 12.sp),
            maxLines = 2,
            modifier = Modifier.weight(1f, fill = false),
        )
        if (canPeek) {
            Spacer(Modifier.width(5.dp))
            Icon(Icons.Filled.Visibility, contentDescription = null, tint = if (peeking) Palette.gold else Palette.inkFaint, modifier = Modifier.size(14.dp))
        }
    }
}

/** Tap tests start a game some moves in: one move from mate, for the torchlight ending. */
object GameRehearsal {
    var opening: List<String>? = null
    val on: Boolean get() = opening != null

    fun game(): Game = Game().also { g -> opening?.forEach { g.playUci(it) } }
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
 * The rival's words under its name (Rivals/RivalLetters.swift, "Cold Bone"): every rival speaks in
 * carved capitals (Cinzel). The Ashen King's are cold bone white with a thin blood red line down
 * the left; the rivals below him are tarnished silver with no line. Two lines at most, shrinking
 * a little (to 80%) rather than being cut off.
 */
@Composable
private fun RivalWords(line: String, rival: Rival) {
    val bone = rival == Rival.ASHEN_KING
    val dark = Palette.dark
    val ink = if (bone) (if (dark) Color(0.95f, 0.92f, 0.85f) else Color(0.15f, 0.12f, 0.11f))
    else (if (dark) Color(0.76f, 0.77f, 0.80f) else Color(0.27f, 0.27f, 0.29f))
    val blood = if (dark) Color(0.80f, 0.08f, 0.11f) else Color(0.64f, 0.03f, 0.06f)
    val density = androidx.compose.ui.platform.LocalDensity.current
    // A soft black shadow on the dark looks only.
    val shade = if (dark) with(density) { androidx.compose.ui.graphics.Shadow(Color.Black.copy(alpha = 0.85f), androidx.compose.ui.geometry.Offset(0f, 1.dp.toPx()), 3.dp.toPx()) }
    else androidx.compose.ui.graphics.Shadow.None
    androidx.compose.animation.Crossfade(line, label = "taunt") { words ->
        com.chessgamekiller.app.ui.FitText(
            words,
            style = androidx.compose.ui.text.TextStyle(
                fontFamily = com.chessgamekiller.app.ui.Fonts.carved,
                fontWeight = FontWeight.Bold,
                fontSize = 16.5.sp,
                letterSpacing = 0.5.sp,
                lineHeight = 24.sp,
                color = ink,
                shadow = shade,
            ),
            maxLines = 2,
            least = 0.8f,
            modifier = Modifier
                .then(
                    if (bone) Modifier
                        .drawBehind {
                            // The King's thin blood line, a little short of the words at each end.
                            val inset = 2.dp.toPx()
                            val wide = 3.dp.toPx()
                            if (size.height > inset * 2) drawRoundRect(
                                blood, topLeft = Offset(0f, inset), size = androidx.compose.ui.geometry.Size(wide, size.height - inset * 2),
                                cornerRadius = androidx.compose.ui.geometry.CornerRadius(wide / 2, wide / 2),
                            )
                        }
                        .padding(start = 10.dp)
                    else Modifier,
                )
                .testTag("rival-taunt"),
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

/** The iPhone's glass pane: smoked obsidian by night, frosted porcelain by day, with the thin rim every pane wears. */
private fun Modifier.glass(shape: androidx.compose.ui.graphics.Shape, edge: Edge = Edge.GLASS): Modifier =
    this
        .shadow(10.dp, shape, ambientColor = Color.Black.copy(alpha = if (Palette.dark) 0.5f else 0.12f), spotColor = Color.Black.copy(alpha = if (Palette.dark) 0.5f else 0.12f))
        .clip(shape)
        .background(Palette.glass)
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
                    // "Club · Elo ~1600", as on the iPhone's card.
                    Text(
                        "${rival.levelName} · Elo ${rival.elo}",
                        style = Type.small.copy(fontSize = 11.sp, color = (if (Palette.dark) Color.White else Palette.ink).copy(alpha = 0.6f)),
                        maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false).testTag("rival-strength"),
                    )
                    Spacer(Modifier.width(8.dp))
                    Taken(taken, lead = 0)
                }
                // Rival banter (You > Settings): off, the rival plays in silence.
                if (Progress.banterOn) RivalWords(line, rival)
            }
        }
    }
}

/** A dock control: its icon with its name under it. One that is switched on is gold, with a bead under it. */
@Composable
private fun DockButton(
    title: String, icon: androidx.compose.ui.graphics.vector.ImageVector, modifier: Modifier = Modifier,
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
            .clickable(enabled = enabled, onClick = onClick)
            .defaultMinSize(minWidth = 44.dp, minHeight = 56.dp)
            .padding(horizontal = 2.dp, vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Icon(icon, contentDescription = null, tint = ink, modifier = Modifier.size(23.dp))
        Spacer(Modifier.height(4.dp))
        Text(title, style = Type.small.copy(fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, color = ink), maxLines = 1)
        Box(Modifier.padding(top = 2.dp).size(3.dp).clip(CircleShape).background(if (on && enabled) Palette.gold else Color.Transparent))
    }
}

/**
 * Leo's orb in the dock (CoachOrb): a gauge round it with your share of the game in gold, the
 * rival's in grey, meeting at the tick at the top when it is even; inside, sparkles, the rival's
 * coin breathing while it thinks, or the result once the game is over. A tap opens Leo.
 */
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
private fun CoachOrb(
    rival: Rival, thinking: Boolean, over: Boolean, won: Boolean?, share: Float, open: Boolean,
    grade: Grade?, onClick: () -> Unit, onHold: () -> Unit, modifier: Modifier = Modifier,
) {
    // It answers the finger at once: the orb dips the moment it is touched.
    val touch = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
    val pressed by touch.collectIsPressedAsState()
    val dip by androidx.compose.animation.core.animateFloatAsState(
        if (pressed) 0.9f else 1f, androidx.compose.animation.core.spring(dampingRatio = 0.6f, stiffness = 900f), label = "dip",
    )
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
            .graphicsLayer { scaleX = dip; scaleY = dip }
            .clip(CircleShape)
            .background(faint.copy(alpha = if (Palette.dark) 0.055f else 0.04f))
            .border(0.75.dp, Brush.linearGradient(listOf(accent.copy(alpha = if (open) 0.8f else 0.35f), faint.copy(alpha = 0.08f))), CircleShape)
            .combinedClickable(
                interactionSource = touch,
                indication = androidx.compose.foundation.LocalIndication.current,
                onClickLabel = if (open) "Close the coach" else "Open the coach",
                onLongClickLabel = "Talk it through",
                onLongClick = onHold,
                onClick = onClick,
            )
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
            grade != null -> Box(Modifier.testTag("orb-grade")) { GradeMark(grade, gradeColor(grade)) }
            else -> Icon(Icons.Filled.AutoAwesome, null, tint = accent, modifier = Modifier.size(22.dp))
        }
    }
}

/** Tilted / Flat beside the moves, as on the iPhone (BoardViewSwitch): the one in use sits in a gilded capsule. */
@Composable
private fun TiltSwitch() {
    val shape = CircleShape
    Row(Modifier.fillMaxHeight().glass(shape).padding(3.dp), verticalAlignment = Alignment.CenterVertically) {
        for ((label, tilted) in listOf("3D" to true, "Flat" to false)) {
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
