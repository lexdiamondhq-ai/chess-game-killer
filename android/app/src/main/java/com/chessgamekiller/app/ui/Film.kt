package com.chessgamekiller.app.ui

import android.content.Context
import android.graphics.Matrix
import android.view.TextureView
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.exoplayer.ExoPlayer

/**
 * The iPhone's films (the lava opening, the rivals' welcomes, the intro, the rooms), bundled in
 * assets/films as on the iPhone. Each one fills the screen with no controls, as the iPhone's
 * RivalFilmLayer does, and mixes with whatever else is playing.
 */
object Films {
    private var names: Set<String>? = null

    /** Whether the film is in the app: a build without it skips straight past. */
    fun has(context: Context, name: String): Boolean {
        val known = names ?: (context.assets.list("films")?.toSet() ?: emptySet()).also { names = it }
        return "$name.mp4" in known
    }

    fun uri(name: String) = "asset:///films/$name.mp4"

    /**
     * How loud a rival's welcome plays when a Play button opened it: half (about 6 dB down), as on
     * the iPhone (RivalWelcome.filmVolume), so it is not a jump out of the quiet Home music.
     */
    const val FROM_PLAY_VOLUME = 0.5f

    /** A player for one film, made ready and not yet playing, its sound at [level] of the file's own. */
    fun player(context: Context, name: String, muted: Boolean = false, level: Float = 1f): ExoPlayer =
        ExoPlayer.Builder(context)
            // A film never takes the sound from music the player has on (iOS: mixWithOthers).
            .setAudioAttributes(AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MOVIE).build(), false)
            .build()
            .apply {
                setMediaItem(MediaItem.fromUri(uri(name)))
                volume = if (muted) 0f else level
                prepare()
            }
}

/**
 * One film filling [modifier], cropped to fill (aspect fill), on a TextureView so it fades and
 * moves with the screen around it. It plays from the top as it appears, pauses while the app is
 * away and picks up again on return, and calls [onEnded] once at its end; its last frame holds.
 */
@Composable
fun FilmView(
    player: ExoPlayer,
    modifier: Modifier = Modifier,
    autoPlay: Boolean = true,
    onEnded: () -> Unit = {},
) {
    val ended = rememberUpdatedState(onEnded)
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(player) {
        val listener = object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                if (state == Player.STATE_ENDED) ended.value()
            }
        }
        player.addListener(listener)
        if (autoPlay) player.play()
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_STOP -> player.pause()
                Lifecycle.Event.ON_START -> if (autoPlay && player.playbackState != Player.STATE_ENDED) player.play()
                else -> {}
            }
        }
        lifecycle.addObserver(observer)
        onDispose {
            lifecycle.removeObserver(observer)
            player.removeListener(listener)
        }
    }
    AndroidView(
        factory = { context ->
            TextureView(context).also { view ->
                fun fit() {
                    val size: VideoSize = player.videoSize
                    if (size.width == 0 || size.height == 0 || view.width == 0 || view.height == 0) return
                    val w = view.width.toFloat(); val h = view.height.toFloat()
                    val vw = size.width * size.pixelWidthHeightRatio; val vh = size.height.toFloat()
                    val scale = maxOf(w / vw, h / vh)
                    view.setTransform(Matrix().apply { setScale(vw * scale / w, vh * scale / h, w / 2, h / 2) })
                }
                player.setVideoTextureView(view)
                player.addListener(object : Player.Listener {
                    override fun onVideoSizeChanged(videoSize: VideoSize) = fit()
                })
                view.addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ -> fit() }
            }
        },
        modifier = modifier,
    )
}

/** A film's player, made once for this screen and let go when it leaves. */
@Composable
fun rememberFilm(name: String, muted: Boolean = false, level: Float = 1f): ExoPlayer? {
    val context = LocalContext.current
    val player = remember(name) { if (Films.has(context, name)) Films.player(context, name, muted, level) else null }
    DisposableEffect(player) { onDispose { player?.release() } }
    return player
}
