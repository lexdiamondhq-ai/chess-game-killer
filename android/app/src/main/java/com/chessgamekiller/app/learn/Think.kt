package com.chessgamekiller.app.learn

import com.chessgamekiller.app.readOrSetAside
import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.chessgamekiller.app.engine.EngineLine
import com.chessgamekiller.app.engine.Eval
import com.chessgamekiller.app.game.Judge
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import kotlin.math.exp
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sqrt
import kotlin.random.Random
import org.json.JSONArray
import org.json.JSONObject

// MARK: - The thinking rooms' record

/**
 * What the thinking rooms remember (the iPhone's ThinkStore): the candidates drill's points and best round,
 * the positions shown lately, the level the check found, and the longest See ahead streak.
 */
object Think {
    private var prefs: SharedPreferences? = null

    var positions by mutableIntStateOf(0); private set
    var points by mutableIntStateOf(0); private set
    /** Positions where the winner was on the list, and where it was the first idea. */
    var found by mutableIntStateOf(0); private set
    var foundFirst by mutableIntStateOf(0); private set
    var rounds by mutableIntStateOf(0); private set
    var bestRound by mutableIntStateOf(0); private set
    /** The rating the level check found, if it was taken. */
    var level by mutableStateOf<Int?>(null); private set
    /** The longest run of See ahead answers in a row. */
    var seeAheadBest by mutableIntStateOf(0); private set
    private var recent: List<String> = emptyList()

    const val RECENT_LIMIT = 300

    val recentIds: Set<String> get() = recent.toSet()

    fun load(context: Context) {
        if (prefs != null) return
        val p = context.getSharedPreferences("think", Context.MODE_PRIVATE)
        prefs = p
        p.readOrSetAside("state", "{}") { text ->
            val o = JSONObject(text)
            positions = o.optInt("positions")
            points = o.optInt("points")
            found = o.optInt("found")
            foundFirst = o.optInt("foundFirst")
            rounds = o.optInt("rounds")
            bestRound = o.optInt("bestRound")
            level = if (o.has("level")) o.optInt("level") else null
            seeAheadBest = o.optInt("seeAheadBest")
            recent = o.optJSONArray("recent")?.let { a -> (0 until a.length()).map { a.getString(it) } } ?: emptyList()
        }
    }

    private fun save() {
        val p = prefs ?: return
        val o = JSONObject()
        o.put("positions", positions).put("points", points).put("found", found).put("foundFirst", foundFirst)
        o.put("rounds", rounds).put("bestRound", bestRound).put("seeAheadBest", seeAheadBest).put("recent", JSONArray(recent))
        level?.let { o.put("level", it) }
        p.edit().putString("state", o.toString()).apply()
    }

    /** For the tests: a clean record, or one with a best round and a level already. */
    fun pose(bestRound: Int = 0, rounds: Int = 0, level: Int? = null, seeAheadBest: Int = 0) {
        positions = 0; points = 0; found = 0; foundFirst = 0
        this.rounds = rounds; this.bestRound = bestRound; this.level = level; this.seeAheadBest = seeAheadBest
        recent = emptyList()
        save()
    }

    /** Notes one judged position of the candidates drill. */
    fun record(report: CandidateReport, puzzleId: String) {
        positions += 1
        points += report.points
        if (report.foundAt != null) {
            found += 1
            if (report.foundAt == 0) foundFirst += 1
        }
        recent = (recent + puzzleId).takeLast(RECENT_LIMIT)
        save()
    }

    /** Ends a round of the candidates drill. True when it is a new best. */
    fun finishRound(points: Int): Boolean {
        rounds += 1
        val best = points > bestRound
        if (best) bestRound = points
        save()
        return best
    }

    fun recordLevel(rating: Int) {
        level = rating
        save()
    }

    /** Notes a See ahead streak. True when it is the longest yet. */
    fun recordSeeAhead(streak: Int): Boolean {
        if (streak <= seeAheadBest) return false
        seeAheadBest = streak
        save()
        return true
    }

    /** "Club player · 1540", once the level check was taken. */
    val levelStatus: String? get() = level?.let { "${LevelBand.of(it).title} · $it" }
}

// MARK: - Judging a list of candidates

/** The coach's word for a move, from how the engine scores it for the player. */
enum class CandidateVerdict(val words: String) {
    ALLOWS_MATE("allows mate"), LOSES_MATERIAL("loses material"), WORSE("leaves you worse"), EQUAL("about equal"),
    EDGE("keeps an edge"), WINS("wins"), MATES("mates");

    companion object {
        fun of(eval: Eval): CandidateVerdict {
            val mate = eval.mate
            if (mate != null) return if (mate > 0) MATES else ALLOWS_MATE
            val cp = eval.cp ?: 0
            return when {
                cp >= 250 -> WINS
                cp >= 70 -> EDGE
                cp > -70 -> EQUAL
                cp > -250 -> WORSE
                else -> LOSES_MATERIAL
            }
        }
    }
}

/** One move in the coach's verdict on a list of candidates. */
data class CandidateRow(
    val uci: String,
    val san: String,
    val verdict: CandidateVerdict?,
    val isWinner: Boolean,
    /** Its place in the coach's top three, from 0. */
    val leoRank: Int?,
    /** Its place on the player's list, from 0. */
    val listed: Int?,
) {
    /** Whether it earned a point: on the player's list, and the winner or one of the coach's top three. */
    val isMatch: Boolean get() = listed != null && (isWinner || leoRank != null)
}

/** The coach's verdict on one position: the winner first, then the rest from best to worst. */
data class CandidateReport(
    val rows: List<CandidateRow>,
    /** Where the winner was on the player's list, from 0; null when it wasn't there. */
    val foundAt: Int?,
    val otherMatches: Int,
    val points: Int,
    val usedEngine: Boolean,
    val takeaway: String,
)

/** Scores a list of candidate moves the way the iPhone's CandidateJudge does. */
object CandidateJudge {
    const val TOP_COUNT = 3
    const val MAX_POINTS = 5

    /** Two promotions on the same squares count as the same move, whatever the piece. */
    fun same(a: String, b: String): Boolean = a == b || (a.length == 5 && b.length == 5 && a.take(4) == b.take(4))

    private fun played(uci: String, position: Position): Pair<Move, Position>? {
        val move = Move.fromUci(uci)?.let { position.normalize(it) } ?: return null
        if (!position.isLegal(move)) return null
        return move to position.play(move)
    }

    private fun san(uci: String, position: Position): String = played(uci, position)?.let { position.san(it.first) } ?: uci

    /** Whether a move checks or captures: the moves to look at first. */
    fun isForcing(uci: String, position: Position): Boolean {
        val (move, after) = played(uci, position) ?: return false
        val mover = position[move.from]
        val enPassant = mover.lowercaseChar() == 'p' && (move.from and 7) != (move.to and 7) && position[move.to] == '.'
        return after.inCheck || position[move.to] != '.' || enPassant
    }

    /** What a move leads to when it ends the game at once: mate, or stalemate. Null otherwise. */
    fun finalEval(uci: String, position: Position): Eval? {
        val (_, after) = played(uci, position) ?: return null
        if (after.legalMoves().isNotEmpty()) return null
        return if (after.inCheck) Eval(mate = 1) else Eval(cp = 0)
    }

    /**
     * The verdict. [winner] is the puzzle's answer and [candidates] the player's list, in order. [lines] are the
     * engine's best lines for the position and [extra] its score for any listed move outside them, both from the
     * player's side. With no lines the winner still counts: only the coach's top three is left out.
     */
    fun report(
        position: Position, winner: String, candidates: List<String>, lines: List<EngineLine>,
        extra: Map<String, Eval> = emptyMap(), mate: Boolean = false,
    ): CandidateReport {
        val usedEngine = lines.isNotEmpty()
        val top = ArrayList<String>()
        for (line in lines) {
            val move = line.moves.firstOrNull() ?: continue
            if (top.any { same(it, move) }) continue
            top.add(move)
            if (top.size == TOP_COUNT) break
        }
        fun evalOf(move: String): Eval? =
            lines.firstOrNull { line -> line.moves.firstOrNull()?.let { same(it, move) } == true }?.eval
                ?: extra.entries.firstOrNull { same(it.key, move) }?.value
        fun listed(move: String): Int? = candidates.indexOfFirst { same(it, move) }.takeIf { it >= 0 }
        fun rank(move: String): Int? = if (usedEngine) top.indexOfFirst { same(it, move) }.takeIf { it >= 0 } else null

        val moves = arrayListOf(winner)
        if (usedEngine) for (move in top + candidates) if (moves.none { same(it, move) }) moves.add(move)
        val rows = moves.map { move ->
            val isWinner = same(move, winner)
            var verdict = if (usedEngine) evalOf(move)?.let { CandidateVerdict.of(it) } else null
            // The puzzle's answer wins, whatever a short search made of it.
            if (isWinner) verdict = if (mate || verdict == CandidateVerdict.MATES) CandidateVerdict.MATES else CandidateVerdict.WINS
            CandidateRow(move, san(move, position), verdict, isWinner, rank(move), listed(move))
        }
        fun strength(row: CandidateRow): Double = evalOf(row.uci)?.let { Judge.winningChances(it) } ?: -2.0
        // Strongest first; a stable sort keeps equal moves in the order they were listed.
        val rest = rows.drop(1).sortedByDescending { strength(it) }

        val foundAt = listed(winner)
        val otherMatches = candidates.count { !same(it, winner) && rank(it) != null }
        val points = (if (foundAt == null) 0 else 2) + (if (foundAt == 0) 1 else 0) + otherMatches
        return CandidateReport(
            rows = rows.take(1) + rest, foundAt = foundAt, otherMatches = otherMatches, points = points, usedEngine = usedEngine,
            takeaway = takeaway(foundAt, candidates.size, rows.firstOrNull()?.san ?: winner, isForcing(winner, position)),
        )
    }

    fun takeaway(foundAt: Int?, listed: Int, winner: String, forcing: Boolean): String = when {
        foundAt == 0 && listed == 1 -> "You saw $winner at once. Still list two or three moves; it's the habit that counts."
        foundAt == 0 -> "Your first idea, $winner, wins. Weighing the others is what makes it safe."
        foundAt == 1 -> "You found it as your second candidate: always list more than one."
        foundAt == 2 -> "Your third candidate won. That's exactly why we list three."
        forcing -> "The winner was $winner. Look at every check and capture before anything else."
        else -> "The winner was the quiet $winner. After checks and captures, look for threats."
    }
}

/** A round of the candidates drill: five positions, five points each. */
data class CandidateRound(val reports: List<CandidateReport> = emptyList()) {
    val points: Int get() = reports.sumOf { it.points }
    val found: Int get() = reports.count { it.foundAt != null }
    val foundFirst: Int get() = reports.count { it.foundAt == 0 }
    val isFinished: Boolean get() = reports.size >= LENGTH

    fun add(report: CandidateReport): CandidateRound = if (isFinished) this else copy(reports = reports + report)

    val summary: String
        get() = when (found) {
            0 -> "No winners this time. Next round, start each list with checks, captures and threats."
            1 -> "One winner out of five. Start each list with checks, captures and threats."
            2 -> "Two winners out of five. Start each list with checks, captures and threats."
            3 -> "Three winners out of five. The habit is working."
            4 -> "Four winners out of five. The habit is working."
            else -> "Five winners out of five. Your list never let you down."
        }

    companion object {
        const val LENGTH = 5
        const val MAX_POINTS = LENGTH * CandidateJudge.MAX_POINTS
    }
}

// MARK: - Picking positions

/** Picks positions for the candidates drill, See ahead and the level check from the Lichess pack. */
object ThinkPicker {
    private val windows = intArrayOf(100, 200, 400, 800, 3000)

    /** At least two moves to find, so there is a real choice to weigh, and an answer that wins and not one that only holds. */
    fun suitsCandidates(puzzle: LichessPuzzle): Boolean =
        puzzle.length >= 2 && "mateIn1" !in puzzle.themes && "defensiveMove" !in puzzle.themes

    /** A position for the candidates drill near [rating]: a middlegame when there is one, then an opening, then any that suits. */
    fun candidatePosition(library: PuzzleLibrary, rating: Int, avoid: Set<String>, random: Random): LichessPuzzle? {
        for (tag in listOf("middlegame", "opening", null)) {
            for (window in windows) library.pickWhere(rating, window, avoid, random, tag, ::suitsCandidates)?.let { return it }
        }
        // Every position was played lately: a repeat and not nothing.
        for (window in windows) library.pickWhere(rating, window, emptySet(), random, null, ::suitsCandidates)?.let { return it }
        return null
    }

    /** A puzzle for the level check near [rating]. Short ones come first, so ten fit in a couple of minutes. */
    fun levelPuzzle(library: PuzzleLibrary, rating: Int, avoid: Set<String>, random: Random): LichessPuzzle? {
        val steps = listOf(2 to 75, 2 to 150, 3 to 150, 3 to 300, 5 to 600, Int.MAX_VALUE to 3000)
        for ((longest, window) in steps) library.pickWhere(rating, window, avoid, random) { it.length <= longest }?.let { return it }
        return null
    }

    /** A puzzle for See ahead: long enough to read [depth] moves each way and still leave one to find. */
    fun seeAheadPuzzle(library: PuzzleLibrary, rating: Int, depth: Int, avoid: Set<String>, random: Random): LichessPuzzle? {
        for (window in intArrayOf(150, 300, 600, 3000)) {
            library.pickWhere(rating, window, avoid, random) { it.length >= depth + 1 }?.let { return it }
        }
        return library.pickWhere(rating, 3000, emptySet(), random) { it.length >= depth + 1 }
    }
}

// MARK: - The level check

/**
 * Estimates a player's puzzle rating from a short run of puzzles (the iPhone's LevelEstimator). It keeps a belief
 * about every rating the player could have and, after each answer, weighs each by how likely that answer was.
 * The next puzzle is pitched at the middle of what is left, so the first steps are big and the later ones small.
 */
class LevelEstimator private constructor(val answers: List<Answer>, private val weights: DoubleArray) {
    data class Answer(val rating: Int, val solved: Boolean)

    constructor() : this(emptyList(), normalized(DoubleArray(GRID.size) { i ->
        val z = (GRID[i] - START) / SPREAD
        exp(-0.5 * z * z)
    }))

    val isDone: Boolean get() = answers.size >= QUESTIONS
    val solved: Int get() = answers.count { it.solved }

    private val mean: Double get() = GRID.indices.sumOf { GRID[it] * weights[it] }

    /** The estimate, to the nearest 10. */
    val estimate: Int get() = (mean / 10).roundToInt() * 10

    /** How sure the estimate is: one standard deviation, in rating points. */
    val uncertainty: Int
        get() {
            val m = mean
            return sqrt(GRID.indices.sumOf { weights[it] * (GRID[it] - m) * (GRID[it] - m) }).roundToInt()
        }

    /** The rating to pitch the next puzzle at: the start first, then the middle of the belief. */
    val nextRating: Int get() = if (answers.isEmpty()) START else mean.roundToInt().coerceIn(PITCH_LOW, PITCH_HIGH)

    fun record(rating: Int, solved: Boolean): LevelEstimator {
        if (isDone) return this
        val next = DoubleArray(weights.size) { i ->
            val chance = chance(GRID[i].toDouble(), rating)
            weights[i] * (if (solved) chance else 1 - chance)
        }
        return LevelEstimator(answers + Answer(rating, solved), normalized(next))
    }

    companion object {
        /** How many puzzles the check asks. */
        const val QUESTIONS = 10
        /** The first puzzle's rating, and the middle of the starting belief. */
        const val START = 1200
        /** How widely the starting belief spreads: wide, so it never holds a strong player back. */
        const val SPREAD = 800.0
        /** The chance of solving a puzzle far too hard (a lucky guess) and of missing one far too easy (a slip). */
        const val GUESS = 0.02
        const val SLIP = 0.1
        /** Where puzzles are pitched: inside the pack's range. */
        const val PITCH_LOW = 500
        const val PITCH_HIGH = 2700
        /** The ratings the estimate can take. */
        val GRID: IntArray = IntArray(251) { 400 + it * 10 }

        /** The chance a player of [ability] solves a puzzle rated [rating]: the Elo curve, softened by guesses and slips. */
        fun chance(ability: Double, rating: Int): Double {
            val elo = 1 / (1 + 10.0.pow((rating - ability) / 400))
            return GUESS + (1 - GUESS - SLIP) * elo
        }

        private fun normalized(weights: DoubleArray): DoubleArray {
            val total = weights.sum()
            return if (total > 0) DoubleArray(weights.size) { weights[it] / total } else weights
        }
    }
}

/** A friendly name for a range of puzzle ratings, and what it means for training. */
enum class LevelBand(val floor: Int, val title: String, val advice: String) {
    BEGINNER(0, "Beginner", "We'll start with the essentials: how pieces get won, and how to keep yours safe."),
    IMPROVER(1000, "Improver", "You know the basics, so we'll drill forks, pins and safe moves until they're second nature."),
    CLUB(1400, "Club player", "You see the common tactics. Now we'll sharpen your calculation and your endgames."),
    STRONG_CLUB(1800, "Strong club player", "You can skip the basics. Deeper combinations and precise endgames are where your points are."),
    EXPERT(2200, "Expert", "Expect hard puzzles, long calculation and grandmaster games. The basics won't slow you down.");

    companion object {
        fun of(rating: Int): LevelBand = entries.lastOrNull { rating >= it.floor } ?: BEGINNER
    }
}
