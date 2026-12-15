package com.chessgamekiller.app.show

import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/** The opening's beats, in seconds from the first dot (the iPhone's GildedKnightOpening.Beat). */
object OpeningBeat {
    const val wordsLength = 0.45f
    const val fallStarts = 0.45f
    const val lands = 2.45f
    const val dissolves = 3.20f
    const val dissolveLength = 0.50f
    /** The slow camera push-in over the whole opening. */
    const val pushIn = 0.06f
    /** With animations removed: the settled picture, a brief hold, then a plain dissolve. */
    const val stillAt = 3.17f
    const val stillDissolve = 0.40f
    const val skipLength = 0.25f

    fun clamp(x: Float): Float = x.coerceIn(0f, 1f)
    fun smoothstep(edge0: Float, edge1: Float, x: Float): Float { val t = clamp((x - edge0) / (edge1 - edge0)); return t * t * (3 - 2 * t) }

    /** How far the camera has pushed in. */
    fun zoom(t: Float): Float = 1f + pushIn * clamp(t / (dissolves + dissolveLength))
}

/**
 * Where everything sits: laid out on the iPhone's 390 x 844 design and scaled to the screen. The
 * words are in the top third; the knight settles in the middle (its centre at 58% of the height).
 */
class OpeningLayout(val width: Float, val height: Float) {
    val scale: Float = min(width / 390f, height / 844f)
    private val centre = height * 0.21f
    /** The baselines of "Beauty", "of" and "Chess". */
    val baselines: List<Float> = listOf(150f, 205f, 284f).map { centre + (it - 177f) * scale }
    val knightHeight: Float = 290f * scale
    val knightAspect: Float = 606f / 1200f
    val startY: Float = -knightHeight / 2 - 20f * scale
    val landY: Float = height * 0.58f
    val floorY: Float = landY + knightHeight * 0.48f
    val lensRadius: Float = max(knightHeight * 0.62f, 170f * scale)
    val gap: Float = 2.6f * scale
    val dotRadius: Float = 1.0f * scale

    class Knight(val visible: Boolean, val y: Float, val rotation: Float)

    /** A calm glide: mostly steady, easing in at the top and settling very softly. */
    fun knight(t: Float): Knight {
        if (t < OpeningBeat.fallStarts) return Knight(false, startY, 0f)
        val u = min(1f, (t - OpeningBeat.fallStarts) / (OpeningBeat.lands - OpeningBeat.fallStarts))
        val io = if (u < 0.5f) 4 * u * u * u else 1 - (-2 * u + 2).pow(3) / 2
        val e = 0.35f * u + 0.65f * io
        return Knight(true, startY + (landY - startY) * e, (1 - io) * -6f)
    }
}

/**
 * "Beauty / of Chess" as fine gold dots, how every dot moves while the knight passes through, and
 * the dust it sheds (the iPhone's GoldDustField). The dots' homes come from the drawn words; the
 * fall is worked out once at 60 steps a second (a spring pulls each dot home; inside the glass
 * ball the dots are pushed outward and swirled a little), so drawing only looks up a frame. The
 * dust comes from seeded numbers, so it is the same on every open.
 */
class GoldDust(val layout: OpeningLayout, val homeX: FloatArray, val homeY: FloatArray) {
    val count: Int = min(homeX.size, homeY.size)
    val phase = FloatArray(count)
    val shade = FloatArray(count)

    /** x, y, size for every dot, frame after frame, from the fall's start until the dots settle. */
    private var frames = FloatArray(0)
    var frameCount = 0
        private set

    /** The dust: dx, dy, vx, vy, r for one speck every 1/540 s from the fall's start until just after landing. */
    private var dust = FloatArray(0)
    val dustCount: Int get() = dust.size / 5

    private var seed = 0x9E3779B97F4A7C15uL
    private fun random(): Float {
        seed = seed * 6364136223846793005uL + 1442695040888963407uL
        return (seed shr 40).toFloat() / (1 shl 24).toFloat()
    }

    init {
        for (i in 0 until count) { phase[i] = random() * 6.283f; shade[i] = 0.75f + random() * 0.35f }
        makeDust()
        simulate()
    }

    /** The frame to read at [t], or -1 while the dots are at home. */
    fun frameIndex(t: Float): Int {
        if (t < OpeningBeat.fallStarts) return -1
        val f = ((t - OpeningBeat.fallStarts) * stepsPerSecond).toInt()
        return if (f < frameCount) f else -1
    }

    fun x(i: Int, frame: Int): Float = if (frame < 0) homeX[i] else frames[(frame * count + i) * 3]
    fun y(i: Int, frame: Int): Float = if (frame < 0) homeY[i] else frames[(frame * count + i) * 3 + 1]
    fun size(i: Int, frame: Int): Float = if (frame < 0) 1f else frames[(frame * count + i) * 3 + 2]

    /** Calls [body] with x, y, radius and life (1 down to 0) for every speck of dust alive at [t]. */
    inline fun forEachDust(t: Float, body: (Float, Float, Float, Float) -> Unit) {
        val kw = layout.knightHeight * layout.knightAspect
        val kh = layout.knightHeight
        val cx = layout.width / 2
        val s = layout.scale
        for (i in 0 until dustCount) {
            val born = OpeningBeat.fallStarts + i / dustPerSecond
            val age = t - born
            if (age < 0f || age >= dustLife) continue
            val steps = age * stepsPerSecond
            val bornY = layout.knight(born).y
            val x = cx + speck(i, 0) * kw * 0.8f + speck(i, 2) * steps * s
            val rise = speck(i, 3) * (1 - 0.99f.pow(steps)) / 0.01f
            val y = bornY + speck(i, 1) * kh * 0.7f + rise * s
            body(x, y, speck(i, 4) * s, 1 - age / dustLife)
        }
    }

    fun speck(i: Int, part: Int): Float = dust[i * 5 + part]

    private fun makeDust() {
        val total = (((OpeningBeat.lands + 0.3f) - OpeningBeat.fallStarts) * dustPerSecond).toInt()
        dust = FloatArray(total * 5)
        for (i in 0 until total) {
            dust[i * 5] = random() - 0.5f
            dust[i * 5 + 1] = random() - 0.3f
            dust[i * 5 + 2] = (random() - 0.5f) * 0.5f
            dust[i * 5 + 3] = -0.3f - random() * 0.6f
            dust[i * 5 + 4] = 0.4f + random() * 0.9f
        }
    }

    private fun simulate() {
        val n = count
        if (n == 0) return
        val dt = 1f / stepsPerSecond
        frameCount = (((OpeningBeat.lands - OpeningBeat.fallStarts) + settleAfterLanding) * stepsPerSecond).toInt()
        frames = FloatArray(frameCount * n * 3)
        val x = homeX.copyOf(n); val y = homeY.copyOf(n)
        val vx = FloatArray(n); val vy = FloatArray(n)
        val s = FloatArray(n) { 1f }
        val cx = layout.width / 2
        val lens = layout.lensRadius
        val spring = 0.12f; val damp = 0.82f
        for (f in 0 until frameCount) {
            val t = OpeningBeat.fallStarts + f * dt
            val knightY = layout.knight(t).y
            val lensOn = t < OpeningBeat.lands
            for (i in 0 until n) {
                var tx = homeX[i]; var ty = homeY[i]; var ts = 1f
                if (lensOn) {
                    val dx = homeX[i] - cx; val dy = homeY[i] - knightY
                    val d = sqrt(dx * dx + dy * dy)
                    if (d < lens) {
                        val nrm = d / lens
                        val m = sqrt(nrm)
                        val angle = atan2(dy, dx) + (1 - nrm) * 0.3f
                        tx = cx + cos(angle) * m * lens * 1.02f
                        ty = knightY + sin(angle) * m * lens * 1.02f
                        ts = 1 + (1 - nrm) * 1.3f
                    }
                }
                vx[i] += (tx - x[i]) * spring
                vy[i] += (ty - y[i]) * spring
                vx[i] *= damp
                vy[i] *= damp
                if (ts > 1.0001f) {
                    // Inside the glass the dots follow closely, so the bulge reads as a lens.
                    x[i] += (tx - x[i]) * 0.5f
                    y[i] += (ty - y[i]) * 0.5f
                    vx[i] *= 0.5f
                    vy[i] *= 0.5f
                }
                x[i] += vx[i]
                y[i] += vy[i]
                s[i] += (ts - s[i]) * 0.3f
                val o = (f * n + i) * 3
                frames[o] = x[i]
                frames[o + 1] = y[i]
                frames[o + 2] = s[i]
            }
        }
    }

    companion object {
        const val stepsPerSecond = 60f
        const val settleAfterLanding = 0.7f
        const val dustPerSecond = 540f
        const val dustLife = 100f / 60f
    }
}
