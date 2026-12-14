package com.chessgamekiller.app.show

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.R
import com.chessgamekiller.app.game.Rival
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** The iPhone's name for each rival's films and music (Rivals/Films: rival-<slug>-film.mp4). */
val Rival.slug: String get() = when (this) {
    Rival.APPRENTICE -> "600s"
    Rival.CUB -> "1000s"; Rival.HUNTER -> "1200s"; Rival.BERSERKER -> "1600s"
    Rival.LIONHEART -> "2000s"; Rival.ASHEN_KING -> "masters"
}

/** Seconds into the welcome film where the rival meets your eyes and the score hits (RivalFilm.beat). */
val Rival.beat: Double get() = when (this) {
    Rival.APPRENTICE -> 7.0
    Rival.CUB -> 3.9; Rival.HUNTER -> 3.5; Rival.BERSERKER -> 4.3; Rival.LIONHEART -> 4.0; Rival.ASHEN_KING -> 4.6
}

val Rival.theme: Int get() = when (this) {
    Rival.APPRENTICE -> R.raw.rival_600s_theme
    Rival.CUB -> R.raw.rival_1000s_theme; Rival.HUNTER -> R.raw.rival_1200s_theme
    Rival.BERSERKER -> R.raw.rival_1600s_theme; Rival.LIONHEART -> R.raw.rival_2000s_theme
    Rival.ASHEN_KING -> R.raw.rival_masters_theme
}

/**
 * The rival's theme under the game, as on the iPhone (RivalTheme in Rivals/RivalFilms.swift): it
 * comes in over three seconds as a game begins, loops quietly, steps back under a check's knocks,
 * and fades as the game ends or leaves the screen. The same game picks it up where it rested; a
 * new game hears it from the top. You > Sound > Rival themes turns it off.
 */
object RivalTheme {
    /** At its fullest, as loud as the iPhone plays it. */
    const val VOLUME = 0.26f

    private val scope = MainScope()
    private var player: MediaPlayer? = null
    private var loaded: Rival? = null
    private var heard: Int? = null
    private var level = 0f
    private var fade: Job? = null
    private var steps = 0

    /** The theme for [rival]'s game number [game] comes in, or carries on. */
    fun play(context: Context, rival: Rival, game: Int) {
        if (!Progress.themesOn || UnderTest.on) return
        if (loaded != rival || player == null) {
            player?.release()
            player = runCatching {
                MediaPlayer.create(
                    context, rival.theme,
                    AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build(),
                    0,
                )
            }.getOrNull()?.apply { isLooping = true }
            loaded = rival
            heard = null
            level = 0f
        }
        val p = player ?: return
        if (!p.isPlaying) {
            if (heard != game) p.seekTo(0)
            set(0f)
            p.start()
        }
        heard = game
        fadeTo(VOLUME, 3000)
    }

    /** Fades out and pauses, keeping its place. */
    fun rest(millis: Long = 1200) {
        val p = player ?: return
        if (!p.isPlaying) return
        fadeTo(0f, millis) { player?.pause() }
    }

    /** Under a check's two knocks: down in a blink, held half a second, then back. */
    fun stepBack() {
        val p = player ?: return
        if (!p.isPlaying) return
        val mine = ++steps
        fadeTo(VOLUME * 0.45f, 50)
        scope.launch {
            delay(500)
            if (steps == mine && player?.isPlaying == true) fadeTo(VOLUME, 500)
        }
    }

    /** Lets the player go: the app is closing the game for good. */
    fun stop() {
        fade?.cancel()
        player?.release()
        player = null
        loaded = null
    }

    private fun set(volume: Float) {
        level = volume
        player?.setVolume(volume, volume)
    }

    private fun fadeTo(target: Float, millis: Long, then: () -> Unit = {}) {
        fade?.cancel()
        val from = level
        fade = scope.launch {
            val frames = (millis / 33).coerceAtLeast(1)
            for (i in 1..frames) {
                set(from + (target - from) * i / frames)
                delay(33)
            }
            then()
        }
    }
}
