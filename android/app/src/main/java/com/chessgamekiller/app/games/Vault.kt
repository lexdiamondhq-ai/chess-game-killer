package com.chessgamekiller.app.games

import com.chessgamekiller.app.SetAside
import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.chessgamekiller.app.game.Grade
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.game.Verdict
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

/** How a kept game ended, for you. */
enum class GameResult(val title: String) { WIN("Win"), LOSS("Loss"), DRAW("Draw"), UNFINISHED("Unfinished") }

/** One of your moves as the coach graded it, kept with the game for Rewind (Rewind/SavedGame.swift). */
data class SavedMoment(
    /** The game's ply count once the move was on the board (1 is White's first move). */
    val ply: Int,
    val grade: Grade,
    val san: String,
    val uci: String,
    val byWhite: Boolean,
    val fenBefore: String,
    val fenAfter: String,
    /** The engine's choice, when it differs from the move played. */
    val best: String? = null,
    val bestUci: String? = null,
    /** The engine's whole line from the position before the move, best move first. */
    val bestLine: List<String> = emptyList(),
    /** The other side's best answer to the move played. */
    val reply: String? = null,
    /** Winning chances for the mover, -1 to 1, before and after the move. */
    val before: Double = 0.0,
    val after: Double = 0.0,
) {
    /** How much the move gave away, in winning chances. */
    val loss: Double get() = (before - after).coerceAtLeast(0.0)

    /** "6. O-O" or "6... Nxd5". */
    val numbered: String get() {
        val number = moveNumber(fenBefore)
        return if (byWhite) "$number. $san" else "$number... $san"
    }

    val isSlip: Boolean get() = grade.isSlip

    fun json(): JSONObject = JSONObject()
        .put("ply", ply).put("grade", grade.name).put("san", san).put("uci", uci).put("byWhite", byWhite)
        .put("fenBefore", fenBefore).put("fenAfter", fenAfter)
        .put("best", best ?: JSONObject.NULL).put("bestUci", bestUci ?: JSONObject.NULL)
        .put("bestLine", JSONArray(bestLine)).put("reply", reply ?: JSONObject.NULL)
        .put("before", before).put("after", after)

    companion object {
        fun moveNumber(fen: String): Int = fen.split(" ").getOrNull(5)?.toIntOrNull() ?: 1

        fun from(o: JSONObject): SavedMoment? = runCatching {
            SavedMoment(
                // A grade this build doesn't know (a newer one wrote it) reads as a plain good move, and
                // a move with no side written was made by the side to move in the position before it.
                o.getInt("ply"), runCatching { Grade.valueOf(o.getString("grade")) }.getOrDefault(Grade.GOOD),
                o.getString("san"), o.getString("uci"),
                if (o.has("byWhite")) o.getBoolean("byWhite") else o.getString("fenBefore").split(" ").getOrNull(1) != "b",
                o.getString("fenBefore"), o.getString("fenAfter"),
                o.text("best"), o.text("bestUci"), o.optJSONArray("bestLine").texts(), o.text("reply"),
                o.optDouble("before", 0.0), o.optDouble("after", 0.0),
            )
        }.getOrNull()

        /** One of the game screen's verdicts, as a kept moment. Its ply counts from 0 there. */
        fun of(v: Verdict, playWhite: Boolean): SavedMoment = SavedMoment(
            v.ply + 1, v.grade, v.played, v.playedUci, playWhite, v.fenBefore, v.fenAfter,
            v.best, v.bestUci, v.bestLine, v.reply, v.before, v.after,
        )
    }
}

/** A finished game, kept on this phone so it can be rewound. */
data class SavedGame(
    val id: String,
    /** When it was played, in milliseconds. */
    val date: Long,
    /** The rival's name, or the person's. */
    val opponent: String,
    /** The rival, by its name in [Rival]. Null against a person. */
    val rival: String?,
    val playerIsWhite: Boolean,
    val result: GameResult,
    val accuracy: Int?,
    /** Every position, the start first and the final one last. */
    val positions: List<String>,
    /** Every move in standard notation; one fewer than the positions. */
    val moves: List<String>,
    val moments: List<SavedMoment>,
    /** Plies you have gone back and fixed. */
    val rewritten: Set<Int> = emptySet(),
    /** Where a game brought in from a chess site was played ("lichess" or "chess.com"). */
    val source: String? = null,
    /** The game's id on that site, so the same game is never brought in twice. */
    val sourceId: String? = null,
    val opponentRating: Int? = null,
    /** Set once Leo has graded your moves in a game against a person or one brought in. */
    val graded: Boolean? = null,
) {
    val isImported: Boolean get() = source != null
    val isAgainstPerson: Boolean get() = rival == null && !isImported
    /** A finished game whose moves Leo has not read yet. */
    val awaitsGrading: Boolean get() = rival == null && graded != true && moments.isEmpty() && result != GameResult.UNFINISHED
    /** A game whose moves Leo has graded for your side. */
    val isPlayersOwn: Boolean get() = rival != null || graded == true

    val theRival: Rival? get() = rival?.let { name -> Rival.entries.firstOrNull { it.name == name } }
    val finalFen: String get() = positions.lastOrNull() ?: ""
    val moveCount: Int get() = (moves.size + 1) / 2
    val movesLabel: String get() = if (moveCount == 1) "1 move" else "$moveCount moves"

    /** Your moves, in order. */
    val playerMoments: List<SavedMoment> get() =
        moments.filter { !isPlayersOwn || it.byWhite == playerIsWhite }.sortedBy { it.ply }

    /** Moves to go back and fix: the worst few that cost something and have a better move to find. */
    val toRewrite: List<SavedMoment> get() =
        playerMoments.filter { it.isSlip && it.bestUci != null }
            .sortedByDescending { it.loss }.take(MAX_TO_REWRITE).sortedBy { it.ply }

    /** Moves to be proud of: a mate, and the best moves that gained the most. */
    val highlights: List<SavedMoment> get() {
        val mine = playerMoments
        val picked = mine.filter { it.grade == Grade.CHECKMATE }.toMutableList()
        var previous = 0.0
        val gains = mine.map { m -> (m to m.after - previous).also { previous = m.after } }
        val strong = gains.filter { (m, gain) -> (m.grade == Grade.BEST || m.grade == Grade.EXCELLENT) && gain > 0.12 }
            .sortedByDescending { it.second }.take(2).map { it.first }
        picked += strong.filter { it !in picked }
        return picked
    }

    /** Every stop on the line, in the order played. */
    val keyMoments: List<SavedMoment> get() {
        val rewrite = toRewrite
        val proud = highlights.filter { h -> rewrite.none { it.ply == h.ply } }
        return (rewrite + proud).sortedBy { it.ply }
    }

    val leftToRewrite: Int get() = toRewrite.count { it.ply !in rewritten }

    /** Who was winning after each graded move, from your side, -1 to 1, by ply. Starts level. */
    val lifeline: List<Pair<Int, Double>> get() {
        val points = mutableListOf(0 to 0.0)
        for (m in moments.sortedBy { it.ply }) {
            val forWhite = if (m.byWhite) m.after else -m.after
            points += m.ply to (if (playerIsWhite) forWhite else -forWhite)
        }
        val last = points.last()
        if (result != GameResult.UNFINISHED && last.first < moves.size) {
            // The final move was the other side's: show how it ended.
            val end = when (result) { GameResult.WIN -> 1.0; GameResult.LOSS -> -1.0; else -> last.second }
            points += moves.size to end
        }
        return points
    }

    /** The line's value at any ply, between the graded moves. */
    fun valueAt(ply: Int): Double {
        val points = lifeline
        val after = points.indexOfFirst { it.first >= ply }
        if (after < 0) return points.last().second
        if (after == 0) return points[0].second
        val a = points[after - 1]; val b = points[after]
        if (b.first <= a.first) return b.second
        val t = (ply - a.first).toDouble() / (b.first - a.first)
        return a.second + (b.second - a.second) * t
    }

    /** The game's moves in engine notation, read from its positions. A move that can't be read ends the list. */
    val uciMoves: List<String> get() {
        val out = mutableListOf<String>()
        for ((i, san) in moves.withIndex()) {
            val p = positions.getOrNull(i)?.let { Position.fromFen(it) } ?: break
            out += p.parseSan(san)?.uci ?: break
        }
        return out
    }

    /** The move that made [ply] (1 is White's first), in engine notation. */
    fun uciAt(ply: Int): String? {
        moments.firstOrNull { it.ply == ply }?.let { return it.uci }
        val p = positions.getOrNull(ply - 1)?.let { Position.fromFen(it) } ?: return null
        return moves.getOrNull(ply - 1)?.let { p.parseSan(it)?.uci }
    }

    /** "6. O-O" or "6... Nxd5" for any ply of the game. */
    fun moveName(ply: Int): String {
        if (ply < 1 || ply > moves.size) return ""
        val number = (ply + 1) / 2
        return if (ply % 2 == 1) "$number. ${moves[ply - 1]}" else "$number... ${moves[ply - 1]}"
    }

    fun json(): JSONObject = JSONObject()
        .put("id", id).put("date", date).put("opponent", opponent).put("rival", rival ?: JSONObject.NULL)
        .put("playerIsWhite", playerIsWhite).put("result", result.name).put("accuracy", accuracy ?: JSONObject.NULL)
        .put("positions", JSONArray(positions)).put("moves", JSONArray(moves))
        .put("moments", JSONArray().apply { moments.forEach { put(it.json()) } })
        .put("rewritten", JSONArray(rewritten.sorted()))
        .put("source", source ?: JSONObject.NULL).put("sourceId", sourceId ?: JSONObject.NULL)
        .put("opponentRating", opponentRating ?: JSONObject.NULL).put("graded", graded ?: JSONObject.NULL)

    companion object {
        const val MAX_TO_REWRITE = 5

        fun from(o: JSONObject): SavedGame? = runCatching {
            val moments = o.optJSONArray("moments")
            val rewritten = o.optJSONArray("rewritten")
            SavedGame(
                o.getString("id"), o.getLong("date"), o.getString("opponent"), o.text("rival"),
                o.getBoolean("playerIsWhite"),
                // A result this build doesn't know counts for nothing, like a game left unfinished.
                runCatching { GameResult.valueOf(o.getString("result")) }.getOrDefault(GameResult.UNFINISHED),
                if (o.isNull("accuracy")) null else o.optInt("accuracy"),
                o.getJSONArray("positions").texts(), o.getJSONArray("moves").texts(),
                (0 until (moments?.length() ?: 0)).mapNotNull { i -> moments?.optJSONObject(i)?.let { SavedMoment.from(it) } },
                (0 until (rewritten?.length() ?: 0)).mapNotNull { i -> runCatching { rewritten!!.getInt(i) }.getOrNull() }.toSet(),
                o.text("source"), o.text("sourceId"),
                if (o.isNull("opponentRating")) null else o.optInt("opponentRating"),
                if (o.isNull("graded")) null else o.optBoolean("graded"),
            )
        }.getOrNull()

        /**
         * A game from its moves in engine notation: every position and the standard notation are
         * worked out here. A move that doesn't fit ends the game there.
         */
        fun build(
            id: String = UUID.randomUUID().toString(), date: Long, opponent: String, rival: String?, playerIsWhite: Boolean,
            result: GameResult, accuracy: Int?, uci: List<String>, moments: List<SavedMoment>,
            start: Position = Position.start(), source: String? = null, sourceId: String? = null,
            opponentRating: Int? = null, graded: Boolean? = null,
        ): SavedGame {
            val positions = mutableListOf(start.fen)
            val sans = mutableListOf<String>()
            var p = start
            for (text in uci) {
                val m = Move.fromUci(text)?.let { p.normalize(it) } ?: break
                if (!p.isLegal(m)) break
                sans += p.san(m)
                p = p.play(m)
                positions += p.fen
            }
            return SavedGame(
                id, date, opponent, rival, playerIsWhite, result, accuracy, positions, sans,
                moments.filter { it.ply <= sans.size }, emptySet(), source, sourceId, opponentRating, graded,
            )
        }
    }
}

private fun JSONObject.text(key: String): String? = if (isNull(key) || !has(key)) null else optString(key)
private fun JSONArray?.texts(): List<String> = this?.let { a -> (0 until a.length()).map { a.optString(it) } } ?: emptyList()

/** Your finished games, newest first, kept on this phone (Rewind/GameVault.swift). */
object Vault {
    var games by mutableStateOf<List<SavedGame>>(emptyList()); private set
    /** Games you saved for analysis (☆ Save). A saved game is never pushed out by the limit. */
    var starred by mutableStateOf<Set<String>>(emptySet()); private set

    private var folder: File? = null
    private var loaded = false
    private val writer = Executors.newSingleThreadExecutor()

    /** Enough for weeks of play without the file growing without end. */
    const val LIMIT = 150

    fun load(context: Context) {
        if (loaded) return
        loaded = true
        val dir = context.applicationContext.filesDir
        folder = dir
        games = read(File(dir, "games.json"))
        starred = readStarred(File(dir, "games.saved.json"))
    }

    /** The ids saved for analysis. A file that isn't a list is set aside, not written over. */
    internal fun readStarred(file: File): Set<String> {
        if (!file.exists()) return emptySet()
        return runCatching { JSONArray(file.readText()).let { a -> (0 until a.length()).map { a.getString(it) }.toSet() } }
            .getOrElse { SetAside.move(file); emptySet() }
    }

    /** For tests: these games, kept in memory only. Null goes back to the phone's own. */
    fun pose(posed: List<SavedGame>?, stars: Set<String> = emptySet(), context: Context? = null) {
        if (posed == null) {
            loaded = false; folder = null; games = emptyList(); starred = emptySet()
            context?.let { load(it) }
            return
        }
        loaded = true; folder = null; games = posed; starred = stars
    }

    /**
     * The games in a file, skipping any one that can't be read. Nothing unread is lost to the
     * next save: when a game or one of its graded moves is skipped, a copy of the whole file is
     * kept aside first, and a file that can't be read at all is moved aside ([SetAside]).
     */
    fun read(file: File): List<SavedGame> {
        if (!file.exists()) return emptyList()
        val text = runCatching { file.readText() }.getOrElse { SetAside.move(file); return emptyList() }
        val games = runCatching { parse(text) }.getOrElse { SetAside.move(file); return emptyList() }
        if (skipped(text, games) > 0) SetAside.copy(file)
        return games
    }

    fun parse(text: String): List<SavedGame> {
        val a = JSONArray(text)
        return (0 until a.length()).mapNotNull { i -> a.optJSONObject(i)?.let { SavedGame.from(it) } }
    }

    /** How many games and graded moves in the saved text did not make it into [read]. */
    internal fun skipped(text: String, read: List<SavedGame>): Int {
        val a = JSONArray(text)
        val byId = read.associateBy { it.id }
        var moments = 0
        for (i in 0 until a.length()) {
            val o = a.optJSONObject(i) ?: continue
            val game = byId[o.optString("id")] ?: continue
            moments += ((o.optJSONArray("moments")?.length() ?: 0) - game.moments.size).coerceAtLeast(0)
        }
        return (a.length() - read.size).coerceAtLeast(0) + moments
    }

    fun game(id: String): SavedGame? = games.firstOrNull { it.id == id }

    /** Whether a game from a chess site is already here. */
    fun hasImported(sourceId: String): Boolean = games.any { it.sourceId == sourceId }

    /** Adds a game, or brings a kept one up to date (its last grades can land after the game ends). */
    fun record(game: SavedGame) {
        if (game.moves.isEmpty()) return
        val at = games.indexOfFirst { it.id == game.id }
        if (at >= 0) {
            val updated = game.copy(rewritten = games[at].rewritten, date = games[at].date)
            if (updated == games[at]) return
            games = games.toMutableList().also { it[at] = updated }
        } else {
            // Newest first. A game played here is the newest; one brought in slots in by when it was played.
            val index = if (game.isImported) games.indexOfFirst { it.date <= game.date }.let { if (it < 0) games.size else it } else 0
            games = trimmed(games.toMutableList().also { it.add(index, game) })
        }
        save()
    }

    /** You found the better move at this point of the game. */
    fun markRewritten(ply: Int, id: String) {
        val at = games.indexOfFirst { it.id == id }
        if (at < 0 || ply in games[at].rewritten) return
        games = games.toMutableList().also { it[at] = it[at].copy(rewritten = it[at].rewritten + ply) }
        save()
    }

    fun delete(id: String) {
        games = games.filter { it.id != id }
        if (id in starred) { starred = starred - id; saveStarred() }
        DeepReviews.delete(id)
        save()
    }

    /** Past the limit the oldest games go, but never one saved for analysis. */
    private fun trimmed(list: MutableList<SavedGame>): List<SavedGame> {
        var over = list.size - LIMIT
        var i = list.size - 1
        while (over > 0 && i >= 0) {
            if (list[i].id !in starred) { DeepReviews.delete(list[i].id); list.removeAt(i); over -= 1 }
            i -= 1
        }
        return list
    }

    fun isStarred(id: String): Boolean = id in starred
    val starredGames: List<SavedGame> get() = games.filter { it.id in starred }
    val unstarredGames: List<SavedGame> get() = games.filter { it.id !in starred }

    fun setStarred(on: Boolean, id: String) {
        if (on == (id in starred)) return
        starred = if (on) starred + id else starred - id
        saveStarred()
        if (!on && games.size > LIMIT) { games = trimmed(games.toMutableList()); save() }
    }

    fun toggleStar(id: String) = setStarred(!isStarred(id), id)

    // This week

    private fun recent(now: Long): List<SavedGame> = games.filter { it.date >= now - 7L * 24 * 3600 * 1000 }

    /** Moments rewritten in games from the last seven days. */
    fun rewrittenThisWeek(now: Long = System.currentTimeMillis()): Int =
        recent(now).sumOf { g -> g.toRewrite.count { it.ply in g.rewritten } }

    /** Moments still to fix in games from the last seven days. */
    fun leftThisWeek(now: Long = System.currentTimeMillis()): Int = recent(now).sumOf { it.leftToRewrite }

    private fun save() {
        val dir = folder ?: return
        val snapshot = games
        writer.execute {
            runCatching {
                val text = JSONArray().apply { snapshot.forEach { put(it.json()) } }.toString()
                val fresh = File(dir, "games.json.new")
                fresh.writeText(text)
                fresh.renameTo(File(dir, "games.json"))
            }
        }
    }

    private fun saveStarred() {
        val dir = folder ?: return
        val snapshot = starred.sorted()
        writer.execute { runCatching { File(dir, "games.saved.json").writeText(JSONArray(snapshot).toString()) } }
    }
}
