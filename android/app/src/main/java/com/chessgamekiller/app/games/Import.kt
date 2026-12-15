package com.chessgamekiller.app.games

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.chessgamekiller.app.engine.ChessEngine
import com.chessgamekiller.app.game.Judge
import com.chessgamekiller.chess.Position
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID
import kotlin.coroutines.coroutineContext

/** The chess sites a player can bring their games in from (Rewind/Import/OnlineGames.swift). */
enum class OnlineSite(val wire: String, val title: String) {
    CHESS_COM("chess.com", "Chess.com"), LICHESS("lichess", "Lichess");

    companion object {
        fun named(wire: String?): OnlineSite? = entries.firstOrNull { it.wire == wire }
    }
}

/** A finished game from a chess site, before it is graded: who played, how it ended, and the moves. */
data class ImportedGame(
    val site: OnlineSite,
    /** The game's id on the site. */
    val gameId: String,
    val white: String,
    val black: String,
    val whiteRating: Int?,
    val blackRating: Int?,
    /** True: White won. False: Black won. Null: a draw. */
    val whiteWon: Boolean?,
    /** When it ended, in milliseconds. */
    val date: Long,
    /** Moves in standard notation, from the usual starting position. */
    val moves: List<String>,
) {
    /** The id kept with the saved game, so a game is brought in once. */
    val sourceId: String get() = "${site.wire}:$gameId"

    /** Whether [username] played White. Null when they played neither side. */
    fun playerIsWhite(username: String): Boolean? = when {
        white.equals(username, ignoreCase = true) -> true
        black.equals(username, ignoreCase = true) -> false
        else -> null
    }
}

/** Reading what the sites send. */
object OnlineGames {
    /** How many games one import reads, newest first: enough for habits to show, and quick enough to grade while you wait. */
    const val IMPORT_COUNT = 10

    /** A username as the sites allow them: letters, digits, "_" and "-". Null for anything else. */
    fun cleaned(username: String): String? {
        val name = username.trim()
        if (name.length !in 2..30) return null
        if (!name.all { it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9' || it == '_' || it == '-' }) return null
        return name
    }

    /** Lichess's game export for a player: newest first, standard chess only, one JSON object per line. */
    fun lichessUrl(username: String, max: Int): String? {
        val name = cleaned(username) ?: return null
        return "https://lichess.org/api/games/user/$name?max=$max&moves=true&clocks=false&evals=false&opening=false&finished=true" +
            "&perfType=ultraBullet,bullet,blitz,rapid,classical,correspondence"
    }

    /** Endings that aren't a finished game. */
    private val unfinished = setOf("created", "started", "aborted", "noStart", "unknownFinish", "cheat")

    /** Games from Lichess's export. Lines that aren't finished games of standard chess are skipped. */
    fun parseLichess(text: String): List<ImportedGame> = text.lineSequence().mapNotNull { line ->
        val o = runCatching { JSONObject(line) }.getOrNull() ?: return@mapNotNull null
        val variant = o.optString("variant", "standard")
        if (variant != "standard" || (o.has("initialFen") && !o.isNull("initialFen"))) return@mapNotNull null
        val status = o.optString("status")
        if (status.isEmpty() || status in unfinished) return@mapNotNull null
        val moves = o.optString("moves").split(" ").filter { it.isNotBlank() }
        if (moves.isEmpty()) return@mapNotNull null
        val players = o.optJSONObject("players") ?: return@mapNotNull null
        val white = players.optJSONObject("white") ?: return@mapNotNull null
        val black = players.optJSONObject("black") ?: return@mapNotNull null
        val id = o.optString("id").takeIf { it.isNotEmpty() } ?: return@mapNotNull null
        fun name(p: JSONObject): String =
            p.optJSONObject("user")?.optString("name")?.takeIf { it.isNotEmpty() }
                ?: (if (p.has("aiLevel")) "Stockfish level ${p.optInt("aiLevel")}" else "Anonymous")
        fun rating(p: JSONObject): Int? = if (p.has("rating") && !p.isNull("rating")) p.optInt("rating") else null
        val millis = if (o.has("lastMoveAt")) o.optLong("lastMoveAt") else o.optLong("createdAt", 0)
        ImportedGame(
            OnlineSite.LICHESS, id, name(white), name(black), rating(white), rating(black),
            when (o.optString("winner")) { "white" -> true; "black" -> false; else -> null },
            millis, moves,
        )
    }.toList()

    /** The list of a player's monthly game archives on Chess.com, oldest month first. */
    fun chessComArchivesUrl(username: String): String? =
        cleaned(username)?.let { "https://api.chess.com/pub/player/${it.lowercase()}/games/archives" }

    fun parseChessComArchives(text: String): List<String> {
        val list = runCatching { JSONObject(text).optJSONArray("archives") }.getOrNull() ?: return emptyList()
        return (0 until list.length()).map { list.optString(it) }.filter { it.startsWith("https://api.chess.com/") }
    }

    /** Results that end the game level. */
    private val draws = setOf("agreed", "repetition", "stalemate", "insufficient", "50move", "timevsinsufficient")

    /** One month of a player's Chess.com games, newest first. Games of other variants are skipped. */
    fun parseChessComMonth(text: String): List<ImportedGame> {
        val games = runCatching { JSONObject(text).optJSONArray("games") }.getOrNull() ?: return emptyList()
        return (0 until games.length()).mapNotNull { i ->
            val o = games.optJSONObject(i) ?: return@mapNotNull null
            if (o.optString("rules", "chess") != "chess") return@mapNotNull null
            val setup = o.optString("initial_setup")
            if (setup.isNotEmpty() && !isStandardStart(setup)) return@mapNotNull null
            val pgn = o.optString("pgn").takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            val id = o.optString("uuid").takeIf { it.isNotEmpty() } ?: o.optString("url").substringAfterLast('/').takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            val white = o.optJSONObject("white") ?: return@mapNotNull null
            val black = o.optJSONObject("black") ?: return@mapNotNull null
            val moves = Pgn.moves(pgn)
            if (moves.isEmpty()) return@mapNotNull null
            val whiteResult = white.optString("result")
            val blackResult = black.optString("result")
            val whiteWon: Boolean? = when {
                whiteResult == "win" -> true
                blackResult == "win" -> false
                whiteResult in draws || blackResult in draws -> null
                // Still being played, or an ending this app doesn't know.
                else -> return@mapNotNull null
            }
            fun rating(p: JSONObject): Int? = if (p.has("rating") && !p.isNull("rating")) p.optInt("rating") else null
            ImportedGame(
                OnlineSite.CHESS_COM, id, white.optString("username"), black.optString("username"), rating(white), rating(black),
                whiteWon, o.optLong("end_time", 0) * 1000, moves,
            )
        }.sortedByDescending { it.date }
    }

    /** The usual start, whatever the move counters say. */
    fun isStandardStart(fen: String): Boolean =
        fen.trim().split(" ").take(4) == Position.START_FEN.split(" ").take(4)
}

/** Reading the moves out of a PGN. */
object Pgn {
    private val results = setOf("1-0", "0-1", "1/2-1/2", "*")

    /** The main line's moves in standard notation: headers, comments, side lines, move numbers, annotation marks and the result are left out. */
    fun moves(pgn: String): List<String> {
        // The tags are lines in square brackets; the moves are everything else.
        val body = pgn.lineSequence().filter { !it.trim().startsWith("[") }.joinToString(" ")
        val text = StringBuilder()
        var comment = 0
        var variation = 0
        for (c in body) {
            when {
                c == '{' -> comment += 1
                c == '}' -> comment = maxOf(0, comment - 1)
                c == '(' && comment == 0 -> variation += 1
                c == ')' && comment == 0 -> variation = maxOf(0, variation - 1)
                comment == 0 && variation == 0 -> text.append(c)
            }
        }
        val moves = mutableListOf<String>()
        for (raw in text.split(Regex("\\s+"))) {
            if (raw.isEmpty() || raw in results) continue
            var token = raw
            // "12." or "12..." alone, or glued to the move as in "1.e4".
            val digits = token.takeWhile { it.isDigit() }
            if (digits.isNotEmpty() && token.getOrNull(digits.length) == '.') token = token.drop(digits.length).dropWhile { it == '.' }
            if (token.isEmpty() || token.startsWith("$") || token in results) continue
            moves += token
        }
        return moves
    }
}

/** Why games couldn't be brought in, in words for the player. */
class GameImportException(message: String) : Exception(message) {
    companion object {
        fun badUsername() = GameImportException("That doesn't look like a username. Use letters, numbers, _ or -.")
        fun noSuchPlayer(site: OnlineSite, name: String) = GameImportException("${site.title} has no player called $name.")
        fun slowDown(site: OnlineSite) = GameImportException("${site.title} asked us to wait a minute. Try again shortly.")
        fun unreachable(site: OnlineSite) = GameImportException("Couldn't reach ${site.title}. Check your connection and try again.")
        fun noGames(site: OnlineSite, name: String) = GameImportException("No finished games for $name on ${site.title} yet.")
    }
}

/** Where the recent games come from. An interface so tests can stand in for the sites. */
interface OnlineGameSource {
    /** The player's most recent finished games of standard chess, newest first. */
    suspend fun recentGames(site: OnlineSite, username: String, count: Int): List<ImportedGame>
}

/** The sites' public game APIs: Lichess's game export and Chess.com's monthly archives. Neither needs an account or a key. */
class OnlineGamesClient : OnlineGameSource {
    override suspend fun recentGames(site: OnlineSite, username: String, count: Int): List<ImportedGame> = withContext(Dispatchers.IO) {
        val name = OnlineGames.cleaned(username) ?: throw GameImportException.badUsername()
        val games = when (site) {
            OnlineSite.LICHESS -> {
                val url = OnlineGames.lichessUrl(name, count) ?: throw GameImportException.badUsername()
                OnlineGames.parseLichess(fetch(url, site, name, "application/x-ndjson"))
            }
            OnlineSite.CHESS_COM -> {
                val url = OnlineGames.chessComArchivesUrl(name) ?: throw GameImportException.badUsername()
                val months = OnlineGames.parseChessComArchives(fetch(url, site, name))
                val found = mutableListOf<ImportedGame>()
                // Newest month first, until there are enough (a quiet month may have only a few).
                for (month in months.reversed().take(3)) {
                    if (found.size >= count) break
                    found += OnlineGames.parseChessComMonth(fetch(month, site, name))
                }
                found
            }
        }
        val own = games.filter { it.playerIsWhite(name) != null }
        if (own.isEmpty()) throw GameImportException.noGames(site, name)
        own.sortedByDescending { it.date }.take(count)
    }

    private fun fetch(url: String, site: OnlineSite, name: String, accept: String = "application/json"): String {
        val connection = try {
            (URL(url).openConnection() as HttpURLConnection).apply {
                connectTimeout = 20_000
                readTimeout = 40_000
                setRequestProperty("Accept", accept)
                setRequestProperty("User-Agent", "BeautyOfChess-Android")
            }
        } catch (e: Exception) {
            throw GameImportException.unreachable(site)
        }
        try {
            val status = try { connection.responseCode } catch (e: Exception) { throw GameImportException.unreachable(site) }
            return when (status) {
                200 -> try { connection.inputStream.bufferedReader().use { it.readText() } } catch (e: Exception) { throw GameImportException.unreachable(site) }
                404, 410 -> throw GameImportException.noSuchPlayer(site, name)
                429 -> throw GameImportException.slowDown(site)
                else -> throw GameImportException.unreachable(site)
            }
        } finally {
            connection.disconnect()
        }
    }

    companion object {
        /** What the app uses; the tests put a stand-in here. */
        var live: OnlineGameSource = OnlineGamesClient()
    }
}

/** Turning a site's moves into a game this app can keep. */
object GameImportBuilder {
    /** Notation as the app writes it: "!" and "?" marks dropped, castling with O's. */
    fun cleanSan(san: String): String = san.replace('0', 'O').filter { it != '!' && it != '?' }

    /** The moves in engine notation. Null if a move doesn't fit the position it was played in. */
    fun replay(sanMoves: List<String>, start: Position = Position.start()): List<String>? {
        var p = start
        val uci = mutableListOf<String>()
        for (san in sanMoves) {
            val move = p.parseSan(cleanSan(san)) ?: return null
            uci += move.uci
            p = p.play(move)
        }
        return uci
    }
}

/**
 * Grades your moves in a finished game the way a game against a rival is graded as it is played,
 * move by move against Stockfish (Rewind/Import/GameImport.swift's GameImportGrader).
 */
class GameImportGrader(private val engine: ChessEngine, private val depth: Int = 14, private val beforeMs: Int = 350) {
    /** The game as a kept game. Null if its moves don't replay, you aren't in it, or the reading was stopped. */
    suspend fun grade(online: ImportedGame, username: String): SavedGame? {
        val playerIsWhite = online.playerIsWhite(username) ?: return null
        val uci = GameImportBuilder.replay(online.moves) ?: return null
        val bare = SavedGame.build(
            id = UUID.randomUUID().toString(), date = online.date,
            opponent = if (playerIsWhite) online.black else online.white, rival = null, playerIsWhite = playerIsWhite,
            result = when (online.whiteWon) { null -> GameResult.DRAW; playerIsWhite -> GameResult.WIN; else -> GameResult.LOSS },
            accuracy = null, uci = uci, moments = emptyList(),
            source = online.site.wire, sourceId = online.sourceId,
            opponentRating = if (playerIsWhite) online.blackRating else online.whiteRating, graded = true,
        )
        val moments = read(bare) ?: return null
        return bare.copy(moments = moments, accuracy = accuracy(moments))
    }

    /** Grades your moves in a game kept without grades (one played here against a person). Null when stopped before the end. */
    suspend fun grade(game: SavedGame): SavedGame? {
        if (game.positions.size != game.moves.size + 1) return null
        val moments = read(game) ?: return null
        return game.copy(moments = moments, accuracy = accuracy(moments), graded = true)
    }

    private fun accuracy(moments: List<SavedMoment>): Int? =
        if (moments.isEmpty()) null else moments.sumOf { it.grade.weight } / moments.size

    /** Your moves, graded. Null when the reading was stopped before the end. */
    private suspend fun read(game: SavedGame): List<SavedMoment>? {
        val moments = mutableListOf<SavedMoment>()
        val uci = game.uciMoves
        for (index in uci.indices) {
            val byWhite = index % 2 == 0
            if (byWhite != game.playerIsWhite) continue
            if (!coroutineContext.isActive) return null
            val before = Position.fromFen(game.positions[index]) ?: return null
            val move = com.chessgamekiller.chess.Move.fromUci(uci[index])?.let { before.normalize(it) } ?: return null
            val line = engine.analyze(before.fen, depth, 1, beforeMs).firstOrNull()
            if (!coroutineContext.isActive) return null
            // A move the engine had nothing to say about is left out, as on the iPhone.
            val verdict = Judge.read(engine, index, before, move, line) ?: continue
            moments += SavedMoment.of(verdict, byWhite)
        }
        return moments
    }
}

/**
 * Brings your recent games in from Lichess or Chess.com: fetches them, grades each one and keeps
 * it with the games played here, so Rewind and Leo's deep review read it too.
 */
object GameImporter {
    sealed interface Phase {
        data object Idle : Phase
        data class Fetching(val site: OnlineSite) : Phase
        /** Grading game `done + 1` of `total`. */
        data class Reading(val done: Int, val total: Int) : Phase
        data class Finished(val added: Int) : Phase
        data class Failed(val message: String) : Phase

        val isWorking: Boolean get() = this is Fetching || this is Reading
    }

    /** The account you last brought games in from, remembered for next time. */
    data class Account(val site: OnlineSite, val username: String)

    var phase by mutableStateOf<Phase>(Phase.Idle); private set
    var account by mutableStateOf<Account?>(null); private set

    private var job: Job? = null
    private var loaded = false

    fun load(context: Context) {
        if (loaded) return
        loaded = true
        val prefs = context.applicationContext.getSharedPreferences("games", Context.MODE_PRIVATE)
        val site = OnlineSite.named(prefs.getString("import.site", null))
        val name = prefs.getString("import.username", null)
        account = if (site != null && !name.isNullOrEmpty()) Account(site, name) else null
    }

    private fun remember(context: Context?, found: Account) {
        account = found
        context?.applicationContext?.getSharedPreferences("games", Context.MODE_PRIVATE)?.edit()
            ?.putString("import.site", found.site.wire)?.putString("import.username", found.username)?.apply()
    }

    /** For tests: as if nothing was ever brought in. */
    fun reset() { job?.cancel(); job = null; phase = Phase.Idle; account = null; loaded = true }

    /** Starts bringing games in. What's already here is skipped. */
    fun start(site: OnlineSite, username: String, engine: ChessEngine, scope: CoroutineScope, context: Context? = null, source: OnlineGameSource = OnlineGamesClient.live) {
        job?.cancel()
        job = scope.launch { run(site, username, engine, context, source) }
    }

    /** Stops after the game being graded. Games already graded stay. */
    fun cancel() {
        job?.cancel(); job = null
        if (phase.isWorking) phase = Phase.Idle
    }

    suspend fun run(site: OnlineSite, username: String, engine: ChessEngine, context: Context? = null, source: OnlineGameSource = OnlineGamesClient.live) {
        val name = username.trim()
        if (OnlineGames.cleaned(name) == null) {
            phase = Phase.Failed(GameImportException.badUsername().message ?: "")
            return
        }
        phase = Phase.Fetching(site)
        val games = try {
            source.recentGames(site, name, OnlineGames.IMPORT_COUNT)
        } catch (e: CancellationException) {
            throw e
        } catch (e: GameImportException) {
            phase = Phase.Failed(e.message ?: "")
            return
        } catch (e: Exception) {
            phase = Phase.Failed(GameImportException.unreachable(site).message ?: "")
            return
        }
        remember(context, Account(site, name))
        val fresh = games.filter { !Vault.hasImported(it.sourceId) }
        val grader = GameImportGrader(engine)
        var added = 0
        for ((index, online) in fresh.withIndex()) {
            coroutineContext.ensureActive()
            phase = Phase.Reading(index, fresh.size)
            val game = grader.grade(online, name) ?: continue
            Vault.record(game)
            added += 1
        }
        coroutineContext.ensureActive()
        phase = Phase.Finished(added)
    }
}
