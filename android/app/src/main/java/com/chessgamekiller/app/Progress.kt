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
        roomFilmsSeen = prefs.getStringSet("roomFilms", emptySet())!!.toSet()
        rating = prefs.getInt("rating", 0).takeIf { it > 0 }
        games = prefs.getInt("games", 0)
        wins = prefs.getInt("wins", 0)
        beaten = prefs.getStringSet("beaten", emptySet())!!.toSet()
        bestRating = maxOf(prefs.getInt("bestRating", 0), rating ?: 0)
        shieldBest = prefs.getInt("shieldBest", 0)
        streak = liveStreak()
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
    fun markIntroSeen() { introSeen = true; prefs.edit().putBoolean("introSeen", true).apply() }
    fun markRoomFilmSeen(room: String) { roomFilmsSeen = roomFilmsSeen + room; prefs.edit().putStringSet("roomFilms", roomFilmsSeen).apply() }

    /** The best rating you have reached: a rival opens once it reaches theirs. */
    var bestRating by mutableIntStateOf(0)
        private set

    /** The rival up next: the first open one not yet beaten, never back to the Apprentice once you have climbed. */
    val upNext: Rival get() = Rival.current(beaten, bestRating, allOpen = com.chessgamekiller.app.premium.Premium.isPremium)

    /**
     * A finished game: [score] is 1 for a win, 0.5 for a draw, 0 for a loss. The rating moves
     * like Elo against the rival's strength, starting from 1200.
     */
    fun record(rival: Rival, score: Double) {
        val now = rating ?: 1200
        val expected = 1.0 / (1.0 + 10.0.pow((rival.strength - now) / 400.0))
        val k = if (games < 10) 40 else 24
        rating = (now + k * (score - expected)).roundToInt().coerceIn(100, 3200)
        games += 1
        bestRating = maxOf(bestRating, rating!!)
        if (score >= 1.0) { wins += 1; beaten = beaten + rival.name }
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
