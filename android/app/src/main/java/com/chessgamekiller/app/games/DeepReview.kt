package com.chessgamekiller.app.games

import android.content.Context
import android.media.MediaPlayer
import java.util.Base64
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.chessgamekiller.app.AppCheck
import com.chessgamekiller.app.Progress
import com.chessgamekiller.chess.Position
import kotlinx.coroutines.CancellableContinuation
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import kotlin.coroutines.resume
import kotlin.math.roundToInt

/**
 * The coach's deep review (Rewind/DeepReview.swift): once a game is over, Leo talks through all of
 * it, once, the way a coach at the board would. The phone's Stockfish already graded the game; the
 * server (coach/, POST /review) has Claude tell its story from those grades and reads it aloud in
 * parts, so the board can follow his words.
 */
data class DeepReview(val coach: String, val parts: List<DeepReviewPart>) {
    /** The review's chapters, in order: parts next to each other can share a label. */
    val chapters: List<String> get() = parts.fold(emptyList<String>()) { names, part -> if (names.lastOrNull() != part.label) names + part.label else names }

    fun json(): JSONObject = JSONObject().put("coach", coach).put("parts", JSONArray().apply {
        parts.forEach { put(JSONObject().put("label", it.label).put("kind", it.kind).put("ply", it.ply ?: JSONObject.NULL).put("text", it.text)) }
    })

    companion object {
        fun from(o: JSONObject): DeepReview? {
            val a = o.optJSONArray("parts") ?: return null
            val parts = (0 until a.length()).mapNotNull { i ->
                val p = a.optJSONObject(i) ?: return@mapNotNull null
                val text = p.optString("text").takeIf { it.isNotBlank() } ?: return@mapNotNull null
                // A kind this app doesn't know is read as a plain moment, so a newer server never breaks an older app.
                val kind = p.optString("kind").takeIf { it in DeepReviewPart.KINDS } ?: "moment"
                DeepReviewPart(p.optString("label"), kind, if (p.isNull("ply") || !p.has("ply")) null else p.optInt("ply"), text)
            }
            if (parts.isEmpty()) return null
            return DeepReview(o.optString("coach", "leo").ifEmpty { "leo" }, parts)
        }
    }
}

/** One part of the review: a few sentences, about one move at most. */
data class DeepReviewPart(
    /** The chapter's name, like "The pawn on d4". */
    val label: String,
    /** intro, praise, mistake, moment or habit. */
    val kind: String,
    /** The move the part is about, counted from 1 (White's first move). Null: about no one move. */
    val ply: Int?,
    val text: String,
) {
    val wordCount: Int get() = text.split(Regex("\\s+")).count { it.isNotEmpty() }

    /** How long the words stay up when nothing is read aloud. */
    val readingMs: Long get() = (maxOf(3.0, wordCount / 2.8) * 1000).toLong()

    /** Where the board stands for this part: before a mistake, so the better move can be shown; after any other move. */
    fun boardPly(game: SavedGame): Int? {
        val at = ply ?: return null
        if (at < 1 || at > game.moves.size) return null
        return if (kind == "mistake") at - 1 else at
    }

    companion object {
        val KINDS = setOf("intro", "praise", "mistake", "moment", "habit")
    }
}

/** POST /review: the game with the grades the phone already has (coach/PROTOCOL.md). */
object DeepReviewRequest {
    /** The fewest plies and graded moves a game needs for there to be a story to tell. */
    const val FEWEST_PLIES = 16
    const val FEWEST_GRADED = 5

    /** Whether this game can be reviewed: finished, your own, and long enough. */
    fun offered(game: SavedGame): Boolean =
        game.result != GameResult.UNFINISHED && game.isPlayersOwn && game.moves.size >= FEWEST_PLIES &&
            game.positions.size == game.moves.size + 1 && game.playerMoments.size >= FEWEST_GRADED

    /** Null for a game that can't be reviewed. */
    fun body(game: SavedGame, voice: Boolean): JSONObject? {
        if (!offered(game)) return null
        val rival = game.theRival
        val o = JSONObject()
            .put("v", 1)
            .put("player", if (game.playerIsWhite) "white" else "black")
            .put("result", game.result.name.lowercase())
            .put("moves", JSONArray(game.moves))
            .put("voice", voice)
        // A person's name stays on the phone: only a rival is named.
        if (rival != null && !game.isImported) o.put("rival", rival.title)
        (game.opponentRating ?: rival?.strength)?.let { o.put("rivalRating", it) }
        game.positions.firstOrNull()?.takeIf { it != Position.start().fen }?.let { o.put("start", it) }
        o.put("graded", JSONArray().apply {
            for (m in game.playerMoments) {
                val line = LineExplorer.steps(m.bestLine.ifEmpty { listOfNotNull(m.bestUci) }, m.fenBefore, 0, 6).map { it.san }
                val g = JSONObject()
                    .put("ply", m.ply).put("grade", wire(m))
                    .put("before", (m.before * 1000).roundToInt() / 1000.0).put("after", (m.after * 1000).roundToInt() / 1000.0)
                if (m.best != null) {
                    g.put("best", m.best)
                    if (line.isNotEmpty()) g.put("line", JSONArray(line))
                }
                put(g)
            }
        })
        return o
    }

    /** The grade as the iPhone names it on the wire. */
    private fun wire(m: SavedMoment): String = m.grade.name.lowercase()
}

/** One line of the review's stream: the words first, then each part's voice in any order, then done. */
sealed interface DeepReviewEvent {
    data class Review(val review: DeepReview) : DeepReviewEvent
    /** A part read aloud as an MP3, or null when the server has no voice for it. */
    class Voice(val part: Int, val mp3: ByteArray?) : DeepReviewEvent
    data object Done : DeepReviewEvent
    /** The server's error code, like "upstream". The stream ends with it. */
    data class Failed(val code: String) : DeepReviewEvent

    companion object {
        /** Reads one line of the stream. Null for a blank line or a kind of line this app doesn't know. */
        fun decode(line: String): DeepReviewEvent? {
            val text = line.trim()
            if (text.isEmpty()) return null
            val o = runCatching { JSONObject(text) }.getOrNull() ?: return null
            return when (o.optString("type")) {
                "review" -> DeepReview.from(o)?.let { Review(it) } ?: Failed("internal")
                "voice" -> {
                    val part = if (o.has("part")) o.optInt("part", -1) else -1
                    if (part < 0) return null
                    val audio = if (o.isNull("audio")) null else o.optString("audio").takeIf { it.isNotEmpty() }
                    Voice(part, audio?.let { runCatching { Base64.getMimeDecoder().decode(it) }.getOrNull() }?.takeIf { it.isNotEmpty() })
                }
                "done" -> Done
                "error" -> Failed(o.optString("error").ifEmpty { "internal" })
                else -> null
            }
        }
    }
}

/** Reviews already heard, kept on this phone with their recordings, so hearing one again is instant and free. */
object DeepReviews {
    private var folder: File? = null

    /** As many reviews as are kept; the oldest go first. About 1.5 MB each. */
    const val LIMIT = 30

    fun start(context: Context) {
        if (folder == null) folder = File(context.applicationContext.filesDir, "DeepReviews")
    }

    /** For tests: keep nothing (null) or keep in [dir]. */
    fun pose(dir: File?) { folder = dir }

    private fun folder(game: String): File? = folder?.let { File(it, game.replace(Regex("[^A-Za-z0-9-]"), "_")) }

    fun has(game: String): Boolean = folder(game)?.let { File(it, "review.json").exists() } == true

    fun review(game: String): DeepReview? = runCatching {
        folder(game)?.let { DeepReview.from(JSONObject(File(it, "review.json").readText())) }
    }.getOrNull()

    /** A part's recording, when it was kept. */
    fun voice(part: Int, game: String): File? = folder(game)?.let { File(it, "part-$part.mp3") }?.takeIf { it.exists() && it.length() > 0 }

    /** Keeps a new review, replacing any earlier one of this game and its recordings. */
    fun save(review: DeepReview, game: String) {
        val dir = folder(game) ?: return
        runCatching {
            dir.deleteRecursively()
            dir.mkdirs()
            File(dir, "review.json").writeText(review.json().toString())
        }
        prune(dir)
    }

    fun saveVoice(mp3: ByteArray, part: Int, game: String): File? {
        val dir = folder(game)?.takeIf { it.exists() } ?: return null
        return runCatching { File(dir, "part-$part.mp3").also { it.writeBytes(mp3) } }.getOrNull()
    }

    fun delete(game: String) { runCatching { folder(game)?.deleteRecursively() } }

    /** Drops the oldest reviews past the limit. */
    private fun prune(keeping: File) {
        val kept = folder?.listFiles()?.filter { it.isDirectory } ?: return
        if (kept.size <= LIMIT) return
        kept.filter { it != keeping }.sortedBy { it.lastModified() }.take(kept.size - LIMIT).forEach { runCatching { it.deleteRecursively() } }
    }
}

/** Where a deep review comes from: the coach's server, or a stand-in for the tests. */
fun interface DeepReviewTransport {
    fun review(body: JSONObject): Flow<DeepReviewEvent>
}

/** The coach's server over HTTPS: one POST /review, then lines (review, a voice line per part, done) as they arrive. */
class DeepReviewServer(private val baseUrl: String = "https://coach.chess-game-killer.workers.dev") : DeepReviewTransport {
    override fun review(body: JSONObject): Flow<DeepReviewEvent> = flow {
        // Asked once more only when the server didn't know this phone's pass.
        if (!ask(body) { emit(it) }) ask(body, retried = true) { emit(it) }
    }.flowOn(Dispatchers.IO)

    /** One request. False when it was refused for a stale pass and is worth sending again. */
    private suspend fun ask(body: JSONObject, retried: Boolean = false, emit: suspend (DeepReviewEvent) -> Unit): Boolean {
        val connection = (URL("$baseUrl/review").openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            doOutput = true
            connectTimeout = 15_000
            // Nothing arrives while Claude writes, so the wait between bytes is the long one.
            readTimeout = 70_000
            setRequestProperty("Content-Type", "application/json")
            setRequestProperty("Accept", "application/x-ndjson")
        }
        try {
            AppCheck.sign(connection, baseUrl)
            connection.outputStream.use { it.write(body.toString().toByteArray()) }
            val status = connection.responseCode
            val stale = AppCheck.shouldRetry(connection, baseUrl, status)
            if (status != 200) {
                if (stale && !retried) return false
                // Refused before the stream started: a small JSON body names the error.
                val text = runCatching { connection.errorStream?.bufferedReader()?.use { it.readText() } }.getOrNull().orEmpty()
                val code = runCatching { JSONObject(text).optString("error") }.getOrNull().orEmpty()
                emit(DeepReviewEvent.Failed(code.ifEmpty { if (status == 429) "rate_limited" else "internal" }))
                return true
            }
            connection.inputStream.bufferedReader().use { reader ->
                while (true) {
                    val line = reader.readLine() ?: break
                    val event = DeepReviewEvent.decode(line) ?: continue
                    emit(event)
                    if (event is DeepReviewEvent.Done || event is DeepReviewEvent.Failed) break
                }
            }
            return true
        } finally {
            connection.disconnect()
        }
    }

    companion object {
        /** What the app uses; the tap tests put a stand-in here. */
        var live: DeepReviewTransport = DeepReviewServer()
    }
}

/**
 * Plays a deep review (Rewind/DeepReviewPlayer.swift): asks for it, or takes the one kept with the
 * game, then reads it part by part. [index] is the part being read; the screen moves the board to it.
 */
class DeepReviewPlayer(
    val game: SavedGame,
    private val scope: CoroutineScope,
    private val context: Context,
    private val transport: DeepReviewTransport = DeepReviewServer.live,
    private val onNewReview: () -> Unit = {},
) {
    enum class Phase { LOADING, PLAYING, PAUSED, FINISHED, FAILED }

    var phase by mutableStateOf(Phase.LOADING); private set
    var problem by mutableStateOf<String?>(null); private set
    var review by mutableStateOf<DeepReview?>(null); private set
    var index by mutableIntStateOf(0); private set
    /** The words are up but the part's recording hasn't arrived. */
    var waitingForVoice by mutableStateOf(false); private set

    private val voices = HashMap<Int, File>()
    private val voiceless = HashSet<Int>()
    private var streamEnded = false
    private var loading: Job? = null
    private var reading: Job? = null
    private var player: MediaPlayer? = null

    val part: DeepReviewPart? get() = review?.parts?.getOrNull(index)
    val partCount: Int get() = review?.parts?.size ?: 0

    fun start() {
        stopEverything()
        index = 0
        problem = null
        DeepReviews.review(game.id)?.let { kept ->
            review = kept
            streamEnded = true
            phase = Phase.PLAYING
            read(0)
            return
        }
        review = null
        voices.clear(); voiceless.clear()
        streamEnded = false
        phase = Phase.LOADING
        val body = DeepReviewRequest.body(game, voice = Progress.soundsOn)
        if (body == null) {
            fail("This game is too short for Leo to review.")
            return
        }
        loading = scope.launch {
            val finished = runCatching {
                withTimeoutOrNull(100_000) { transport.review(body).collect { take(it) }; true }
            }
            if (!isActive) return@launch
            streamEnded = true
            if (review == null && phase == Phase.LOADING) {
                fail(when {
                    finished.isFailure -> "Leo needs the internet to review your game."
                    finished.getOrNull() == null -> problem("timeout")
                    else -> problem("internal")
                })
            }
        }
    }

    fun pause() {
        if (phase != Phase.PLAYING) return
        stopReading()
        phase = Phase.PAUSED
    }

    fun resume() {
        if (review == null || (phase != Phase.PAUSED && phase != Phase.FINISHED)) return
        if (phase == Phase.FINISHED) index = 0
        phase = Phase.PLAYING
        read(index)
    }

    fun go(to: Int) {
        val all = review ?: return
        if (to !in all.parts.indices) return
        when (phase) {
            Phase.PLAYING -> read(to)
            Phase.PAUSED, Phase.FINISHED -> { index = to; phase = Phase.PAUSED }
            else -> {}
        }
    }

    fun close() = stopEverything()

    private fun fail(why: String) { problem = why; phase = Phase.FAILED }

    private fun take(event: DeepReviewEvent) {
        when (event) {
            is DeepReviewEvent.Review -> {
                if (review != null) return
                review = event.review
                DeepReviews.save(event.review, game.id)
                onNewReview()
                index = 0
                phase = Phase.PLAYING
                read(0)
            }
            is DeepReviewEvent.Voice -> {
                val mp3 = event.mp3
                val file = mp3?.let { DeepReviews.saveVoice(it, event.part, game.id) ?: cached(it, event.part) }
                if (file != null) voices[event.part] = file else voiceless += event.part
            }
            DeepReviewEvent.Done -> streamEnded = true
            is DeepReviewEvent.Failed -> {
                streamEnded = true
                if (review == null && phase == Phase.LOADING) fail(problem(event.code))
            }
        }
    }

    /** A recording kept only for this hearing, when reviews aren't being kept. */
    private fun cached(mp3: ByteArray, part: Int): File? =
        runCatching { File(context.cacheDir, "review-part-$part.mp3").also { it.writeBytes(mp3) } }.getOrNull()

    private fun read(from: Int) {
        stopReading()
        index = from
        reading = scope.launch {
            var at = from
            while (isActive) {
                val all = review ?: break
                if (at >= all.parts.size) break
                index = at
                val part = all.parts[at]
                val recording = recording(at)
                if (!isActive) return@launch
                val began = System.currentTimeMillis()
                if (recording != null && Progress.soundsOn) play(recording)
                if (!isActive) return@launch
                // Nothing was read aloud: leave the words up long enough to read them.
                if (System.currentTimeMillis() - began < 1000) delay(part.readingMs) else delay(350)
                at += 1
            }
            if (!isActive) return@launch
            reading = null
            phase = Phase.FINISHED
        }
    }

    /** The part's recording: the one that arrived, the one kept, or, after a short wait, none. */
    private suspend fun recording(part: Int): File? {
        val began = System.currentTimeMillis()
        try {
            while (voices[part] == null && part !in voiceless && !streamEnded && System.currentTimeMillis() - began < LONGEST_WAIT_MS) {
                // Said only once the wait is a real one, and never with sound off.
                if (!waitingForVoice && Progress.soundsOn && System.currentTimeMillis() - began > 600) waitingForVoice = true
                delay(120)
            }
        } finally {
            waitingForVoice = false
        }
        return voices[part] ?: DeepReviews.voice(part, game.id)
    }

    private suspend fun play(file: File) = suspendCancellableCoroutine { done: CancellableContinuation<Unit> ->
        val made = runCatching {
            MediaPlayer().apply {
                setDataSource(file.absolutePath)
                setOnCompletionListener { if (done.isActive) done.resume(Unit) }
                setOnErrorListener { _, _, _ -> if (done.isActive) done.resume(Unit); true }
                prepare()
                start()
            }
        }.getOrNull()
        player?.release()
        player = made
        if (made == null && done.isActive) done.resume(Unit)
        done.invokeOnCancellation { runCatching { made?.release() } }
    }

    private fun stopReading() {
        reading?.cancel(); reading = null
        runCatching { player?.release() }; player = null
        waitingForVoice = false
    }

    private fun stopEverything() {
        loading?.cancel(); loading = null
        stopReading()
    }

    companion object {
        /** The longest the words wait for a voice that hasn't come. */
        const val LONGEST_WAIT_MS = 6000L

        /** The server's error code, in Leo's words. */
        fun problem(code: String): String = when (code) {
            "rate_limited" -> "Leo needs a breath. Try again in a minute."
            "daily_limit" -> "Leo has reviewed a lot of games today. He's back tomorrow."
            "timeout" -> "Leo took too long over this one. Try again."
            // An old version, or a limit on this phone or network.
            else -> AppCheck.line(code) ?: "Leo couldn't review this one. Try again."
        }
    }
}
