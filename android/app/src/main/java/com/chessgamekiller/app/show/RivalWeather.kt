package com.chessgamekiller.app.show

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import com.chessgamekiller.app.R
import com.chessgamekiller.app.game.Rival
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.sin

/** Each rival's weather on its card (RivalWeather on the iPhone). */
enum class Weather { SMOKE, LEAVES, SNOW, STORM, TORCHES, ASH }

val Rival.weather: Weather get() = when (this) {
    Rival.APPRENTICE -> Weather.SMOKE
    Rival.CUB -> Weather.LEAVES; Rival.HUNTER -> Weather.SNOW; Rival.BERSERKER -> Weather.STORM
    Rival.LIONHEART -> Weather.TORCHES; Rival.ASHEN_KING -> Weather.ASH
}

/** The slice of the rival's film behind its card. */
val Rival.card: Int get() = when (this) {
    Rival.APPRENTICE -> R.drawable.rival_600s_strip
    Rival.CUB -> R.drawable.rival_1000s_strip; Rival.HUNTER -> R.drawable.rival_1200s_strip
    Rival.BERSERKER -> R.drawable.rival_1600s_strip; Rival.LIONHEART -> R.drawable.rival_2000s_strip
    Rival.ASHEN_KING -> R.drawable.rival_masters_strip
}

/**
 * Behind the rival's card on the dark looks, as on the iPhone (RivalCardBackdrop): the film's
 * slice, a veil darker on the left where the coin and the words are, and the rival's weather:
 * the Cub's autumn leaves and lantern, the Hunter's snow, the Berserker's rain and lightning,
 * the Lionheart's torchlight and sparks, the Ashen King's fire and falling ash. With animations
 * off (or under the tap tests) the weather holds still.
 */
@Composable
fun RivalCardBackdrop(rival: Rival, modifier: Modifier = Modifier, rests: Boolean = false) {
    val context = LocalContext.current
    val still = remember { reducedMotion(context) || UnderTest.on }
    var time by remember { mutableFloatStateOf(3.2f) }
    LaunchedEffect(still, rests) {
        if (still || rests) return@LaunchedEffect
        val start = withFrameNanos { it }
        while (true) {
            withFrameNanos { now -> time = 3.2f + (now - start) / 1e9f }
        }
    }
    Box(modifier) {
        Image(painterResource(rival.card), null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        Box(
            Modifier.fillMaxSize().background(
                Brush.horizontalGradient(listOf(Color.Black.copy(alpha = 0.58f), Color.Black.copy(alpha = 0.32f), Color.Black.copy(alpha = 0.12f))),
            ),
        )
        Canvas(Modifier.fillMaxSize()) {
            // The iPhone paints in points; this paints in dp the same way.
            val d = density
            scale(d, d, Offset.Zero) {
                WeatherPainter(rival.weather, time.toDouble(), size.width / d, size.height / d).paint(this)
            }
        }
    }
}

private class WeatherPainter(val weather: Weather, val time: Double, val w: Float, val h: Float) {
    /** A steady random number in 0..<1 for particle [i], [salt] telling its numbers apart. */
    private fun noise(i: Int, salt: Int): Double {
        val x = sin(i * 12.9898 + salt * 78.233) * 43758.5453
        return x - floor(x)
    }

    private fun wrap(value: Double, length: Double): Double {
        val r = value % length
        return if (r < 0) r + length else r
    }

    /** A soft flicker in about 0...1, like a flame. */
    private fun flicker(seed: Double) =
        0.5 + 0.22 * sin(time * 7.3 + seed) + 0.16 * sin(time * 12.1 + seed * 2) + 0.12 * sin(time * 3.1 + seed * 3)

    fun paint(scope: DrawScope) = when (weather) {
        Weather.SMOKE -> scope.smoke()
        Weather.LEAVES -> scope.leaves()
        Weather.SNOW -> scope.snow()
        Weather.STORM -> scope.storm()
        Weather.TORCHES -> scope.torches()
        Weather.ASH -> scope.ash()
    }

    private fun DrawScope.glow(center: Offset, radius: Float, color: Color, opacity: Double) {
        drawCircle(
            Brush.radialGradient(listOf(color.copy(alpha = opacity.toFloat().coerceIn(0f, 1f)), color.copy(alpha = 0f)), center, radius),
            radius, center,
        )
    }

    private fun DrawScope.dot(x: Double, y: Double, r: Double, color: Color, alpha: Double) =
        drawCircle(color, r.toFloat(), Offset(x.toFloat(), y.toFloat()), alpha = alpha.toFloat().coerceIn(0f, 1f))

    // The Apprentice: stove smoke drifting through the castle basement in a light breeze.
    private fun DrawScope.smoke() {
        // The wood stove's low glow on the right, as in his film.
        glow(Offset(w - 30f, h * 0.9f), h * 0.7f, Color(1f, 0.5f, 0.18f), 0.24 + 0.08 * flicker(2.0))
        val grey = Color(0.8f, 0.82f, 0.86f)
        for (i in 0 until 20) {
            // Each wisp drifts left on the breeze and rises a little, swelling and fading as it goes.
            val speed = 20 + noise(i, 1) * 18
            val span = w + 120.0
            val travel = wrap(time * speed + noise(i, 2) * span, span)
            val life = travel / span
            val x = w + 60 - travel
            val y = h * (0.25 + noise(i, 3) * 0.75) - life * h * 0.35 + sin(time * 0.6 + i) * 4
            val r = (14 + noise(i, 4) * 18 + life * 22).toFloat() * 1.3f
            val a = ((0.26 + noise(i, 5) * 0.18) * sin(Math.PI * life)).toFloat().coerceIn(0f, 1f)
            // A soft oval of haze: a round glow, stretched wide.
            withTransform({
                translate(x.toFloat(), y.toFloat())
                scale(1.6f, 1f, Offset.Zero)
            }) {
                drawCircle(Brush.radialGradient(listOf(grey.copy(alpha = a), grey.copy(alpha = 0f)), Offset.Zero, r), r, Offset.Zero)
            }
        }
    }

    // The Cub: autumn leaves in the birch woods, and his lantern.
    private fun DrawScope.leaves() {
        glow(Offset(34f, h * 0.78f), h * 0.75f, Color(1f, 0.62f, 0.22f), 0.26 + 0.1 * flicker(1.0))
        val colors = listOf(Color(0.79f, 0.4f, 0.16f), Color(0.88f, 0.54f, 0.18f), Color(0.66f, 0.27f, 0.11f), Color(0.85f, 0.63f, 0.23f))
        val leaf = Path().apply {
            moveTo(0f, -5f)
            cubicTo(4f, -2.5f, 4f, 2.5f, 0f, 5f)
            cubicTo(-4f, 2.5f, -4f, -2.5f, 0f, -5f)
        }
        for (i in 0 until 11) {
            val fall = 9 + noise(i, 1) * 9
            val span = h + 24.0
            val y = wrap(time * fall + noise(i, 2) * span, span) - 12
            val x = wrap(noise(i, 3) * w + time * 5 + sin(time * 0.9 + i) * 14, w + 24.0) - 12
            val spin = time * (40 + noise(i, 4) * 80) + i * 47
            val s = 0.75 + noise(i, 5) * 0.6
            withTransform({
                translate(x.toFloat(), y.toFloat())
                rotate(spin.toFloat(), Offset.Zero)
                scale((s * (0.55 + 0.45 * abs(cos(time * 1.7 + i)))).toFloat(), s.toFloat(), Offset.Zero)
            }) {
                drawPath(leaf, colors[i % colors.size], alpha = (0.7 + noise(i, 6) * 0.3).toFloat())
            }
        }
    }

    // The Hunter: snow over the night forest.
    private fun DrawScope.snow() {
        for (i in 0 until 60) {
            val fall = 7 + noise(i, 1) * 12
            val span = h + 8.0
            val y = wrap(time * fall + noise(i, 2) * span, span) - 4
            val x = wrap(noise(i, 3) * w + sin(time * 0.7 + i) * 8 - time * 3, w.toDouble())
            dot(x, y, 0.6 + noise(i, 4) * 1.6, Color.White, 0.35 + noise(i, 5) * 0.55)
        }
    }

    // The Berserker: slanting rain, and lightning now and then.
    private fun DrawScope.storm() {
        val period = 11.0
        val cycle = floor(time / period).toInt()
        val at = time - cycle * period - (2 + noise(cycle, 7) * 6)
        if (at >= 0 && at < 0.55) {
            // Two quick flashes, the second the brighter, then fading.
            val flash = when {
                at < 0.08 -> at / 0.08 * 0.6
                at < 0.16 -> 0.25
                at < 0.24 -> 1.0
                else -> maxOf(0.0, 1 - (at - 0.24) / 0.31)
            }.toFloat()
            val sky = Color(0.8f, 0.86f, 1f)
            drawRect(Brush.linearGradient(listOf(sky.copy(alpha = 0.05f * flash), sky.copy(alpha = 0.42f * flash)), Offset.Zero, Offset(w, h)))
            val bolt = Path()
            var px = w * (0.62 + noise(cycle, 8) * 0.3)
            bolt.moveTo(px.toFloat(), -2f)
            for (step in 1..6) {
                px += (noise(cycle * 7 + step, 9) - 0.55) * 26
                bolt.lineTo(px.toFloat(), h * step / 6f + 2)
            }
            drawPath(bolt, Color(0.74f, 0.82f, 1f), alpha = flash * 0.5f, style = Stroke(5f, cap = StrokeCap.Round))
            drawPath(bolt, Color(0.94f, 0.96f, 1f), alpha = flash, style = Stroke(1.6f))
        }
        for (i in 0 until 55) {
            val fall = 230 + noise(i, 1) * 90
            val length = 9 + noise(i, 2) * 10
            val span = h + length
            val y = wrap(time * fall + noise(i, 3) * span, span) - length
            val x = wrap(noise(i, 4) * w * 1.2 - (y + length) * 0.3, w * 1.2)
            drawLine(
                Color(0.78f, 0.84f, 0.92f).copy(alpha = (0.22 + noise(i, 5) * 0.32).toFloat()),
                Offset(x.toFloat(), y.toFloat()), Offset((x - length * 0.3).toFloat(), (y + length).toFloat()), 0.8f,
            )
        }
    }

    // The Lionheart: torchlight in the throne hall, and sparks rising.
    private fun DrawScope.torches() {
        val ember = Color(1f, 0.62f, 0.2f)
        glow(Offset(w * 0.84f, h * 0.8f), h * 1f, ember, 0.3 + 0.16 * flicker(0.0))
        glow(Offset(w * 0.16f, h * 0.85f), h * 0.7f, ember, 0.12 + 0.08 * flicker(2.4))
        for (i in 0 until 20) {
            val rise = 9 + noise(i, 1) * 12
            val span = h + 6.0
            val y = h - wrap(time * rise + noise(i, 2) * span, span) + 3
            val x = w * (0.45 + noise(i, 3) * 0.55) + sin(time * 1.3 + i * 2) * 6
            val r = 0.6 + noise(i, 4) * 1.1
            // Brightest low down, gone by the top.
            val a = (y / h * 1.4).coerceIn(0.0, 1.0) * (0.55 + 0.45 * flicker(i.toDouble()))
            dot(x, y, r + 2, Color(1f, 0.68f, 0.23f), a * 0.25)
            dot(x, y, r, Color(1f, 0.83f, 0.48f), a)
        }
    }

    // The Ashen King: a fire breathing from below, grey ash falling, embers rising.
    private fun DrawScope.ash() {
        val breath = (0.5 + 0.5 * sin(time * 1.1)).toFloat()
        drawRect(
            Brush.radialGradient(
                listOf(
                    Color(0.9f, 0.24f, 0.08f).copy(alpha = 0.38f + 0.18f * breath),
                    Color(0.63f, 0.1f, 0.04f).copy(alpha = 0.14f + 0.08f * breath),
                    Color(0.47f, 0.04f, 0.02f).copy(alpha = 0f),
                ),
                center = Offset(w * 0.55f, h * 1.25f), radius = w * 0.55f,
            ),
        )
        for (i in 0 until 30) {
            val fall = 6 + noise(i, 1) * 9
            val span = h + 8.0
            val y = wrap(time * fall + noise(i, 2) * span, span) - 4
            val x = wrap(noise(i, 3) * w + sin(time * 0.6 + i) * 10 + time * 2, w.toDouble())
            val s = (0.8 + noise(i, 4) * 1.6).toFloat()
            withTransform({
                translate(x.toFloat(), y.toFloat())
                rotate((time * 50 * (noise(i, 5) - 0.5) + i * 30).toFloat(), Offset.Zero)
            }) {
                drawRect(Color(0.68f, 0.68f, 0.68f), Offset(-s * 0.8f, -s * 0.5f), Size(s * 1.6f, s), alpha = (0.35 + noise(i, 6) * 0.4).toFloat())
            }
        }
        for (i in 0 until 12) {
            val rise = 10 + noise(i, 7) * 14
            val span = h * 0.8
            val y = h - wrap(time * rise + noise(i, 8) * span, span)
            val x = noise(i, 9) * w + sin(time * 1.5 + i) * 7
            val r = 0.6 + noise(i, 10) * 1.0
            val a = ((y - h * 0.2) / (h * 0.5)).coerceIn(0.0, 1.0)
            dot(x, y, r + 2.5, Color(1f, 0.23f, 0.06f), a * 0.3)
            dot(x, y, r, Color(1f, 0.42f, 0.16f), a)
        }
    }
}
