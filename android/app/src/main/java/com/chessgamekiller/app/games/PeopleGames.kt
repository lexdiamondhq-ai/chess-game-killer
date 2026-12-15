package com.chessgamekiller.app.games

import android.content.Context
import com.chessgamekiller.app.engine.ChessEngine
import com.chessgamekiller.app.online.GameState
import kotlinx.coroutines.isActive
import kotlin.coroutines.coroutineContext

/**
 * Games played here against people (the iPhone's FriendGameArchive): a game with a friend, online
 * or by the day is kept the moment it ends, with no grades, so nobody waits on the engine at the
 * end of a game. [QuietGrader] reads your side of it afterwards.
 */
object PeopleGames {
    /** Ways a game ends without ever having been played. */
    private val unplayed = setOf("aborted", "cancelled", "expired")

    /** The id a game against a person is kept under: one per game on the server. */
    fun id(code: String): String = "people-$code"

    /** A finished game as a kept game. Null for one that never really happened or whose moves don't replay. */
    fun saved(state: GameState, seat: String, date: Long = System.currentTimeMillis()): SavedGame? {
        if (!state.over || state.moves.isEmpty() || state.reason in unplayed) return null
        val white = seat == "white"
        val name = state.seat(if (white) "black" else "white").name?.takeIf { it.isNotBlank() } ?: "Friend"
        val game = SavedGame.build(
            id = id(state.code), date = date, opponent = name, rival = null, playerIsWhite = white,
            result = when (state.winner) { null -> GameResult.DRAW; seat -> GameResult.WIN; else -> GameResult.LOSS },
            accuracy = null, uci = state.moves, moments = emptyList(),
        )
        return game.takeIf { it.moves.size == state.moves.size }
    }

    /**
     * Keeps the game in Your games, once: a game deleted there stays deleted, and one Leo has read
     * since is not put back without its grades.
     */
    fun keep(context: Context, state: GameState, seat: String): SavedGame? {
        val game = saved(state, seat) ?: return null
        Vault.load(context)
        val prefs = context.getSharedPreferences("games", Context.MODE_PRIVATE)
        val recorded = prefs.getStringSet("people.recorded", emptySet()) ?: emptySet()
        if (state.code !in recorded) {
            if (Vault.game(game.id) == null) Vault.record(game)
            prefs.edit().putStringSet("people.recorded", recorded + state.code).apply()
        }
        return Vault.game(game.id)
    }
}

/**
 * Reads the games played here against people (Rewind/QuietGrader.swift): your side of each, move
 * by move, so Rewind has its moments. A few at a time, newest first, and only while a screen that
 * leaves the engine alone is open: leaving that screen stops it, and what is left waits.
 */
object QuietGrader {
    /** The most games read in one go, so a long backlog is read a little at a time. */
    const val AT_A_TIME = 12

    /** One go. Returns how many games were read. */
    suspend fun run(engine: ChessEngine): Int {
        val grader = GameImportGrader(engine)
        var read = 0
        // Games whose positions don't replay: left as they are, and not asked about again this go.
        val setAside = mutableSetOf<String>()
        while (read < AT_A_TIME && coroutineContext.isActive) {
            val game = Vault.games.firstOrNull { it.awaitsGrading && it.id !in setAside } ?: break
            val graded = grader.grade(game)
            if (graded == null) {
                if (!coroutineContext.isActive) break
                setAside += game.id
                continue
            }
            read += 1
            // Deleted while it was being read: nothing to bring up to date.
            if (Vault.game(game.id) != null) Vault.record(graded)
        }
        return read
    }
}
