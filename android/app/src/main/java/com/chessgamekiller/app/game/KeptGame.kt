package com.chessgamekiller.app.game

import com.chessgamekiller.app.SetAside
import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.chessgamekiller.chess.Game
import org.json.JSONArray
import org.json.JSONObject

/**
 * A game against a rival that is still being played, as it is written to the phone after every
 * move (the iPhone's KeptGame): who, which side, the moves, the grades so far and whether help
 * was used. Home offers Resume from it, and the game screen picks it up again when Android
 * rebuilds the screen or ends the app in the background.
 */
data class KeptGame(
    /** The game's own id: the one it will be kept under in Your games. */
    val id: String,
    val rival: String,
    val playWhite: Boolean,
    val uci: List<String>,
    /** Undo or a hint was used: the army earns half. */
    val helped: Boolean = false,
    /** Which game against this rival it is, so his lines and theme carry on as they were. */
    val gameNumber: Int = 0,
    val verdicts: List<Verdict> = emptyList(),
    val at: Long = 0,
) {
    val theRival: Rival? get() = Rival.entries.firstOrNull { it.name == rival }

    /** "Move 12", as the game's own title says it. */
    val moveText: String get() = "Move ${uci.size / 2 + 1}"

    /** The game with its moves played again. Moves that no longer replay end it there. */
    fun replay(): Game = Game().also { g -> for (move in uci) g.playUci(move) ?: break }

    fun json(): JSONObject = JSONObject()
        .put("id", id).put("rival", rival).put("playWhite", playWhite).put("uci", JSONArray(uci))
        .put("helped", helped).put("gameNumber", gameNumber).put("at", at)
        .put("verdicts", JSONArray(verdicts.map { verdictJson(it) }))

    companion object {
        fun from(o: JSONObject): KeptGame? = runCatching {
            val moves = o.getJSONArray("uci")
            val grades = o.optJSONArray("verdicts")
            KeptGame(
                id = o.getString("id"), rival = o.getString("rival"), playWhite = o.getBoolean("playWhite"),
                uci = (0 until moves.length()).map { moves.getString(it) },
                helped = o.optBoolean("helped"), gameNumber = o.optInt("gameNumber"),
                verdicts = if (grades == null) emptyList() else (0 until grades.length()).mapNotNull { i -> grades.optJSONObject(i)?.let { verdictFrom(it) } },
                at = o.optLong("at"),
            ).takeIf { it.id.isNotBlank() && it.theRival != null && it.uci.isNotEmpty() }
        }.getOrNull()

        private fun verdictJson(v: Verdict): JSONObject = JSONObject()
            .put("ply", v.ply).put("grade", v.grade.name).put("played", v.played).put("playedUci", v.playedUci)
            .put("best", v.best ?: JSONObject.NULL).put("bestUci", v.bestUci ?: JSONObject.NULL)
            .put("fenBefore", v.fenBefore).put("fenAfter", v.fenAfter).put("before", v.before).put("after", v.after)
            .put("bestLine", JSONArray(v.bestLine)).put("reply", v.reply ?: JSONObject.NULL)

        /** A grade that no longer reads (a newer app wrote it) is dropped; the game is still kept. */
        private fun verdictFrom(o: JSONObject): Verdict? = runCatching {
            val line = o.optJSONArray("bestLine")
            Verdict(
                ply = o.getInt("ply"), grade = Grade.valueOf(o.getString("grade")),
                played = o.getString("played"), playedUci = o.getString("playedUci"),
                best = text(o, "best"), bestUci = text(o, "bestUci"),
                fenBefore = o.getString("fenBefore"), fenAfter = o.optString("fenAfter"),
                before = o.optDouble("before", 0.0), after = o.optDouble("after", 0.0),
                bestLine = if (line == null) emptyList() else (0 until line.length()).map { line.optString(it) },
                reply = text(o, "reply"),
            )
        }.getOrNull()

        private fun text(o: JSONObject, key: String): String? = if (o.isNull(key) || !o.has(key)) null else o.optString(key)
    }
}

/**
 * The rival games under way on this phone: one for each rival at most, written after every move
 * and let go when the game ends. Leaving a game never costs anything (the owner's rule): it waits
 * here, and Home's Play reads Resume.
 */
object KeptGames {
    private var prefs: SharedPreferences? = null

    var all by mutableStateOf<List<KeptGame>>(emptyList())
        private set

    /** Off under the tap tests, whose games start fresh every time. */
    var on = !com.chessgamekiller.app.show.UnderTest.on

    fun load(context: Context) {
        if (prefs != null) return
        val store = context.getSharedPreferences("games-under-way", Context.MODE_PRIVATE)
        prefs = store
        val text = store.getString("games", null)
        all = read(text)
        // A game this build can't read is left out; the saved text is kept aside first, so the
        // next move's save can't drop it for good.
        if (text != null && all.size < entries(text)) SetAside.keep(store, "games")
    }

    /** How many games the saved text holds, read or not. Text that isn't a list at all counts as more than any. */
    internal fun entries(text: String): Int = runCatching { JSONArray(text).length() }.getOrDefault(Int.MAX_VALUE)

    /** The saved text as games; anything unreadable is left out, never thrown. */
    internal fun read(text: String?): List<KeptGame> = runCatching {
        val a = JSONArray(text ?: "[]")
        (0 until a.length()).mapNotNull { i -> a.optJSONObject(i)?.let { KeptGame.from(it) } }
    }.getOrDefault(emptyList())

    internal fun write(games: List<KeptGame>): String = JSONArray(games.map { it.json() }).toString()

    /** The game under way against [rival], if there is one. */
    fun of(rival: Rival): KeptGame? = all.firstOrNull { it.rival == rival.name }

    fun byId(id: String): KeptGame? = all.firstOrNull { it.id == id }

    /** The one played last: Home opens on its rival. */
    val latest: KeptGame? get() = all.maxByOrNull { it.at }

    /** Keeps the game as it stands, in place of any other against the same rival. */
    fun keep(game: KeptGame) {
        if (!on || game.uci.isEmpty()) return
        if (byId(game.id)?.copy(at = game.at) == game) return
        all = all.filter { it.rival != game.rival && it.id != game.id } + game
        save()
    }

    /** The game ended, or was taken back to its first move: nothing to resume. */
    fun clear(id: String) {
        if (all.none { it.id == id }) return
        all = all.filter { it.id != id }
        save()
    }

    private fun save() {
        prefs?.edit()?.putString("games", write(all))?.apply()
    }
}
