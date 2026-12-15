package com.chessgamekiller.app.learn

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Sounds
import com.chessgamekiller.app.engine.Engines
import com.chessgamekiller.app.engine.Eval
import com.chessgamekiller.app.premium.Premium
import com.chessgamekiller.app.premium.PremiumFeature
import com.chessgamekiller.app.ui.BoardArrow
import com.chessgamekiller.app.ui.ChessBoard
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import com.chessgamekiller.chess.squareName
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// MARK: - The Calculation door

/**
 * Calculation (the iPhone's CalculationDoorView): the rooms that train seeing further and missing less.
 * Candidate moves and Guess the Move are Premium's; free players get one See ahead a day.
 */
@Composable
fun CalculationPage(onBack: () -> Unit, open: (String) -> Unit) {
    val context = LocalContext.current
    remember { Think.load(context); Vision.load(context); true }
    val games = remember { Masters.masters(context).size + Masters.classics(context).size }
    val roomsOpen = Premium.opens(PremiumFeature.TRAINING_ROOMS)
    RoomPage("Learn", "Calculation", "calculation-page", onBack, intro = "Strong players see further and miss less. These train exactly that.") {
        RoomSection("In your head")
        RoomRow(
            "☰", "Candidate moves", "Name your best two or three moves before you choose. Leo shows what you missed.", "calc-candidates",
            value = if (!roomsOpen) "Premium" else if (Think.rounds > 0) "Best ${Think.bestRound}" else null,
        ) { if (roomsOpen) open("candidates") else Premium.offer(PremiumFeature.TRAINING_ROOMS) }
        RoomRow(
            "◐", "See ahead",
            "The moves are read out but the pieces stay still. Play them in your head, then find the winner. Blindfold hides the pieces too.",
            "calc-see-ahead", value = if (Think.seeAheadBest > 1) "Best ${Think.seeAheadBest}" else null,
        ) { if (Premium.use(PremiumFeature.CALCULATION_DRILL)) open("see-ahead") else Premium.offer(PremiumFeature.CALCULATION_DRILL) }

        RoomSection("Board vision")
        RoomRow("⌖", "Board scan", "Find every check, capture and threat. The Traffic Light, until it's automatic.", "calc-scan", value = Vision.scanStatus) { open("board-scan") }
        RoomRow("▦", "Coordinates", "Know every square at a glance. Thirty seconds, as many as you can.", "calc-coordinates", value = Vision.coordinatesStatus) { open("coordinates") }

        RoomSection("Like a grandmaster")
        RoomRow(
            "♚", "Guess the Move",
            "Sit in a grandmaster's chair. Guess every move of a famous classic or a recent top game and get scored against the master.",
            "calc-guess", value = if (roomsOpen) "$games games" else "Premium",
        ) { if (roomsOpen) open("guess") else Premium.offer(PremiumFeature.TRAINING_ROOMS) }
    }
}

// MARK: - Candidate moves

private enum class CandidatePhase { LOADING, SETUP, LISTING, CHECKING, JUDGED, SUMMARY, EMPTY }

private fun candidatePrompt(listed: Int): String = when (listed) {
    0 -> "Which moves deserve a closer look? Move a piece to add one, up to three."
    1 -> "Good. What else? Look at checks, captures and threats."
    2 -> "One more, or check your list with me."
    else -> "That's your list. Tap a move below to drop it, or check it with me."
}

/**
 * Candidate moves (the iPhone's CandidateMovesView): a real position, and before choosing, the player names up to
 * three moves worth a look. Leo then shows the winner, his own top three and what each listed move does. Five
 * positions make a round, five points each.
 */
@Composable
fun CandidateMovesScreen(onExit: () -> Unit) {
    val context = LocalContext.current
    remember { Think.load(context); true }
    val scope = rememberCoroutineScope()
    val sounds = remember { Sounds(context) }
    val engine = remember { Engines.get(context) }
    var phase by remember { mutableStateOf(CandidatePhase.LOADING) }
    var puzzle by remember { mutableStateOf<LichessPuzzle?>(null) }
    /** The position the player weighs, after the opponent's move. */
    var faced by remember { mutableStateOf<Position?>(null) }
    var shown by remember { mutableStateOf<Position?>(null) }
    var lastMove by remember { mutableStateOf<Move?>(null) }
    var candidates by remember { mutableStateOf<List<String>>(emptyList()) }
    var message by remember { mutableStateOf("") }
    var tone by remember { mutableStateOf(RoomTone.COACH) }
    var report by remember { mutableStateOf<CandidateReport?>(null) }
    var round by remember { mutableStateOf(CandidateRound()) }
    var used by remember { mutableStateOf<Set<String>>(emptySet()) }
    var lineShown by remember { mutableStateOf(false) }
    var playing by remember { mutableStateOf(false) }
    var newBest by remember { mutableStateOf(false) }

    fun load() {
        phase = CandidatePhase.LOADING
        report = null; candidates = emptyList(); lineShown = false; playing = false; tone = RoomTone.COACH
        scope.launch {
            val pack = Puzzles.ready(context)
            val avoid = Puzzles.recentIds + Think.recentIds + used
            val next = if (pack == null) null else withContext(Dispatchers.Default) {
                ThinkPicker.candidatePosition(pack, Puzzles.rating, avoid, Puzzles.random)
            }
            val start = next?.let { Position.fromFen(it.fen) }
            val setup = if (next == null || start == null) null else next.moves.firstOrNull()?.let { Move.fromUci(it) }?.let { start.normalize(it) }
            if (next == null || start == null || setup == null || !start.isLegal(setup)) {
                phase = CandidatePhase.EMPTY
                return@launch
            }
            val after = start.play(setup)
            puzzle = next
            used = used + next.id
            faced = after
            shown = start
            lastMove = null
            message = "Here's their move."
            phase = CandidatePhase.SETUP
            delay(450)
            sounds.playMove(start.san(setup))
            shown = after
            lastMove = setup
            delay(450)
            message = candidatePrompt(0)
            phase = CandidatePhase.LISTING
        }
    }

    /** A piece moved on the board: the move goes on the list and the piece stays where it was. */
    fun add(move: Move) {
        val position = faced ?: return
        val winner = puzzle?.moves?.getOrNull(1) ?: return
        if (phase != CandidatePhase.LISTING) return
        var made = move
        if (position.needsPromotion(made.from, made.to)) {
            // A pawn reaching the last rank becomes what the winner makes of it, else a queen.
            val w = Move.fromUci(winner)
            val piece = if (w != null && w.from == made.from && w.to == made.to) (w.promotion ?: 'q') else 'q'
            made = Move(made.from, made.to, piece)
        }
        if (!position.isLegal(made)) return
        val uci = made.uci
        if (candidates.any { CandidateJudge.same(it, uci) }) {
            message = "That one's already on your list."
        } else if (candidates.size >= CandidateJudge.TOP_COUNT) {
            message = "Three is plenty. Tap a move below to drop it first."
        } else {
            candidates = candidates + uci
            message = candidatePrompt(candidates.size)
        }
    }

    fun drop(uci: String) {
        if (phase != CandidatePhase.LISTING) return
        candidates = candidates - uci
        message = candidatePrompt(candidates.size)
    }

    fun check() {
        val position = faced ?: return
        val current = puzzle ?: return
        val winner = current.moves.getOrNull(1) ?: return
        if (phase != CandidatePhase.LISTING || candidates.isEmpty()) return
        phase = CandidatePhase.CHECKING
        message = "Let me look at your list…"
        val listed = candidates
        scope.launch {
            val began = System.currentTimeMillis()
            val lines = try { engine.analyze(position.fen, 18, 4, 1200) } catch (e: Exception) { emptyList() }
            // A listed move outside the engine's lines still gets a word: what it leads to.
            val extra = HashMap<String, Eval>()
            if (lines.isNotEmpty()) {
                for (uci in listed) {
                    if (lines.any { line -> line.moves.firstOrNull()?.let { CandidateJudge.same(it, uci) } == true }) continue
                    var eval = CandidateJudge.finalEval(uci, position)
                    if (eval == null) {
                        val move = Move.fromUci(uci)?.let { position.normalize(it) }
                        if (move != null && position.isLegal(move)) {
                            val reply = try { engine.analyze(position.play(move).fen, 14, 1, 500) } catch (e: Exception) { emptyList() }
                            eval = reply.firstOrNull()?.eval?.flipped()
                        }
                    }
                    if (eval != null) extra[uci] = eval
                }
            }
            val waited = System.currentTimeMillis() - began
            if (waited < 700) delay(700 - waited)
            val made = CandidateJudge.report(position, winner, listed, lines, extra, mate = current.mateIn != null)
            report = made
            round = round.add(made)
            Think.record(made, current.id)
            tone = if (made.foundAt != null) RoomTone.SUCCESS else RoomTone.COACH
            message = made.takeaway
            phase = CandidatePhase.JUDGED
        }
    }

    /** Plays the winning line on the board, a move at a time. */
    fun showLine() {
        val position = faced ?: return
        val current = puzzle ?: return
        if (phase != CandidatePhase.JUDGED || playing || lineShown) return
        playing = true
        tone = RoomTone.COACH
        message = "Here's how it goes."
        scope.launch {
            var at: Position = position
            val sans = ArrayList<String>()
            for (uci in current.moves.drop(1)) {
                val move = Move.fromUci(uci)?.let { at.normalize(it) } ?: break
                if (!at.isLegal(move)) break
                delay(650)
                val san = at.san(move)
                sans.add(san)
                sounds.playMove(san)
                at = at.play(move)
                shown = at
                lastMove = move
            }
            message = "The winning line: ${sans.joinToString(" ")}"
            playing = false
            lineShown = true
        }
    }

    fun next() {
        if (phase != CandidatePhase.JUDGED || playing) return
        if (round.isFinished) {
            newBest = Think.finishRound(round.points)
            phase = CandidatePhase.SUMMARY
        } else load()
    }

    LaunchedEffect(Unit) { load() }

    val judged = phase == CandidatePhase.JUDGED || phase == CandidatePhase.SUMMARY
    val number = minOf(CandidateRound.LENGTH, round.reports.size + if (judged) 0 else 1)
    val subtitle = when (phase) {
        CandidatePhase.SUMMARY -> "Round complete"
        CandidatePhase.LOADING, CandidatePhase.EMPTY -> "Name the moves worth a look"
        else -> "Position $number of ${CandidateRound.LENGTH}"
    }
    Column(Modifier.fillMaxSize().testTag("candidates-room")) {
        RoomHeader("Candidate moves", subtitle, "candidates-close", trailing = {
            Column(horizontalAlignment = Alignment.End) {
                Text("${round.points}", style = Type.heading.copy(fontSize = 20.sp, color = Palette.gold), modifier = Modifier.testTag("candidates-points"))
                Text("points", style = Type.small.copy(fontSize = 11.sp))
            }
        }, onClose = onExit)
        val position = shown
        val base = faced
        val current = puzzle
        when {
            phase == CandidatePhase.SUMMARY -> {
                Column(
                    Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).testTag("candidates-summary"),
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Column(Modifier.fillMaxWidth().card(padding = 18.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("${round.points}", style = Type.title.copy(fontSize = 48.sp, color = Palette.gold), modifier = Modifier.testTag("candidates-total"))
                        Text("points out of ${CandidateRound.MAX_POINTS}", style = Type.small.copy(fontSize = 13.sp))
                        if (newBest) RoomChip("New best round", tag = "candidates-new-best")
                    }
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        RoomStat("${round.found} of ${CandidateRound.LENGTH}", "winners found", Modifier.weight(1f))
                        RoomStat("${round.foundFirst}", "first ideas", Modifier.weight(1f))
                        RoomStat("${Think.bestRound}", "best round", Modifier.weight(1f))
                    }
                    RoomMessage(round.summary, if (round.found >= 3) RoomTone.SUCCESS else RoomTone.COACH, tag = "candidates-closing")
                }
                Row(Modifier.navigationBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    QuietButton("Done", modifier = Modifier.weight(1f).testTag("candidates-done")) { onExit() }
                    GoldButton("Another round", modifier = Modifier.weight(1f).testTag("candidates-again")) {
                        round = CandidateRound()
                        newBest = false
                        load()
                    }
                }
            }
            phase == CandidatePhase.EMPTY -> {
                Column(Modifier.weight(1f).padding(16.dp)) { RoomMessage("No positions to show yet.", RoomTone.COACH, tag = "candidates-empty") }
            }
            phase != CandidatePhase.LOADING && position != null && base != null && current != null -> {
                val made = report
                val winner = current.moves.getOrNull(1)?.let { Move.fromUci(it) }
                // The arrows belong to the position the list is about, not to the line played out after it.
                val atBase = position === base
                val moves = candidates.map { Move.fromUci(it) }
                val arrows = ArrayList<BoardArrow>()
                val labels = HashMap<Int, String>()
                if (atBase) {
                    moves.forEachIndexed { i, m ->
                        if (m != null) {
                            arrows.add(BoardArrow(m.from, m.to, BoardArrow.Tone.INFO))
                            labels[m.to] = "${i + 1}"
                        }
                    }
                    if (made != null && winner != null) arrows.add(BoardArrow(winner.from, winner.to, BoardArrow.Tone.GOOD))
                }
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    // A bar for each position of the round.
                    Row(Modifier.padding(horizontal = 18.dp), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                        for (i in 0 until CandidateRound.LENGTH) {
                            val done = round.reports.getOrNull(i)
                            Box(
                                Modifier.weight(1f).height(4.dp).clip(RoundedCornerShape(50)).background(
                                    when {
                                        done == null -> Palette.ink.copy(alpha = 0.14f)
                                        done.foundAt != null -> Palette.good
                                        else -> Palette.bad
                                    },
                                ),
                            )
                        }
                    }
                    Text(
                        "${if (base.whiteToMove) "White" else "Black"} to move", style = Type.small.copy(fontSize = 12.5.sp),
                        modifier = Modifier.padding(horizontal = 18.dp),
                    )
                    ChessBoard(
                        position = position, flipped = !base.whiteToMove, lastMove = lastMove, arrows = arrows, labels = labels,
                        interactive = phase == CandidatePhase.LISTING, onMove = { add(it) },
                        modifier = Modifier.padding(horizontal = 6.dp),
                    )
                    RoomMessage(message, tone, Modifier.padding(horizontal = 16.dp), tag = "candidates-message")
                    if (made == null) {
                        // The list so far: tap a move to drop it.
                        Row(Modifier.padding(horizontal = 16.dp).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            candidates.forEachIndexed { i, uci ->
                                val san = Move.fromUci(uci)?.let { base.normalize(it) }?.takeIf { base.isLegal(it) }?.let { base.san(it) } ?: uci
                                Row(
                                    Modifier.clip(RoundedCornerShape(50)).background(Palette.info.copy(alpha = 0.16f))
                                        .border(0.75.dp, Palette.info.copy(alpha = 0.5f), RoundedCornerShape(50))
                                        .clickable(enabled = phase == CandidatePhase.LISTING) { drop(uci) }
                                        .padding(horizontal = 12.dp, vertical = 8.dp).testTag("candidate-$i"),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Text("${i + 1}", style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Palette.info))
                                    Text(san, style = Type.body.copy(fontSize = 14.5.sp, fontWeight = FontWeight.SemiBold), modifier = Modifier.padding(horizontal = 8.dp))
                                    Text("✕", style = Type.small.copy(fontSize = 11.sp))
                                }
                            }
                        }
                    } else {
                        VerdictCard(made, Modifier.padding(horizontal = 16.dp))
                    }
                    Spacer(Modifier.height(4.dp))
                }
                Row(Modifier.navigationBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (made == null) {
                        val checking = phase == CandidatePhase.CHECKING
                        GoldButton(
                            if (checking) "Leo is checking…" else "Check my candidates",
                            enabled = phase == CandidatePhase.LISTING && candidates.isNotEmpty(),
                            modifier = Modifier.fillMaxWidth().testTag("candidates-check"),
                        ) { check() }
                    } else {
                        if (!lineShown) QuietButton("Show the winning line", enabled = !playing, modifier = Modifier.weight(1f).testTag("candidates-line")) { showLine() }
                        GoldButton(
                            if (round.isFinished) "See your round" else "Next position", enabled = !playing,
                            modifier = Modifier.weight(1f).testTag("candidates-next"),
                        ) { next() }
                    }
                }
            }
            else -> PuzzlesLoading(Modifier.weight(1f))
        }
    }
}

/** Leo's verdict on a list: the points, each move with his word for it, and where the points came from. */
@Composable
private fun VerdictCard(report: CandidateReport, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth().card(padding = 16.dp, radius = 18.dp).testTag("candidates-verdict"), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Leo's verdict", style = Type.heading.copy(fontSize = 16.sp), modifier = Modifier.weight(1f))
            Text("+${report.points}", style = Type.heading.copy(fontSize = 18.sp, color = if (report.points > 0) Palette.good else Palette.inkSoft), modifier = Modifier.testTag("candidates-earned"))
        }
        for (row in report.rows) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.testTag("verdict-${row.uci}")) {
                val tint = if (row.isWinner) Palette.good else Palette.info
                Box(Modifier.size(22.dp).clip(CircleShape).background(if (row.listed != null || row.isWinner) tint.copy(alpha = 0.18f) else Color.Transparent), contentAlignment = Alignment.Center) {
                    Text(
                        when {
                            row.listed != null -> "${row.listed + 1}"
                            row.isWinner -> "♛"
                            else -> "○"
                        },
                        style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.Bold, color = if (row.listed != null || row.isWinner) tint else Palette.inkFaint),
                    )
                }
                Text(
                    row.san, maxLines = 1,
                    style = Type.body.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = if (row.listed == null && !row.isWinner) Palette.inkSoft else Palette.ink),
                    modifier = Modifier.padding(start = 10.dp).width(74.dp),
                )
                val verdict = row.verdict
                Text(
                    verdict?.words ?: "", maxLines = 1,
                    style = Type.small.copy(
                        fontSize = 13.sp, fontWeight = FontWeight.Medium,
                        color = when (verdict) {
                            CandidateVerdict.MATES, CandidateVerdict.WINS -> Palette.good
                            CandidateVerdict.WORSE -> Color(0xFFE39A6A)
                            CandidateVerdict.LOSES_MATERIAL, CandidateVerdict.ALLOWS_MATE -> Palette.bad
                            else -> Palette.ink
                        },
                    ),
                    modifier = Modifier.weight(1f),
                )
                if (row.isMatch) Text("✓", style = Type.body.copy(fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Palette.good))
            }
        }
        val parts = ArrayList<String>()
        if (report.foundAt != null) parts.add("Winner on your list +2")
        if (report.foundAt == 0) parts.add("first idea +1")
        if (report.otherMatches > 0) parts.add("Leo's top three +${report.otherMatches}")
        Text(
            if (parts.isEmpty()) "No points this time. The winner is on the board in green." else parts.joinToString(" · "),
            style = Type.small.copy(fontSize = 12.5.sp), modifier = Modifier.testTag("candidates-scoring"),
        )
    }
}

// MARK: - See ahead

private enum class AheadPhase { LOADING, MEMORIZE, SOLVING, RIGHT, WRONG, EMPTY }

/** One See ahead exercise: where the board stands, the moves read out, and the move to find after them. */
private class AheadExercise(
    val id: String,
    /** The position on the board: the pieces stay here while the moves are read. */
    val start: Position,
    /** The moves read out, numbered: "23... Qxd4 24. Rxd4 Rc1+". */
    val line: String,
    /** The position in the player's head, after the moves. */
    val pictured: Position,
    val answer: Move,
    val answerSan: String,
) {
    companion object {
        fun make(puzzle: LichessPuzzle, depth: Int): AheadExercise? {
            val start = Position.fromFen(puzzle.fen) ?: return null
            val count = depth * 2 + 1
            if (puzzle.moves.size <= count) return null
            var at: Position = start
            var number = puzzle.fen.split(' ').getOrNull(5)?.toIntOrNull() ?: 1
            val text = StringBuilder()
            for ((i, uci) in puzzle.moves.take(count).withIndex()) {
                val move = Move.fromUci(uci)?.let { at.normalize(it) } ?: return null
                if (!at.isLegal(move)) return null
                if (at.whiteToMove) text.append("$number. ") else if (i == 0) text.append("$number... ")
                text.append(at.san(move)).append(' ')
                if (!at.whiteToMove) number += 1
                at = at.play(move)
            }
            val answer = Move.fromUci(puzzle.moves[count])?.let { at.normalize(it) } ?: return null
            if (!at.isLegal(answer)) return null
            return AheadExercise(puzzle.id, start, text.toString().trim(), at, answer, at.san(answer))
        }
    }
}

/**
 * See ahead (the iPhone's CalculationView): the moves are read out but the pieces stay still. The player plays them
 * in their head, then taps the winning move's two squares. Blindfold hides the pieces as well.
 */
@Composable
fun SeeAheadScreen(onExit: () -> Unit) {
    val context = LocalContext.current
    remember { Think.load(context); true }
    val scope = rememberCoroutineScope()
    val sounds = remember { Sounds(context) }
    var depth by rememberSaveable { mutableIntStateOf(1) }
    var blindfold by rememberSaveable { mutableStateOf(false) }
    var phase by remember { mutableStateOf(AheadPhase.LOADING) }
    var exercise by remember { mutableStateOf<AheadExercise?>(null) }
    var from by remember { mutableStateOf<Int?>(null) }
    var streak by remember { mutableIntStateOf(0) }
    var solved by remember { mutableIntStateOf(0) }
    var tried by remember { mutableIntStateOf(0) }
    var beatBest by remember { mutableStateOf(false) }
    var used by remember { mutableStateOf<Set<String>>(emptySet()) }

    fun load() {
        phase = AheadPhase.LOADING
        from = null
        val moves = depth
        scope.launch {
            val pack = Puzzles.ready(context)
            val avoid = Puzzles.recentIds + used
            // The longer the line, the easier the puzzle it comes from.
            val rating = maxOf(900, Puzzles.rating - 200 * (moves - 1))
            val made = if (pack == null) null else withContext(Dispatchers.Default) {
                var found: AheadExercise? = null
                var tries = 0
                var skip = avoid
                while (found == null && tries < 6) {
                    val puzzle = ThinkPicker.seeAheadPuzzle(pack, rating, moves, skip, Puzzles.random) ?: break
                    found = AheadExercise.make(puzzle, moves)
                    skip = skip + puzzle.id
                    tries += 1
                }
                found
            }
            if (made == null) {
                phase = AheadPhase.EMPTY
                return@launch
            }
            exercise = made
            used = used + made.id
            phase = if (blindfold) AheadPhase.MEMORIZE else AheadPhase.SOLVING
        }
    }

    fun finish(right: Boolean) {
        val current = exercise ?: return
        tried += 1
        from = null
        if (right) {
            solved += 1
            streak += 1
            beatBest = Think.recordSeeAhead(streak)
            Training.recordPractice(4 + 2 * depth)
            sounds.playMove(current.answerSan)
            phase = AheadPhase.RIGHT
        } else {
            streak = 0
            beatBest = false
            phase = AheadPhase.WRONG
        }
        Puzzles.recordTraining(current.id, if (right) Outcome.FIRST_TRY else Outcome.MISSED)
    }

    /** Two taps name the move: the piece's square, then where it goes. */
    fun tap(square: Int) {
        val current = exercise ?: return
        if (phase != AheadPhase.SOLVING) return
        val first = from
        if (first == null) { from = square; return }
        if (first == square) { from = null; return }
        val guess = Move(first, square)
        val pictured = current.pictured
        val legal = pictured.normalize(guess).takeIf { pictured.isLegal(it) }
        val mates = legal != null && pictured.play(legal).let { it.inCheck && it.legalMoves().isEmpty() }
        finish(mates || (first == current.answer.from && square == current.answer.to))
    }

    LaunchedEffect(Unit) { load() }

    Column(Modifier.fillMaxSize().testTag("ahead-room")) {
        RoomHeader("See ahead", "See the moves in your head", "ahead-close", onClose = onExit)
        val current = exercise
        when {
            phase == AheadPhase.EMPTY -> Column(Modifier.weight(1f).padding(16.dp)) {
                RoomMessage("I couldn't find a line that long just now. Try a shorter one.", RoomTone.COACH, tag = "ahead-empty")
                Segments(listOf(1 to "Short", 2 to "Medium", 3 to "Long"), depth, "ahead-depth", Modifier.padding(top = 12.dp)) { depth = it; load() }
            }
            phase == AheadPhase.LOADING || current == null -> PuzzlesLoading(Modifier.weight(1f))
            else -> {
                val over = phase == AheadPhase.RIGHT || phase == AheadPhase.WRONG
                val playerWhite = current.pictured.whiteToMove
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(
                        current.line, style = Type.heading.copy(fontSize = 18.sp, lineHeight = 25.sp), textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 18.dp).card(padding = 12.dp, radius = 16.dp).testTag("ahead-line"),
                    )
                    if (blindfold && phase == AheadPhase.SOLVING) {
                        EmptyBoard(
                            flipped = !playerWhite, flashes = from?.let { mapOf(it to true) } ?: emptyMap(), enabled = true,
                            modifier = Modifier.padding(horizontal = 6.dp), tag = "ahead-board",
                        ) { tap(it) }
                    } else {
                        ChessBoard(
                            // While solving the pieces stay where they started; afterwards, the position that was pictured.
                            position = if (over) current.pictured else current.start, flipped = !playerWhite, interactive = false,
                            marks = if (phase == AheadPhase.SOLVING) (from?.let { mapOf(it to Palette.selected) } ?: emptyMap()) else emptyMap(),
                            arrows = if (over) listOf(BoardArrow(current.answer.from, current.answer.to, BoardArrow.Tone.GOOD)) else emptyList(),
                            onSquareTap = { tap(it) },
                            modifier = Modifier.padding(horizontal = 6.dp),
                        )
                    }
                    val picked = from
                    val (words, tone) = when (phase) {
                        AheadPhase.MEMORIZE -> "Blindfold. Memorize the position, then the pieces disappear." to RoomTone.COACH
                        AheadPhase.RIGHT -> "Yes, ${current.answerSan}! That's the position you saw in your head. Streak $streak.${if (beatBest && streak > 1) " A new best!" else ""}" to RoomTone.SUCCESS
                        AheadPhase.WRONG -> "The move was ${current.answerSan}. Here's the position you were picturing." to RoomTone.WRONG
                        else ->
                            if (picked != null) "From ${squareName(picked)}. Now tap where it goes." to RoomTone.HINT
                            else "Play the moves above in your head. Then find ${if (playerWhite) "White" else "Black"}'s winning move: tap its piece's square, then where it goes." to RoomTone.COACH
                    }
                    RoomMessage(words, tone, Modifier.padding(horizontal = 16.dp), tag = "ahead-message")
                    Row(Modifier.padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text("Moves ahead", style = Type.small.copy(fontSize = 12.5.sp), modifier = Modifier.padding(end = 10.dp))
                        Segments(listOf(1 to "Short", 2 to "Medium", 3 to "Long"), depth, "ahead-depth", Modifier.weight(1f)) {
                            if (it != depth) { depth = it; load() }
                        }
                    }
                    Row(
                        Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(padding = 12.dp, radius = 16.dp).clickable {
                            blindfold = !blindfold
                            if (phase == AheadPhase.MEMORIZE && !blindfold) phase = AheadPhase.SOLVING
                        }.testTag("ahead-blindfold"),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text("Blindfold", style = Type.body.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold), modifier = Modifier.weight(1f))
                        Text(if (blindfold) "On" else "Off", style = Type.body.copy(fontSize = 14.sp, color = if (blindfold) Palette.gold else Palette.inkSoft))
                    }
                    Spacer(Modifier.height(4.dp))
                }
                Row(Modifier.navigationBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    when (phase) {
                        AheadPhase.MEMORIZE -> GoldButton("I've got it", modifier = Modifier.fillMaxWidth().testTag("ahead-ready")) { phase = AheadPhase.SOLVING }
                        AheadPhase.SOLVING -> QuietButton("Show me", modifier = Modifier.fillMaxWidth().testTag("ahead-show")) { finish(false) }
                        else -> {
                            Text("$solved of $tried", style = Type.heading.copy(fontSize = 16.sp), modifier = Modifier.weight(1f).testTag("ahead-tally"))
                            GoldButton("Next", modifier = Modifier.weight(1f).testTag("ahead-next")) { load() }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Find my level

private enum class LevelPhase { INTRO, SOLVING, ANSWERED, FINISHED }

/**
 * Find my level (the iPhone's LevelCheckView): ten puzzles with no hints and one try each, harder after a solve and
 * easier after a miss, then an estimated rating, so a strong player can skip the basics. [onFinish] gets the rating,
 * or null when the check was skipped or left early.
 */
@Composable
fun LevelCheckScreen(onFinish: (Int?) -> Unit) {
    val context = LocalContext.current
    remember { Think.load(context); true }
    val scope = rememberCoroutineScope()
    val sounds = remember { Sounds(context) }
    var phase by remember { mutableStateOf(LevelPhase.INTRO) }
    var estimator by remember { mutableStateOf(LevelEstimator()) }
    var puzzle by remember { mutableStateOf<LichessPuzzle?>(null) }
    var runner by remember { mutableStateOf<DrillState?>(null) }
    var running by remember { mutableStateOf<Job?>(null) }
    var lastSolved by remember { mutableStateOf(false) }
    var used by remember { mutableStateOf<Set<String>>(emptySet()) }
    var loading by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) { Puzzles.ready(context) }

    fun next() {
        loading = true
        scope.launch {
            val pack = Puzzles.ready(context)
            val target = estimator.nextRating
            val avoid = used
            val item = if (pack == null) null else withContext(Dispatchers.Default) { ThinkPicker.levelPuzzle(pack, target, avoid, Puzzles.random) }
            loading = false
            if (item == null) {
                // Out of puzzles: the estimate stands on the answers so far.
                phase = LevelPhase.FINISHED
                return@launch
            }
            used = used + item.id
            // Each puzzle plays on its own job, so an answer stops whatever it was still doing.
            val job = Job(scope.coroutineContext[Job])
            running = job
            puzzle = item
            // A test, not practice: strict, and the coach keeps quiet.
            runner = DrillState(item.drill, CoroutineScope(scope.coroutineContext + job), null, null, null, sounds, strict = true).also { it.begin() }
            phase = LevelPhase.SOLVING
        }
    }

    fun answer(solved: Boolean) {
        val current = puzzle ?: return
        if (phase != LevelPhase.SOLVING) return
        running?.cancel()
        estimator = estimator.record(current.rating, solved)
        lastSolved = solved
        phase = LevelPhase.ANSWERED
        scope.launch {
            delay(if (solved) 700 else 1000)
            if (estimator.isDone) phase = LevelPhase.FINISHED else next()
        }
    }

    // The first wrong move is a miss, and a solve is a solve.
    val state = runner
    val slipped = state != null && state.slips > 0
    val outcome = state?.outcome
    LaunchedEffect(state, slipped, outcome) {
        if (phase == LevelPhase.SOLVING && state != null) {
            if (slipped) answer(false) else if (outcome != null) answer(outcome == Outcome.FIRST_TRY)
        }
    }

    val asked = estimator.answers.size
    val subtitle = when (phase) {
        LevelPhase.INTRO -> "Ten puzzles, about two minutes"
        LevelPhase.FINISHED -> "Your result"
        else -> "Puzzle ${minOf(LevelEstimator.QUESTIONS, asked + if (phase == LevelPhase.SOLVING) 1 else 0)} of ${LevelEstimator.QUESTIONS}"
    }
    Column(Modifier.fillMaxSize().testTag("level-room")) {
        RoomHeader("Find my level", subtitle, "level-close", onClose = { running?.cancel(); onFinish(null) })
        when {
            phase == LevelPhase.INTRO -> {
                Column(
                    Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).testTag("level-intro"),
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    Text("◎", fontSize = 52.sp, color = Palette.gold, modifier = Modifier.padding(top = 24.dp))
                    Text("Find your level", style = Type.title.copy(fontSize = 26.sp))
                    Text(
                        "A quick check so Leo starts you in the right place, and you skip what you already know.",
                        style = Type.body.copy(fontSize = 15.sp, color = Palette.inkSoft), textAlign = TextAlign.Center,
                    )
                    Column(Modifier.fillMaxWidth().card(padding = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        for ((glyph, line) in listOf("◷" to "Ten puzzles, about two minutes", "⇅" to "Harder after a solve, easier after a miss", "✕" to "No hints, one try each")) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(glyph, fontSize = 18.sp, color = Palette.gold, modifier = Modifier.width(34.dp))
                                Text(line, style = Type.body.copy(fontSize = 15.sp))
                            }
                        }
                    }
                }
                Column(Modifier.navigationBarsPadding().padding(horizontal = 20.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    val ready = Puzzles.library != null && !loading
                    GoldButton(if (ready) "Start" else "Loading puzzles…", enabled = ready, modifier = Modifier.fillMaxWidth().testTag("level-start")) {
                        if (estimator.isDone) phase = LevelPhase.FINISHED else next()
                    }
                    QuietButton("Skip", modifier = Modifier.fillMaxWidth().testTag("level-skip")) { onFinish(null) }
                }
            }
            phase == LevelPhase.FINISHED -> {
                val rating = estimator.estimate
                val band = LevelBand.of(rating)
                Column(
                    Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).testTag("level-result"),
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    Column(Modifier.fillMaxWidth().card(padding = 22.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text("Your level", style = Type.small.copy(fontSize = 14.sp, fontWeight = FontWeight.SemiBold))
                        Text("$rating", style = Type.title.copy(fontSize = 46.sp, color = Palette.gold), modifier = Modifier.testTag("level-rating"))
                        Text(band.title, style = Type.heading.copy(fontSize = 20.sp), modifier = Modifier.testTag("level-band"))
                        // The five bands, with the player's lit.
                        Row(Modifier.fillMaxWidth().padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                            for (step in LevelBand.entries) {
                                Box(Modifier.weight(1f).height(6.dp).clip(RoundedCornerShape(50)).background(if (step.ordinal <= band.ordinal) Palette.gold else Palette.ink.copy(alpha = 0.14f)))
                            }
                        }
                        Text(band.advice, style = Type.body.copy(fontSize = 14.5.sp, color = Palette.inkSoft), textAlign = TextAlign.Center, modifier = Modifier.padding(top = 4.dp))
                    }
                    Text(
                        "You solved ${estimator.solved} of ${estimator.answers.size}. Puzzle ratings run from about 400 to 2900.",
                        style = Type.small.copy(fontSize = 12.5.sp), textAlign = TextAlign.Center, modifier = Modifier.padding(horizontal = 8.dp).testTag("level-tally"),
                    )
                }
                GoldButton("Start training", modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp).testTag("level-done")) {
                    Think.recordLevel(rating)
                    onFinish(rating)
                }
            }
            state != null -> {
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    // A bar for each of the ten: green solved, red missed.
                    Row(Modifier.padding(horizontal = 18.dp).testTag("level-progress"), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        for (i in 0 until LevelEstimator.QUESTIONS) {
                            val given = estimator.answers.getOrNull(i)
                            Box(
                                Modifier.weight(1f).height(4.dp).clip(RoundedCornerShape(50)).background(
                                    when {
                                        given == null -> Palette.ink.copy(alpha = 0.14f)
                                        given.solved -> Palette.good
                                        else -> Palette.bad
                                    },
                                ),
                            )
                        }
                    }
                    ChessBoard(
                        position = state.position, flipped = !state.learnerWhite, lastMove = state.lastMove,
                        interactive = phase == LevelPhase.SOLVING && state.canMove, onMove = { state.onMove(it) },
                        modifier = Modifier.padding(horizontal = 6.dp),
                    )
                    val (words, tone) = when {
                        phase == LevelPhase.ANSWERED && lastSolved -> "Solved." to RoomTone.SUCCESS
                        phase == LevelPhase.ANSWERED -> "Not this one. On to the next." to RoomTone.WRONG
                        state.good == true -> "Good. Keep going." to RoomTone.COACH
                        else -> "Find the best move for ${if (state.learnerWhite) "White" else "Black"}." to RoomTone.COACH
                    }
                    RoomMessage(words, tone, Modifier.padding(horizontal = 16.dp), tag = "level-message")
                }
                QuietButton(
                    "Pass", enabled = phase == LevelPhase.SOLVING,
                    modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp).testTag("level-pass"),
                ) { answer(false) }
            }
            else -> PuzzlesLoading(Modifier.weight(1f))
        }
    }
}
