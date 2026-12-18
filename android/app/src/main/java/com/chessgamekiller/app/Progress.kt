package com.chessgamekiller.app

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.chessgamekiller.app.game.Rival
import java.time.LocalDate
import kotlin.math.pow
import kotlin.math.roundToInt

/** Light, dark, or as the phone is. */
enum class Appearance(val label: String) { SYSTEM("Automatic"), LIGHT("Light"), DARK("Dark") }

/** Which side you take against a rival. */
enum class SideChoice(val label: String) { WHITE("White"), BLACK("Black"), RANDOM("Either") }

/**
 * What the app remembers on this phone: your settings, your rating, the rivals you've beaten and
 * your streak. Home's numbers (Rating, Wins, Streak) read from here.
 */
object Progress {
    private lateinit var prefs: SharedPreferences

    var appearance by mutableStateOf(Appearance.SYSTEM)
        private set
    var soundsOn by mutableStateOf(true)
        private set
    var musicOn by mutableStateOf(true)
        private set
    var side by mutableStateOf(SideChoice.WHITE)
        private set
    /** Each rival's theme under the game, as the iPhone's Settings > Sound & feel > Rival themes. */
    var themesOn by mutableStateOf(true)
        private set
    /** Asks before a move is sent in games against people (the iPhone's Settings > Board > Confirm moves). */
    var confirmMoves by mutableStateOf(true)
        private set
    /** The tilted 3D board (the iPhone's default), or the flat one. */
    var tilted by mutableStateOf(true)
        private set
    /** The tilted board's pieces, as the iPhone's Settings > Pieces. */
    var pieceSet by mutableStateOf(com.chessgamekiller.app.ui.PieceSet.STONE)
        private set
    /** The intro film plays once, after the first opening. */
    var introSeen by mutableStateOf(false)
        private set
    /** The rooms whose film has played, so it plays only the first time. */
    var roomFilmsSeen by mutableStateOf<Set<String>>(emptySet())
        private set
    /** Nil until your first finished game: Home shows "New". */
    var rating by mutableStateOf<Int?>(null); private set
    var games by mutableIntStateOf(0)
        private set
    var wins by mutableIntStateOf(0)
        private set
    var streak by mutableIntStateOf(0)
        private set
    var beaten by mutableStateOf<Set<String>>(emptySet()); private set
    // You > Settings switches the iPhone has (Views/SettingsSheet.swift), each kept under its own key.
    /** The letters and numbers along the flat board's edge. */
    var coordinatesOn by mutableStateOf(true)
        private set
    /** Each of your moves is rated, from Best to Blunder. */
    var moveGrades by mutableStateOf(true)
        private set
    /** Leo's picks are ready each time the coach opens. Off, they wait until asked for. */
    var moveHints by mutableStateOf(false)
        private set
    /** The coach lists a second choice too. */
    var runnerUp by mutableStateOf(true)
        private set
    /** Rivals talk to you during the game. */
    var banterOn by mutableStateOf(true)
        private set
    /** A light tap under the finger on moves and on the coach. */
    var hapticsOn by mutableStateOf(true)
        private set
    /** Leo reads lessons and answers aloud. The words always show. */
    var coachVoice by mutableStateOf(true)
        private set
    /** The first run's four pages have been seen (or skipped). */
    var welcomeSeen by mutableStateOf(false)
        private set
    /** The welcome's answer to "How much chess have you played?", by its name; null until answered. */
    var experience by mutableStateOf<String?>(null)
        private set
    /** The rival the welcome picked to start against, until someone is beaten. */
    var firstRival by mutableStateOf<Rival?>(null)
        private set
    /** Blunder Shield: the most safe picks in a row, ever. */
    var shieldBest by mutableIntStateOf(0)
        private set

    fun load(context: Context) {
        if (::prefs.isInitialized) return
        prefs = context.getSharedPreferences("progress", Context.MODE_PRIVATE)
        // Dark until you choose, as on the iPhone. The tap tests start on the phone's own setting.
        appearance = runCatching { Appearance.valueOf(prefs.getString("appearance", null)!!) }
            .getOrDefault(if (com.chessgamekiller.app.show.UnderTest.on) Appearance.SYSTEM else Appearance.DARK)
        soundsOn = prefs.getBoolean("sounds", true)
        musicOn = prefs.getBoolean("music", true)
        side = runCatching { SideChoice.valueOf(prefs.getString("side", null)!!) }.getOrDefault(SideChoice.WHITE)
        themesOn = prefs.getBoolean("rivalThemes", true)
        tilted = prefs.getBoolean("tilted", true)
        confirmMoves = prefs.getBoolean("confirmMoves", true)
        pieceSet = runCatching { com.chessgamekiller.app.ui.PieceSet.valueOf(prefs.getString("pieceSet", null)!!) }.getOrDefault(com.chessgamekiller.app.ui.PieceSet.STONE)
        introSeen = prefs.getBoolean("introSeen", false)
        welcomeSeen = prefs.getBoolean("welcomeSeen", false)
        experience = prefs.getString("experience", null)
        firstRival = prefs.getString("firstRival", null)?.let { name -> Rival.entries.firstOrNull { it.name == name } }
        coordinatesOn = prefs.getBoolean("coordinates", true)
        moveGrades = prefs.getBoolean("moveGrades", true)
        moveHints = prefs.getBoolean("moveHints", false)
        runnerUp = prefs.getBoolean("runnerUp", true)
        banterOn = prefs.getBoolean("banter", true)
        hapticsOn = prefs.getBoolean("haptics", true)
        coachVoice = prefs.getBoolean("coachVoice", true)
        roomFilmsSeen = prefs.getStringSet("roomFilms", emptySet())!!.toSet()
        rating = prefs.getInt("rating", 0).takeIf { it > 0 }
        games = prefs.getInt("games", 0)
        wins = prefs.getInt("wins", 0)
        beaten = prefs.getStringSet("beaten", emptySet())!!.toSet()
        bestRating = maxOf(prefs.getInt("bestRating", 0), rating ?: 0)
        shieldBest = prefs.getInt("shieldBest", 0)
        streak = liveStreak()
        loadTrophies()
    }

    // MARK: The Trophy Hall

    /** Wins in a row right now, and the longest run ever. */
    var winRun by mutableIntStateOf(0)
        private set
    var longestRun by mutableIntStateOf(0)
        private set
    /** The best accuracy of any finished game. */
    var bestAccuracy by mutableStateOf<Int?>(null)
        private set
    /** The day each rival was first beaten, and in how many moves: cut into the stand under his bust. */
    var firstWins by mutableStateOf<Map<String, Win>>(emptyMap())
        private set
    /** Your best wins: the strongest rivals first, then the cleanest games. */
    var bestWins by mutableStateOf<List<Win>>(emptyList())
        private set

    /** For the tests and the store pictures: the hall with busts earned, kept in memory only. */
    fun poseTrophies(beaten: Set<String>, firsts: Map<String, Win>, best: List<Win>) {
        this.beaten = beaten
        firstWins = firsts
        bestWins = best
    }

    private fun loadTrophies() {
        prefs.readOrSetAside("trophies", "{}") { text ->
            val o = org.json.JSONObject(text)
            winRun = o.optInt("run", 0)
            longestRun = o.optInt("longest", 0)
            bestAccuracy = o.optInt("accuracy", -1).takeIf { it >= 0 }
            val first = o.optJSONObject("first")
            firstWins = first?.keys()?.asSequence()?.mapNotNull { key -> Win.from(first.optJSONArray(key))?.let { key to it } }?.toMap() ?: emptyMap()
            val wins = o.optJSONArray("wins")
            bestWins = (0 until (wins?.length() ?: 0)).mapNotNull { Win.from(wins!!.optJSONArray(it)) }
        }
    }

    /**
     * A finished game, for the Trophy Hall: [won] is null for a draw, [moves] counts both sides'
     * moves, [accuracy] is the game's number when the engine read it. A win with [helped] (a hint
     * was played) is not his first defeat: the day under his bust waits for a win without one.
     */
    fun noteGame(rival: Rival, won: Boolean?, moves: Int, accuracy: Int?, helped: Boolean = false) {
        if (!::prefs.isInitialized) return
        winRun = if (won == true) winRun + 1 else 0
        longestRun = maxOf(longestRun, winRun)
        if (accuracy != null && moves >= 10) bestAccuracy = maxOf(bestAccuracy ?: 0, accuracy)
        if (won == true) {
            val win = Win(rival.name, LocalDate.now().toEpochDay(), (moves + 1) / 2, accuracy)
            if (FairPlay.beats(1.0, helped) && rival.name !in firstWins) firstWins = firstWins + (rival.name to win)
            bestWins = (bestWins + win)
                .sortedWith(compareByDescending<Win> { w -> Rival.entries.firstOrNull { it.name == w.rival }?.strength ?: 0 }.thenByDescending { it.accuracy ?: 0 }.thenByDescending { it.day })
                .take(3)
        }
        val o = org.json.JSONObject().put("run", winRun).put("longest", longestRun).put("accuracy", bestAccuracy ?: -1)
        o.put("first", org.json.JSONObject().apply { firstWins.forEach { (k, v) -> put(k, v.json()) } })
        o.put("wins", org.json.JSONArray().apply { bestWins.forEach { put(it.json()) } })
        prefs.edit().putString("trophies", o.toString()).apply()
    }

    fun noteShield(run: Int) {
        if (run <= shieldBest) return
        shieldBest = run
        if (::prefs.isInitialized) prefs.edit().putInt("shieldBest", run).apply()
    }

    fun chooseAppearance(value: Appearance) { appearance = value; prefs.edit().putString("appearance", value.name).apply() }
    fun chooseSounds(on: Boolean) { soundsOn = on; prefs.edit().putBoolean("sounds", on).apply() }
    fun chooseMusic(on: Boolean) { musicOn = on; prefs.edit().putBoolean("music", on).apply() }
    fun chooseSide(value: SideChoice) { side = value; prefs.edit().putString("side", value.name).apply() }
    fun chooseThemes(on: Boolean) { themesOn = on; prefs.edit().putBoolean("rivalThemes", on).apply() }
    fun chooseConfirmMoves(on: Boolean) { confirmMoves = on; prefs.edit().putBoolean("confirmMoves", on).apply() }
    fun chooseTilted(on: Boolean) { tilted = on; prefs.edit().putBoolean("tilted", on).apply() }
    fun choosePieceSet(value: com.chessgamekiller.app.ui.PieceSet) { pieceSet = value; prefs.edit().putString("pieceSet", value.name).apply() }
    fun chooseCoordinates(on: Boolean) { coordinatesOn = on; prefs.edit().putBoolean("coordinates", on).apply() }
    fun chooseMoveGrades(on: Boolean) { moveGrades = on; prefs.edit().putBoolean("moveGrades", on).apply() }
    fun chooseMoveHints(on: Boolean) { moveHints = on; prefs.edit().putBoolean("moveHints", on).apply() }
    fun chooseRunnerUp(on: Boolean) { runnerUp = on; prefs.edit().putBoolean("runnerUp", on).apply() }
    fun chooseBanter(on: Boolean) { banterOn = on; prefs.edit().putBoolean("banter", on).apply() }
    fun chooseHaptics(on: Boolean) { hapticsOn = on; prefs.edit().putBoolean("haptics", on).apply() }
    fun chooseCoachVoice(on: Boolean) { coachVoice = on; prefs.edit().putBoolean("coachVoice", on).apply() }
    fun markWelcomeSeen() { welcomeSeen = true; prefs.edit().putBoolean("welcomeSeen", true).apply() }

    /**
     * The welcome's answer: the first rival, hints for a beginner, and where the rating starts
     * (the iPhone's WelcomeChoice.apply). The rating only moves while no game has been played.
     */
    fun startFrom(answer: String, rival: Rival, startingRating: Int, hints: Boolean) {
        experience = answer; firstRival = rival; moveHints = hints
        val edit = prefs.edit().putString("experience", answer).putString("firstRival", rival.name).putBoolean("moveHints", hints)
        if (games == 0) {
            rating = startingRating; bestRating = startingRating
            edit.putInt("rating", startingRating).putInt("bestRating", startingRating)
        }
        edit.apply()
    }

    fun markIntroSeen() { introSeen = true; prefs.edit().putBoolean("introSeen", true).apply() }
    fun markRoomFilmSeen(room: String) { roomFilmsSeen = roomFilmsSeen + room; prefs.edit().putStringSet("roomFilms", roomFilmsSeen).apply() }

    /** The best rating you have reached: a rival opens once it reaches theirs. */
    var bestRating by mutableIntStateOf(0)
        private set

    /** The rival up next: the first open one not yet beaten, never back to the Apprentice once you have climbed. */
    val upNext: Rival get() {
        val allOpen = com.chessgamekiller.app.premium.Premium.isPremium
        // Until someone is beaten, the rival the welcome picked comes first.
        firstRival?.takeIf { beaten.isEmpty() && (allOpen || Rival.open(it, beaten, bestRating)) }?.let { return it }
        // After that the climb goes on from where it started, as on the iPhone.
        return Rival.current(beaten, bestRating, allOpen = allOpen, start = firstRival)
    }

    /**
     * A finished game: [score] is 1 for a win, 0.5 for a draw, 0 for a loss. The rating moves
     * like Elo against the rival's strength, starting from 1200. A win with [helped] (a hint was
     * played in it) raises the rating half as far and does not beat the rival, so the next one
     * stays shut until he is beaten without it (the iPhone's SavedGame.helped).
     */
    fun record(rival: Rival, score: Double, helped: Boolean = false) {
        rating = FairPlay.ratingAfter(rating ?: 1200, rival.strength, score, games, helped)
        games += 1
        bestRating = maxOf(bestRating, rating!!)
        if (score >= 1.0) wins += 1
        if (FairPlay.beats(score, helped)) beaten = beaten + rival.name
        prefs.edit()
            .putInt("rating", rating!!).putInt("games", games).putInt("wins", wins)
            .putStringSet("beaten", beaten).putInt("bestRating", bestRating)
            .apply()
        markActiveDay()
    }

    /** A game, a lesson, a session or Today's Move keeps the streak: one run of days for the whole app. */
    fun markActiveDay() {
        if (!::prefs.isInitialized) return
        val today = LocalDate.now().toEpochDay()
        val last = prefs.getLong("lastDay", -1)
        val run = prefs.getInt("run", 0)
        val newRun = when (today - last) { 0L -> run.coerceAtLeast(1); 1L -> run + 1; else -> 1 }
        prefs.edit().putLong("lastDay", today).putInt("run", newRun).apply()
        streak = newRun
    }

    /** The run of days in a row with a game, or 0 once a day has been missed. */
    private fun liveStreak(): Int {
        val last = prefs.getLong("lastDay", -1)
        if (last < 0) return 0
        return if (LocalDate.now().toEpochDay() - last <= 1) prefs.getInt("run", 0) else 0
    }
}

/**
 * What a game against a rival is worth, as on the iPhone (Home/HomeModel.swift, SavedGame.helped):
 * a win in which a hint was played counts for half the rating and does not beat the rival.
 */
object FairPlay {
    /** The line the scoreboard adds, gently, to a win with a hint in it. */
    const val HELPED_LINE = "Won with help: half rating."

    /**
     * The rating after one finished game. [score] is 1, 0.5 or 0; [gamesBefore] is how many were
     * played before it (the first ten move the rating faster). Only a win is halved by [helped]:
     * a loss or a draw with hints costs what it always did.
     */
    fun ratingAfter(now: Int, strength: Int, score: Double, gamesBefore: Int, helped: Boolean): Int {
        val expected = 1.0 / (1.0 + 10.0.pow((strength - now) / 400.0))
        val k = if (gamesBefore < 10) 40 else 24
        val change = k * (score - expected)
        val counted = if (helped && score >= 1.0) change / 2 else change
        return (now + counted).roundToInt().coerceIn(100, 3200)
    }

    /** Whether the game beats the rival: a win, and without a hint played. */
    fun beats(score: Double, helped: Boolean): Boolean = score >= 1.0 && !helped
}

/** A win against a rival, kept for the Trophy Hall: who, the day, how many moves, how clean. */
data class Win(val rival: String, val day: Long, val moves: Int, val accuracy: Int?) {
    fun json(): org.json.JSONArray = org.json.JSONArray().put(rival).put(day).put(moves).put(accuracy ?: -1)

    /** "Dec 14". */
    val dayText: String get() = runCatching {
        LocalDate.ofEpochDay(day).format(java.time.format.DateTimeFormatter.ofPattern("MMM d", java.util.Locale.US))
    }.getOrDefault("")

    companion object {
        fun from(a: org.json.JSONArray?): Win? {
            if (a == null || a.length() < 4) return null
            return Win(a.optString(0), a.optLong(1), a.optInt(2), a.optInt(3, -1).takeIf { it >= 0 })
        }
    }
}
