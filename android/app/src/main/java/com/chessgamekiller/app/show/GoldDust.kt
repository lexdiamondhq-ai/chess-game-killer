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
    const val pushIn = 0.05f
    /** The words lift from the middle of the screen into their place between these two moments. */
    const val liftStarts = 0.55f
    const val liftEnds = 1.65f
    /** The gold seams light from the foot of the knight to its head, starting just before it lands. */
    const val ignitionStarts = 2.42f
    const val ignitionEnds = 3.18f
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
 * Where everything sits: laid out on the iPhone's 390 x 844 design and scaled to the screen
 * (GoldDustField.Layout). The words gather in the middle of the screen and lift into their band
 * (centred at 30.6% of the height); the 264 pt knight settles with its centre at 59.4%.
 */
class OpeningLayout(val width: Float, val height: Float) {
    val scale: Float = min(width / 390f, height / 844f)
    private val titleCentre = height * 0.306f
    /** The baselines of "Beauty", "of" and "Chess", once the words have lifted into place. */
    val baselines: List<Float> = listOf(titleCentre - 22f * scale, titleCentre + 20f * scale, titleCentre + 76f * scale)
    val knightHeight: Float = 264f * scale
    val knightAspect: Float = 729f / 1400f
    val startY: Float = -knightHeight / 2 - 22f * scale
    val landY: Float = height * 0.594f
    val floorY: Float = landY + knightHeight * 0.482f
    val lensRadius: Float = max(knightHeight * 0.62f, 168f * scale)
    val gap: Float = 1.95f * scale
    val dotRadius: Float = 0.78f * scale
    /** How far below their place the words gather, before they lift. */
    val drop: Float = 92f * scale

    class Knight(val visible: Boolean, val y: Float, val rotation: Float, val scale: Float)

    /** A slow, straight descent with no turn: it eases in, and settles on a soft cushion as it lands. */
    fun knight(t: Float): Knight {
        if (t < OpeningBeat.fallStarts) return Knight(false, startY, 0f, 1f)
        val u = OpeningBeat.clamp((t - OpeningBeat.fallStarts) / (OpeningBeat.lands - OpeningBeat.fallStarts))
        val curve = u * u * (3 - 2 * u)
        val cushion = 1 - (1 - u).pow(2.5f)
        val e = 0.78f * curve + 0.22f * cushion
        val size = 1f + 0.055f * (1 - u).pow(2f)
        return Knight(true, startY + (landY - startY) * e, 0f, size)
    }
}

/**
 * "Beauty / of / Chess" as fine dots (ivory, "of" in champagne gold), how every dot moves while
 * the knight passes through, the dust it sheds and the sparks on the floor as it lands (the
 * iPhone's GoldDustField). The dots' homes come from the drawn words; they gather a little lower,
 * in the middle of the screen, and lift home as the knight comes down. The fall is worked out
 * once at 60 steps a second (a spring pulls each dot to its place; inside the glass ball the dots
 * are pushed outward and swirled a little), so drawing only looks up a frame. The dust and the
 * sparks come from seeded numbers, so they are the same on every open.
 */
class GoldDust(
    val layout: OpeningLayout,
    val homeX: FloatArray,
    val homeY: FloatArray,
    /** Which word each dot belongs to: 0 "Beauty", 1 "of", 2 "Chess". */
    val line: ByteArray = ByteArray(min(homeX.size, homeY.size)),
) {
    val count: Int = min(homeX.size, homeY.size)
    val phase = FloatArray(count)
    val shade = FloatArray(count)

    /** x, y, size for every dot, frame after frame, from the fall's start until the dots settle. */
    private var frames = FloatArray(0)
    var frameCount = 0
        private set

    /** The dust: dx, dy, vx, vy, r for one speck every 1/520 s from the fall's start until just after landing. */
    private var dust = FloatArray(0)
    val dustCount: Int get() = dust.size / 5

    /** The floor sparks: angle, speed, size, delay, life for each of the 36. */
    private val sparks = FloatArray(SPARKS * 5)
    val sparkCount: Int get() = SPARKS

    private var seed = 0x9E3779B97F4A7C15uL
    private fun random(): Float {
        seed = seed * 6364136223846793005uL + 1442695040888963407uL
        return (seed shr 40).toFloat() / (1 shl 24).toFloat()
    }

    init {
        for (k in 0 until SPARKS) {
            sparks[k * 5] = (k / SPARKS.toFloat()) * 2f * Math.PI.toFloat() + (random() - 0.5f) * 0.14f
            sparks[k * 5 + 1] = 125f + random() * 85f
            sparks[k * 5 + 2] = 0.80f + random() * 0.80f
            sparks[k * 5 + 3] = random() * 0.08f
            sparks[k * 5 + 4] = 0.52f + random() * 0.24f
        }
        for (i in 0 until count) { phase[i] = random() * 6.283f; shade[i] = 0.78f + random() * 0.30f }
        makeDust()
        simulate()
    }

    /** Whether dot [i] is in "of", the gold word. */
    fun isGold(i: Int): Boolean = line[i].toInt() == 1

    /** The frame to read at [t], or -1 while the dots are still (gathered before the fall, home after it). */
    fun frameIndex(t: Float): Int {
        if (t < OpeningBeat.fallStarts) return -1
        val f = ((t - OpeningBeat.fallStarts) * stepsPerSecond).toInt()
        return if (f < frameCount) f else -1
    }

    /** With no frame: gathered in the middle of the screen before the fall, at home after the dots settle. */
    fun x(i: Int, frame: Int): Float = if (frame < 0) homeX[i] else frames[(frame * count + i) * 3]
    fun y(i: Int, frame: Int, t: Float): Float = when {
        frame >= 0 -> frames[(frame * count + i) * 3 + 1]
        t < OpeningBeat.fallStarts -> homeY[i] + layout.drop
        else -> homeY[i]
    }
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
            val x = cx + speck(i, 0) * kw * 0.78f + speck(i, 2) * steps * s
            val rise = speck(i, 3) * (1 - 0.99f.pow(steps)) / 0.01f
            val y = bornY + speck(i, 1) * kh * 0.68f + rise * s
            body(x, y, speck(i, 4) * s, 1 - age / dustLife)
        }
    }

    fun speck(i: Int, part: Int): Float = dust[i * 5 + part]

    /**
     * Calls [body] with x, y, radius and brightness (0.92 down to 0) for every floor spark alive
     * at [t]: they run outward from under the knight, flattened onto the floor at [floorY].
     */
    inline fun forEachSpark(t: Float, body: (Float, Float, Float, Float) -> Unit) {
        val cx = layout.width / 2
        val s = layout.scale
        val floorY = layout.floorY
        for (k in 0 until sparkCount) {
            val age = (t - OpeningBeat.lands) - spark(k, 3)
            val life = spark(k, 4)
            if (age <= 0f || age >= life) continue
            val su = age / life
            val out = 1 - (1 - su).pow(1.8f)
            val dist = (34f + spark(k, 1) * out) * s
            body(cx + cos(spark(k, 0)) * dist, floorY + sin(spark(k, 0)) * dist * 0.18f, spark(k, 2) * s, (1 - su) * 0.92f)
        }
    }

    fun spark(k: Int, part: Int): Float = sparks[k * 5 + part]

    private fun makeDust() {
        val total = (((OpeningBeat.lands + 0.3f) - OpeningBeat.fallStarts) * dustPerSecond).toInt()
        dust = FloatArray(total * 5)
        for (i in 0 until total) {
            dust[i * 5] = random() - 0.5f
            dust[i * 5 + 1] = random() - 0.3f
            dust[i * 5 + 2] = (random() - 0.5f) * 0.42f
            dust[i * 5 + 3] = -0.28f - random() * 0.52f
            dust[i * 5 + 4] = 0.42f + random() * 0.84f
        }
    }

    private fun simulate() {
        val n = count
        if (n == 0) return
        val dt = 1f / stepsPerSecond
        frameCount = (((OpeningBeat.lands - OpeningBeat.fallStarts) + settleAfterLanding) * stepsPerSecond).toInt()
        frames = FloatArray(frameCount * n * 3)
        val drop = layout.drop
        val x = homeX.copyOf(n)
        val y = FloatArray(n) { homeY[it] + drop }
        val vx = FloatArray(n); val vy = FloatArray(n)
        val s = FloatArray(n) { 1f }
        val cx = layout.width / 2
        val lens = layout.lensRadius
        val spring = 0.12f; val damp = 0.82f
        for (f in 0 until frameCount) {
            val t = OpeningBeat.fallStarts + f * dt
            val knightY = layout.knight(t).y
            val lensOn = t < OpeningBeat.lands
            // The words lift from the middle of the screen into their place.
            val lift = (1f - OpeningBeat.smoothstep(OpeningBeat.liftStarts, OpeningBeat.liftEnds, t)) * drop
            for (i in 0 until n) {
                val placeY = homeY[i] + lift
                var tx = homeX[i]; var ty = placeY; var ts = 1f
                if (lensOn) {
                    val dx = homeX[i] - cx; val dy = placeY - knightY
                    val d = sqrt(dx * dx + dy * dy)
                    if (d < lens) {
                        val nrm = d / lens
                        val m = sqrt(nrm)
                        val angle = atan2(dy, dx) + (1 - nrm) * 0.28f
                        tx = cx + cos(angle) * m * lens * 1.02f
                        ty = knightY + sin(angle) * m * lens * 1.02f
                        ts = 1 + (1 - nrm) * 1.25f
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
        const val dustPerSecond = 520f
        const val dustLife = 1.65f
        const val SPARKS = 36
    }
}
