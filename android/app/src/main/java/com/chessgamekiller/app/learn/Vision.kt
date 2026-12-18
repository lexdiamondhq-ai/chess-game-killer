package com.chessgamekiller.app.learn

import com.chessgamekiller.app.readOrSetAside
import android.content.Context
import android.content.SharedPreferences
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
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
import androidx.compose.runtime.mutableLongStateOf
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
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Sounds
import com.chessgamekiller.app.ui.BoardArrow
import com.chessgamekiller.app.ui.ChessBoard
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import com.chessgamekiller.chess.fileOf
import com.chessgamekiller.chess.rankOf
import com.chessgamekiller.chess.squareName
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.roundToInt
import kotlin.random.Random
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

// MARK: - Board scan: the rules

/**
 * Board scan (the iPhone's BoardScan): a real position, and one thing to find in it. Every check you can
 * give, every piece of theirs you can take, or every piece of yours in danger. The Traffic Light, until it's automatic.
 */
object BoardScan {
    enum class Kind(val title: String, val instruction: String, val glyph: String) {
        CHECKS("Checks", "Tap every square where you can give check.", "♚"),
        CAPTURES("Captures", "Tap every piece of theirs you can take.", "⚔"),
        THREATS("Threats", "Tap every piece of yours in danger: attacked by something cheaper, or attacked and not defended.", "⚠"),
    }

    enum class Mode(val title: String, val detail: String, val glyph: String) {
        CHECKS("Checks", "Every check you can give", "♚"),
        CAPTURES("Captures", "Every piece you can take", "⚔"),
        THREATS("Threats", "Every piece of yours in danger", "⚠"),
        MIXED("Mixed", "All three, one at a time", "⇄");

        /** What each position of a round asks for. Mixed goes round the three, from [start]. */
        fun kinds(count: Int, start: Int = 0): List<Kind> = when (this) {
            CHECKS -> List(count) { Kind.CHECKS }
            CAPTURES -> List(count) { Kind.CAPTURES }
            THREATS -> List(count) { Kind.THREATS }
            MIXED -> List(count) { Kind.entries[(it + start) % Kind.entries.size] }
        }
    }

    /** One thing to find: the square to tap, the piece that does it (for the arrow on a miss), and its name. */
    data class Target(val square: Int, val from: Int, val name: String)

    const val POSITIONS = 8
    const val MOST_TARGETS = 6

    /** What a piece is worth in a trade; the king can't be traded. */
    fun value(piece: Char): Int = when (piece.lowercaseChar()) { 'p' -> 1; 'n', 'b' -> 3; 'r' -> 5; 'q' -> 9; 'k' -> 100; else -> 0 }

    fun pieceName(piece: Char): String = when (piece.lowercaseChar()) {
        'p' -> "pawn"; 'n' -> "knight"; 'b' -> "bishop"; 'r' -> "rook"; 'q' -> "queen"; else -> "king"
    }

    /** "a, b and c". */
    fun list(names: List<String>): String = when (names.size) {
        0 -> ""
        1 -> names[0]
        else -> names.dropLast(1).joinToString(", ") + " and " + names.last()
    }

    fun targets(kind: Kind, position: Position): List<Target>? = when (kind) {
        Kind.CHECKS -> checks(position)
        Kind.CAPTURES -> captures(position)
        Kind.THREATS -> threats(position)
    }

    /** Every square a move of yours gives check on, named by its cheapest piece. Null when castling gives check: no one square to tap. */
    fun checks(p: Position): List<Target>? {
        val found = LinkedHashMap<Int, Move>()
        for (m in p.legalMoves()) {
            if (!p.play(m).inCheck) continue
            val piece = p[m.from]
            if (piece.lowercaseChar() == 'k' && abs(fileOf(m.to) - fileOf(m.from)) == 2) return null
            val kept = found[m.to]
            if (kept != null && value(p[kept.from]) <= value(piece)) continue
            found[m.to] = m
        }
        return found.map { (square, m) -> Target(square, m.from, p.san(m)) }.sortedBy { it.square }
    }

    /** Every piece of theirs a legal move takes, en passant too, with the cheapest piece that takes it. */
    fun captures(p: Position): List<Target> {
        val found = LinkedHashMap<Int, Int>()
        for (m in p.legalMoves()) {
            val piece = p[m.from]
            val victim = if (p[m.to] != '.') m.to
            else if (piece.lowercaseChar() == 'p' && fileOf(m.to) != fileOf(m.from)) rankOf(m.from) * 8 + fileOf(m.to)
            else continue
            val kept = found[victim]
            if (kept != null && value(p[kept]) <= value(piece)) continue
            found[victim] = m.from
        }
        return found.map { (square, from) -> Target(square, from, "their ${pieceName(p[square])} on ${squareName(square)}") }.sortedBy { it.square }
    }

    /**
     * Every piece of yours in danger if it were their move: attacked by something cheaper, or attacked and not
     * defended. Null when you are in check (the only threat that matters then).
     */
    fun threats(p: Position): List<Target>? {
        val theirs = p.nullMove() ?: return null
        val found = LinkedHashMap<Int, Int>()
        for (m in theirs.legalMoves()) {
            val victim = theirs[m.to]
            if (victim == '.' || victim.lowercaseChar() == 'k') continue
            val attacker = theirs[m.from]
            val kept = found[m.to]
            if (kept != null && value(theirs[kept]) <= value(attacker)) continue
            val cheaper = value(attacker) < value(victim)
            if (cheaper || theirs.play(m).legalMoves().none { it.to == m.to }) found[m.to] = m.from
        }
        return found.map { (square, from) -> Target(square, from, "your ${pieceName(p[square])} on ${squareName(square)}") }.sortedBy { it.square }
    }

    /** One position of a round: a puzzle's position after the opponent's move, and what to find in it. */
    class Exercise(val puzzleId: String, val kind: Kind, val start: Position, val theirMove: Move?, val position: Position, val targets: List<Target>) {
        fun target(square: Int): Target? = targets.firstOrNull { it.square == square }
    }

    fun exercise(id: String, startFen: String, theirMove: String?, kind: Kind): Exercise? {
        val start = Position.fromFen(startFen) ?: return null
        val move = theirMove?.let { u -> Move.fromUci(u)?.let { start.normalize(it) }?.takeIf { start.isLegal(it) } ?: return null }
        val position = move?.let { start.play(it) } ?: start
        val targets = targets(kind, position)?.takeIf { it.isNotEmpty() } ?: return null
        return Exercise(id, kind, start, move, position, targets)
    }

    /** How one position went: what was found, the wrong taps, and the time it took. */
    data class Attempt(val exercise: Exercise, val found: Set<Int> = emptySet(), val slips: List<Int> = emptyList(), val seconds: Double? = null) {
        val isComplete: Boolean get() = found.size == exercise.targets.size
        val missed: List<Target> get() = exercise.targets.filter { it.square !in found }
        val outcome: Outcome
            get() = when {
                !isComplete -> if (found.isEmpty()) Outcome.MISSED else Outcome.AFTER_MISTAKE
                slips.isEmpty() -> Outcome.FIRST_TRY
                else -> Outcome.AFTER_MISTAKE
            }

        /** A tap: a new find, a slip, or the same attempt back when that square was tapped before. */
        fun tap(square: Int): Attempt = when {
            square in found || square in slips -> this
            exercise.target(square) != null -> copy(found = found + square)
            else -> copy(slips = slips + square)
        }
    }

    /** A round's score: what was found out of what was there, the slips, and the seconds a position took. */
    data class Summary(val found: Int, val total: Int, val slips: Int, val seconds: Double) {
        val percent: Int get() = (total + slips).let { out -> if (out == 0) 0 else (found.toDouble() / out * 100).roundToInt() }

        fun beats(other: Summary?): Boolean {
            if (other == null) return total > 0
            if (percent != other.percent) return percent > other.percent
            return seconds < other.seconds
        }

        companion object {
            fun of(attempts: List<Attempt>): Summary {
                val times = attempts.mapNotNull { it.seconds }
                return Summary(
                    attempts.sumOf { it.found.size }, attempts.sumOf { it.exercise.targets.size }, attempts.sumOf { it.slips.size },
                    if (times.isEmpty()) 0.0 else times.sum() / times.size,
                )
            }
        }
    }

    fun time(seconds: Double): String = "%.1f s".format(seconds)

    /** A round's positions from the pack, near [rating], none of them from [avoid] (the ones scanned lately). */
    fun exercises(library: PuzzleLibrary, mode: Mode, rating: Int, avoid: Set<String>, count: Int = POSITIONS, random: Random = Random.Default): List<Exercise> {
        val used = avoid.toMutableSet()
        val picked = ArrayList<Exercise>()
        for (kind in mode.kinds(count, random.nextInt(Kind.entries.size))) {
            val exercise = pick(kind, library, rating, used, random) ?: pick(kind, library, rating, picked.map { it.puzzleId }.toSet(), random) ?: continue
            picked.add(exercise)
            used.add(exercise.puzzleId)
        }
        return picked
    }

    private fun pick(kind: Kind, library: PuzzleLibrary, rating: Int, avoid: Set<String>, random: Random): Exercise? {
        for (window in intArrayOf(100, 200, 400, 800, 4000)) {
            val lo = library.firstAtLeast(rating - window)
            val hi = library.firstAtLeast(rating + window + 1)
            if (hi <= lo) continue
            for (attempt in 0 until 24) {
                val puzzle = library.at(lo + random.nextInt(hi - lo)) ?: continue
                if (puzzle.id in avoid) continue
                val made = exercise(puzzle.id, puzzle.fen, puzzle.moves.firstOrNull(), kind) ?: continue
                if (made.targets.size > MOST_TARGETS) continue
                // A lone target is too easy to make up most of a round.
                if (made.targets.size == 1 && attempt < 12 && random.nextBoolean()) continue
                return made
            }
        }
        return null
    }
}

// MARK: - The record

/** Board vision's record (the iPhone's VisionStore): the best coordinate rounds and the best scans. */
object Vision {
    private var prefs: SharedPreferences? = null
    var coordinatesWhite by mutableIntStateOf(0); private set
    var coordinatesBlack by mutableIntStateOf(0); private set
    var scans by mutableStateOf<Map<String, BoardScan.Summary>>(emptyMap()); private set
    private var recent: List<String> = emptyList()

    const val RECENT_LIMIT = 300

    fun load(context: Context) {
        if (prefs != null) return
        val p = context.getSharedPreferences("vision", Context.MODE_PRIVATE)
        prefs = p
        p.readOrSetAside("state", "{}") { text ->
            val o = JSONObject(text)
            coordinatesWhite = o.optInt("coordinatesWhite")
            coordinatesBlack = o.optInt("coordinatesBlack")
            recent = o.optJSONArray("recentScans")?.let { a -> (0 until a.length()).map { a.getString(it) } } ?: emptyList()
            scans = o.optJSONObject("scans")?.let { s ->
                s.keys().asSequence().associateWith { key ->
                    val v = s.getJSONObject(key)
                    BoardScan.Summary(v.optInt("found"), v.optInt("total"), v.optInt("slips"), v.optDouble("seconds", 0.0))
                }
            } ?: emptyMap()
        }
    }

    private fun save() {
        val p = prefs ?: return
        val o = JSONObject().put("coordinatesWhite", coordinatesWhite).put("coordinatesBlack", coordinatesBlack).put("recentScans", JSONArray(recent))
        o.put("scans", JSONObject().apply {
            scans.forEach { (k, v) -> put(k, JSONObject().put("found", v.found).put("total", v.total).put("slips", v.slips).put("seconds", v.seconds)) }
        })
        p.edit().putString("state", o.toString()).apply()
    }

    /** For the tests: a clean record. */
    fun pose(white: Int = 0, black: Int = 0) {
        coordinatesWhite = white; coordinatesBlack = black; scans = emptyMap(); recent = emptyList()
        save()
    }

    fun coordinatesBest(white: Boolean): Int = if (white) coordinatesWhite else coordinatesBlack

    /** Saves a coordinates round. True when it is that side's new best. */
    fun finishCoordinates(score: Int, white: Boolean): Boolean {
        val best = score > coordinatesBest(white)
        if (best) { if (white) coordinatesWhite = score else coordinatesBlack = score }
        save()
        return best
    }

    fun scanBest(mode: BoardScan.Mode): BoardScan.Summary? = scans[mode.name.lowercase()]

    val recentScans: Set<String> get() = recent.toSet()

    /** Saves a scan round. True when it is that scan's new best. */
    fun finishScan(summary: BoardScan.Summary, mode: BoardScan.Mode, puzzles: List<String>): Boolean {
        recent = (recent + puzzles).takeLast(RECENT_LIMIT)
        val best = summary.beats(scanBest(mode))
        if (best) scans = scans + (mode.name.lowercase() to summary)
        save()
        return best
    }

    val bestSquares: Int get() = maxOf(coordinatesWhite, coordinatesBlack)
    val coordinatesStatus: String? get() = if (bestSquares > 0) "Best $bestSquares" else null
    val scanStatus: String? get() = scans.values.maxOfOrNull { it.percent }?.let { "Best $it%" }
}

// MARK: - Coordinates

private enum class CoordPhase { READY, COUNTDOWN, PLAYING, FINISHED }

/**
 * Coordinates (the iPhone's CoordinatesView): a square is named, the player taps it on a board with no labels.
 * Thirty seconds, as many as you can; a wrong tap only costs time.
 */
@Composable
fun CoordinatesScreen(onExit: () -> Unit, random: Random = Random.Default) {
    val context = LocalContext.current
    remember { Vision.load(context); true }
    val scope = rememberCoroutineScope()
    var white by rememberSaveable { mutableStateOf(true) }
    var phase by remember { mutableStateOf(CoordPhase.READY) }
    var count by remember { mutableIntStateOf(3) }
    var target by remember { mutableIntStateOf(28) }
    var upcoming by remember { mutableIntStateOf(35) }
    var score by remember { mutableIntStateOf(0) }
    var misses by remember { mutableIntStateOf(0) }
    /** Each wrong tap: the square asked for and the one tapped. */
    var mixUps by remember { mutableStateOf<List<Pair<Int, Int>>>(emptyList()) }
    var endsAt by remember { mutableLongStateOf(0L) }
    var now by remember { mutableLongStateOf(0L) }
    var newBest by remember { mutableStateOf(false) }
    var previousBest by remember { mutableIntStateOf(0) }
    /** Squares lighting up for a moment after a tap: green when right, red when wrong. */
    var flashes by remember { mutableStateOf<Map<Int, Boolean>>(emptyMap()) }
    val sideName = if (white) "White" else "Black"
    val best = Vision.coordinatesBest(white)

    fun pick(vararg avoid: Int): Int {
        while (true) { val s = random.nextInt(64); if (s !in avoid) return s }
    }

    fun finish() {
        if (phase != CoordPhase.PLAYING) return
        previousBest = Vision.coordinatesBest(white)
        newBest = Vision.finishCoordinates(score, white)
        if (score > 0) Training.recordPractice(minOf(10, score / 2 + 1))
        flashes = emptyMap()
        phase = CoordPhase.FINISHED
    }

    fun start() {
        if (phase == CoordPhase.COUNTDOWN || phase == CoordPhase.PLAYING) return
        score = 0; misses = 0; mixUps = emptyList(); flashes = emptyMap(); newBest = false
        target = pick()
        upcoming = pick(target)
        phase = CoordPhase.COUNTDOWN
        scope.launch {
            for (n in listOf(3, 2, 1)) { count = n; delay(650) }
            now = System.currentTimeMillis()
            endsAt = now + 30_000
            phase = CoordPhase.PLAYING
        }
    }

    fun tap(square: Int) {
        if (phase != CoordPhase.PLAYING) return
        if (System.currentTimeMillis() >= endsAt) { finish(); return }
        val right = square == target
        if (right) {
            score += 1
            val found = target
            target = upcoming
            upcoming = pick(target, found)
        } else {
            misses += 1
            mixUps = mixUps + (target to square)
        }
        flashes = flashes + (square to right)
        scope.launch { delay(700); flashes = flashes - square }
    }

    // The round's clock: thirty seconds on the wall.
    LaunchedEffect(phase, endsAt) {
        if (phase != CoordPhase.PLAYING) return@LaunchedEffect
        while (true) {
            now = System.currentTimeMillis()
            if (now >= endsAt) { finish(); break }
            delay(100)
        }
    }

    val message = when (phase) {
        CoordPhase.READY -> "I name a square, you tap it. No labels on the board, thirty seconds on the clock."
        CoordPhase.COUNTDOWN, CoordPhase.PLAYING -> "Find each square as I name it. A wrong tap only costs time."
        CoordPhase.FINISHED -> {
            val squares = if (score == 1) "1 square" else "$score squares"
            val first = when {
                score == 0 -> "Time! Tap each square as soon as you see its name."
                newBest && previousBest == 0 -> "$squares: your first score as $sideName. Now beat it."
                newBest -> "New best as $sideName: $squares! Your eyes are getting quicker."
                else -> "$squares. Your best as $sideName is $best."
            }
            // The square stumbled on most, the latest one if several tie.
            val counts = mixUps.groupingBy { it.first }.eachCount()
            val worst = mixUps.asReversed().maxByOrNull { counts[it.first] ?: 0 }
            if (worst == null) first else "$first Watch ${squareName(worst.first)}: you tapped ${squareName(worst.second)}."
        }
    }

    Column(Modifier.fillMaxSize().testTag("coordinates-room")) {
        RoomHeader("Coordinates", if (phase == CoordPhase.READY || phase == CoordPhase.FINISHED) "Know every square at a glance" else "Playing as $sideName", "coordinates-close", onClose = onExit)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            // Above the board, always the same height so the board stays put.
            Box(Modifier.fillMaxWidth().heightIn(min = 104.dp).padding(horizontal = 16.dp), contentAlignment = Alignment.Center) {
                when (phase) {
                    CoordPhase.READY -> RoomMessage(message, RoomTone.COACH)
                    CoordPhase.COUNTDOWN -> Text("$count", style = Type.title.copy(fontSize = 64.sp, color = Palette.gold), modifier = Modifier.testTag("coordinates-countdown"))
                    CoordPhase.PLAYING -> Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        val left = ceil(((endsAt - now).coerceAtLeast(0)) / 1000.0).toInt()
                        Row(Modifier.fillMaxWidth()) {
                            Text("⏱ $left", style = Type.heading.copy(fontSize = 17.sp, color = if (left <= 5) Palette.bad else Palette.inkSoft), modifier = Modifier.testTag("coordinates-clock"))
                            Spacer(Modifier.weight(1f))
                            Text("✓ $score", style = Type.heading.copy(fontSize = 17.sp, color = Palette.gold), modifier = Modifier.testTag("coordinates-score"))
                        }
                        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                            Text(squareName(target), style = Type.title.copy(fontSize = 54.sp), modifier = Modifier.testTag("coordinates-target"))
                            Text(squareName(upcoming), style = Type.heading.copy(fontSize = 22.sp, color = Palette.inkFaint), modifier = Modifier.padding(bottom = 10.dp))
                        }
                    }
                    CoordPhase.FINISHED -> Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("$score", style = Type.title.copy(fontSize = 54.sp, color = Palette.gold), modifier = Modifier.testTag("coordinates-result"))
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(if (score == 1) "square in 30 seconds" else "squares in 30 seconds", style = Type.small.copy(fontSize = 13.sp))
                            if (newBest) RoomChip("New best", tag = "coordinates-new-best")
                        }
                        val taps = score + misses
                        if (taps > 0) Text("${(score * 100.0 / taps).roundToInt()}% of your taps were right", style = Type.small.copy(fontSize = 12.sp))
                    }
                }
            }
            EmptyBoard(flipped = !white, flashes = flashes, enabled = phase == CoordPhase.PLAYING, modifier = Modifier.padding(horizontal = 6.dp)) { tap(it) }
            if (phase == CoordPhase.FINISHED) RoomMessage(message, RoomTone.COACH, Modifier.padding(horizontal = 16.dp))
        }
        if (phase == CoordPhase.READY || phase == CoordPhase.FINISHED) {
            Column(Modifier.navigationBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("$sideName at the bottom", style = Type.body.copy(fontSize = 14.sp, fontWeight = FontWeight.SemiBold))
                        Text(if (best > 0) "Best $best" else "No score yet", style = Type.small.copy(fontSize = 12.sp), modifier = Modifier.testTag("coordinates-best"))
                    }
                    Segments(listOf(true to "White", false to "Black"), white, "coordinates-side", Modifier.width(170.dp), key = { if (it) "white" else "black" }) {
                        white = it
                        phase = CoordPhase.READY
                    }
                }
                GoldButton(if (phase == CoordPhase.FINISHED) "Again" else "Start", modifier = Modifier.fillMaxWidth().testTag("coordinates-start")) { start() }
            }
        }
    }
}

/** A board with no pieces and no labels: sixty-four squares to tap. Each is tagged "coord-e4". */
@Composable
internal fun EmptyBoard(flipped: Boolean, flashes: Map<Int, Boolean>, enabled: Boolean, modifier: Modifier = Modifier, tag: String = "coordinates-board", onTap: (Int) -> Unit) {
    val shape = RoundedCornerShape(6.dp)
    Column(modifier.fillMaxWidth().aspectRatio(1f).clip(shape).border(1.dp, Palette.gold.copy(alpha = 0.45f), shape).testTag(tag)) {
        for (row in 0..7) {
            Row(Modifier.fillMaxWidth().weight(1f)) {
                for (col in 0..7) {
                    val file = if (flipped) 7 - col else col
                    val rank = if (flipped) row else 7 - row
                    val sq = rank * 8 + file
                    val light = (file + rank) % 2 == 1
                    val flash = flashes[sq]
                    Box(
                        Modifier.weight(1f).fillMaxSize().background(if (light) Palette.lightSquare else Palette.darkSquare)
                            .background(when (flash) { true -> Palette.good.copy(alpha = 0.75f); false -> Palette.bad.copy(alpha = 0.75f); null -> Color.Transparent })
                            .clickable(enabled = enabled) { onTap(sq) }
                            .testTag("coord-${squareName(sq)}")
                            .semantics { contentDescription = "Square" },
                    )
                }
            }
        }
    }
}

// MARK: - Board scan: the room

private enum class ScanPhase { CHOOSING, LOADING, INTRO, SCANNING, REVEALED, FINISHED }

/**
 * Board scan (the iPhone's BoardScanView): eight real positions from the pack, near the player's puzzle rating; in
 * each, find every check, every capture, or every piece of yours in danger.
 */
@Composable
fun BoardScanScreen(onExit: () -> Unit) {
    val context = LocalContext.current
    remember { Vision.load(context); true }
    val scope = rememberCoroutineScope()
    val sounds = remember { Sounds(context) }
    var mode by rememberSaveable { mutableStateOf(BoardScan.Mode.CHECKS) }
    var phase by remember { mutableStateOf(ScanPhase.CHOOSING) }
    var attempts by remember { mutableStateOf<List<BoardScan.Attempt>>(emptyList()) }
    var index by remember { mutableIntStateOf(0) }
    var shown by remember { mutableStateOf<Position?>(null) }
    var lastMove by remember { mutableStateOf<Move?>(null) }
    var startedAt by remember { mutableLongStateOf(0L) }
    var summary by remember { mutableStateOf<BoardScan.Summary?>(null) }
    var newBest by remember { mutableStateOf(false) }
    var nothing by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) { Puzzles.ready(context) }

    fun show() {
        val exercise = attempts[index].exercise
        shown = exercise.start
        lastMove = null
        phase = ScanPhase.INTRO
        scope.launch {
            delay(450)
            exercise.theirMove?.let { m ->
                sounds.playMove(exercise.start.san(m))
                shown = exercise.position
                lastMove = m
            }
            delay(450)
            startedAt = System.currentTimeMillis()
            phase = ScanPhase.SCANNING
        }
    }

    fun start(picked: BoardScan.Mode) {
        val pack = Puzzles.library ?: return
        if (phase == ScanPhase.LOADING) return
        mode = picked
        nothing = false
        phase = ScanPhase.LOADING
        scope.launch {
            // Picking a round reads a few dozen positions through the rules: off the main thread.
            val exercises = withContext(Dispatchers.Default) { BoardScan.exercises(pack, picked, Puzzles.rating, Vision.recentScans) }
            if (exercises.isEmpty()) { nothing = true; phase = ScanPhase.CHOOSING; return@launch }
            attempts = exercises.map { BoardScan.Attempt(it) }
            index = 0
            summary = null
            show()
        }
    }

    fun reveal() {
        attempts = attempts.mapIndexed { i, a -> if (i == index) a.copy(seconds = maxOf(0L, System.currentTimeMillis() - startedAt) / 1000.0) else a }
        phase = ScanPhase.REVEALED
    }

    fun tap(square: Int) {
        if (phase != ScanPhase.SCANNING) return
        val next = attempts[index].tap(square)
        attempts = attempts.mapIndexed { i, a -> if (i == index) next else a }
        if (next.isComplete) reveal()
    }

    fun next() {
        if (phase != ScanPhase.REVEALED) return
        if (index == attempts.size - 1) {
            val made = BoardScan.Summary.of(attempts)
            summary = made
            newBest = Vision.finishScan(made, mode, attempts.map { it.exercise.puzzleId })
            Training.recordPractice(maxOf(2, made.found))
            phase = ScanPhase.FINISHED
        } else {
            index += 1
            show()
        }
    }

    val attempt = attempts.getOrNull(index)
    val subtitle = when {
        attempt == null || phase == ScanPhase.CHOOSING || phase == ScanPhase.LOADING -> "Checks, captures and threats"
        phase == ScanPhase.FINISHED -> "${mode.title} · ${attempts.size} positions"
        else -> "${mode.title} · ${index + 1} of ${attempts.size}"
    }
    Column(Modifier.fillMaxSize().testTag("scan-room")) {
        RoomHeader("Board scan", subtitle, "scan-close", onClose = onExit)
        val position = shown
        val made = summary
        when {
            phase == ScanPhase.CHOOSING || phase == ScanPhase.LOADING || attempt == null -> {
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).testTag("scan-start"), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    RoomMessage(
                        if (nothing) "I couldn't find positions for that scan just now. Try another one."
                        else "Before every move, strong players look for checks, captures and threats. Eight real positions: find them all.",
                        RoomTone.COACH, Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                    )
                    for (option in BoardScan.Mode.entries) {
                        val on = option == mode
                        Row(
                            Modifier.padding(horizontal = 16.dp, vertical = 5.dp).fillMaxWidth().card(padding = 14.dp, radius = 20.dp, glow = if (on) Palette.gold else null)
                                .clickable { mode = option }.testTag("scan-mode-${option.name.lowercase()}"),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(option.glyph, fontSize = 20.sp, color = Palette.gold, modifier = Modifier.width(34.dp))
                            Column(Modifier.weight(1f)) {
                                Text(option.title, style = Type.heading.copy(fontSize = 16.5.sp))
                                Text(option.detail, style = Type.small.copy(fontSize = 12.5.sp))
                            }
                            Vision.scanBest(option)?.let { Text("Best ${it.percent}%", style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Palette.gold)) }
                            if (on) Text("✓", style = Type.heading.copy(color = Palette.gold), modifier = Modifier.padding(start = 8.dp))
                        }
                    }
                    Text("Positions from real games on Lichess.", style = Type.small.copy(fontSize = 12.sp, color = Palette.inkFaint),
                        modifier = Modifier.fillMaxWidth().padding(top = 8.dp, start = 20.dp))
                }
                val ready = Puzzles.library != null && phase != ScanPhase.LOADING
                GoldButton(if (ready) "Start" else "Loading puzzles…", enabled = ready,
                    modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp).testTag("scan-begin")) { start(mode) }
            }
            phase == ScanPhase.FINISHED && made != null -> {
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).testTag("scan-results"), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Column(Modifier.fillMaxWidth().card(padding = 18.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text("${made.percent}%", style = Type.title.copy(fontSize = 48.sp, color = Palette.gold), modifier = Modifier.testTag("scan-percent"))
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            RoomStat("${made.found} of ${made.total}", "found", Modifier.weight(1f))
                            RoomStat("${made.slips}", if (made.slips == 1) "slip" else "slips", Modifier.weight(1f))
                            RoomStat(BoardScan.time(made.seconds), "a position", Modifier.weight(1f))
                        }
                        val best = Vision.scanBest(mode)
                        if (newBest) RoomChip("New best", tag = "scan-new-best")
                        else if (best != null) Text("Best ${best.percent}%, ${BoardScan.time(best.seconds)} a position", style = Type.small.copy(fontSize = 12.sp))
                    }
                    // A line for each position: what it asked, how many were found, the slips and the time.
                    for ((i, a) in attempts.withIndex()) {
                        Row(Modifier.fillMaxWidth().card(padding = 10.dp, radius = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.size(10.dp).clip(CircleShape).background(outcomeColor(a.outcome)))
                            Text("${i + 1}", style = Type.small.copy(fontSize = 12.sp, fontWeight = FontWeight.Bold), modifier = Modifier.padding(start = 8.dp).width(22.dp))
                            Text(a.exercise.kind.title, style = Type.body.copy(fontSize = 13.5.sp), modifier = Modifier.weight(1f))
                            if (a.slips.isNotEmpty()) Text("✕ ${a.slips.size}", style = Type.small.copy(fontSize = 12.sp, color = Palette.bad), modifier = Modifier.padding(end = 10.dp))
                            Text("${a.found.size}/${a.exercise.targets.size}", style = Type.small.copy(fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold), modifier = Modifier.padding(end = 10.dp))
                            Text(BoardScan.time(a.seconds ?: 0.0), style = Type.small.copy(fontSize = 12.sp))
                        }
                    }
                    RoomMessage(
                        when {
                            made.percent == 100 -> "A perfect scan. That's how strong players look at every position."
                            made.found == made.total -> "Everything found. Now make every tap count: look once more before you tap."
                            else -> "You found ${made.found} of ${made.total}. Checks, captures, threats: every position, every move."
                        },
                        if (made.percent == 100) RoomTone.SUCCESS else RoomTone.COACH, tag = "scan-closing",
                    )
                }
                Row(Modifier.navigationBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    QuietButton("Other scans", modifier = Modifier.weight(1f).testTag("scan-others")) { phase = ScanPhase.CHOOSING; attempts = emptyList() }
                    GoldButton("Again", modifier = Modifier.weight(1f).testTag("scan-again")) { start(mode) }
                }
            }
            position != null -> {
                val exercise = attempt.exercise
                val revealed = phase == ScanPhase.REVEALED
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    // A dot for each position so far.
                    Row(Modifier.padding(horizontal = 18.dp), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                        for ((i, a) in attempts.withIndex()) {
                            val played = i < index || (i == index && revealed)
                            Box(Modifier.weight(1f).height(4.dp).clip(RoundedCornerShape(50)).background(if (played) outcomeColor(a.outcome) else Palette.ink.copy(alpha = 0.14f)))
                        }
                    }
                    Row(Modifier.padding(horizontal = 18.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text("${exercise.kind.glyph} ${exercise.kind.title}", style = Type.heading.copy(fontSize = 19.sp, color = Palette.gold), modifier = Modifier.testTag("scan-kind"))
                        Text("${if (exercise.position.whiteToMove) "White" else "Black"} to move", style = Type.small.copy(fontSize = 12.5.sp), modifier = Modifier.padding(start = 10.dp).weight(1f))
                        Text(
                            if (revealed) "${attempt.found.size} of ${exercise.targets.size} · ${BoardScan.time(attempt.seconds ?: 0.0)}"
                            else "${exercise.targets.size - attempt.found.size} to find",
                            style = Type.body.copy(fontSize = 14.sp, fontWeight = FontWeight.SemiBold), modifier = Modifier.testTag("scan-counter"),
                        )
                    }
                    ChessBoard(
                        position = position, flipped = !exercise.position.whiteToMove, lastMove = lastMove, interactive = false,
                        // Found squares glow green, slips red, and what was missed shows once the position is over.
                        marks = attempt.found.associateWith { Palette.good } + attempt.slips.associateWith { Palette.bad } +
                            (if (revealed) attempt.missed.associate { it.square to Color(0xFFE39A6A) } else emptyMap()),
                        arrows = if (revealed) attempt.missed.map { BoardArrow(it.from, it.square, BoardArrow.Tone.INFO) } else emptyList(),
                        onSquareTap = { tap(it) },
                        modifier = Modifier.padding(horizontal = 6.dp),
                    )
                    val (words, tone) = if (!revealed) exercise.kind.instruction to RoomTone.COACH else {
                        val total = exercise.targets.size
                        val time = BoardScan.time(attempt.seconds ?: 0.0)
                        val missed = attempt.missed
                        if (missed.isEmpty()) {
                            val found = if (total == 1) "Found it" else "All $total found"
                            when (attempt.slips.size) {
                                0 -> "$found in $time. Clean scan." to RoomTone.SUCCESS
                                1 -> "$found in $time, with one slip." to RoomTone.HINT
                                else -> "$found in $time, with ${attempt.slips.size} slips." to RoomTone.HINT
                            }
                        } else {
                            val names = missed.take(3).map { it.name } + if (missed.size > 3) listOf("${missed.size - 3} more") else emptyList()
                            val opener = if (attempt.found.isEmpty()) "" else "${attempt.found.size} of $total. "
                            (opener + "You missed ${BoardScan.list(names)}.") to RoomTone.WRONG
                        }
                    }
                    RoomMessage(words, tone, Modifier.padding(horizontal = 16.dp), tag = "scan-message")
                }
                Box(Modifier.navigationBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp)) {
                    if (revealed) GoldButton(if (index == attempts.size - 1) "See results" else "Next", modifier = Modifier.fillMaxWidth().testTag("scan-next")) { next() }
                    else QuietButton("That's all", enabled = phase == ScanPhase.SCANNING, modifier = Modifier.fillMaxWidth().testTag("scan-done")) { if (phase == ScanPhase.SCANNING) reveal() }
                }
            }
            else -> PuzzlesLoading(Modifier.weight(1f))
        }
    }
}

private fun outcomeColor(outcome: Outcome): Color = when (outcome) {
    Outcome.FIRST_TRY -> Palette.good
    Outcome.WITH_HINT, Outcome.AFTER_MISTAKE -> Palette.gold
    Outcome.MISSED -> Palette.bad
}
