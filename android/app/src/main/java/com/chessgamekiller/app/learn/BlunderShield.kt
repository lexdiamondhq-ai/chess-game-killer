package com.chessgamekiller.app.learn

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.Sounds
import com.chessgamekiller.app.engine.ChessEngine
import com.chessgamekiller.app.engine.EngineLine
import com.chessgamekiller.app.engine.Engines
import com.chessgamekiller.app.engine.Eval
import com.chessgamekiller.app.ui.BoardArrow
import com.chessgamekiller.app.ui.ChessBoard
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.ceil
import kotlin.random.Random

/**
 * Blunder Shield, as on the iPhone (Puzzles/BlunderShield.swift): a position and two moves.
 * One is safe, the other loses something. Pick the safe one before the gold ring runs out.
 * Ten positions make a round; every safe pick in a row grows the shield.
 *
 * Positions come from your own game mistakes first (the move you played against the engine's),
 * then from the Lichess pack: a puzzle starts with the opponent's blunder, so that move is the
 * bad one and Stockfish names a safe one beside it.
 */
data class ShieldPosition(
    val id: String,
    /** The position, with the side choosing to move. */
    val fen: String,
    /** The move that keeps everything, in engine notation. */
    val safe: String,
    /** The move that loses something. */
    val blunder: String,
    /** From one of your own games. */
    val yours: Boolean,
) {
    val moverWhite: Boolean get() = fen.split(' ').getOrNull(1) != "b"
}

/** One of the two cards: the move as people read it, and a few words on what it does. */
data class ShieldOption(val uci: String, val san: String, val words: String, val isSafe: Boolean)

enum class ShieldOutcome { SAFE, BLUNDERED, TIMED_OUT }

object Shield {
    /** Positions in a round. */
    const val ROUND = 10
    /** Seconds to pick in. */
    const val SECONDS = 10
    /** How far behind the side to move may be with the safe move and still call it safe: a pawn and a half. */
    const val WORST_SAFE = -150

    fun holds(e: Eval): Boolean = if (e.mate != null) e.mate > 0 else (e.cp ?: 0) >= WORST_SAFE

    private fun legal(fen: String, uci: String): Move? {
        val p = Position.fromFen(fen) ?: return null
        val m = Move.fromUci(uci)?.let { p.normalize(it) } ?: return null
        return m.takeIf { p.isLegal(it) }
    }

    /** A game mistake, when both moves are legal and differ. */
    fun from(slip: Slip): ShieldPosition? {
        if (slip.played.isEmpty() || slip.played.take(4) == slip.best.take(4)) return null
        if (legal(slip.fen, slip.best) == null || legal(slip.fen, slip.played) == null) return null
        return ShieldPosition("mistake-${slip.fen.hashCode()}", slip.fen, slip.best, slip.played, yours = true)
    }

    /**
     * A Lichess puzzle's opening blunder beside the engine's move there, when the engine's move is
     * another move and holds the position (not already lost before the blunder).
     */
    fun from(puzzle: DailyPuzzle, line: EngineLine?): ShieldPosition? {
        val blunder = puzzle.moves.firstOrNull() ?: return null
        val best = line ?: return null
        val safe = best.moves.firstOrNull() ?: return null
        if (safe.take(4) == blunder.take(4) || !holds(best.eval)) return null
        if (legal(puzzle.fen, safe) == null || legal(puzzle.fen, blunder) == null) return null
        return ShieldPosition("lichess-${puzzle.id}", puzzle.fen, safe, blunder, yours = false)
    }

    fun option(fen: String, uci: String, isSafe: Boolean): ShieldOption? {
        val p = Position.fromFen(fen) ?: return null
        val m = legal(fen, uci) ?: return null
        return ShieldOption(m.uci, p.san(m), words(p, m), isSafe)
    }

    /** A few plain words for a move: "pawn takes", "queen gives check", "castles". */
    fun words(p: Position, m: Move): String {
        val piece = p[m.from]
        val san = p.san(m)
        if (san.startsWith("O-O")) return "castles"
        if (m.promotion != null) return "pawn promotes"
        val name = when (piece.lowercaseChar()) {
            'k' -> "king"; 'q' -> "queen"; 'r' -> "rook"; 'b' -> "bishop"; 'n' -> "knight"; else -> "pawn"
        }
        val takes = 'x' in san
        val check = san.endsWith("+") || san.endsWith("#")
        return when {
            takes && check -> "$name takes with check"
            takes -> "$name takes"
            check -> "$name gives check"
            else -> "$name moves"
        }
    }

    /** Leo's line on a round. */
    fun summary(safe: Int): String = when {
        safe >= ROUND -> "Ten out of ten. Not one piece given away. That is a wall."
        safe >= 8 -> "Strong. You spotted almost every trap. Look once more at the ones that got through."
        safe >= 5 -> "Good work. The traps that got you are worth a second look: a quick check before every move stops them."
        else -> "Traps are sneaky. Before each move ask: what can they take after this? It gets easier fast."
    }

    /** Leo's word on a pick. */
    fun verdict(outcome: ShieldOutcome, yours: Boolean, safe: String, blunder: String): String = when (outcome) {
        ShieldOutcome.SAFE ->
            if (yours) "Shielded. In your game you played $blunder. This time you saw the trap."
            else "Shielded. $safe keeps everything. $blunder walks into a trap, shown in red."
        ShieldOutcome.BLUNDERED ->
            if (yours) "That's the move you played in your game, and it cost you. $safe was safe."
            else "$blunder loses something: see the red arrow. $safe was the safe move."
        ShieldOutcome.TIMED_OUT -> "Time's up. $safe was safe; $blunder walks into a trap."
    }

    /**
     * The next position: your own mistakes first, then a puzzle the engine checks. Puzzles sit a
     * little below your puzzle rating, since spotting a trap is easier than finding the win, and
     * never today's, so Today's Move isn't given away.
     */
    suspend fun find(engine: ChessEngine, library: Library, own: ArrayDeque<Slip>, used: MutableSet<String>, rating: Int, random: Random): ShieldPosition? {
        while (own.isNotEmpty()) {
            val made = from(own.removeFirst()) ?: continue
            if (used.add(made.id)) return made
        }
        val today = library.dailyPuzzle()?.id
        val near = (rating - 200).coerceAtLeast(600)
        val pool = library.daily.filter { it.id != today && "lichess-${it.id}" !in used }
        if (pool.isEmpty()) return null
        // The closest in strength first, a random handful at a time.
        val close = pool.sortedBy { kotlin.math.abs(it.rating - near) }.take(60).shuffled(random)
        for (puzzle in close.take(8)) {
            used += "lichess-${puzzle.id}"
            val line = engine.analyze(puzzle.fen, 14, 1, 600).firstOrNull()
            from(puzzle, line)?.let { return it }
        }
        return null
    }
}

private enum class ShieldStage { LOADING, CHOOSING, REVEALED, SUMMARY, EMPTY }

@Composable
fun BlunderShieldScreen(library: Library, onExit: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val sounds = remember { Sounds(context) }
    val engine = remember { Engines.get(context) }
    val own = remember { ArrayDeque(Dna.slips(null).shuffled()) }
    val used = remember { HashSet<String>() }
    val random = remember { Random(System.nanoTime()) }

    var stage by remember { mutableStateOf(ShieldStage.LOADING) }
    var position by remember { mutableStateOf<ShieldPosition?>(null) }
    var options by remember { mutableStateOf<List<ShieldOption>>(emptyList()) }
    var picked by remember { mutableStateOf<ShieldOption?>(null) }
    var outcome by remember { mutableStateOf<ShieldOutcome?>(null) }
    var outcomes by remember { mutableStateOf<List<ShieldOutcome>>(emptyList()) }
    var shield by remember { mutableIntStateOf(0) }
    var longest by remember { mutableIntStateOf(0) }
    var newBest by remember { mutableStateOf(false) }
    var startedAt by remember { mutableLongStateOf(0L) }
    var stoppedAt by remember { mutableLongStateOf(0L) }
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    val limitMs = Shield.SECONDS * 1000L
    var finder by remember { mutableStateOf<Job?>(null) }

    fun reveal(option: ShieldOption?) {
        if (stage != ShieldStage.CHOOSING) return
        picked = option
        stoppedAt = System.currentTimeMillis()
        val result = when {
            option == null -> ShieldOutcome.TIMED_OUT
            option.isSafe -> ShieldOutcome.SAFE
            else -> ShieldOutcome.BLUNDERED
        }
        outcome = result
        outcomes = outcomes + result
        shield = if (result == ShieldOutcome.SAFE) shield + 1 else 0
        longest = maxOf(longest, shield)
        if (shield > Progress.shieldBest) { newBest = true; Progress.noteShield(shield) }
        sounds.playMove(if (result == ShieldOutcome.SAFE) "e4" else "exd5")
        stage = ShieldStage.REVEALED
    }

    fun present() {
        stage = ShieldStage.LOADING
        finder?.cancel()
        finder = scope.launch {
            var next: ShieldPosition? = null
            var cards: List<ShieldOption> = emptyList()
            // A position whose two cards can both be written; a few tries before giving up.
            for (attempt in 0 until 4) {
                val found = Shield.find(engine, library, own, used, Training.puzzleRating, random) ?: break
                val safe = Shield.option(found.fen, found.safe, true)
                val blunder = Shield.option(found.fen, found.blunder, false)
                if (safe != null && blunder != null) { next = found; cards = if (random.nextBoolean()) listOf(safe, blunder) else listOf(blunder, safe); break }
            }
            if (next == null) {
                stage = if (outcomes.isEmpty()) ShieldStage.EMPTY else ShieldStage.SUMMARY
                return@launch
            }
            position = next
            options = cards
            picked = null
            outcome = null
            startedAt = System.currentTimeMillis()
            now = startedAt
            stage = ShieldStage.CHOOSING
        }
    }

    LaunchedEffect(Unit) { present() }
    DisposableEffect(Unit) { onDispose { finder?.cancel() } }
    // The ring: wall-clock time, so coming back from the background lands where it should.
    LaunchedEffect(stage, startedAt) {
        while (stage == ShieldStage.CHOOSING) {
            now = System.currentTimeMillis()
            if (now - startedAt >= limitMs) { reveal(null); break }
            delay(100)
        }
    }

    val round = outcomes.size
    val safeCount = outcomes.count { it == ShieldOutcome.SAFE }
    val showing = stage == ShieldStage.CHOOSING || stage == ShieldStage.REVEALED
    Column(Modifier.fillMaxSize().testTag("shield")) {
        Box {
            LearnTopBar(
                when (stage) {
                    ShieldStage.CHOOSING, ShieldStage.REVEALED ->
                        "Position ${(round + if (stage == ShieldStage.REVEALED) 0 else 1).coerceAtMost(Shield.ROUND)} of ${Shield.ROUND} · ${if (position?.moverWhite != false) "White" else "Black"} to move"
                    ShieldStage.LOADING -> "Setting up the next position"
                    ShieldStage.SUMMARY -> "Round complete"
                    ShieldStage.EMPTY -> "Pick the safe move"
                },
                "Blunder Shield", onExit,
            )
            if (showing) {
                val left = (limitMs - ((if (stage == ShieldStage.REVEALED) stoppedAt else now) - startedAt)).coerceIn(0, limitMs)
                ShieldRing(left / limitMs.toFloat(), ceil(left / 1000.0).toInt(), Modifier.align(Alignment.BottomEnd).padding(end = 16.dp, bottom = 4.dp))
            }
        }
        when (stage) {
            ShieldStage.LOADING -> Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                Text("Setting a trap…", style = Type.small.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold), modifier = Modifier.testTag("shield-loading"))
            }
            ShieldStage.EMPTY -> Box(Modifier.weight(1f).fillMaxWidth().padding(20.dp), contentAlignment = Alignment.Center) {
                Text("I couldn't set up any positions just now. Try again in a moment.", style = Type.body, textAlign = TextAlign.Center, modifier = Modifier.testTag("shield-empty"))
            }
            ShieldStage.SUMMARY -> Column(
                Modifier.weight(1f).verticalScroll(rememberScrollState()).navigationBarsPadding().padding(16.dp).testTag("shield-summary"),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                Column(Modifier.fillMaxWidth().card(padding = 22.dp, glow = Palette.gold), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("$safeCount", style = Type.title.copy(fontSize = 52.sp, fontFamily = Fonts.display, color = Palette.gold))
                    Text("safe out of $round", style = Type.small.copy(fontSize = 15.sp))
                    Row(Modifier.padding(top = 10.dp).fillMaxWidth()) {
                        Stat("$longest", "longest shield", Modifier.weight(1f))
                        Stat("${Progress.shieldBest}", if (newBest) "new best" else "best ever", Modifier.weight(1f))
                    }
                }
                Text(Shield.summary(safeCount), style = Type.body, textAlign = TextAlign.Center, modifier = Modifier.padding(horizontal = 8.dp))
                GoldButton("Another round", modifier = Modifier.fillMaxWidth().testTag("shield-again")) {
                    outcomes = emptyList(); longest = shield; newBest = false; present()
                }
                QuietButton("Done", modifier = Modifier.fillMaxWidth().testTag("shield-done")) { onExit() }
            }
            ShieldStage.CHOOSING, ShieldStage.REVEALED -> {
                val current = position
                val revealed = stage == ShieldStage.REVEALED
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    if (current != null) {
                        val arrows = if (!revealed) emptyList() else listOfNotNull(
                            Move.fromUci(current.blunder)?.let { BoardArrow(it.from, it.to, BoardArrow.Tone.BAD) },
                            Move.fromUci(current.safe)?.let { BoardArrow(it.from, it.to, BoardArrow.Tone.GOOD) },
                        )
                        ChessBoard(
                            position = remember(current.fen) { Position.fromFen(current.fen) ?: Position.start() },
                            flipped = !current.moverWhite,
                            arrows = arrows,
                            interactive = false,
                            modifier = Modifier.padding(horizontal = 6.dp),
                        )
                    }
                    val safe = options.firstOrNull { it.isSafe }
                    val trap = options.firstOrNull { !it.isSafe }
                    val result = outcome
                    Text(
                        if (revealed && result != null && safe != null && trap != null) Shield.verdict(result, current?.yours == true, safe.san, trap.san)
                        else if (current?.yours == true) "From one of your games. One of these loses something. Pick the safe one."
                        else "One of these loses something. Pick the safe one.",
                        style = Type.body.copy(
                            fontWeight = FontWeight.SemiBold,
                            color = when { !revealed -> Palette.ink; result == ShieldOutcome.SAFE -> Palette.good; else -> Palette.bad },
                        ),
                        textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 22.dp).testTag("shield-words"),
                    )
                    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        options.forEachIndexed { i, option ->
                            ShieldCard(option, revealed, picked == option, Modifier.weight(1f).testTag("shield-move-$i")) { reveal(option) }
                        }
                    }
                    Text(
                        "Shield $shield · Best ${maxOf(Progress.shieldBest, shield)}",
                        style = Type.small.copy(fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Palette.gold, fontFeatureSettings = "tnum"),
                        textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth().testTag("shield-count"),
                    )
                }
                if (revealed) {
                    GoldButton(
                        if (round >= Shield.ROUND) "See your round" else "Next position",
                        modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp).testTag("shield-next"),
                    ) {
                        if (round >= Shield.ROUND) stage = ShieldStage.SUMMARY else present()
                    }
                }
            }
        }
    }
}

/** The gold ring in the corner: it empties as the seconds run out, with the seconds in it. */
@Composable
private fun ShieldRing(fraction: Float, seconds: Int, modifier: Modifier = Modifier) {
    val gold = Palette.gold
    val track = Palette.line
    Box(modifier.size(44.dp).semantics { contentDescription = "$seconds seconds left" }.testTag("shield-ring"), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val w = 3.5.dp.toPx()
            val inset = Offset(w / 2, w / 2)
            val box = Size(size.width - w, size.height - w)
            drawArc(track, 0f, 360f, false, inset, box, style = Stroke(w))
            drawArc(gold, -90f, 360f * fraction.coerceIn(0f, 1f), false, inset, box, style = Stroke(w, cap = StrokeCap.Round))
        }
        Text("$seconds", style = Type.heading.copy(fontSize = 16.sp, fontWeight = FontWeight.Bold, color = gold, fontFeatureSettings = "tnum"))
    }
}

/**
 * One of the two cards: the move, big, and what it does in small words. After the pick the safe
 * card glows green and the other red.
 */
@Composable
private fun ShieldCard(option: ShieldOption, revealed: Boolean, picked: Boolean, modifier: Modifier, onPick: () -> Unit) {
    val shape = RoundedCornerShape(20.dp)
    val tint: Color? = if (!revealed) null else if (option.isSafe) Palette.good else Palette.bad
    Column(
        modifier
            .clip(shape)
            .background(Palette.card)
            .then(if (tint != null) Modifier.background(tint.copy(alpha = 0.16f)) else Modifier)
            .border(if (picked) 2.dp else 1.dp, tint ?: Palette.gold.copy(alpha = 0.45f), shape)
            .clickable(enabled = !revealed, onClickLabel = "Pick ${option.san}", onClick = onPick)
            .defaultMinSize(minHeight = 86.dp)
            .padding(horizontal = 8.dp, vertical = 14.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
    ) {
        Text(option.san, style = Type.title.copy(fontSize = 26.sp, fontFamily = Fonts.display, fontWeight = FontWeight.SemiBold, color = tint ?: Palette.ink), maxLines = 1)
        Text(
            if (!revealed) option.words else if (option.isSafe) "safe" else "loses something",
            style = Type.small.copy(fontSize = 12.sp), maxLines = 1,
        )
    }
}

@Composable
private fun Stat(value: String, label: String, modifier: Modifier = Modifier) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = Type.heading.copy(fontSize = 18.sp, fontFeatureSettings = "tnum"))
        Text(label, style = Type.small.copy(fontSize = 12.sp))
    }
}
