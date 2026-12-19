package com.chessgamekiller.app.online

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

/** The game server the iPhone uses (play/PROTOCOL.md): the same games, so an Android player can play an iPhone player. */
const val PLAY_SERVER = "https://play.chess-game-killer.workers.dev"

/** A refusal from the game server, with its plain words for a person. */
class PlayError(val status: Int, val code: String, message: String, val game: GameState? = null) : Exception(message)

/** A clock: minutes and the seconds added per move. */
data class Clock(val initial: Int, val increment: Int) {
    val label: String get() = "${initial / 60}+$increment"
    fun json(): JSONObject = JSONObject().put("initial", initial).put("increment", increment)

    companion object {
        /** The clocks the iPhone offers. */
        val choices = listOf(Clock(180, 2), Clock(300, 0), Clock(600, 0), Clock(900, 10))
        fun from(o: JSONObject?): Clock? = o?.let { Clock(it.optInt("initial"), it.optInt("increment")) }
    }
}

/** One side of a game, as the server shows it. */
data class SeatState(
    val name: String?,
    /** Their Vault portrait, by name (PROTOCOL.md, `portrait`); null for none or one this app doesn't have. */
    val portrait: String? = null,
    val seated: Boolean,
    val online: Boolean,
    val reaction: String?,
    val reactionAt: Long,
) {
    companion object {
        fun from(o: JSONObject?): SeatState = SeatState(
            name = o?.optStringOrNull("name"),
            portrait = o?.optStringOrNull("portrait"),
            seated = o?.optBoolean("seated") ?: false,
            online = o?.optBoolean("online") ?: false,
            reaction = o?.optJSONObject("reaction")?.optStringOrNull("kind"),
            reactionAt = o?.optJSONObject("reaction")?.optLong("at") ?: 0,
        )
    }
}

data class ChatLine(val seat: String, val text: String, val at: Long)

/** A rating beside a name in an online game: now, and after the game once it's counted. */
data class SeatRating(val rating: Int, val provisional: Boolean, val after: Int?, val change: Int?)

/** Every REST reply's `game` (PROTOCOL.md, GameState). */
data class GameState(
    val code: String,
    val status: String,
    val clock: Clock?,
    val days: Int?,
    val deadline: Long?,
    val creator: String,
    val white: SeatState,
    val black: SeatState,
    val moves: List<String>,
    val san: List<String>,
    val fen: String,
    val turn: String,
    val whiteMs: Long?,
    val blackMs: Long?,
    val running: String?,
    val since: Long?,
    val drawOffer: String?,
    val chat: List<ChatLine>,
    val rematchBy: String?,
    val rematchCode: String?,
    val winner: String?,
    val reason: String?,
    val online: Boolean,
    val rated: Boolean,
    val ratings: Map<String, SeatRating>,
    /** The server's clock when this was sent, and ours when it arrived: for the clocks. */
    val now: Long,
    val receivedAt: Long,
) {
    val over get() = status == "over"
    val waiting get() = status == "waiting"
    fun seat(side: String) = if (side == "white") white else black

    /** A side's time left in ms, counting down for the side whose clock runs. */
    fun timeLeft(side: String, localNow: Long = System.currentTimeMillis()): Long? {
        val base = (if (side == "white") whiteMs else blackMs) ?: return null
        if (running != side || since == null) return base
        val serverNow = localNow + (now - receivedAt)
        return (base - (serverNow - since)).coerceAtLeast(0)
    }

    companion object {
        fun from(o: JSONObject): GameState {
            val clocks = o.optJSONObject("clocks")
            val result = o.optJSONObject("result")
            val rematch = o.optJSONObject("rematch")
            val ratings = o.optJSONObject("ratings")
            return GameState(
                code = o.optString("code"),
                status = o.optString("status"),
                clock = Clock.from(o.optJSONObject("clock")),
                days = o.optIntOrNull("days"),
                deadline = o.optLongOrNull("deadline"),
                creator = o.optString("creator", "white"),
                white = SeatState.from(o.optJSONObject("white")),
                black = SeatState.from(o.optJSONObject("black")),
                moves = o.optJSONArray("moves").strings(),
                san = o.optJSONArray("san").strings(),
                fen = o.optString("fen"),
                turn = o.optString("turn", "white"),
                whiteMs = clocks?.optLongOrNull("white"),
                blackMs = clocks?.optLongOrNull("black"),
                running = clocks?.optStringOrNull("running"),
                since = clocks?.optLongOrNull("since"),
                drawOffer = o.optStringOrNull("drawOffer"),
                chat = o.optJSONArray("chat")?.let { a ->
                    (0 until a.length()).mapNotNull { i -> a.optJSONObject(i)?.let { ChatLine(it.optString("seat"), it.optString("text"), it.optLong("at")) } }
                } ?: emptyList(),
                rematchBy = rematch?.optStringOrNull("by"),
                rematchCode = rematch?.optStringOrNull("code"),
                winner = result?.optStringOrNull("winner"),
                reason = result?.optStringOrNull("reason"),
                online = o.optBoolean("online"),
                rated = o.optBoolean("rated"),
                ratings = buildMap {
                    for (side in listOf("white", "black")) {
                        ratings?.optJSONObject(side)?.let {
                            put(side, SeatRating(it.optInt("rating"), it.optBoolean("provisional"), it.optIntOrNull("after"), it.optIntOrNull("change")))
                        }
                    }
                },
                now = o.optLong("now", System.currentTimeMillis()),
                receivedAt = System.currentTimeMillis(),
            )
        }
    }
}

/** A seat in a game: its code, which side, and the token that proves it. */
data class Ticket(val code: String, val seat: String, val token: String, val game: GameState?)

/** Someone waiting in the lobby. */
data class Seek(val id: String, val name: String, val rating: Int, val provisional: Boolean, val clock: Clock?, val days: Int?, val waitingFor: Long)

/** A friend found by @username, or one you've played. */
data class Person(val username: String, val name: String, val online: Boolean) {
    companion object {
        fun from(o: JSONObject) = Person(o.optString("username"), o.optString("name"), o.optBoolean("online"))
    }
}

/** A challenge a friend sent to your @username. */
data class Invite(val id: String, val code: String, val clock: Clock?, val seat: String, val at: Long, val from: Person)

/** What the lobby says: still waiting, or a game. */
data class LobbyReply(val seekId: String?, val token: String?, val match: Ticket?, val rating: Int?)

/** The game server over HTTPS, as play/PROTOCOL.md describes it. */
object PlayServer {
    var base = PLAY_SERVER

    /** Your Vault portrait goes with your name, by its name only; a photo of your own never leaves the phone. */
    private fun JSONObject.withPortrait(): JSONObject = apply { com.chessgamekiller.app.you.Portraits.serverName?.let { put("portrait", it) } }

    suspend fun create(name: String, side: String, clock: Clock?, days: Int?, player: String): Ticket {
        val body = JSONObject().put("name", name).put("side", side)
            .put("clock", if (days == null && clock != null) clock.json() else JSONObject.NULL)
            .put("look", "classic").put("player", player).withPortrait()
        if (days != null) body.put("days", days)
        val o = send("POST", "api/games", body)
        return Ticket(o.getString("code"), o.getString("seat"), o.getString("token"), o.optJSONObject("game")?.let(GameState::from))
    }

    /** A game as it stands. The chat comes only with a seat's token (PROTOCOL.md): send the one this phone holds. */
    suspend fun game(code: String, token: String? = null): GameState =
        GameState.from(send("GET", "api/games/$code", token = token).getJSONObject("game"))

    suspend fun join(code: String, name: String, player: String, token: String? = null): Ticket {
        val o = send("POST", "api/games/$code/join", JSONObject().put("name", name).put("player", player).withPortrait(), token)
        return Ticket(code.uppercase(), o.getString("seat"), o.getString("token"), o.optJSONObject("game")?.let(GameState::from))
    }

    suspend fun move(code: String, uci: String, ply: Int, token: String): GameState =
        GameState.from(send("POST", "api/games/$code/move", JSONObject().put("uci", uci).put("ply", ply), token).getJSONObject("game"))

    suspend fun act(code: String, type: String, token: String, text: String? = null): GameState {
        val body = JSONObject().put("type", type)
        if (text != null) body.put("text", text)
        return GameState.from(send("POST", "api/games/$code/action", body, token).getJSONObject("game"))
    }

    // Play online: the lobby.

    suspend fun lobby(): List<Seek> {
        val o = send("GET", "api/lobby?untimed=1&daily=1")
        val a = o.optJSONArray("players") ?: return emptyList()
        return (0 until a.length()).mapNotNull { i ->
            a.optJSONObject(i)?.let {
                Seek(it.optString("id"), it.optString("name"), it.optInt("rating", 1200), it.optBoolean("provisional"),
                    Clock.from(it.optJSONObject("clock")), it.optIntOrNull("days"), it.optLong("waitingFor"))
            }
        }
    }

    suspend fun rating(player: String): Int? =
        send("POST", "api/lobby/me", JSONObject().put("player", player)).optJSONObject("you")?.optInt("rating")

    suspend fun seek(name: String, clock: Clock?, days: Int?, player: String): LobbyReply {
        val body = JSONObject().put("name", name)
            .put("clock", if (days == null && clock != null) clock.json() else JSONObject.NULL)
            .put("look", "classic").put("player", player).withPortrait()
        if (days != null) body.put("days", days)
        return lobbyReply(send("POST", "api/lobby/seeks", body))
    }

    suspend fun checkSeek(id: String, token: String) = lobbyReply(send("POST", "api/lobby/seeks/$id", JSONObject(), token))
    suspend fun cancelSeek(id: String, token: String) = lobbyReply(send("POST", "api/lobby/seeks/$id/cancel", JSONObject(), token))
    suspend fun takeSeek(id: String, name: String, player: String) =
        lobbyReply(send("POST", "api/lobby/seeks/$id/play", JSONObject().put("name", name).put("look", "classic").put("player", player).withPortrait()))

    private fun lobbyReply(o: JSONObject): LobbyReply {
        val match = o.optJSONObject("match")?.let {
            Ticket(it.getString("code"), it.getString("seat"), it.getString("token"), it.optJSONObject("game")?.let(GameState::from))
        }
        return LobbyReply(o.optJSONObject("seek")?.optStringOrNull("id"), o.optStringOrNull("token"), match, o.optJSONObject("you")?.optInt("rating"))
    }

    // Friends by @username.

    suspend fun friends(part: String, body: JSONObject): JSONObject = send("POST", "api/friends/$part", body)

    // MARK: Requests

    private suspend fun send(method: String, path: String, body: JSONObject? = null, token: String? = null, retried: Boolean = false): JSONObject =
        withContext(Dispatchers.IO) {
            val connection = (URL("$base/$path").openConnection() as HttpURLConnection).apply {
                requestMethod = method
                connectTimeout = 15_000
                readTimeout = 15_000
                setRequestProperty("Accept", "application/json")
                com.chessgamekiller.app.AppCheck.stamp(this)
                if (token != null) setRequestProperty("Authorization", "Bearer $token")
                if (body != null) {
                    doOutput = true
                    setRequestProperty("Content-Type", "application/json")
                }
            }
            try {
                if (body != null) connection.outputStream.use { it.write(body.toString().toByteArray()) }
                val status = connection.responseCode
                val text = (if (status in 200..299) connection.inputStream else connection.errorStream)
                    ?.bufferedReader()?.use { it.readText() } ?: ""
                if (status in 200..299) return@withContext JSONObject(text.ifBlank { "{}" })
                // Too much at once: wait as long as the server asks, when that's short, and try once more.
                if (status == 429 && !retried) {
                    val wait = connection.getHeaderField("Retry-After")?.trim()?.toDoubleOrNull() ?: 1.0
                    if (wait <= 10) {
                        delay((wait.coerceAtLeast(0.25) * 1000).toLong())
                        return@withContext send(method, path, body, token, true)
                    }
                }
                val error = runCatching { JSONObject(text) }.getOrNull()
                throw PlayError(
                    status,
                    error?.optString("error") ?: "http_$status",
                    error?.optStringOrNull("message") ?: "Something went wrong. Try again.",
                    error?.optJSONObject("game")?.let(GameState::from),
                )
            } catch (e: IOException) {
                throw PlayError(0, "unreachable", "Can't reach the game server. Check your connection.")
            } finally {
                connection.disconnect()
            }
        }
}

internal fun JSONObject.optStringOrNull(key: String): String? = if (isNull(key) || !has(key)) null else optString(key)
internal fun JSONObject.optLongOrNull(key: String): Long? = if (isNull(key) || !has(key)) null else optLong(key)
internal fun JSONObject.optIntOrNull(key: String): Int? = if (isNull(key) || !has(key)) null else optInt(key)
internal fun JSONArray?.strings(): List<String> = this?.let { a -> (0 until a.length()).map { a.optString(it) } } ?: emptyList()
