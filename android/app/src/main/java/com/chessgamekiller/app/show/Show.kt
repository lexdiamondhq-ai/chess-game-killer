package com.chessgamekiller.app.show

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.chessgamekiller.app.ui.Films
import com.chessgamekiller.app.ui.rememberFilm

/**
 * The films that play once over the app, as on the iPhone: Learn's film the first time Learn
 * opens, Chess DNA's the first time it opens, a room's the first time you walk in. The app shows
 * whichever is asked for over everything, and music rests while one plays.
 */
object Show {
    /** The film over the app now, and where it begins its Begin, if it has one. */
    var film by mutableStateOf<String?>(null)
        private set
    /** Something covers the app (the opening, a film): Home's music waits. */
    var covering by mutableStateOf(false)

    private const val PREFS = "films"

    /** Where the film leads once it is over or skipped (the army's film lands on Your army). */
    private var after: (() -> Unit)? = null

    /** Plays [name] over the app unless it has played before, or the app is under test. */
    fun once(context: Context, name: String) {
        if (UnderTest.on || film != null || !Films.has(context, name)) return
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (prefs.getBoolean(name, false)) return
        prefs.edit().putBoolean(name, true).apply()
        after = null
        film = name
    }

    /** Plays [name] again, from a Watch the film button; [then] runs when it ends or is skipped. */
    fun again(context: Context, name: String, then: (() -> Unit)? = null) {
        if (Films.has(context, name)) { after = then; film = name } else then?.invoke()
    }

    fun seen(context: Context, name: String) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(name, false)

    fun markSeen(context: Context, name: String) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(name, true).apply()

    fun close() {
        film = null
        val next = after
        after = null
        next?.invoke()
    }
}

/** When Begin rises over each film's last frame; films without one give way at their end. */
private val beginAt = mapOf("intro-film" to 55.4)

/** The film Show asks for, over everything, with Skip; it closes at its end or at Begin. */
@Composable
fun ShowFilm() {
    val name = Show.film ?: return
    val player = rememberFilm(name) ?: run { Show.close(); return }
    FilmWithBegin(player, beginAt[name] ?: Double.MAX_VALUE, onDone = { Show.close() }, endsAtEnd = name !in beginAt)
}
