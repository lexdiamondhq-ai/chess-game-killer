package com.chessgamekiller.app.games

import com.chessgamekiller.app.game.Grade
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position

/**
 * What Leo says at one stop of a rewound game (Rewind/RewindStory.swift). Every word comes from
 * the engine's verdict and the board itself, never from guesswork.
 */
data class RewindNote(
    /** A short name for the moment, like "Missed mate". */
    val tag: String,
    val title: String,
    val detail: String,
    /** Whether this is a move to fix (or one to be proud of). */
    val isLesson: Boolean,
) {
    companion object {
        private fun name(c: Char): String = when (c.lowercaseChar()) {
            'p' -> "pawn"; 'n' -> "knight"; 'b' -> "bishop"; 'r' -> "rook"; 'q' -> "queen"; else -> "king"
        }

        private fun value(c: Char): Int = when (c.lowercaseChar()) { 'p' -> 1; 'n', 'b' -> 3; 'r' -> 5; 'q' -> 9; else -> 0 }

        /** Whether the engine's line from the moment ends in checkmate, and in how many of your moves. */
        private fun mateIn(moment: SavedMoment): Int? {
            var p = Position.fromFen(moment.fenBefore) ?: return null
            var played = 0
            for (uci in moment.bestLine) {
                val m = Move.fromUci(uci)?.let { p.normalize(it) } ?: return null
                if (!p.isLegal(m)) return null
                p = p.play(m)
                played += 1
                if (p.inCheck && p.legalMoves().isEmpty()) return (played + 1) / 2
            }
            return null
        }

        /** The piece a move takes, when it takes one. */
        private fun taken(fen: String, uci: String?): Char? {
            val p = Position.fromFen(fen) ?: return null
            val m = uci?.let { Move.fromUci(it) } ?: return null
            return p[m.to].takeIf { it.isLetter() }
        }

        fun make(moment: SavedMoment): RewindNote {
            val grade = moment.grade
            val lesson = grade.isSlip
            val best = moment.best
            if (lesson && best != null) {
                // A mate that was there to play.
                mateIn(moment)?.let { n ->
                    return RewindNote(
                        "Missed mate", if (n == 1) "There was checkmate here." else "There was a checkmate in $n here.",
                        "You played ${moment.san}. $best ${if (n == 1) "ends the game on the spot" else "starts a forced mate"}.", true,
                    )
                }
                // Their answer wins a piece that was safe before.
                val lost = taken(moment.fenAfter, moment.reply)
                if (lost != null && value(lost) >= 3 && (grade == Grade.BLUNDER || grade == Grade.MISTAKE)) {
                    val replySan = Position.fromFen(moment.fenAfter)?.let { p -> moment.reply?.let { Move.fromUci(it) }?.let { p.normalize(it) }?.takeIf { p.isLegal(it) }?.let { p.san(it) } }
                    return RewindNote(
                        "Loose piece", "This left your ${name(lost)} to be taken.",
                        "After ${moment.san}${replySan?.let { ", $it takes it" } ?: " they can take it"}. $best keeps everything safe.", true,
                    )
                }
                // A piece that was there for the taking.
                val free = taken(moment.fenBefore, moment.bestUci)
                if (free != null && value(free) >= 3 && moment.loss >= 0.2) {
                    return RewindNote(
                        "Free piece missed", "Their ${name(free)} was there to take.",
                        "$best takes the ${name(free)}. You played ${moment.san}.", true,
                    )
                }
            }
            val detail = when (grade) {
                Grade.CHECKMATE -> "${moment.san} ends it."
                Grade.BEST -> "${moment.san} is the engine's first choice."
                Grade.EXCELLENT -> "${moment.san} is nearly as strong as anything on the board."
                Grade.GOOD -> "${best ?: "Another move"} was a little stronger."
                Grade.INACCURACY -> "${best ?: "Another move"} was better than ${moment.san}."
                Grade.MISTAKE -> "${best ?: "Another move"} was much better than ${moment.san}."
                Grade.BLUNDER -> "${best ?: "Another move"} was the move, not ${moment.san}."
            }
            val after = if (lesson) " " + GhostVerdict.sentence(moment.before, moment.after) else ""
            return RewindNote(grade.title, fallbackTitle(grade), detail + after, lesson)
        }

        private fun fallbackTitle(grade: Grade): String = when (grade) {
            Grade.CHECKMATE -> "And that's mate."
            Grade.BEST -> "Exactly the engine's move."
            Grade.EXCELLENT -> "A strong move."
            Grade.GOOD -> "A fine move."
            Grade.INACCURACY -> "A little advantage slipped here."
            Grade.MISTAKE -> "This one cost you."
            Grade.BLUNDER -> "This is where it got away."
        }
    }
}
