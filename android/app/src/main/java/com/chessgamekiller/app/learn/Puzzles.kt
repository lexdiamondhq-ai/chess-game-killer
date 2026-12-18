package com.chessgamekiller.app.learn

import com.chessgamekiller.app.SetAside
import com.chessgamekiller.app.readOrSetAside
import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.io.InputStream
import java.time.LocalDate
import java.util.zip.Inflater
import java.util.zip.InflaterInputStream
import kotlin.math.abs
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.random.Random
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** A theme in the puzzle picker, named the way Lichess tags its puzzles (the iPhone's PuzzleTheme). */
data class PuzzleTheme(val id: String, val name: String, val group: Group, val alsoMatches: List<String> = emptyList()) {
    enum class Group(val title: String, val glyph: String) {
        MATES("Checkmates", "♚"), TACTICS("Tactics", "♞"), ADVANCED("Advanced ideas", "✦"), PHASES("Game phases", "♜"),
    }

    val tags: List<String> get() = listOf(id) + alsoMatches

    companion object {
        /** Every theme at once. */
        val ALL = PuzzleTheme("", "All themes", Group.TACTICS)

        val choices: List<PuzzleTheme> = listOf(
            PuzzleTheme("mateIn1", "Mate in 1", Group.MATES),
            PuzzleTheme("mateIn2", "Mate in 2", Group.MATES),
            PuzzleTheme("mateIn3", "Mate in 3", Group.MATES),
            PuzzleTheme("mateIn4", "Mate in 4+", Group.MATES, listOf("mateIn5")),
            PuzzleTheme("backRankMate", "Back-rank mate", Group.MATES),
            PuzzleTheme("smotheredMate", "Smothered mate", Group.MATES),
            PuzzleTheme("anastasiaMate", "Anastasia's mate", Group.MATES),
            PuzzleTheme("arabianMate", "Arabian mate", Group.MATES),
            PuzzleTheme("hookMate", "Hook mate", Group.MATES),
            PuzzleTheme("bodenMate", "Boden's mate", Group.MATES),
            PuzzleTheme("doubleBishopMate", "Two-bishop mate", Group.MATES),
            PuzzleTheme("dovetailMate", "Dovetail mate", Group.MATES),

            PuzzleTheme("fork", "Fork", Group.TACTICS),
            PuzzleTheme("pin", "Pin", Group.TACTICS),
            PuzzleTheme("skewer", "Skewer", Group.TACTICS),
            PuzzleTheme("discoveredAttack", "Discovered attack", Group.TACTICS),
            PuzzleTheme("doubleCheck", "Double check", Group.TACTICS),
            PuzzleTheme("hangingPiece", "Free piece", Group.TACTICS),
            PuzzleTheme("trappedPiece", "Trapped piece", Group.TACTICS),
            PuzzleTheme("promotion", "Promotion", Group.TACTICS),
            PuzzleTheme("advancedPawn", "Advanced pawn", Group.TACTICS),
            PuzzleTheme("kingsideAttack", "Kingside attack", Group.TACTICS),
            PuzzleTheme("queensideAttack", "Queenside attack", Group.TACTICS),
            PuzzleTheme("capturingDefender", "Remove the defender", Group.TACTICS),
            PuzzleTheme("exposedKing", "Exposed king", Group.TACTICS),
            PuzzleTheme("attackingF2F7", "Attack on f2/f7", Group.TACTICS),

            PuzzleTheme("sacrifice", "Sacrifice", Group.ADVANCED),
            PuzzleTheme("deflection", "Deflection", Group.ADVANCED),
            PuzzleTheme("attraction", "Attraction", Group.ADVANCED),
            PuzzleTheme("clearance", "Clearance", Group.ADVANCED),
            PuzzleTheme("interference", "Interference", Group.ADVANCED),
            PuzzleTheme("intermezzo", "In-between move", Group.ADVANCED),
            PuzzleTheme("xRayAttack", "X-ray", Group.ADVANCED),
            PuzzleTheme("quietMove", "Quiet move", Group.ADVANCED),
            PuzzleTheme("defensiveMove", "Defense", Group.ADVANCED),
            PuzzleTheme("zugzwang", "Zugzwang", Group.ADVANCED),
            PuzzleTheme("veryLong", "Long combination", Group.ADVANCED),
            PuzzleTheme("equality", "Save the game", Group.ADVANCED),
            PuzzleTheme("underPromotion", "Underpromotion", Group.ADVANCED),
            PuzzleTheme("enPassant", "En passant", Group.ADVANCED),
            PuzzleTheme("castling", "Castling", Group.ADVANCED),
            PuzzleTheme("masterVsMaster", "From master games", Group.ADVANCED),

            PuzzleTheme("opening", "Opening", Group.PHASES),
            PuzzleTheme("middlegame", "Middlegame", Group.PHASES),
            PuzzleTheme("endgame", "Endgame", Group.PHASES),
            PuzzleTheme("rookEndgame", "Rook endgame", Group.PHASES),
            PuzzleTheme("pawnEndgame", "Pawn endgame", Group.PHASES),
            PuzzleTheme("bishopEndgame", "Bishop endgame", Group.PHASES),
            PuzzleTheme("knightEndgame", "Knight endgame", Group.PHASES),
            PuzzleTheme("queenEndgame", "Queen endgame", Group.PHASES),
        )

        fun named(id: String): PuzzleTheme = choices.firstOrNull { it.id == id } ?: ALL
    }
}

/** One puzzle from the Lichess database, as the pack keeps it: "id,fen,moves,rating,themes". */
class LichessPuzzle(
    val id: String,
    /** The position before the opponent's move. */
    val fen: String,
    /** The opponent's move first, then the answer and replies, in UCI. */
    val moves: List<String>,
    val rating: Int,
    val themes: List<String>,
) {
    /** How many moves the player has to find. */
    val length: Int get() = moves.size / 2

    val mateIn: Int? get() = (1..5).firstOrNull { "mateIn$it" in themes }

    /** Readable names of its themes, for after it is solved. */
    val themeNames: List<String> get() = PuzzleTheme.choices.filter { theme -> theme.tags.any { it in themes } }.map { it.name }.distinct()

    /** Opening, middlegame or endgame, when tagged. */
    val phaseTag: String? get() = listOf("opening", "middlegame", "endgame").firstOrNull { it in themes }

    /** The puzzle's main idea: its most telling tag, else its game phase. */
    val leadMotif: String get() = leadMotifOrder.firstOrNull { it in themes } ?: phaseTag ?: themes.firstOrNull() ?: ""

    val endsInMate: Boolean get() = mateIn != null || "backRankMate" in themes || "smotheredMate" in themes

    /** The puzzle as a training drill, so it plays on the same board as the lessons. */
    val drill: Drill
        get() {
            val mate = mateIn
            val prompt = when {
                mate == 1 -> "Checkmate in one move."
                mate != null -> "Checkmate in $mate moves."
                length == 1 -> "Find the best move."
                else -> "Find the best move. It takes $length moves."
            }
            return Drill(
                id = "lichess-$id", skill = "puzzles", type = "move", rating = rating, fen = fen, setup = moves.firstOrNull(),
                solution = moves.drop(1), alts = emptyList(), mate = mate, squares = emptyList(), move = null, answer = null,
                reply = null, explain = null, options = emptyList(), prompt = prompt, limit = null,
            )
        }

    companion object {
        /** Tags from the most telling idea to the most general, for mixing a Cycles set. */
        val leadMotifOrder = listOf(
            "smotheredMate", "backRankMate", "doubleCheck", "discoveredAttack", "skewer", "pin", "fork",
            "xRayAttack", "interference", "clearance", "deflection", "attraction", "intermezzo", "trappedPiece",
            "hangingPiece", "promotion", "quietMove", "zugzwang", "defensiveMove", "sacrifice", "advancedPawn",
            "mateIn1", "mateIn2", "mateIn3", "mateIn4", "mateIn5", "kingsideAttack", "queensideAttack",
        )

        fun parse(line: String): LichessPuzzle? {
            val fields = line.trim().split(',')
            if (fields.size < 5) return null
            val rating = fields[3].toIntOrNull() ?: return null
            val moves = fields[2].split(' ').filter { it.isNotEmpty() }
            // The opponent's move, then at least one of the player's.
            if (moves.size < 2 || moves.size % 2 != 0) return null
            return LichessPuzzle(fields[0], fields[1], moves, rating, fields[4].split(' ').filter { it.isNotEmpty() })
        }
    }
}

/**
 * Every puzzle in the app: the iPhone's Lichess pack (about 115,000 puzzles). The text stays as bytes
 * and a puzzle is read out only when it is played, so the whole pack costs about 16 MB instead of ten times that.
 */
class PuzzleLibrary private constructor(
    private val text: ByteArray,
    /** Where each puzzle's line starts, in rating order. */
    private val starts: IntArray,
    private val ratings: IntArray,
    /** Where the puzzles with each Lichess tag are in [starts], in rating order. */
    private val byTag: Map<String, IntArray>,
) {
    val size: Int get() = starts.size

    private fun lineAt(start: Int): String {
        var end = start
        while (end < text.size && text[end] != NEWLINE) end++
        return String(text, start, end - start, Charsets.UTF_8)
    }

    /** The puzzle at a place in rating order. */
    fun at(position: Int): LichessPuzzle? = starts.getOrNull(position)?.let { LichessPuzzle.parse(lineAt(it)) }

    fun ratingAt(position: Int): Int = ratings[position]

    /** The puzzle with this Lichess id, if the pack has it. */
    fun puzzle(id: String): LichessPuzzle? {
        val key = id.toByteArray(Charsets.UTF_8)
        if (key.isEmpty()) return null
        outer@ for (start in starts) {
            if (start + key.size >= text.size || text[start + key.size] != COMMA) continue
            for (i in key.indices) if (text[start + i] != key[i]) continue@outer
            return LichessPuzzle.parse(lineAt(start))
        }
        return null
    }

    private fun pool(theme: PuzzleTheme): IntArray? {
        if (theme.id.isEmpty()) return null
        val tags = theme.tags
        if (tags.size == 1) return byTag[tags[0]] ?: IntArray(0)
        return tags.flatMap { (byTag[it] ?: IntArray(0)).asList() }.distinct().sorted().toIntArray()
    }

    fun count(theme: PuzzleTheme): Int = pool(theme)?.size ?: size

    /** The first place in rating order at or above [rating]. */
    fun firstAtLeast(rating: Int, pool: IntArray? = null): Int {
        var lo = 0
        var hi = pool?.size ?: size
        while (lo < hi) {
            val mid = (lo + hi) ushr 1
            if (ratings[pool?.get(mid) ?: mid] < rating) lo = mid + 1 else hi = mid
        }
        return lo
    }

    /** A puzzle near [rating] in the theme, not one of [avoid]. The window widens until something fits. */
    fun pick(near: Int, theme: PuzzleTheme, avoid: Set<String>, random: Random = Random.Default): LichessPuzzle? {
        val pool = pool(theme)
        val n = pool?.size ?: size
        if (n == 0) return null
        fun read(i: Int) = at(pool?.get(i) ?: i)
        for (window in intArrayOf(75, 150, 300, 600, 3000)) {
            val lo = firstAtLeast(near - window, pool)
            val hi = firstAtLeast(near + window + 1, pool)
            val span = hi - lo
            if (span <= 0) continue
            for (attempt in 0 until 24) {
                val found = read(lo + random.nextInt(span))
                if (found != null && found.id !in avoid) return found
            }
            if (span <= 4000) {
                val from = random.nextInt(span)
                for (k in 0 until span) {
                    val found = read(lo + (from + k) % span)
                    if (found != null && found.id !in avoid) return found
                }
            }
        }
        // Everything in the theme was played recently: allow repeats rather than nothing.
        val at = firstAtLeast(near, pool).coerceIn(0, n - 1)
        val below = (at - 1).coerceAtLeast(0)
        val nearest = if (abs(ratings[pool?.get(below) ?: below] - near) < abs(ratings[pool?.get(at) ?: at] - near)) below else at
        return read(nearest)
    }

    /**
     * A puzzle within [window] of [near] that [accept]s and is not one of [avoid]; null when none turns up.
     * With [tag], only puzzles carrying that Lichess tag. A big window is sampled, a small one is read through.
     */
    fun pickWhere(near: Int, window: Int, avoid: Set<String>, random: Random, tag: String? = null, accept: (LichessPuzzle) -> Boolean): LichessPuzzle? {
        val pool: IntArray? = if (tag == null) null else (byTag[tag] ?: return null)
        val lo = firstAtLeast(near - window, pool)
        val hi = firstAtLeast(near + window + 1, pool)
        val span = hi - lo
        if (span <= 0) return null
        val from = random.nextInt(span)
        val tries = minOf(span, 300)
        for (k in 0 until tries) {
            val place = if (span <= 300) lo + (from + k) % span else lo + random.nextInt(span)
            val found = at(pool?.get(place) ?: place) ?: continue
            if (found.id !in avoid && accept(found)) return found
        }
        return null
    }

    /** Up to [limit] puzzles within [window] of [level], in a random order: what a Cycles set is mixed from. */
    fun sample(level: Int, window: Int, limit: Int, random: Random): List<LichessPuzzle> {
        val lo = firstAtLeast(level - window)
        val hi = firstAtLeast(level + window + 1)
        if (hi <= lo) return emptyList()
        val places = (lo until hi).shuffled(random).take(limit)
        return places.mapNotNull { at(it) }
    }

    companion object {
        private const val NEWLINE: Byte = 10
        private const val COMMA: Byte = 44
        private const val SPACE: Byte = 32
        private const val RETURN: Byte = 13

        /** Reads the pack: the CSV, DEFLATE-compressed without a header (scripts/puzzles/build_puzzle_pack.py). */
        fun read(packed: InputStream): PuzzleLibrary = parse(InflaterInputStream(packed, Inflater(true)).use { it.readBytes() })

        /** Reads the CSV itself: a header line, then "id,fen,moves,rating,themes" for each puzzle. */
        fun parse(text: ByteArray): PuzzleLibrary {
            var lines = 0
            for (b in text) if (b == NEWLINE) lines++
            val keys = LongArray(lines + 1)
            var count = 0
            var start = 0
            var first = true
            while (start < text.size) {
                var end = start
                while (end < text.size && text[end] != NEWLINE) end++
                if (first) first = false
                else {
                    // id , fen , moves , rating , themes
                    var commas = 0
                    var movesAt = -1
                    var ratingAt = -1
                    var themesAt = -1
                    var i = start
                    while (i < end && commas < 4) {
                        if (text[i] == COMMA) {
                            commas++
                            when (commas) { 2 -> movesAt = i + 1; 3 -> ratingAt = i + 1; 4 -> themesAt = i + 1 }
                        }
                        i++
                    }
                    if (commas == 4 && movesAt > 0 && ratingAt > movesAt) {
                        var moves = 1
                        for (j in movesAt until ratingAt - 1) if (text[j] == SPACE) moves++
                        var rating = 0
                        var digits = 0
                        for (j in ratingAt until themesAt - 1) {
                            val d = text[j] - 48
                            if (d in 0..9) { rating = rating * 10 + d; digits++ } else { digits = 0; break }
                        }
                        if (digits > 0 && moves >= 2 && moves % 2 == 0) keys[count++] = (rating.toLong() shl 32) or start.toLong()
                    }
                }
                start = end + 1
            }
            val sorted = keys.copyOf(count).also { it.sort() }
            val starts = IntArray(count) { (sorted[it] and 0xFFFFFFFFL).toInt() }
            val ratings = IntArray(count) { (sorted[it] ushr 32).toInt() }
            val tags = HashMap<String, Places>()
            for (position in 0 until count) {
                var i = starts[position]
                var commas = 0
                while (i < text.size && commas < 4) { if (text[i] == COMMA) commas++; i++ }
                var word = i
                while (true) {
                    val over = i >= text.size || text[i] == NEWLINE || text[i] == RETURN
                    if (over || text[i] == SPACE) {
                        if (i > word) tags.getOrPut(String(text, word, i - word, Charsets.US_ASCII)) { Places() }.add(position)
                        word = i + 1
                    }
                    if (over) break
                    i++
                }
            }
            return PuzzleLibrary(text, starts, ratings, tags.mapValues { it.value.toArray() })
        }
    }

    /** A list of whole numbers that grows, without boxing each one. */
    private class Places {
        private var items = IntArray(16)
        private var count = 0
        fun add(value: Int) {
            if (count == items.size) items = items.copyOf(count * 2)
            items[count++] = value
        }
        fun toArray(): IntArray = items.copyOf(count)
    }
}

// MARK: - Review

/** One missed puzzle waiting for review. Days are counted from 1970, like the rest of the app's calendars. */
data class PuzzleReviewItem(val id: String, val box: Int, val due: Long, val added: Long, val misses: Int)

/**
 * Rated puzzles that weren't solved cleanly, back for another look on a Leitner schedule: tomorrow, then
 * after 3, 7 and 16 days. A clean solve moves a puzzle up a box, anything less sends it back to tomorrow,
 * and a clean solve from the last box retires it as learned.
 */
data class PuzzleReviewQueue(val items: List<PuzzleReviewItem> = emptyList(), val learned: Int = 0) {
    /** What happens to a puzzle after a review: it returns in [days], or with null it is learned and leaves. */
    data class Result(val days: Int?)

    val ids: Set<String> get() = items.map { it.id }.toSet()

    fun contains(id: String) = items.any { it.id == id }

    /** The puzzles due on [day], most overdue first. */
    fun due(day: Long): List<PuzzleReviewItem> = items.filter { it.due <= day }.sortedWith(compareBy({ it.due }, { it.added }))

    /** When the next puzzle that isn't due yet comes back. */
    fun nextDue(day: Long): Long? = items.map { it.due }.filter { it > day }.minOrNull()

    /** A puzzle missed in rated play or in review: it comes back tomorrow. */
    fun missed(id: String, day: Long, now: Long): PuzzleReviewQueue {
        val due = day + INTERVALS[0]
        if (contains(id)) return copy(items = items.map { if (it.id == id) it.copy(box = 0, due = due, misses = it.misses + 1) else it })
        var next = items + PuzzleReviewItem(id, 0, due, now, 1)
        if (next.size > CAPACITY) next = next - next.minBy { it.added }
        return copy(items = next)
    }

    /** A review played. The result is null when the puzzle isn't in the queue. */
    fun reviewed(id: String, clean: Boolean, day: Long, now: Long): Pair<PuzzleReviewQueue, Result?> {
        val item = items.firstOrNull { it.id == id } ?: return this to null
        if (!clean) return missed(id, day, now) to Result(INTERVALS[0])
        val box = item.box + 1
        if (box >= INTERVALS.size) return copy(items = items - item, learned = learned + 1) to Result(null)
        return copy(items = items.map { if (it.id == id) it.copy(box = box, due = day + INTERVALS[box]) else it }) to Result(INTERVALS[box])
    }

    fun remove(id: String) = copy(items = items.filter { it.id != id })

    fun json(): JSONObject = JSONObject().put("learned", learned).put("items", JSONArray().apply {
        items.forEach { put(JSONObject().put("id", it.id).put("box", it.box).put("due", it.due).put("added", it.added).put("misses", it.misses)) }
    })

    companion object {
        /** Days until a puzzle comes back, by box. */
        val INTERVALS = listOf(1, 3, 7, 16)
        /** The most puzzles kept. Past it the oldest leave first, so review stays a few minutes a day. */
        const val CAPACITY = 100

        fun from(o: JSONObject?): PuzzleReviewQueue {
            if (o == null) return PuzzleReviewQueue()
            val a = o.optJSONArray("items") ?: JSONArray()
            return PuzzleReviewQueue(
                (0 until a.length()).mapNotNull { i ->
                    val item = a.optJSONObject(i) ?: return@mapNotNull null
                    val id = item.optString("id").takeIf { it.isNotEmpty() } ?: return@mapNotNull null
                    PuzzleReviewItem(id, item.optInt("box"), item.optLong("due"), item.optLong("added"), item.optInt("misses", 1))
                },
                o.optInt("learned"),
            )
        }
    }
}

// MARK: - Cycles

/** One puzzle played in a cycle: solved cleanly or not, and the thinking time (the clock runs only on the player's move). */
data class CycleAttempt(val id: String, val clean: Boolean, val seconds: Double)

/** One pass through the set. */
data class CycleRun(
    /** The set's puzzles, in the order this cycle plays them. */
    val order: List<String>,
    /** The time to beat; null for the first cycle, played at the player's own pace. */
    val target: Double?,
    val attempts: List<CycleAttempt> = emptyList(),
    /** Time already spent on the puzzle up next, from a visit that ended part way through it. */
    val carried: Double = 0.0,
    /** The day it was finished. */
    val finished: Long? = null,
) {
    val isFinished: Boolean get() = attempts.size >= order.size
    val nextPuzzleId: String? get() = if (isFinished) null else order[attempts.size]
    val elapsed: Double get() = carried + attempts.sumOf { it.seconds }
    val cleanCount: Int get() = attempts.count { it.clean }
    val accuracy: Double get() = if (attempts.isEmpty()) 0.0 else cleanCount.toDouble() / attempts.size
    val beatTarget: Boolean? get() = target?.let { elapsed <= it }
}

/**
 * A Woodpecker set (Axel Smith and Hans Tikkanen): the same puzzles solved cycle after cycle, each cycle aiming for
 * half the time of the one before, until the targets reach a few seconds a puzzle or five cycles are done.
 */
data class CycleSet(val level: Int, val puzzleIds: List<String>, val floor: Double, val cycles: List<CycleRun>) {
    sealed class Stage {
        /** A cycle under way; [puzzle] is the one up next, counting from 1. */
        data class Playing(val cycle: Int, val puzzle: Int) : Stage()
        /** A cycle finished and the next one not started yet. */
        data class Between(val next: Int, val target: Double) : Stage()
        data object Complete : Stage()
    }

    val count: Int get() = puzzleIds.size
    val currentRun: CycleRun? get() = cycles.lastOrNull()
    val finishedRuns: List<CycleRun> get() = cycles.filter { it.isFinished }

    /** The target for the cycle after the last one finished: half its time, never below the floor. */
    val nextTarget: Double?
        get() {
            val last = cycles.lastOrNull() ?: return null
            if (!last.isFinished || cycles.size >= MAX_CYCLES || puzzleIds.isEmpty()) return null
            if (last.target != null && last.target <= floor) return null
            return maxOf(floor, Math.rint(last.elapsed / 2))
        }

    val stage: Stage
        get() {
            val last = cycles.lastOrNull()
            if (last == null || puzzleIds.isEmpty()) return Stage.Complete
            if (!last.isFinished) return Stage.Playing(cycles.size, last.attempts.size + 1)
            return nextTarget?.let { Stage.Between(cycles.size + 1, it) } ?: Stage.Complete
        }

    val isComplete: Boolean get() = stage == Stage.Complete

    /** Counts the puzzle up next as played, with any time carried over. Null for any other puzzle, so a late call can't skip one. */
    fun record(id: String, clean: Boolean, seconds: Double, day: Long): CycleSet? {
        val run = cycles.lastOrNull() ?: return null
        if (run.nextPuzzleId != id) return null
        val attempts = run.attempts + CycleAttempt(id, clean, maxOf(0.0, seconds) + run.carried)
        val done = attempts.size >= run.order.size
        return copy(cycles = cycles.dropLast(1) + run.copy(attempts = attempts, carried = 0.0, finished = if (done) day else null))
    }

    /** Keeps the time spent on the puzzle up next when the player leaves part way through it. */
    fun carry(seconds: Double): CycleSet {
        val run = cycles.lastOrNull() ?: return this
        if (seconds <= 0 || run.isFinished) return this
        return copy(cycles = cycles.dropLast(1) + run.copy(carried = run.carried + seconds))
    }

    /** Starts the next cycle: the same puzzles in a new order, with half the last cycle's time to beat. */
    fun startNextCycle(random: Random): CycleSet? {
        val target = nextTarget ?: return null
        val last = cycles.lastOrNull() ?: return null
        return copy(cycles = cycles + CycleRun(reshuffled(puzzleIds, last.order, random), target))
    }

    /** Takes out a puzzle the pack no longer has, with its share of the floor. */
    fun remove(id: String, day: Long): CycleSet {
        if (id !in puzzleIds) return this
        return copy(
            puzzleIds = puzzleIds - id,
            floor = Math.rint(floor * (puzzleIds.size - 1) / puzzleIds.size),
            cycles = cycles.map { run ->
                val order = run.order - id
                val attempts = run.attempts.filter { it.id != id }
                run.copy(
                    order = order, attempts = attempts, carried = if (run.nextPuzzleId == id) 0.0 else run.carried,
                    finished = run.finished ?: if (attempts.size >= order.size) day else null,
                )
            },
        )
    }

    /** Whether the last cycle finished today, so the next one is better after a night's sleep. */
    fun restSuggested(day: Long): Boolean = stage is Stage.Between && cycles.lastOrNull()?.finished == day

    /** One line for the Puzzles door: "Cycle 2 · 12 of 20", "Cycle 3 ready", or "Cycle 3 tomorrow". Null once the set is complete. */
    fun status(day: Long): String? = when (val s = stage) {
        is Stage.Playing -> "Cycle ${s.cycle} · ${s.puzzle} of $count"
        is Stage.Between -> if (restSuggested(day)) "Cycle ${s.next} tomorrow" else "Cycle ${s.next} ready"
        Stage.Complete -> null
    }

    fun json(): JSONObject = JSONObject().put("level", level).put("ids", JSONArray(puzzleIds)).put("floor", floor).put("cycles", JSONArray().apply {
        cycles.forEach { run ->
            put(JSONObject().put("order", JSONArray(run.order)).put("target", run.target ?: JSONObject.NULL).put("carried", run.carried)
                .put("finished", run.finished ?: JSONObject.NULL)
                .put("attempts", JSONArray().apply { run.attempts.forEach { put(JSONArray().put(it.id).put(it.clean).put(it.seconds)) } }))
        }
    })

    companion object {
        const val MAX_CYCLES = 5
        /** The quickest a target goes: a moment to take in the position, then two seconds for each move to play. */
        const val FLOOR_PER_PUZZLE = 2.0
        const val FLOOR_PER_MOVE = 2.0
        /** How far below the player's puzzle rating a set is built: recognition, not struggle. */
        const val RATING_BELOW = 200

        fun level(rating: Int): Int = (rating - RATING_BELOW).coerceIn(450, 2700)

        private fun strings(a: JSONArray?): List<String> = if (a == null) emptyList() else (0 until a.length()).map { a.getString(it) }

        fun from(o: JSONObject?): CycleSet? = runCatching {
            if (o == null) return null
            val runs = o.getJSONArray("cycles")
            CycleSet(
                o.getInt("level"), strings(o.getJSONArray("ids")), o.getDouble("floor"),
                (0 until runs.length()).map { i ->
                    val r = runs.getJSONObject(i)
                    val a = r.optJSONArray("attempts") ?: JSONArray()
                    CycleRun(
                        strings(r.getJSONArray("order")), if (r.isNull("target")) null else r.getDouble("target"),
                        (0 until a.length()).map { k -> a.getJSONArray(k).let { CycleAttempt(it.getString(0), it.getBoolean(1), it.getDouble(2)) } },
                        r.optDouble("carried", 0.0), if (r.isNull("finished")) null else r.getLong("finished"),
                    )
                },
            )
        }.getOrNull()

        /** A new order for the next cycle: never the last cycle's order, and never opening with the puzzle that just closed it. */
        fun reshuffled(ids: List<String>, previous: List<String>, random: Random): List<String> {
            if (ids.size <= 2) return ids.reversed()
            var order = ids
            repeat(10) {
                order = ids.shuffled(random)
                if (order != previous && order.first() != previous.lastOrNull()) return order
            }
            return if (order.first() == previous.lastOrNull()) order.drop(1) + order.first() else order
        }

        /** A new set from the pack around 200 below [rating], avoiding [avoid], with its first cycle ready to play. */
        fun make(library: PuzzleLibrary, size: Int, rating: Int, avoid: Set<String>, random: Random): CycleSet? {
            val level = level(rating)
            val picked = pick(library, size, level, avoid, random)
            if (picked.isEmpty()) return null
            val ids = picked.map { it.id }
            return CycleSet(level, ids, picked.sumOf { FLOOR_PER_PUZZLE + FLOOR_PER_MOVE * it.length }, listOf(CycleRun(ids, null)))
        }

        /**
         * Puzzles of one to three moves near [level], mixed so no single idea takes over: each motif at most an
         * eighth of the set, mates at most three in ten, mate in one at most one in ten, and no game phase more than
         * six in ten. Ratings widen up to 250 either side to keep that mix; past that the mix loosens instead.
         */
        fun pick(library: PuzzleLibrary, count: Int, level: Int, avoid: Set<String>, random: Random): List<LichessPuzzle> {
            if (count <= 0) return emptyList()
            fun fresh(window: Int) = library.sample(level, window, count * 30, random).filter { it.length in 1..3 && it.id !in avoid }
            for (window in listOf(100, 175, 250)) {
                val picked = mixed(fresh(window), count, listOf(1))
                if (picked.size == count) return picked
            }
            var pool = emptyList<LichessPuzzle>()
            for (window in listOf(250, 400, 700, 3000)) {
                pool = fresh(window)
                if (pool.size >= count * 2) break
            }
            // Nearly everything was played lately: the nearest puzzles will do.
            if (pool.size < count) pool = library.sample(level, 3000, count * 30, random).sortedBy { abs(it.rating - level) }.take(count * 4).shuffled(random)
            return mixed(pool, count, listOf(1, 2, Int.MAX_VALUE))
        }

        private fun mixed(pool: List<LichessPuzzle>, count: Int, loosenesses: List<Int>): List<LichessPuzzle> {
            val motifLimit = maxOf(2, Math.ceil(count / 8.0).toInt())
            val mateLimit = maxOf(1, (count * 0.3).roundToInt())
            val mateInOneLimit = maxOf(1, (count * 0.1).roundToInt())
            val phaseLimit = maxOf(1, Math.ceil(count * 0.6).toInt())
            val motifs = HashMap<String, Int>()
            val phases = HashMap<String, Int>()
            var mates = 0
            var mateInOnes = 0
            val picked = ArrayList<LichessPuzzle>()
            val taken = HashSet<String>()
            for (loose in loosenesses) {
                for (p in pool) {
                    if (picked.size >= count) break
                    if (p.id in taken) continue
                    if (loose != Int.MAX_VALUE) {
                        if ((motifs[p.leadMotif] ?: 0) >= motifLimit * loose) continue
                        val phase = p.phaseTag
                        if (phase != null && (phases[phase] ?: 0) >= phaseLimit * loose) continue
                        if (p.endsInMate && mates >= mateLimit * loose) continue
                        if (p.mateIn == 1 && mateInOnes >= mateInOneLimit * loose) continue
                    }
                    picked.add(p)
                    taken.add(p.id)
                    motifs[p.leadMotif] = (motifs[p.leadMotif] ?: 0) + 1
                    p.phaseTag?.let { phases[it] = (phases[it] ?: 0) + 1 }
                    if (p.endsInMate) mates++
                    if (p.mateIn == 1) mateInOnes++
                }
            }
            return picked
        }
    }
}

/** Times as the Cycles screens show them: "4:10", or "1:02:05" past an hour. */
fun clockText(seconds: Double): String {
    val total = maxOf(0, seconds.toInt())
    val hours = total / 3600
    val minutes = total / 60 % 60
    val rest = total % 60
    return if (hours > 0) "%d:%02d:%02d".format(hours, minutes, rest) else "%d:%02d".format(minutes, rest)
}

// MARK: - The player's puzzle record

/**
 * The player's puzzle record (the iPhone's PuzzleStore): rating, streaks, the Puzzle Rush best, the puzzles seen
 * lately, the missed puzzles waiting for review and the Cycles set. Saved after each change.
 */
object Puzzles {
    private var prefs: SharedPreferences? = null
    private val reading = Mutex()

    /** Null until the pack has loaded (it reads in the background). */
    var library by mutableStateOf<PuzzleLibrary?>(null); private set

    var rating by mutableIntStateOf(1000); private set
    var played by mutableIntStateOf(0); private set
    var solved by mutableIntStateOf(0); private set
    /** Puzzles solved cleanly in a row. */
    var streak by mutableIntStateOf(0); private set
    var bestStreak by mutableIntStateOf(0); private set
    var highestRating by mutableIntStateOf(1000); private set
    var rushBest by mutableIntStateOf(0); private set
    /** The theme picked last time; empty for all. */
    var themeId by mutableStateOf(""); private set
    var reviews by mutableStateOf(PuzzleReviewQueue()); private set
    var cycleSet by mutableStateOf<CycleSet?>(null); private set
    var setsFinished by mutableIntStateOf(0); private set
    /** The last few hundred puzzles played, so they don't come back soon. */
    private var recent: List<String> = emptyList()
    private var lastServed: String? = null
    /** For the tests: the same puzzles every time. */
    var random: Random = Random.Default

    const val RECENT_LIMIT = 400
    /** The puzzles played lately, for the rooms that pick their own. */
    val recentIds: Set<String> get() = recent.toSet()
    val today: Long get() = LocalDate.now().toEpochDay()

    val theme: PuzzleTheme get() = PuzzleTheme.named(themeId)

    fun load(context: Context) {
        if (prefs != null) return
        val p = context.getSharedPreferences("puzzles", Context.MODE_PRIVATE)
        prefs = p
        p.readOrSetAside("state", "{}") { text ->
            val o = JSONObject(text)
            rating = o.optInt("rating", 1000)
            played = o.optInt("played")
            solved = o.optInt("solved")
            streak = o.optInt("streak")
            bestStreak = o.optInt("bestStreak")
            highestRating = o.optInt("highestRating", rating)
            rushBest = o.optInt("rushBest")
            themeId = o.optString("themeId")
            recent = o.optJSONArray("recent")?.let { a -> (0 until a.length()).map { a.getString(it) } } ?: emptyList()
            reviews = PuzzleReviewQueue.from(o.optJSONObject("reviews"))
            cycleSet = CycleSet.from(o.optJSONObject("cycles"))
            setsFinished = o.optInt("setsFinished")
            // A puzzle set or a review this build can't read is left out; the saved text is kept aside
            // first, so the next save can't drop it for good.
            val reviewsSaved = o.optJSONObject("reviews")?.optJSONArray("items")?.length() ?: 0
            if ((cycleSet == null && o.optJSONObject("cycles") != null) || reviews.items.size < reviewsSaved) SetAside.keep(p, "state")
        }
    }

    private fun save() {
        val p = prefs ?: return
        val o = JSONObject()
        o.put("rating", rating).put("played", played).put("solved", solved).put("streak", streak).put("bestStreak", bestStreak)
        o.put("highestRating", highestRating).put("rushBest", rushBest).put("themeId", themeId)
        o.put("recent", JSONArray(recent)).put("reviews", reviews.json()).put("setsFinished", setsFinished)
        cycleSet?.let { o.put("cycles", it.json()) }
        p.edit().putString("state", o.toString()).apply()
    }

    /** Reads the bundled pack off the main thread, once. A screen that asks while it is being read waits for that same read. */
    suspend fun ready(context: Context): PuzzleLibrary? {
        library?.let { return it }
        load(context)
        val app = context.applicationContext
        return reading.withLock {
            library ?: withContext(Dispatchers.IO) {
                runCatching { app.assets.open("lichess-puzzles.pack").use { PuzzleLibrary.read(it) } }.getOrNull()
            }?.also { library = it }
        }
    }

    /** For the tests: a small library and a clean record, without a phone. */
    fun pose(pack: PuzzleLibrary?, rating: Int = 1000, reviews: PuzzleReviewQueue = PuzzleReviewQueue(), cycles: CycleSet? = null) {
        library = pack
        this.rating = rating; played = 0; solved = 0; streak = 0; bestStreak = 0; highestRating = rating; rushBest = 0
        themeId = ""; recent = emptyList(); lastServed = null; this.reviews = reviews; cycleSet = cycles; setsFinished = 0
        save()
    }

    fun pickTheme(theme: PuzzleTheme) {
        themeId = theme.id
        save()
    }

    // MARK: Picking

    /** The next rated puzzle: one near the player's rating, in the chosen theme, not one played lately. */
    fun nextRated(): LichessPuzzle? {
        val avoid = recent.toMutableSet()
        lastServed?.let { avoid.add(it) }
        return library?.pick(rating, theme, avoid, random)?.also { lastServed = it.id }
    }

    /** A Puzzle Rush puzzle: they start easy and climb with every one solved. */
    fun nextRush(solvedSoFar: Int, avoid: Set<String>): LichessPuzzle? =
        library?.pick(rushRating(solvedSoFar), PuzzleTheme.ALL, avoid + recent, random)

    fun rushRating(solved: Int): Int = minOf(2800, 600 + solved * 55)

    // MARK: Recording

    private fun remember(id: String) {
        recent = (recent + id).takeLast(RECENT_LIMIT)
    }

    /**
     * Records a rated puzzle and returns the rating change. Only a clean solve counts as a win, as on Lichess;
     * a solve with a hint or after a slip is a loss, but a smaller one. Anything short of a clean solve goes
     * into the review queue for tomorrow.
     */
    fun record(puzzle: LichessPuzzle, outcome: Outcome): Int {
        val won = outcome == Outcome.FIRST_TRY
        val score = when (outcome) { Outcome.FIRST_TRY -> 1.0; Outcome.WITH_HINT, Outcome.AFTER_MISTAKE -> 0.25; Outcome.MISSED -> 0.0 }
        val change = ratingChange(rating, puzzle.rating, played, score)
        rating = (rating + change).coerceIn(400, 3200)
        highestRating = maxOf(highestRating, rating)
        played += 1
        if (won) {
            solved += 1
            streak += 1
            bestStreak = maxOf(bestStreak, streak)
        } else streak = 0
        val now = System.currentTimeMillis()
        if (!won) reviews = reviews.missed(puzzle.id, today, now)
        else if (reviews.contains(puzzle.id)) reviews = reviews.reviewed(puzzle.id, true, today, now).first
        remember(puzzle.id)
        save()
        return change
    }

    /** Moves fast while the rating is new, then settles. */
    fun ratingChange(rating: Int, puzzleRating: Int, played: Int, score: Double): Int {
        val expected = 1 / (1 + 10.0.pow((puzzleRating - rating) / 400.0))
        val k = if (played < 20) 48.0 else if (played < 60) 32.0 else 20.0
        return Math.rint(k * (score - expected)).toInt()
    }

    /** A puzzle played inside a training room: the rating stays put, but it counts as seen and a miss goes into review. */
    fun recordTraining(id: String, outcome: Outcome) {
        val clean = outcome == Outcome.FIRST_TRY
        val now = System.currentTimeMillis()
        if (reviews.contains(id)) reviews = reviews.reviewed(id, clean, today, now).first
        else if (!clean) reviews = reviews.missed(id, today, now)
        remember(id)
        save()
    }

    /** Notes a Rush puzzle as seen, without touching the rating. */
    fun seen(puzzle: LichessPuzzle) {
        remember(puzzle.id)
        save()
    }

    /** Saves a Puzzle Rush score. True when it is a new best. */
    fun finishRush(score: Int): Boolean {
        val best = score > rushBest
        if (best) rushBest = score
        save()
        return best
    }

    /** Sets the puzzle rating from the level check. The highest rating follows it while no rated puzzle has been played. */
    fun calibrate(placed: Int) {
        rating = placed.coerceIn(400, 3200)
        highestRating = if (played == 0) rating else maxOf(highestRating, rating)
        save()
    }

    // MARK: Review

    val reviewsDue: Int get() = reviews.due(today).size

    /** Records a review, which never changes the rating. Says when the puzzle comes back, or that it's learned. */
    fun recordReview(id: String, outcome: Outcome): PuzzleReviewQueue.Result? {
        val (next, result) = reviews.reviewed(id, outcome == Outcome.FIRST_TRY, today, System.currentTimeMillis())
        reviews = next
        save()
        return result
    }

    /** Takes a puzzle the pack no longer has out of the review queue. */
    fun dropReview(id: String) {
        reviews = reviews.remove(id)
        save()
    }

    // MARK: Cycles

    val cycleStatus: String? get() = cycleSet?.status(today)
    val cycleSetInProgress: Boolean get() = cycleSet?.isComplete == false

    /** Builds a new set from the pack, avoiding puzzles seen lately, and starts its first cycle. Replaces any set there was. */
    fun startCycleSet(size: Int): Boolean {
        val pack = library ?: return false
        val avoid = recent.toSet() + reviews.ids + (cycleSet?.puzzleIds ?: emptyList())
        val set = CycleSet.make(pack, size, rating, avoid, random) ?: return false
        cycleSet = set
        // Seen now, so rated play doesn't serve them while the set is being learned.
        set.puzzleIds.forEach { remember(it) }
        save()
        return true
    }

    /** Records the puzzle up next in the current cycle. Cycles never change the puzzle rating. */
    fun recordCycle(id: String, clean: Boolean, seconds: Double) {
        val next = cycleSet?.record(id, clean, seconds, today) ?: return
        if (next.isComplete) setsFinished += 1
        cycleSet = next
        save()
    }

    /** Keeps the time spent on a puzzle the player left part way through. */
    fun pauseCycle(seconds: Double) {
        val set = cycleSet ?: return
        if (seconds <= 0) return
        cycleSet = set.carry(seconds)
        save()
    }

    fun startNextCycle(): Boolean {
        val next = cycleSet?.startNextCycle(random) ?: return false
        cycleSet = next
        save()
        return true
    }

    fun dropFromCycles(id: String) {
        val set = cycleSet ?: return
        cycleSet = set.remove(id, today)
        save()
    }
}
