package com.chessgamekiller.app.games

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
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
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Sounds
import com.chessgamekiller.app.engine.Engines
import com.chessgamekiller.app.game.Judge
import com.chessgamekiller.app.learn.DrillPanel
import com.chessgamekiller.app.learn.DrillState
import com.chessgamekiller.app.learn.Segments
import com.chessgamekiller.app.learn.Slip
import com.chessgamekiller.app.premium.Premium
import com.chessgamekiller.app.premium.PremiumFeature
import com.chessgamekiller.app.ui.BoardArrow
import com.chessgamekiller.app.ui.GameBoard
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/** How deep "Show me" goes, remembered between games. */
/** Game review (You > Settings, and the switch in Rewind): how deep Leo looks at what could have been. */
object RewindSettings {
    fun level(context: Context): ReviewLevel =
        context.getSharedPreferences("games", Context.MODE_PRIVATE).getString("rewind.level", null)
            ?.let { name -> ReviewLevel.entries.firstOrNull { it.name == name } } ?: ReviewLevel.CLUB

    fun keep(context: Context, level: ReviewLevel) {
        context.getSharedPreferences("games", Context.MODE_PRIVATE).edit().putString("rewind.level", level.name).apply()
    }
}

/**
 * Rewind (Rewind/RewindView.swift): a finished game told as a story. The board above, the game's
 * line below it to drag through, and Leo's word on each moment that mattered. At a mistake: walk
 * the better line, follow the other side's best tries or play your own move against Stockfish,
 * then take the move back and find it yourself. With Premium, Leo also talks through the whole
 * game once, the board following his words.
 */
@Composable
fun RewindScreen(
    gameId: String,
    onBack: () -> Unit,
    startAt: Int? = null,
    opensReview: Boolean = false,
    onPlayAgain: ((SavedGame) -> Unit)? = null,
) {
    val context = LocalContext.current
    remember { Vault.load(context); DeepReviews.start(context); true }
    val game = Vault.game(gameId)
    if (game == null) {
        // Deleted while it was open.
        LaunchedEffect(Unit) { onBack() }
        return
    }
    val scope = rememberCoroutineScope()
    val engine = remember { Engines.get(context) }
    val moments = game.keyMoments

    var ply by remember(gameId) {
        val first = game.toRewrite.firstOrNull { it.ply !in game.rewritten } ?: game.keyMoments.firstOrNull()
        mutableIntStateOf((startAt ?: first?.let { it.ply - 1 } ?: game.moves.size).coerceIn(0, game.moves.size))
    }
    var level by remember { mutableStateOf(RewindSettings.level(context)) }
    var explorer by remember(gameId) { mutableStateOf<LineExplorer?>(null) }
    var autoplay by remember { mutableStateOf<Job?>(null) }
    var replay by remember { mutableStateOf<Job?>(null) }
    var chance by remember(gameId) { mutableStateOf<SavedMoment?>(null) }
    var deep by remember(gameId) { mutableStateOf<DeepReviewPlayer?>(null) }
    /** Where the review last put the board. Anywhere else, you have taken the board back. */
    var deepPly by remember { mutableStateOf<Int?>(null) }
    var kept by remember(gameId) { mutableStateOf(DeepReviews.has(gameId)) }
    var confirmDelete by remember { mutableStateOf(false) }

    /** The moment the board is on: the position before it was played, or just after. */
    val focused = moments.firstOrNull { it.ply == ply + 1 } ?: moments.firstOrNull { it.ply == ply }
    val note = remember(focused) { focused?.let { RewindNote.make(it) } }

    fun stopAutoplay() { autoplay?.cancel(); autoplay = null }
    fun stopReplay() { replay?.cancel(); replay = null }
    fun stopGhost() {
        stopAutoplay()
        explorer?.cancel()
        explorer = null
    }

    /** You moved the board yourself: a line closes, the replay stops and the coach waits. */
    fun go(to: Int) {
        val next = to.coerceIn(0, game.moves.size)
        stopReplay()
        if (explorer != null) stopGhost()
        deep?.let { if (next != deepPly) it.pause() }
        ply = next
    }

    fun startAutoplay() {
        stopAutoplay()
        val line = explorer ?: return
        if (line.atEnd) line.go(0)
        autoplay = scope.launch {
            while (isActive) {
                delay(1400)
                if (line.atEnd) {
                    if (line.thinking && line.steps.size < line.level.depth) continue
                    break
                }
                line.stepForward()
            }
            autoplay = null
        }
    }

    /** Opens the better line from the moment on the board, and plays it. */
    fun startGhost() {
        val moment = focused ?: return
        val line = moment.bestLine.ifEmpty { listOfNotNull(moment.bestUci) }
        if (line.isEmpty()) return
        stopGhost(); stopReplay()
        // The board shows the moment from before it was played.
        ply = moment.ply - 1
        val made = LineExplorer(moment.fenBefore, line, game.playerIsWhite, level, engine, scope)
        if (made.steps.isEmpty()) return
        explorer = made
        made.refresh()
        startAutoplay()
    }

    /** Takes today's free full Rewind for this game (this game again today is free). */
    fun fullRewind(): Boolean {
        if (Premium.use(PremiumFeature.FULL_REWIND, game.id)) return true
        Premium.offer(PremiumFeature.FULL_REWIND)
        return false
    }

    /** Plays the game from where the board is (from the start, when it is at the end), a move every 1.4 s. */
    fun startReplay() {
        stopReplay()
        if (ply >= game.moves.size) ply = 0
        replay = scope.launch {
            while (isActive) {
                delay(1400)
                if (ply >= game.moves.size) break
                ply += 1
            }
            replay = null
        }
    }

    fun closeDeep() {
        deep?.close()
        deep = null
        deepPly = null
        kept = DeepReviews.has(game.id)
    }

    /** The AI notice before the first review that has to be written. */
    var aiNotice by remember { mutableStateOf(false) }

    /** Opens Leo's review of this game. One kept with the game is free to hear again; a new one is Premium's. */
    fun openDeep() {
        stopGhost(); stopReplay()
        if (!DeepReviews.has(game.id) && !Premium.canUse(PremiumFeature.DEEP_REVIEW, game.id)) {
            Premium.offer(PremiumFeature.DEEP_REVIEW)
            return
        }
        // A new review sends the game to be written: the first one asks before it goes (AiNotice).
        if (!DeepReviews.has(game.id) && !com.chessgamekiller.app.AiNotices.isAgreed(context, com.chessgamekiller.app.AiNotice.REVIEW)) {
            aiNotice = true
            return
        }
        val player = DeepReviewPlayer(game, scope, context.applicationContext) { Premium.use(PremiumFeature.DEEP_REVIEW, game.id) }
        deepPly = null
        deep = player
        player.start()
    }

    if (aiNotice) {
        com.chessgamekiller.app.AiNoticeDialog(
            com.chessgamekiller.app.AiNotice.REVIEW,
            onAgree = { aiNotice = false; openDeep() },
            onNotNow = { aiNotice = false },
        )
    }

    // The board follows the part being read. A part about no one move leaves it where it is.
    val reading = deep
    val readingIndex = reading?.index
    val readingPhase = reading?.phase
    LaunchedEffect(reading, readingIndex, readingPhase) {
        if (reading != null && readingPhase == DeepReviewPlayer.Phase.PLAYING) {
            val stop = reading.part?.boardPly(game)
            deepPly = stop ?: ply
            if (stop != null && stop != ply) ply = stop
        }
    }
    LaunchedEffect(gameId) { if (opensReview && deep == null) openDeep() }
    DisposableEffect(gameId) { onDispose { autoplay?.cancel(); replay?.cancel(); explorer?.cancel(); deep?.close() } }

    fun back() {
        // Out of the review or a line first, then out of Rewind.
        when {
            chance != null -> chance = null
            deep != null -> closeDeep()
            explorer != null -> stopGhost()
            else -> onBack()
        }
    }
    BackHandler { back() }

    chance?.let { moment ->
        SecondChance(game, moment, onClose = { chance = null })
        return
    }

    // What the board shows: the game at the ply, the better line being walked, or the review's stop.
    val line = explorer
    val part = reading?.part?.takeIf { it.boardPly(game) == ply }
    var shownFen = game.positions[ply.coerceIn(0, game.positions.size - 1)]
    var lastMove: Move? = null
    var arrows = emptyList<BoardArrow>()
    var highlights = emptySet<Int>()
    when {
        line != null -> {
            shownFen = line.fen
            lastMove = line.current?.let { Move.fromUci(it.uci) }
            arrows = listOfNotNull(
                line.next?.let { Move.fromUci(it.uci) }?.let { BoardArrow(it.from, it.to, BoardArrow.Tone.BEST) },
                line.branches.firstOrNull()?.moves?.firstOrNull()?.let { Move.fromUci(it) }?.let { BoardArrow(it.from, it.to, BoardArrow.Tone.INFO) },
            )
        }
        part != null && part.kind == "mistake" -> {
            // Before the mistake: the move played and the engine's move, drawn.
            val moment = game.moments.firstOrNull { it.ply == part.ply }
            arrows = listOfNotNull(
                moment?.let { Move.fromUci(it.uci) }?.let { BoardArrow(it.from, it.to, BoardArrow.Tone.BAD) },
                moment?.bestUci?.let { Move.fromUci(it) }?.let { BoardArrow(it.from, it.to, BoardArrow.Tone.BEST) },
            )
        }
        else -> {
            if (ply > 0) lastMove = remember(gameId, ply) { game.uciAt(ply)?.let { Move.fromUci(it) } }
            // Before a moment's move: where it went from, lit.
            if (focused != null && focused.ply == ply + 1) Move.fromUci(focused.uci)?.let { highlights = setOf(it.from) }
        }
    }
    val position = remember(shownFen) { Position.fromFen(shownFen) ?: Position.start() }

    // Solid and touch-tight: the finished game may sit underneath (Review game on its scoreboard).
    Column(Modifier.fillMaxSize().background(Palette.night).pointerInput(Unit) { detectTapGestures { } }.testTag("rewind")) {
        // Header: back, where you are, and a rematch.
        Row(Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 6.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = { back() }, modifier = Modifier.testTag("rewind-back")) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = if (line == null && reading == null) "Back" else "Back to the game", tint = Palette.ink)
            }
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(
                    (if (line != null) "${line.level.title} review" else "Rewind · vs ${game.opponent}").uppercase(),
                    style = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.2.sp), maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
                Text(
                    when {
                        line != null -> if (line.ownMoveAt == null) "What could have been" else "Your line"
                        ply == 0 -> "The start"
                        // The move being decided: before White's sixth move is "Move 6".
                        else -> "Move ${minOf(game.moveCount, ply / 2 + 1)} of ${game.moveCount}"
                    },
                    style = Type.heading.copy(fontSize = 16.sp), maxLines = 1, modifier = Modifier.testTag("rewind-position"),
                )
            }
            Box(Modifier.widthIn(min = 48.dp), contentAlignment = Alignment.CenterEnd) {
                if (onPlayAgain != null && game.rival != null && line == null && reading == null) {
                    Text(
                        "Rematch", style = Type.button.copy(fontSize = 13.sp, color = Palette.ink),
                        modifier = Modifier.clip(RoundedCornerShape(50)).clickable { onPlayAgain(game) }.padding(horizontal = 10.dp, vertical = 12.dp).testTag("rewind-rematch"),
                    )
                }
            }
        }

        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).navigationBarsPadding()) {
            GameBoard(
                position = position,
                flipped = !game.playerIsWhite,
                lastMove = lastMove,
                arrows = arrows,
                interactive = line != null,
                highlights = highlights,
                onMove = { m -> stopAutoplay(); line?.play(m.uci) },
                modifier = Modifier.padding(horizontal = 6.dp),
            )
            Lifeline(
                game, ply,
                Modifier.padding(top = 10.dp, start = 8.dp, end = 8.dp).fillMaxWidth().height(if (line == null) 78.dp else 56.dp),
                ghost = if (line != null && focused != null) {
                    val mine = if (focused.byWhite == game.playerIsWhite) focused.before else -focused.before
                    (focused.ply - 1) to (line.eval?.let { Judge.winningChances(it) } ?: mine)
                } else null,
                onPly = { go(it) },
                onMoment = { go(it.ply - 1) },
            )
            if (line == null && reading == null) {
                // Back a move, play, forward a move: in a long game the line is too fine to drag to one move.
                Row(Modifier.fillMaxWidth().padding(top = 2.dp), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
                    RoundButton(Icons.AutoMirrored.Filled.KeyboardArrowLeft, "Previous move", "rewind-prev", enabled = ply > 0, small = true) { go(ply - 1) }
                    Spacer(Modifier.width(10.dp))
                    RoundButton(
                        if (replay == null) Icons.Filled.PlayArrow else Icons.Filled.Pause, if (replay == null) "Play the game" else "Pause",
                        "rewind-play", enabled = game.moves.isNotEmpty(), small = true,
                    ) { if (replay == null) startReplay() else stopReplay() }
                    Spacer(Modifier.width(10.dp))
                    RoundButton(Icons.AutoMirrored.Filled.KeyboardArrowRight, "Next move", "rewind-next", enabled = ply < game.moves.size, small = true) { go(ply + 1) }
                }
                if (DeepReviewRequest.offered(game)) {
                    DeepReviewRow(kept = kept, open = Premium.opens(PremiumFeature.DEEP_REVIEW), modifier = Modifier.padding(horizontal = 12.dp).padding(top = 10.dp)) { openDeep() }
                }
            }
            if (line != null) {
                Segments(
                    ReviewLevel.entries.map { it to it.title }, line.level, "explorer-level",
                    Modifier.padding(horizontal = 12.dp).padding(top = 8.dp), key = { it.name.lowercase() },
                ) { picked -> level = picked; RewindSettings.keep(context, picked); line.changeLevel(picked) }
            }

            // The card: the review, the line being walked, or Leo's word on the moment.
            Column(Modifier.padding(horizontal = 12.dp).padding(top = 10.dp, bottom = 12.dp).fillMaxWidth().card(padding = 16.dp, radius = 26.dp).testTag("rewind-card")) {
                when {
                    reading != null -> DeepReviewCard(reading, onClose = { closeDeep() })
                    line != null && focused != null -> ExplorerCard(
                        line, canTryIt = focused.ply !in game.rewritten, playing = autoplay != null,
                        onTouch = { stopAutoplay() }, onPlay = { startAutoplay() },
                        onTryIt = { stopGhost(); chance = focused },
                    )
                    else -> {
                        if (focused != null && note != null) {
                            MomentText(game, focused, note)
                            val rewritten = focused.ply in game.rewritten
                            if (note.isLesson && focused.bestUci != null) {
                                Row(Modifier.fillMaxWidth().padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                    QuietButton("Show me", modifier = Modifier.weight(1f).testTag("rewind-show")) { if (fullRewind()) startGhost() }
                                    if (!rewritten) GoldButton("Take it back", modifier = Modifier.weight(1f).testTag("rewind-take-back")) {
                                        if (fullRewind()) { stopReplay(); chance = focused }
                                    }
                                }
                            }
                        } else {
                            Text(if (ply == 0) "The start" else game.moveName(ply), style = Type.heading.copy(fontSize = 19.sp), modifier = Modifier.testTag("rewind-move"))
                            Text(
                                when {
                                    moments.isNotEmpty() -> "Drag along the line to move through the game, or tap a dot to jump to a moment."
                                    // A game with a person is kept without grades, so it isn't called clean.
                                    game.isPlayersOwn -> "A clean game: nothing here needs rewriting."
                                    else -> "Drag along the line to move through the game."
                                },
                                style = Type.body.copy(fontSize = 15.sp, color = Palette.inkSoft), modifier = Modifier.padding(top = 6.dp),
                            )
                            game.accuracy?.let {
                                Text("Accuracy $it%  ·  ${game.result.title}", style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold), modifier = Modifier.padding(top = 8.dp))
                            }
                        }
                        // Back and forward through the moments, with where you are among them.
                        val previous = moments.lastOrNull { it.ply - 1 < ply && it.ply != ply }
                        val next = moments.firstOrNull { it.ply - 1 > ply }
                        val index = focused?.let { f -> moments.indexOfFirst { it.ply == f.ply } }?.takeIf { it >= 0 }
                        Row(Modifier.fillMaxWidth().padding(top = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                "‹ ${previous?.numbered ?: "Start"}", style = Type.button.copy(fontSize = 13.sp, color = if (previous != null) Palette.ink else Palette.inkFaint), maxLines = 1,
                                modifier = Modifier.clip(RoundedCornerShape(50)).clickable(enabled = previous != null) { previous?.let { go(it.ply - 1) } }.padding(vertical = 8.dp).testTag("rewind-moment-prev"),
                            )
                            Text(
                                when {
                                    moments.isEmpty() -> "No moments"
                                    index != null -> "${index + 1} of ${moments.size} moments"
                                    else -> "${moments.size} moments"
                                },
                                style = Type.small.copy(fontSize = 12.5.sp), textAlign = TextAlign.Center, modifier = Modifier.weight(1f).testTag("rewind-moments"),
                            )
                            Text(
                                "${next?.numbered ?: "End"} ›", style = Type.button.copy(fontSize = 13.sp, color = if (next != null) Palette.ink else Palette.inkFaint), maxLines = 1,
                                modifier = Modifier.clip(RoundedCornerShape(50)).clickable(enabled = next != null) { next?.let { go(it.ply - 1) } }.padding(vertical = 8.dp).testTag("rewind-moment-next"),
                            )
                        }
                    }
                }
            }
            if (line == null && reading == null) {
                Text(
                    "Delete this game", style = Type.small.copy(fontSize = 12.5.sp, color = Palette.inkFaint),
                    modifier = Modifier.align(Alignment.CenterHorizontally).clip(RoundedCornerShape(50)).clickable { confirmDelete = true }.padding(horizontal = 14.dp, vertical = 10.dp).testTag("rewind-delete"),
                )
            }
        }
    }

    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            containerColor = Palette.card,
            title = { Text("Delete this game?", style = Type.heading) },
            text = { Text("It leaves Your games, with its moments and Leo's review.", style = Type.body) },
            confirmButton = { QuietButton("Delete", modifier = Modifier.testTag("rewind-delete-confirm")) { confirmDelete = false; Vault.delete(game.id); onBack() } },
            dismissButton = { QuietButton("Keep it") { confirmDelete = false } },
        )
    }
}

/** A round gold well with a fine rim, as the step and play buttons wear. */
@Composable
private fun RoundButton(icon: ImageVector, label: String, tag: String, enabled: Boolean = true, small: Boolean = false, onClick: () -> Unit) {
    val side = if (small) 36.dp else 44.dp
    Box(
        Modifier.size(side).clip(CircleShape).background(Palette.gold.copy(alpha = 0.12f)).border(0.75.dp, Palette.gold.copy(alpha = 0.35f), CircleShape)
            .clickable(enabled = enabled, onClickLabel = label, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) { Icon(icon, contentDescription = label, tint = Palette.ink.copy(alpha = if (enabled) 0.85f else 0.3f), modifier = Modifier.size(if (small) 20.dp else 22.dp)) }
}

/** A small colored name for the moment: "Missed mate", or "Rewritten" once it is fixed. */
@Composable
private fun MomentTag(text: String, color: Color, modifier: Modifier = Modifier, tag: String = "moment-tag") {
    Row(
        modifier.clip(RoundedCornerShape(50)).background(color.copy(alpha = if (Palette.dark) 0.17f else 0.10f))
            .border(0.75.dp, color.copy(alpha = 0.35f), RoundedCornerShape(50)).padding(horizontal = 12.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(7.dp).clip(CircleShape).background(color))
        Spacer(Modifier.width(6.dp))
        Text(text, style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = color), maxLines = 1, modifier = Modifier.testTag(tag))
    }
}

@Composable
private fun MomentText(game: SavedGame, moment: SavedMoment, note: RewindNote) {
    val rewritten = moment.ply in game.rewritten
    val color = RewindColors.of(moment, rewritten)
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        MomentTag(if (rewritten) "Rewritten" else note.tag, color, tag = "rewind-tag")
        Spacer(Modifier.weight(1f))
        Text(moment.numbered, style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold))
    }
    Text(if (rewritten) "You found it." else note.title, style = Type.title.copy(fontSize = 21.sp), modifier = Modifier.padding(top = 10.dp).testTag("rewind-title"))
    Text(
        if (rewritten) "This moment is rewritten. ${if (game.leftToRewrite == 0) "Every moment in this game is fixed." else "${game.leftToRewrite} left in this game."}" else note.detail,
        style = Type.body.copy(fontSize = 15.sp, lineHeight = 21.sp, color = Palette.inkSoft), modifier = Modifier.padding(top = 6.dp).testTag("rewind-detail"),
    )
}

/** The better line from a moment: every move tappable, Leo's word on the one on the board, and the other side's best tries. */
@Composable
private fun ExplorerCard(line: LineExplorer, canTryIt: Boolean, playing: Boolean, onTouch: () -> Unit, onPlay: () -> Unit, onTryIt: () -> Unit) {
    Column(Modifier.testTag("explorer-card")) {
        // Every move of the line; the one on the board is lit.
        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            StepPill("Start", lit = line.cursor == 0, own = false, tag = "explorer-step-0") { onTouch(); line.go(0) }
            for (step in line.steps) {
                StepPill(step.numbered, lit = line.cursor == step.index + 1, own = line.ownMoveAt == step.index, tag = "explorer-step-${step.index + 1}") { onTouch(); line.go(step.index + 1) }
            }
            if (line.thinking && line.atEnd) Text("…", style = Type.heading.copy(color = Palette.inkSoft), modifier = Modifier.padding(horizontal = 8.dp))
        }
        Text(line.sentence, style = Type.heading.copy(fontSize = 16.sp, lineHeight = 22.sp), modifier = Modifier.padding(top = 12.dp).testTag("explorer-sentence"))
        val eval = line.eval
        if (eval != null) {
            Row(Modifier.padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("Here: ${LineNarrator.outlook(Judge.winningChances(eval))}", style = Type.small.copy(fontSize = 13.5.sp), modifier = Modifier.testTag("explorer-outlook"))
                if (line.level.showsNumbers) {
                    Spacer(Modifier.width(6.dp))
                    Text(
                        eval.label(), style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold),
                        modifier = Modifier.clip(RoundedCornerShape(50)).background(Palette.ink.copy(alpha = 0.08f)).padding(horizontal = 6.dp, vertical = 2.dp),
                    )
                }
            }
        } else if (line.thinking) {
            Text("Stockfish is looking…", style = Type.small.copy(fontSize = 13.5.sp), modifier = Modifier.padding(top = 4.dp))
        }
        if (line.branches.isNotEmpty()) {
            // The other side's best tries here (both sides' on Grandmaster), to follow instead.
            Text(
                (if (line.playerToMove) "Or you could play" else "If they try instead").uppercase(),
                style = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.2.sp), modifier = Modifier.padding(top = 14.dp, bottom = 6.dp),
            )
            line.branches.forEachIndexed { i, branch ->
                Row(
                    Modifier.fillMaxWidth().padding(bottom = 6.dp).clip(RoundedCornerShape(12.dp)).background(Palette.ink.copy(alpha = 0.05f))
                        .clickable { onTouch(); line.follow(branch) }.defaultMinSize(minHeight = 38.dp).padding(horizontal = 12.dp).testTag("explorer-branch-$i"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(branch.san, style = Type.button.copy(fontSize = 14.sp, color = Palette.ink), modifier = Modifier.widthIn(min = 54.dp))
                    Text(branch.note, style = Type.small.copy(fontSize = 13.5.sp), modifier = Modifier.weight(1f).padding(start = 10.dp), maxLines = 1)
                    if (line.level.showsNumbers) Text(branch.eval.label(), style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold))
                    Text("  ↳", style = Type.small.copy(fontSize = 13.sp, color = Palette.inkFaint))
                }
            }
        }
        if (line.ownMoveAt == null) {
            Text("Move a piece on the board to try a move of your own.", style = Type.small.copy(fontSize = 12.5.sp), modifier = Modifier.padding(top = 12.dp))
        }
        Row(Modifier.fillMaxWidth().padding(top = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            RoundButton(Icons.AutoMirrored.Filled.KeyboardArrowLeft, "Previous move", "explorer-prev", enabled = line.cursor > 0) { onTouch(); line.stepBack() }
            Spacer(Modifier.width(8.dp))
            RoundButton(if (playing) Icons.Filled.Pause else Icons.Filled.PlayArrow, if (playing) "Pause" else "Play the line", "explorer-play") { if (playing) onTouch() else onPlay() }
            Spacer(Modifier.width(8.dp))
            RoundButton(Icons.AutoMirrored.Filled.KeyboardArrowRight, "Next move", "explorer-next", enabled = !line.atEnd) { onTouch(); line.stepForward() }
            Spacer(Modifier.weight(1f))
            if (canTryIt) GoldButton("Try it myself", modifier = Modifier.testTag("explorer-try"), onClick = onTryIt)
            else Text("✓ Rewritten", style = Type.button.copy(fontSize = 14.sp, color = Palette.gold))
        }
    }
}

@Composable
private fun StepPill(text: String, lit: Boolean, own: Boolean, tag: String, onClick: () -> Unit) {
    Text(
        if (own) "☞ $text" else text, maxLines = 1,
        style = Type.button.copy(fontSize = 13.5.sp, color = if (lit) Palette.gold else Palette.inkSoft),
        modifier = Modifier.clip(RoundedCornerShape(10.dp)).background(if (lit) Palette.gold.copy(alpha = 0.16f) else Palette.ink.copy(alpha = 0.05f))
            .clickable(onClick = onClick).padding(horizontal = 10.dp, vertical = 7.dp).testTag(tag),
    )
}

/** Leo's coin, as the coach wears it beside his words. */
@Composable
private fun LeoCoin(size: Int) {
    Box(
        Modifier.size(size.dp).clip(CircleShape).background(Brush.verticalGradient(listOf(Palette.goldTop, Palette.goldFoot))),
        contentAlignment = Alignment.Center,
    ) { Text("♞", fontSize = (size / 2).sp, color = Palette.onMetal) }
}

/** The way in to the deep review, under the game's line. */
@Composable
fun DeepReviewRow(kept: Boolean, open: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val shape = RoundedCornerShape(20.dp)
    Row(
        modifier.fillMaxWidth().clip(shape).background(Palette.gold.copy(alpha = 0.10f)).border(0.75.dp, Palette.gold.copy(alpha = 0.3f), shape)
            .clickable(onClick = onClick).defaultMinSize(minHeight = 56.dp).padding(horizontal = 12.dp, vertical = 8.dp).testTag("rewind-deep"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LeoCoin(36)
        Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
            Text("Leo's deep review", style = Type.heading.copy(fontSize = 15.5.sp), maxLines = 1)
            Text(
                when {
                    kept -> "Hear it again"
                    open -> "The whole game, in about 90 seconds"
                    else -> "Premium · the whole game, in about 90 seconds"
                },
                style = Type.small.copy(fontSize = 12.sp), maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
        }
        Box(
            Modifier.size(36.dp).clip(CircleShape).background(Palette.gold.copy(alpha = 0.12f)).border(0.75.dp, Palette.gold.copy(alpha = 0.35f), CircleShape),
            contentAlignment = Alignment.Center,
        ) { Icon(if (open || kept) Icons.Filled.PlayArrow else Icons.Filled.Lock, contentDescription = null, tint = Palette.gold, modifier = Modifier.size(18.dp)) }
    }
}

/** The deep review while it plays: who is talking, the chapter, the words, and the way through its parts. */
@Composable
private fun DeepReviewCard(player: DeepReviewPlayer, onClose: () -> Unit) {
    val phase = player.phase
    Column(Modifier.testTag("deep-card")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            LeoCoin(40)
            Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
                Text(
                    (if (player.waitingForVoice && phase == DeepReviewPlayer.Phase.PLAYING) "Leo's voice is on its way" else "Leo's deep review").uppercase(),
                    style = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.2.sp), maxLines = 1,
                )
                Text(
                    when (phase) {
                        DeepReviewPlayer.Phase.LOADING -> "Going through your game"
                        DeepReviewPlayer.Phase.FAILED -> "No review this time"
                        else -> player.part?.label ?: ""
                    },
                    style = Type.heading.copy(fontSize = 16.sp), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.testTag("deep-chapter"),
                )
            }
            Box(
                Modifier.size(36.dp).clip(CircleShape).background(Palette.gold.copy(alpha = 0.12f)).border(0.75.dp, Palette.gold.copy(alpha = 0.35f), CircleShape)
                    .clickable(onClickLabel = "Close the review", onClick = onClose).testTag("deep-close"),
                contentAlignment = Alignment.Center,
            ) { Text("✕", style = Type.button.copy(fontSize = 13.sp, color = Palette.ink.copy(alpha = 0.85f))) }
        }
        when (phase) {
            DeepReviewPlayer.Phase.LOADING -> {
                Text("About fifteen seconds.", style = Type.body.copy(fontSize = 15.sp), modifier = Modifier.padding(top = 16.dp).testTag("deep-waiting"))
                Text("He reads every move before he says a word.", style = Type.small.copy(fontSize = 13.5.sp), modifier = Modifier.padding(top = 6.dp))
            }
            DeepReviewPlayer.Phase.FAILED -> {
                Text(player.problem ?: DeepReviewPlayer.problem("internal"), style = Type.body.copy(fontSize = 15.sp, color = Palette.inkSoft), modifier = Modifier.padding(top = 16.dp).testTag("deep-problem"))
                GoldButton("Try again", modifier = Modifier.padding(top = 14.dp).testTag("deep-retry")) { player.start() }
            }
            else -> {
                // One thin bar for each part; the ones read so far are gold.
                Row(Modifier.fillMaxWidth().padding(top = 14.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    for (i in 0 until maxOf(player.partCount, 1)) {
                        Box(Modifier.weight(1f).height(3.dp).clip(RoundedCornerShape(50)).background(if (i <= player.index) Palette.gold else Palette.ink.copy(alpha = 0.14f)))
                    }
                }
                Text(
                    player.part?.text ?: "", style = Type.body.copy(fontSize = 16.sp, lineHeight = 23.sp),
                    modifier = Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 12.dp).testTag("deep-text"),
                )
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    RoundButton(Icons.AutoMirrored.Filled.KeyboardArrowLeft, "Previous part", "deep-prev", enabled = player.index > 0) { player.go(player.index - 1) }
                    Spacer(Modifier.width(8.dp))
                    val playing = phase == DeepReviewPlayer.Phase.PLAYING
                    RoundButton(
                        if (playing) Icons.Filled.Pause else Icons.Filled.PlayArrow,
                        if (playing) "Pause" else if (phase == DeepReviewPlayer.Phase.FINISHED) "Hear it again" else "Play", "deep-play",
                    ) { if (playing) player.pause() else player.resume() }
                    Spacer(Modifier.width(8.dp))
                    RoundButton(Icons.AutoMirrored.Filled.KeyboardArrowRight, "Next part", "deep-next", enabled = player.index + 1 < player.partCount) { player.go(player.index + 1) }
                    Spacer(Modifier.weight(1f))
                    if (phase == DeepReviewPlayer.Phase.FINISHED) GoldButton("Done", modifier = Modifier.testTag("deep-done"), onClick = onClose)
                    else Text("${player.index + 1} of ${player.partCount}", style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold), modifier = Modifier.testTag("deep-count"))
                }
            }
        }
    }
}

/** Taking a move back: the position before it, against the clock of nobody, to find the better one. */
@Composable
private fun SecondChance(game: SavedGame, moment: SavedMoment, onClose: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val sounds = remember { Sounds(context) }
    var solved by remember(moment.ply) { mutableStateOf(false) }
    val state = remember(game.id, moment.ply) {
        val drill = Slip(moment.fenBefore, moment.uci, moment.bestUci ?: moment.uci, "mistake", 0).asDrill(moment.ply)
        DrillState(drill, scope, Engines.get(context), null, null, sounds, onFinished = { outcome ->
            if (outcome.solved) {
                solved = true
                Vault.markRewritten(moment.ply, game.id)
            }
        }).also { it.begin() }
    }
    Column(Modifier.fillMaxSize().background(Palette.night).pointerInput(Unit) { detectTapGestures { } }.testTag("chance")) {
        Row(Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("SECOND CHANCE", style = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.2.sp))
                Text(moment.numbered, style = Type.heading.copy(fontSize = 17.sp))
            }
            QuietButton(if (state.done) "Done" else "Close", modifier = Modifier.testTag("chance-close"), onClick = onClose)
        }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).navigationBarsPadding()) {
            DrillPanel(state) {
                if (solved) Text(
                    "✓ Rewritten", style = Type.heading.copy(fontSize = 17.sp, color = Palette.gold), textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp).testTag("chance-rewritten"),
                )
                GoldButton("Back to the game", modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp).testTag("chance-done"), onClick = onClose)
            }
        }
    }
}
