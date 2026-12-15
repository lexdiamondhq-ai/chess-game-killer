package com.chessgamekiller.app.games

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.chessgamekiller.app.engine.ChessEngine
import com.chessgamekiller.app.engine.EngineLine
import com.chessgamekiller.app.engine.Eval
import com.chessgamekiller.app.game.Judge
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import com.chessgamekiller.chess.squareName
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/** How deep Rewind goes when it shows what could have been (Rewind/LineExplorer.swift). */
enum class ReviewLevel(val title: String, val blurb: String, val depth: Int, val branches: Int) {
    COACH("Coach", "A few moves ahead, in plain words.", 4, 0),
    CLUB("Club", "Six moves ahead, with their best tries.", 6, 2),
    GRANDMASTER("Grandmaster", "Ten moves deep, every branch, with the numbers.", 10, 3);

    val showsNumbers: Boolean get() = this == GRANDMASTER

    /** Club shows the other side's tries only; Grandmaster shows both sides'. */
    fun showsBranches(playerToMove: Boolean): Boolean = when (this) {
        COACH -> false
        CLUB -> !playerToMove
        GRANDMASTER -> true
    }
}

/** One move of a line being explored. */
data class LineStep(val index: Int, val uci: String, val san: String, val fenBefore: String, val fenAfter: String, val byWhite: Boolean) {
    /** "6. Nxf7" or "6... Kxf7". */
    val numbered: String get() {
        val number = SavedMoment.moveNumber(fenBefore)
        return if (byWhite) "$number. $san" else "$number... $san"
    }
}

/** Another move at a step of the line, with where the engine thinks it leads. */
data class LineBranch(val moves: List<String>, val san: String, val forPlayer: Double, val eval: Eval, val note: String)

/**
 * The better line from a moment of a game, to walk through move by move: step to any move, try
 * the other side's best answers, or play your own move and let Stockfish answer.
 */
class LineExplorer(
    val root: String,
    line: List<String>,
    val playerIsWhite: Boolean,
    level: ReviewLevel,
    private val engine: ChessEngine?,
    private val scope: CoroutineScope,
) {
    var level by mutableStateOf(level); private set
    var steps by mutableStateOf(steps(line, root, 0, level.depth)); private set
    /** How many of the steps are on the board. 0 is the moment itself. */
    var cursor by mutableIntStateOf(0); private set
    /** Other moves from the position on the board, best first. */
    var branches by mutableStateOf<List<LineBranch>>(emptyList()); private set
    /** The position on the board, from your side. */
    var eval by mutableStateOf<Eval?>(null); private set
    var thinking by mutableStateOf(false); private set
    /** Set once you have left the engine's line with a move of your own. */
    var ownMoveAt by mutableStateOf<Int?>(null); private set

    private val cache = HashMap<String, List<EngineLine>>()
    private var work: Job? = null
    private var generation = 0

    val fen: String get() = if (cursor == 0) root else steps[cursor - 1].fenAfter
    val position: Position get() = Position.fromFen(fen) ?: Position.start()
    val current: LineStep? get() = if (cursor > 0) steps[cursor - 1] else null
    val next: LineStep? get() = steps.getOrNull(cursor)
    val atEnd: Boolean get() = cursor >= steps.size
    val playerToMove: Boolean get() = position.whiteToMove == playerIsWhite

    /** What Leo says about the move just shown. */
    val sentence: String get() {
        val shown = current ?: return next?.let { "Watch ${LineNarrator.owner(it.byWhite, playerIsWhite)} ${it.san}." } ?: ""
        return LineNarrator.describe(shown, playerIsWhite)
    }

    fun go(to: Int) {
        val target = to.coerceIn(0, steps.size)
        if (target == cursor) return
        cursor = target
        refresh()
    }

    fun stepForward() = go(cursor + 1)
    fun stepBack() = go(cursor - 1)

    fun changeLevel(to: ReviewLevel) {
        if (to == level) return
        level = to
        if (steps.size > to.depth && ownMoveAt == null) {
            steps = steps.take(to.depth)
            cursor = cursor.coerceAtMost(steps.size)
        }
        refresh()
    }

    /** Follows another move from here: the line becomes that move and what the engine expects after it. */
    fun follow(branch: LineBranch) {
        steps = steps.take(cursor) + steps(branch.moves, fen, cursor, level.depth - cursor)
        cursor = (cursor + 1).coerceAtMost(steps.size)
        refresh()
    }

    /** A move of your own from the position on the board; the engine carries on from there. */
    fun play(uci: String) {
        val step = steps(listOf(uci), fen, cursor, 1).firstOrNull() ?: return
        steps = steps.take(cursor) + step
        ownMoveAt = cursor
        cursor += 1
        branches = emptyList()
        refresh()
    }

    fun cancel() {
        work?.cancel()
        generation += 1
        thinking = false
    }

    /**
     * Looks again at the position on the board: its score and the other moves from it. Then runs
     * the line on to the level's depth, so there is always more to see.
     */
    fun refresh() {
        cancel()
        val gen = generation
        val here = fen
        val wanted = level.branches
        val shows = level.showsBranches(playerToMove)
        val engine = engine
        if (engine == null) { branches = emptyList(); return }
        thinking = true
        work = scope.launch {
            val lines = lines(here, maxOf(1, wanted + 1), engine)
            if (!isActive || gen != generation) return@launch
            val moverWhite = Position.fromFen(here)?.whiteToMove ?: true
            lines.firstOrNull()?.let { top -> eval = if (moverWhite == playerIsWhite) top.eval else top.eval.flipped() }
            val found = if (shows) lines.mapNotNull { branch(it, here) } else emptyList()
            branches = found.filter { it.moves.firstOrNull() != next?.uci }.take(wanted)
            fillToDepth(gen, engine)
            if (!isActive || gen != generation) return@launch
            // The line may have grown into the move a branch named.
            branches = found.filter { it.moves.firstOrNull() != next?.uci }.take(wanted)
            thinking = false
        }
    }

    private suspend fun fillToDepth(gen: Int, engine: ChessEngine) {
        while (steps.size < level.depth) {
            val from = steps.lastOrNull()?.fenAfter ?: root
            val top = lines(from, 1, engine).firstOrNull() ?: return
            if (gen != generation) return
            val before = steps.size
            steps = steps + steps(top.moves, from, steps.size, level.depth - steps.size)
            if (steps.size == before) return
        }
    }

    private suspend fun lines(fen: String, count: Int, engine: ChessEngine): List<EngineLine> {
        cache[fen]?.let { if (it.size >= count) return it }
        val found = engine.analyze(fen, 14, count, 1200)
        if (found.isEmpty()) return found
        cache[fen]?.let { if (it.size > found.size) return it }
        cache[fen] = found
        return found
    }

    private fun branch(line: EngineLine, fen: String): LineBranch? {
        val first = line.moves.firstOrNull() ?: return null
        val p = Position.fromFen(fen) ?: return null
        val m = Move.fromUci(first)?.let { p.normalize(it) }?.takeIf { p.isLegal(it) } ?: return null
        val mine = p.whiteToMove == playerIsWhite
        val chances = Judge.winningChances(line.eval)
        val forPlayer = if (mine) chances else -chances
        return LineBranch(line.moves, p.san(m), forPlayer, if (mine) line.eval else line.eval.flipped(), LineNarrator.outlook(forPlayer))
    }

    companion object {
        /** Moves played out from a position, stopping at the first that doesn't fit. */
        fun steps(moves: List<String>, from: String, startingAt: Int, limit: Int): List<LineStep> {
            val out = mutableListOf<LineStep>()
            var p = Position.fromFen(from) ?: return out
            for (uci in moves.take(limit.coerceAtLeast(0))) {
                val m = Move.fromUci(uci)?.let { p.normalize(it) } ?: break
                if (!p.isLegal(m)) break
                val after = p.play(m)
                out += LineStep(startingAt + out.size, m.uci, p.san(m), p.fen, after.fen, p.whiteToMove)
                p = after
            }
            return out
        }
    }
}

/** How an engine score reads beside a branch: "+1.4", "−0.6", "M3". */
fun Eval.label(): String {
    mate?.let { return if (it > 0) "M$it" else "−M${-it}" }
    val pawns = (cp ?: 0) / 100.0
    return (if (pawns >= 0) "+" else "−") + String.format(java.util.Locale.US, "%.1f", kotlin.math.abs(pawns))
}

/**
 * Plain words for a move in a line: what it takes, what it hits, whether it checks. Built from
 * the board alone, so it never claims more than the position shows.
 */
object LineNarrator {
    fun owner(byWhite: Boolean, playerIsWhite: Boolean): String = if (byWhite == playerIsWhite) "your" else "their"

    private fun name(c: Char): String = when (c.lowercaseChar()) {
        'p' -> "pawn"; 'n' -> "knight"; 'b' -> "bishop"; 'r' -> "rook"; 'q' -> "queen"; else -> "king"
    }

    private fun value(c: Char): Int = when (c.lowercaseChar()) { 'p' -> 1; 'n', 'b' -> 3; 'r' -> 5; 'q' -> 9; else -> 0 }

    private fun list(names: List<String>): String = if (names.size == 2) "${names[0]} and ${names[1]}" else names.joinToString(", ")

    fun describe(step: LineStep, playerIsWhite: Boolean): String {
        val before = Position.fromFen(step.fenBefore) ?: return step.san
        val after = Position.fromFen(step.fenAfter) ?: return step.san
        val move = Move.fromUci(step.uci) ?: return step.san
        val mover = before[move.from]
        if (!mover.isLetter()) return step.san
        val whose = owner(step.byWhite, playerIsWhite)
        val theirs = if (whose == "your") "their" else "your"
        val subject = "${whose.replaceFirstChar { it.uppercase() }} ${name(mover)}"

        if (step.san.endsWith("#")) return "${step.san}. Checkmate."
        if (step.san.startsWith("O-O")) return "${step.san}: $whose king castles to safety."

        val parts = mutableListOf<String>()
        val victim = before[move.to]
        val enemy = { c: Char -> c.isLetter() && c.isUpperCase() != mover.isUpperCase() }
        when {
            enemy(victim) -> parts += "takes $theirs ${name(victim)}"
            mover.lowercaseChar() == 'p' && (move.from and 7) != (move.to and 7) -> parts += "takes a pawn en passant"
            else -> parts += "goes to ${squareName(move.to)}"
        }
        // Not always a queen (you may pick a knight): name the piece now on the square.
        if (step.uci.length == 5) parts += "and becomes a ${name(after[move.to])}"

        // What the piece now hits: read from a free move of its own, so a pinned piece claims nothing.
        val targets = after.nullMove()?.legalMoves().orEmpty()
            .filter { it.from == move.to }.map { after[it.to] }
            .filter { enemy(it) && it.lowercaseChar() != 'k' }
            .sortedByDescending { value(it) }.map { name(it) }.distinct()
        val check = "+" in step.san
        when {
            targets.size >= 2 -> parts += "${if (check) "with check, " else ""}and hits the ${list(targets.take(2))} at once"
            check -> parts += if (targets.isEmpty()) "with check" else "with check, and the ${targets[0]} is attacked too"
            targets.isNotEmpty() -> parts += "and attacks the ${targets[0]}"
        }
        var text = "${step.san}: $subject ${parts.joinToString(" ")}."
        // Attacked where it landed with nothing of its own behind it.
        val hanging = mover.lowercaseChar() != 'k' && after.isAttacked(move.to, !mover.isUpperCase()) && !after.isAttacked(move.to, mover.isUpperCase())
        if (hanging) text += " It can be taken."
        return text
    }

    /** Where a line leaves you, in words. */
    fun outlook(forPlayer: Double): String = when {
        forPlayer >= 0.6 -> "you're winning"
        forPlayer >= 0.25 -> "you're better"
        forPlayer >= -0.25 -> "about even"
        forPlayer >= -0.6 -> "they're better"
        else -> "they're winning"
    }
}

/** How a better line ends, said in words rather than numbers (Rewind/RewindStory.swift). */
object GhostVerdict {
    fun sentence(best: Double, played: Double): String {
        val side = when {
            best >= 0.6 -> "you'd be winning"
            best >= 0.25 -> "you'd be clearly better"
            best >= -0.15 -> "the game would stay level"
            else -> "you'd still be fighting"
        }
        return if (best - played >= 0.3) "Instead, $side. That's the game you could have had." else "Instead, $side. A smaller step, but a real one."
    }
}
