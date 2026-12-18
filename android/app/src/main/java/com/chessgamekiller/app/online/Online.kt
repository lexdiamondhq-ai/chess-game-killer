package com.chessgamekiller.app.online

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.security.SecureRandom

/** A game this phone holds a seat in, as the Play people page lists it. */
data class MyGame(
    val code: String,
    val seat: String,
    val token: String,
    val opponent: String?,
    val status: String,
    val yourTurn: Boolean,
    val result: String?,
    val clock: String,
    val updatedAt: Long,
) {
    fun json(): JSONObject = JSONObject().put("code", code).put("seat", seat).put("token", token)
        .put("opponent", opponent ?: JSONObject.NULL).put("status", status).put("yourTurn", yourTurn)
        .put("result", result ?: JSONObject.NULL).put("clock", clock).put("updatedAt", updatedAt)

    companion object {
        fun from(o: JSONObject) = MyGame(
            o.getString("code"), o.getString("seat"), o.getString("token"), o.optStringOrNull("opponent"),
            o.optString("status", "waiting"), o.optBoolean("yourTurn"), o.optStringOrNull("result"),
            o.optString("clock", ""), o.optLong("updatedAt"),
        )
    }
}

/**
 * Playing people on this phone: the private player key (the same kind the iPhone makes, so the server
 * treats both alike), your name and @username, and the games you have a seat in.
 */
object Online {
    private lateinit var prefs: SharedPreferences
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    /** 32 hex characters, made once. The server keeps only its hash; it is never shown. */
    var player = ""
        private set
    var name by mutableStateOf("")
        private set
    var username by mutableStateOf<String?>(null)
        private set
    var games by mutableStateOf<List<MyGame>>(emptyList())
        private set
    var invites by mutableStateOf<List<Invite>>(emptyList())
        private set
    var people by mutableStateOf<List<Person>>(emptyList())
        private set

    val loaded get() = ::prefs.isInitialized

    fun load(context: Context) {
        if (loaded) return
        prefs = context.getSharedPreferences("online", Context.MODE_PRIVATE)
        player = prefs.getString("player", null)?.takeIf { it.length == 32 && it.all { c -> c in "0123456789abcdef" } }
            ?: newPlayerKey().also { prefs.edit().putString("player", it).apply() }
        blockedGames = prefs.getStringSet("blockedGames", emptySet())?.toSet() ?: emptySet()
        name = prefs.getString("name", "") ?: ""
        username = prefs.getString("username", null)
        games = runCatching {
            val a = JSONArray(prefs.getString("games", "[]"))
            (0 until a.length()).map { MyGame.from(a.getJSONObject(it)) }
        }.getOrDefault(emptyList())
    }

    val askedForAlerts get() = loaded && prefs.getBoolean("askedAlerts", false)
    fun markAskedForAlerts() { prefs.edit().putBoolean("askedAlerts", true).apply() }

    /**
     * Set by Delete my account: this phone's alert token stays off the server until you next open
     * Play people (resumeAlerts).
     */
    val alertsPaused get() = loaded && prefs.getBoolean("alertsPaused", false)
    fun resumeAlerts() { if (loaded) prefs.edit().remove("alertsPaused").apply() }

    // MARK: Block

    /**
     * The games in which you blocked the other player, by code, so their chat stays hidden when the
     * game is opened again. The block itself is kept by the server (play/PROTOCOL.md, "Block").
     */
    var blockedGames by mutableStateOf<Set<String>>(emptySet())
        private set

    fun isBlocked(code: String) = code in blockedGames

    fun setBlocked(code: String, blocked: Boolean) {
        blockedGames = blockedIn(blockedGames, code, blocked)
        if (loaded) prefs.edit().putStringSet("blockedGames", blockedGames).apply()
    }

    // MARK: Delete my account

    /**
     * Deletes everything the game server keeps for this phone's player key (the @username and name,
     * your people, challenges, the alert token, blocks and the online rating), then throws the key
     * away and makes a new one, so nothing left on the server leads back to this phone. Throws, and
     * changes nothing here, when the server couldn't be reached.
     */
    suspend fun deleteAccount() {
        PlayServer.friends("forget", body())
        val fresh = newPlayerKey()
        player = fresh
        username = null
        invites = emptyList()
        people = emptyList()
        blockedGames = emptySet()
        prefs.edit().putString("player", fresh).remove("username").remove("blockedGames").putBoolean("alertsPaused", true).apply()
    }

    /** The name the other player sees: the one you chose, else your @username, else "Player". */
    val shownName get() = name.ifBlank { username?.takeIf { it.isNotBlank() } ?: "Player" }

    fun chooseName(value: String) {
        name = value.trim().replace(Regex("\\s+"), " ").take(24)
        prefs.edit().putString("name", name).apply()
    }

    // MARK: Your games

    fun remember(ticket: Ticket, state: GameState? = ticket.game) {
        val old = games.firstOrNull { it.code == ticket.code }
        val entry = MyGame(
            code = ticket.code, seat = ticket.seat, token = ticket.token,
            opponent = state?.seat(other(ticket.seat))?.name ?: old?.opponent,
            status = state?.status ?: old?.status ?: "waiting",
            yourTurn = state?.let { it.status == "active" && it.turn == ticket.seat } ?: old?.yourTurn ?: false,
            result = state?.let { resultWords(it, ticket.seat) } ?: old?.result,
            clock = state?.let { describeClock(it) } ?: old?.clock ?: "",
            updatedAt = System.currentTimeMillis(),
        )
        games = (listOf(entry) + games.filter { it.code != ticket.code }).take(30)
        save()
    }

    /** Keeps a game's line in the list up to date after a state arrives. */
    fun update(state: GameState) {
        val mine = games.firstOrNull { it.code == state.code } ?: return
        remember(Ticket(mine.code, mine.seat, mine.token, null), state)
    }

    fun forget(code: String) { games = games.filter { it.code != code }; save() }
    fun ticket(code: String): Ticket? = games.firstOrNull { it.code == code }?.let { Ticket(it.code, it.seat, it.token, null) }

    private fun save() {
        if (!loaded) return
        prefs.edit().putString("games", JSONArray(games.map { it.json() }).toString()).apply()
    }

    /** Checks every unfinished game, so the list says whose move it is. */
    fun refresh() {
        scope.launch {
            for (g in games.filter { it.status != "over" }) {
                runCatching { PlayServer.game(g.code) }.onSuccess { update(it) }
                    .onFailure { if ((it as? PlayError)?.status == 404) forget(g.code) }
            }
        }
    }

    // MARK: Friends by @username

    private fun body() = JSONObject().put("player", player)

    /** Checks in with the directory: your @username, and the name friends see. */
    suspend fun checkIn() {
        val o = PlayServer.friends("me", body().apply { if (name.isNotBlank()) put("name", name) })
        storeUsername(o.optJSONObject("you")?.optStringOrNull("username"))
    }

    suspend fun claim(wanted: String) {
        val o = PlayServer.friends("claim", body().put("username", wanted.trim().removePrefix("@")).apply { if (name.isNotBlank()) put("name", name) })
        storeUsername(o.optJSONObject("you")?.optStringOrNull("username"))
    }

    private fun storeUsername(value: String?) {
        username = value
        prefs.edit().putString("username", value).apply()
    }

    suspend fun search(q: String): List<Person> {
        val a = PlayServer.friends("search", body().put("q", q)).optJSONArray("players") ?: return emptyList()
        return (0 until a.length()).map { Person.from(a.getJSONObject(it)) }
    }

    suspend fun loadPeople() {
        val a = PlayServer.friends("people", body()).optJSONArray("people") ?: return
        people = (0 until a.length()).map { Person.from(a.getJSONObject(it)) }
    }

    suspend fun loadInbox() {
        val a = PlayServer.friends("inbox", body()).optJSONArray("invites") ?: return
        invites = (0 until a.length()).map { i ->
            val o = a.getJSONObject(i)
            Invite(o.optString("id"), o.optString("code"), Clock.from(o.optJSONObject("clock")), o.optString("seat"), o.optLong("at"),
                Person.from(o.optJSONObject("from") ?: JSONObject()))
        }
    }

    suspend fun invite(username: String, code: String): Person =
        Person.from(PlayServer.friends("invite", body().put("to", username).put("code", code)).optJSONObject("sent") ?: JSONObject())

    suspend fun dismiss(id: String) {
        PlayServer.friends("dismiss", body().put("id", id))
        invites = invites.filter { it.id != id }
    }

    /** Hands the server this phone's alert token (Firebase), or forgets it with null. */
    suspend fun sendPhone(token: String?) {
        PlayServer.friends("phone", body().put("phone", token ?: JSONObject.NULL).put("platform", "android"))
    }
}

fun other(side: String) = if (side == "white") "black" else "white"

/** A new private player key: 32 hex characters. */
internal fun newPlayerKey(): String = ByteArray(16).also { SecureRandom().nextBytes(it) }.joinToString("") { "%02x".format(it) }

/** The blocked games with one added or taken out. At most 200 are kept: a game is gone from the server 30 days after it ends. */
internal fun blockedIn(games: Set<String>, code: String, blocked: Boolean): Set<String> =
    if (blocked) (games + code).toList().takeLast(200).toSet() else games - code

/** The chat a player sees: with the other side blocked, only their own lines. */
internal fun visibleChat(chat: List<ChatLine>, seat: String, blocked: Boolean): List<ChatLine> =
    if (blocked) chat.filter { it.seat == seat } else chat

fun describeClock(state: GameState): String = when {
    state.days != null -> if (state.days == 1) "1 day a move" else "${state.days} days a move"
    state.clock != null -> state.clock.label
    else -> "No clock"
}

/** "You won by checkmate", "Draw by agreement", from your side's view. */
fun resultWords(state: GameState, seat: String): String? {
    if (!state.over) return null
    val reason = when (state.reason) {
        "checkmate" -> "by checkmate"
        "resign" -> "by resignation"
        "timeout" -> "on time"
        "left" -> "after they left"
        "stalemate" -> "by stalemate"
        "repetition" -> "by repetition"
        "fifty_moves" -> "by the 50-move rule"
        "insufficient" -> "(nobody can mate)"
        "agreement" -> "by agreement"
        "timeout_insufficient" -> "on time, no mating material"
        "aborted" -> return "Game stopped"
        "cancelled" -> return "Challenge withdrawn"
        "expired" -> return "Game expired"
        else -> ""
    }
    return when (state.winner) {
        null -> "Draw $reason".trim()
        seat -> "You won $reason".trim()
        else -> if (state.reason == "left") "You lost: you left" else "You lost $reason".trim()
    }
}
