package com.chessgamekiller.app.games

import com.chessgamekiller.app.game.Grade

/** What a highlight is in the story of the game, with the line Leo has for it (Reel/HighlightReel.swift). */
enum class ReelKind(val title: String, val line: String) {
    BRILLIANT("Best move", "What a move. This is the one I'd frame."),
    TURNING_POINT("Turning point", "And right here, the whole game turned."),
    BLUNDER("The one that hurt", "Ah. This is the one to learn from."),
    FINISH("The finish", "And that's how you finish a game."),
}

data class ReelHighlight(val kind: ReelKind, val moment: SavedMoment)

/** Where the reel is at a moment of its running time. */
sealed interface ReelScene {
    data class Intro(val progress: Double) : ReelScene
    data class Highlight(val index: Int, val time: Double) : ReelScene
    data class Outro(val progress: Double) : ReelScene
}

/** A finished game cut down to its story: up to three moments and how it ended. */
data class GameReel(
    val player: String,
    val opponent: String,
    val playerIsWhite: Boolean,
    val result: GameResult,
    val accuracy: Int?,
    val moveCount: Int,
    val highlights: List<ReelHighlight>,
    val finalFen: String,
) {
    val endLine: String get() = when (result) {
        GameResult.WIN -> "A win. Well played."
        GameResult.LOSS -> "Not this time. We shall have them next game."
        else -> "Honours even. A fair result."
    }

    /** The whole reel, in seconds. */
    val length: Double get() = INTRO + highlights.size * HIGHLIGHT + OUTRO

    fun scene(at: Double): ReelScene {
        if (at < INTRO) return ReelScene.Intro(at / INTRO)
        val t = at - INTRO
        val index = (t / HIGHLIGHT).toInt()
        if (index < highlights.size) return ReelScene.Highlight(index, t - index * HIGHLIGHT)
        val outro = t - highlights.size * HIGHLIGHT
        return ReelScene.Outro((outro / OUTRO).coerceIn(0.0, 1.0))
    }

    companion object {
        const val INTRO = 3.2
        const val HIGHLIGHT = 6.5
        const val OUTRO = 4.0
        /** Within a highlight: the move's arrow shows, then the move lands. */
        const val MOVE_LANDS_AT = 2.4

        const val INTRO_LINE = "Here's how it went."

        /**
         * Picks the moments. Best: the strong move that gained the most. Turning point: the move that
         * took the game from one side to the other. Blunder: the move that gave the most away. A mate
         * replaces the best move. In the order they were played.
         */
        fun make(game: SavedGame, player: String = "You"): GameReel {
            val moments = game.playerMoments
            val chosen = mutableMapOf<ReelKind, SavedMoment>()

            // How much each move changed things since your previous move.
            var previous = 0.0
            val swings = moments.map { m -> (m to (m.after - previous)).also { previous = m.after } }

            val mate = moments.lastOrNull { it.grade == Grade.CHECKMATE }
            if (mate != null) {
                chosen[ReelKind.FINISH] = mate
            } else {
                swings.filter { (m, swing) -> (m.grade == Grade.BEST || m.grade == Grade.EXCELLENT) && swing > 0.1 }
                    .maxByOrNull { it.second }?.let { chosen[ReelKind.BRILLIANT] = it.first }
            }
            moments.filter { it.grade == Grade.BLUNDER || it.grade == Grade.MISTAKE }
                .maxByOrNull { it.before - it.after }?.let { chosen[ReelKind.BLUNDER] = it }
            val used = chosen.values.map { it.ply }.toSet()
            // The game crossed from one side to the other: the biggest such swing.
            swings.filter { (m, swing) -> m.ply !in used && kotlin.math.abs(swing) > 0.35 && ((m.after - swing) < 0) != (m.after < 0) }
                .maxByOrNull { kotlin.math.abs(it.second) }?.let { chosen[ReelKind.TURNING_POINT] = it.first }

            return GameReel(
                player = player, opponent = game.opponent, playerIsWhite = game.playerIsWhite,
                result = game.result, accuracy = game.accuracy, moveCount = game.moveCount,
                highlights = chosen.map { ReelHighlight(it.key, it.value) }.sortedBy { it.moment.ply },
                finalFen = game.finalFen,
            )
        }
    }
}
