package com.chessgamekiller.app.game

import com.chessgamekiller.app.engine.ChessEngine
import com.chessgamekiller.app.engine.EngineLine
import com.chessgamekiller.app.engine.Eval
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import kotlin.math.exp

/** How good a move was, best first, as the iPhone grades it (Engine/Coach.swift). */
enum class Grade(val title: String, val weight: Int) {
    CHECKMATE("Checkmate", 100),
    BEST("Best move", 100),
    EXCELLENT("Excellent", 95),
    GOOD("Good move", 85),
    INACCURACY("Inaccuracy", 60),
    MISTAKE("Mistake", 35),
    BLUNDER("Blunder", 10);

    /** The three you can tap to see what you missed. */
    val isSlip: Boolean get() = this == INACCURACY || this == MISTAKE || this == BLUNDER
}

/** One of your moves, read by the engine: its grade, and the better move when there was one. */
data class Verdict(
    /** Which move of the game it was, counting both sides from 0. */
    val ply: Int,
    val grade: Grade,
    val played: String,
    val playedUci: String,
    /** The engine's choice, when it differs from yours. */
    val best: String?,
    val bestUci: String?,
    val fenBefore: String,
    /** The position once the move was played. */
    val fenAfter: String = "",
    /** Winning chances for the mover, -1 to 1, before and after the move (kept for Rewind's line). */
    val before: Double = 0.0,
    val after: Double = 0.0,
    /** The engine's whole line from the position before the move, best move first. */
    val bestLine: List<String> = emptyList(),
    /** The other side's best answer to the move played. */
    val reply: String? = null,
) {
    /** The short line under your status, as the iPhone's dock words it. */
    val line: String get() {
        val better = best ?: "another move"
        return when (grade) {
            Grade.CHECKMATE -> "$played ends it."
            Grade.BEST -> "$played is the engine's first choice."
            Grade.EXCELLENT -> "$played is nearly as strong as $better."
            Grade.GOOD -> "$better was a little stronger."
            Grade.INACCURACY -> "$better was better."
            Grade.MISTAKE -> "$better was much better."
            Grade.BLUNDER -> "$better was the move."
        }
    }
}

/**
 * Grades a move by what it cost the mover, as the iPhone does: the harshest of the drop in winning
 * chances (Lichess's scale), walking into a forced mate, and material the engine's own lines say
 * the move gives away.
 */
object Judge {
    /** Chance of winning between -1 and 1, the curve Lichess uses. Mates count as won or lost. */
    fun winningChances(e: Eval): Double = when {
        e.mate != null -> if (e.mate > 0) 1.0 else -1.0
        else -> 2 / (1 + exp(-0.00368208 * (e.cp ?: 0).coerceIn(-1000, 1000))) - 1
    }

    private fun cp(e: Eval): Int = when {
        e.mate != null -> if (e.mate > 0) 2000 else -2000
        else -> e.cp ?: 0
    }

    private fun gettingMated(e: Eval) = e.mate != null && e.mate <= 0
    private fun clearlyWinning(e: Eval) = if (e.mate != null) e.mate > 0 else (e.cp ?: 0) >= 500

    private fun byChance(loss: Double): Grade = when {
        loss < 0.04 -> Grade.EXCELLENT
        loss < 0.10 -> Grade.GOOD
        loss < 0.20 -> Grade.INACCURACY
        loss < 0.30 -> Grade.MISTAKE
        else -> Grade.BLUNDER
    }

    private fun worse(a: Grade, b: Grade) = if (a.ordinal >= b.ordinal) a else b

    /** [before] and [after] are both from the mover's view; [materialLoss] is in pawns. */
    fun grade(before: Eval, after: Eval, playedBest: Boolean, materialLoss: Int? = null): Grade {
        if (playedBest) return Grade.BEST
        var result = byChance(winningChances(before) - winningChances(after))
        if (gettingMated(after) && !gettingMated(before)) result = Grade.BLUNDER
        if (materialLoss != null && cp(before) - cp(after) > 20) {
            var byMaterial = when {
                materialLoss >= 3 -> Grade.BLUNDER
                materialLoss == 2 -> Grade.MISTAKE
                materialLoss == 1 -> Grade.INACCURACY
                else -> Grade.EXCELLENT
            }
            // Still clearly winning: it gave a lot back without throwing the game.
            if (clearlyWinning(after) && byMaterial == Grade.BLUNDER) byMaterial = Grade.MISTAKE
            result = worse(result, byMaterial)
        }
        // A move the engine scores within half a pawn of its own is never a mistake or a blunder,
        // whatever material it gives up: that is a sacrifice the engine believes in. Walking into
        // a forced mate still is one.
        val walkedIntoMate = gettingMated(after) && !gettingMated(before)
        if (!walkedIntoMate && cp(before) - cp(after) <= SOUND_MARGIN && (result == Grade.MISTAKE || result == Grade.BLUNDER)) {
            result = Grade.INACCURACY
        }
        return result
    }

    /** How far below the engine's best, in centipawns, a move may score and never be a mistake or a blunder. */
    const val SOUND_MARGIN = 50

    /** How far the side to move in [fen] is ahead in pawns once [moves] are played; null when one doesn't fit. */
    fun materialLead(fen: String, moves: List<String>): Int? {
        var p = Position.fromFen(fen) ?: return null
        val moverWhite = p.whiteToMove
        for (uci in moves) {
            val m = Move.fromUci(uci)?.let { p.normalize(it) } ?: return null
            if (!p.isLegal(m)) return null
            p = p.play(m)
        }
        var lead = 0
        for (sq in 0 until 64) {
            val c = p[sq]
            val v = when (c.lowercaseChar()) { 'p' -> 1; 'n', 'b' -> 3; 'r' -> 5; 'q' -> 9; else -> 0 }
            if (v != 0) lead += if (c.isUpperCase() == moverWhite) v else -v
        }
        return lead
    }

    /**
     * How many pawns the played line ends up behind the best line. Compared after 2, 4 and 6
     * moves and the smallest gap counts, so a trade one line reaches a move later isn't a loss.
     */
    fun materialLoss(fen: String, best: List<String>, played: List<String>): Int? {
        val horizon = minOf(6, best.size, played.size)
        if (horizon < 2) return null
        var smallest: Int? = null
        var plies = 2
        while (plies <= horizon) {
            val mine = materialLead(fen, best.take(plies)) ?: break
            val theirs = materialLead(fen, played.take(plies)) ?: break
            smallest = minOf(smallest ?: Int.MAX_VALUE, mine - theirs)
            plies += 2
        }
        return smallest
    }

    /** The game's accuracy out of 100, from how many moves got each grade (Rewind/SavedGame.swift). */
    fun accuracy(verdicts: List<Verdict>): Int? {
        if (verdicts.isEmpty()) return null
        return verdicts.sumOf { it.grade.weight } / verdicts.size
    }

    /**
     * Reads one move. [before] is the engine's line where the move was played; the position after
     * it is read here, unless the move ended the game.
     */
    suspend fun read(engine: ChessEngine, ply: Int, position: Position, move: Move, before: EngineLine?): Verdict? {
        val m = position.normalize(move)
        val san = position.san(m)
        val after = position.play(m)
        if (after.legalMoves().isEmpty() && after.inCheck) {
            val had = before?.let { winningChances(it.eval) } ?: 1.0
            return Verdict(ply, Grade.CHECKMATE, san, m.uci, null, null, position.fen, after.fen, had, 1.0, before?.moves.orEmpty())
        }
        val line = before ?: return null
        val bestUci = line.moves.firstOrNull() ?: return null
        val bestMove = Move.fromUci(bestUci)?.let { position.normalize(it) }
        val playedBest = bestMove == m
        val best = if (playedBest || bestMove == null || !position.isLegal(bestMove)) null else position.san(bestMove)
        val chanceBefore = winningChances(line.eval)
        if (playedBest) return Verdict(ply, Grade.BEST, san, m.uci, null, null, position.fen, after.fen, chanceBefore, chanceBefore, line.moves)
        val reply = if (after.legalMoves().isEmpty()) null else engine.analyze(after.fen, DEPTH, 1, TIME_MS).firstOrNull()
        val afterEval = when {
            after.legalMoves().isEmpty() -> Eval(cp = 0)
            reply != null -> reply.eval.flipped()
            else -> return null
        }
        val loss = reply?.let { materialLoss(position.fen, line.moves, listOf(m.uci) + it.moves) }
        val grade = grade(line.eval, afterEval, playedBest = false, materialLoss = loss)
        return Verdict(
            ply, grade, san, m.uci, best, bestMove?.uci.takeIf { best != null }, position.fen, after.fen,
            chanceBefore, winningChances(afterEval), line.moves, reply?.moves?.firstOrNull(),
        )
    }

    const val DEPTH = 12
    const val TIME_MS = 300
}

/**
 * The moves a hint has shown in the position on the board: the lit move under your line, and
 * Leo's picks in the open coach. Playing one of them is playing a hint, whoever's hand made the
 * move (the iPhone's MatchController.playedHint); a hint that was showing but not followed is not.
 */
class ShownHints {
    private var fen: String? = null
    private val moves = mutableSetOf<String>()

    /** [uci] was shown as a hint in the position [fen]. */
    fun note(fen: String, uci: String) {
        if (this.fen != fen) { this.fen = fen; moves.clear() }
        moves += uci
    }

    /** Whether [uci], played in the position [fen], was a move a hint was showing there. */
    fun shown(fen: String, uci: String): Boolean = this.fen == fen && uci in moves

    fun clear() { fen = null; moves.clear() }
}
