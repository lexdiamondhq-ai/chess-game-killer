package com.chessgamekiller.app.show

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Paint
import android.media.MediaPlayer
import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

/** Whether the app runs under its tap tests: no films, no music, straight to the screens. */
object UnderTest {
    val on: Boolean by lazy {
        runCatching { Class.forName("androidx.test.platform.app.InstrumentationRegistry") }.isSuccess
    }
}

/** Whether the phone asks for less motion (Settings > Accessibility > Remove animations). */
fun reducedMotion(context: Context): Boolean =
    runCatching { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }.getOrDefault(false)

/** The Royal script golds (GildedKnightOpening.swift). */
internal val Gold = Color(0xFFE8C27A)
internal val PaleGold = Color(0xFFFBEFCB)
internal val DeepGold = Color(0xFFB8893F)

/**
 * The opening as the app starts, on every open, as on the iPhone (App/GildedKnightOpening.swift):
 * "Slow Motion Gold" (Alex's pick, 2026-12-13).
 *
 * Out of black, "Beauty / of Chess" gathers in fine gold dots in the top third, from left to
 * right. A gold knight glides down from above, straight through the words, and settles in the
 * middle of the screen, shedding a trail of gold dust: as it passes, the dots around it bulge
 * outward as if the words were seen through a glass ball, then spring back. A pool of gold light
 * grows on a dark glossy floor as it nears, and it settles there with a thin ring and a soft tap
 * in the hand. The whole picture pushes in slowly like a film camera, then dissolves into Home.
 * A soft temple bell as the fall begins, with strings swelling into the landing. 3.7 seconds; a
 * tap skips it; with animations removed it shows the settled picture briefly and dissolves.
 */
@Composable
fun Opening(
    /** For pictures: hold the opening at this many seconds in, instead of playing it. */
    frozenAt: Float? = null,
    onFinished: () -> Unit,
) {
    val context = LocalContext.current
    val still = remember { frozenAt != null || reducedMotion(context) }
    val cover = remember { Animatable(1f) }
    var done by remember { mutableStateOf(false) }
    var time by remember(frozenAt) { mutableFloatStateOf(frozenAt ?: if (still) OpeningBeat.stillAt else 0f) }
    val scope = rememberCoroutineScope()
    val haptics = LocalHapticFeedback.current
    val sound = remember {
        if (still || !Progress.soundsOn) null
        else runCatching { MediaPlayer.create(context, R.raw.opening_drop)?.apply { setVolume(0.9f, 0.9f) } }.getOrNull()
    }

    fun finish(length: Int) {
        if (done) return
        done = true
        scope.launch {
            launch {
                // The sound goes down with the picture.
                val steps = 8
                for (i in steps downTo 0) {
                    runCatching { sound?.setVolume(0.9f * i / steps, 0.9f * i / steps) }
                    delay((min(240, length) / steps).toLong())
                }
            }
            cover.animateTo(0f, tween(length, easing = FastOutSlowInEasing))
            runCatching { sound?.pause() }
            onFinished()
        }
    }

    // Back during the opening skips the opening and nothing else: without this the press went
    // to the page lying under it (on the first open, the welcome, which it closed for good).
    androidx.activity.compose.BackHandler(enabled = frozenAt == null) { finish((OpeningBeat.skipLength * 1000).toInt()) }

    DisposableEffect(Unit) {
        Show.covering = true
        onDispose { Show.covering = false; runCatching { sound?.release() } }
    }

    BoxWithConstraints(
        Modifier
            .fillMaxSize()
            .graphicsLayer {
                alpha = cover.value
                val s = if (still) 1f else 1f + 0.06f * (1f - cover.value)
                scaleX = s; scaleY = s
            }
            .background(Color.Black)
            .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { if (frozenAt == null) finish((OpeningBeat.skipLength * 1000).toInt()) }
            .testTag("opening"),
    ) {
        val width = constraints.maxWidth.toFloat()
        val height = constraints.maxHeight.toFloat()
        // The dots, the dust and the knight are worked out once, off the main thread.
        val made by produceState<Result<OpeningScene>?>(null, width, height) {
            value = withContext(Dispatchers.Default) { runCatching { OpeningScene.make(context, width, height) } }
        }
        val scene = made?.getOrNull()

        LaunchedEffect(made) {
            val result = made ?: return@LaunchedEffect
            // Nothing to show (it never happened in testing): straight on to Home.
            if (frozenAt != null) { OpeningStill.drawn = result.isSuccess; return@LaunchedEffect }
            if (result.isFailure) { finish(200); return@LaunchedEffect }
            if (still) { delay(150); finish((OpeningBeat.stillDissolve * 1000).toInt()); return@LaunchedEffect }
            runCatching { sound?.start() }
            val start = withFrameNanos { it }
            var landed = false
            while (cover.value > 0f) {
                val t = (withFrameNanos { it } - start) / 1_000_000_000f
                time = t
                if (!landed && t >= OpeningBeat.lands) {
                    landed = true
                    // A soft tap in the hand as the knight settles.
                    if (!done && Progress.hapticsOn) haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                }
                if (!done && t >= OpeningBeat.dissolves) finish((OpeningBeat.dissolveLength * 1000).toInt())
            }
        }

        if (scene != null) {
            Canvas(Modifier.fillMaxSize()) { drawOpening(scene, time) }
        }
        if (!still) {
            Text(
                "TAP TO SKIP",
                style = TextStyle(fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.6.sp, color = Color(0xFFF5F0E6)),
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .navigationBarsPadding()
                    .padding(bottom = 24.dp)
                    .graphicsLayer { alpha = if (done) 0f else OpeningBeat.smoothstep(1.25f, 1.80f, time) * 0.42f },
            )
        }
    }
}

/** The tap tests hold the opening still at a moment, as the iPhone's previews do, to take its picture. */
object OpeningStill {
    var at by mutableStateOf<Float?>(null)
    /** The held picture is made and on the screen. */
    var drawn by mutableStateOf(false)
}

/** Everything the opening draws from: the dots and the dust, the knight's picture, and the brushes' scratch space. */
internal class OpeningScene(val dust: GoldDust, val knight: ImageBitmap?) {
    val layout: OpeningLayout get() = dust.layout
    // Dots are drawn in a few batches by brightness, as round points; the ones in the glass one by one.
    val buckets = Array(DOT_BUCKETS) { FloatArray(dust.count * 2) }
    val filled = IntArray(DOT_BUCKETS)
    val points = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeCap = Paint.Cap.ROUND }
    val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }

    companion object {
        const val DOT_BUCKETS = 8

        fun make(context: Context, width: Float, height: Float): OpeningScene {
            val layout = OpeningLayout(width, height)
            val (xs, ys) = sampleWords(context, layout)
            val knight = runCatching { BitmapFactory.decodeResource(context.resources, R.drawable.opening_drop_knight)?.asImageBitmap() }.getOrNull()
            return OpeningScene(GoldDust(layout, xs, ys), knight)
        }

        /**
         * "Beauty / of Chess" in Cormorant Garamond ("of" in its italic), drawn once and sampled
         * on a fine grid: every sample inside a letter is a dot's home.
         */
        private fun sampleWords(context: Context, layout: OpeningLayout): Pair<FloatArray, FloatArray> {
            val s = layout.scale
            val w = ceil(layout.width).toInt()
            // Only the band the words are in is drawn.
            val h = min(ceil(layout.height), ceil(layout.baselines[2] + 60f * s)).toInt()
            if (w <= 0 || h <= 0) return FloatArray(0) to FloatArray(0)
            val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = android.graphics.Canvas(bitmap)
            val upright = runCatching { context.resources.getFont(R.font.cormorant_semibold) }.getOrNull()
            val italic = runCatching { context.resources.getFont(R.font.cormorant_medium_italic) }.getOrNull()
            val lines = listOf(Triple("Beauty", upright, 104f), Triple("of", italic, 58f), Triple("Chess", upright, 104f))
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = android.graphics.Color.WHITE; textAlign = Paint.Align.CENTER }
            for ((index, line) in lines.withIndex()) {
                paint.typeface = line.second
                paint.textSize = line.third * s
                canvas.drawText(line.first, w / 2f, layout.baselines[index], paint)
            }
            val pixels = IntArray(w * h)
            bitmap.getPixels(pixels, 0, w, 0, 0, w, h)
            bitmap.recycle()
            val xs = ArrayList<Float>(4096); val ys = ArrayList<Float>(4096)
            var y = 0f
            while (y < h) {
                val row = min(h - 1, y.roundToInt())
                var x = 0f
                while (x < w) {
                    val col = min(w - 1, x.roundToInt())
                    if ((pixels[row * w + col] ushr 24) > 110) { xs.add(x); ys.add(y) }
                    x += layout.gap
                }
                y += layout.gap
            }
            return xs.toFloatArray() to ys.toFloatArray()
        }
    }
}

private val StageWarm = Color(0xFF17120C)
private val StageDark = Color(0xFF030203)
private val FloorGold = Color(0xFFF0C778)
private const val DOT_R = 240; private const val DOT_G = 205; private const val DOT_B = 135
private const val LENS_R = 255; private const val LENS_G = 238; private const val LENS_B = 200

private fun DrawScope.drawOpening(scene: OpeningScene, t: Float) {
    val layout = scene.layout
    if (size.width < 10f || size.height < 10f) return
    // Warm black stage (it does not move with the camera).
    drawRect(Color.Black)
    val reach = size.height * 0.75f
    drawRect(Brush.radialGradient(0f to StageWarm, (40f / reach).coerceIn(0f, 0.5f) to StageWarm, 1f to StageDark, center = Offset(size.width / 2, size.height * 0.45f), radius = reach))

    // The slow camera push-in.
    val zoom = OpeningBeat.zoom(t)
    withTransform({ scale(zoom, zoom, Offset(size.width / 2, size.height * 0.55f)) }) {
        drawDots(scene, t)

        val knight = layout.knight(t)
        if (!knight.visible) return@withTransform
        val cx = size.width / 2
        val s = layout.scale
        val kh = layout.knightHeight
        val kw = kh * layout.knightAspect
        val floorY = layout.floorY
        val box = IntSize(kw.roundToInt(), kh.roundToInt())
        val corner = IntOffset((-kw / 2).roundToInt(), (-kh / 2).roundToInt())

        // A pool of gold light grows on the floor as the knight nears it.
        val near = OpeningBeat.clamp((knight.y - (layout.landY - 200f * s)) / (200f * s))
        val glowR = kh * 0.48f
        if (near > 0f) {
            withTransform({ translate(cx, floorY); scale(1f, 0.2f, Offset.Zero) }) {
                drawCircle(Brush.radialGradient(listOf(FloorGold.copy(alpha = 0.6f * near * near), Color.Transparent), center = Offset.Zero, radius = glowR), radius = glowR, center = Offset.Zero)
            }
        }
        // One thin ring spreads out as it settles.
        val lu = OpeningBeat.clamp((t - OpeningBeat.lands) / 0.9f)
        if (t > OpeningBeat.lands && lu < 1f) {
            val rx = (60f + lu * 150f) * kh / 400f
            drawOval(Color(0xFFF0CC8C).copy(alpha = 0.5f * (1 - lu)), topLeft = Offset(cx - rx, floorY - rx * 0.16f), size = Size(rx * 2, rx * 0.32f), style = Stroke(width = max(1f, s * 0.5f)))
        }

        // Its reflection in the dark glossy floor.
        if (near > 0f && scene.knight != null) {
            withTransform({ translate(cx, floorY + (floorY - knight.y)); scale(1f, -1f, Offset.Zero); rotate(-knight.rotation, Offset.Zero) }) {
                drawImage(scene.knight, dstOffset = corner, dstSize = box, alpha = 0.16f * near, filterQuality = FilterQuality.High)
            }
            // The floor fades the reflection out into the dark.
            drawRect(
                Brush.verticalGradient(listOf(Color(0x000A0806), Color(0xFF080605)), startY = floorY, endY = floorY + kh * 0.55f),
                topLeft = Offset(-size.width, floorY + 1f), size = Size(size.width * 3, size.height),
            )
        }

        drawDust(scene, t)

        if (scene.knight != null) {
            withTransform({ translate(cx, knight.y); rotate(knight.rotation, Offset.Zero) }) {
                drawImage(scene.knight, dstOffset = corner, dstSize = box, filterQuality = FilterQuality.High)
            }
        }
    }
}

/** The words: dots gather from left to right, twinkle a little, and bulge and brighten inside the glass. */
private fun DrawScope.drawDots(scene: OpeningScene, t: Float) {
    val field = scene.dust
    val gather = OpeningBeat.clamp(t / OpeningBeat.wordsLength)
    val frame = field.frameIndex(t)
    val baseR = field.layout.dotRadius
    val width = size.width
    val buckets = OpeningScene.DOT_BUCKETS
    java.util.Arrays.fill(scene.filled, 0)
    drawIntoCanvas { canvas ->
        val native = canvas.nativeCanvas
        for (i in 0 until field.count) {
            val delay = field.homeX[i] / width * 0.35f
            val appear = OpeningBeat.clamp(gather * 1.35f - delay)
            if (appear <= 0f) continue
            val twinkle = 0.86f + 0.14f * sin(t * 3.2f + field.phase[i])
            val alpha = min(1f, appear * twinkle * field.shade[i])
            val x = field.x(i, frame); val y = field.y(i, frame); val s = field.size(i, frame)
            if (s > 1.05f) {
                val lift = min(1f, (s - 1f) * 0.5f) * 0.6f
                scene.fill.setARGB(
                    (alpha * 255).roundToInt().coerceIn(0, 255),
                    (DOT_R + (LENS_R - DOT_R) * lift).roundToInt(),
                    (DOT_G + (LENS_G - DOT_G) * lift).roundToInt(),
                    (DOT_B + (LENS_B - DOT_B) * lift).roundToInt(),
                )
                native.drawCircle(x, y, baseR * s, scene.fill)
            } else {
                val b = (alpha * buckets).toInt().coerceIn(0, buckets - 1)
                val at = scene.filled[b]
                scene.buckets[b][at] = x
                scene.buckets[b][at + 1] = y
                scene.filled[b] = at + 2
            }
        }
        scene.points.strokeWidth = baseR * 2
        for (b in 0 until buckets) {
            if (scene.filled[b] == 0) continue
            scene.points.setARGB((((b + 0.5f) / buckets) * 255).roundToInt(), DOT_R, DOT_G, DOT_B)
            native.drawPoints(scene.buckets[b], 0, scene.filled[b], scene.points)
        }
    }
}

/** The gold dust the knight sheds as it falls: soft specks that drift upward and fade. */
private fun DrawScope.drawDust(scene: OpeningScene, t: Float) {
    drawIntoCanvas { canvas ->
        val native = canvas.nativeCanvas
        scene.dust.forEachDust(t) { x, y, r, life ->
            scene.fill.setARGB((life * 0.10f * 255).roundToInt().coerceIn(0, 255), 250, 214, 140)
            native.drawCircle(x, y, r * 2, scene.fill)
            scene.fill.setARGB((life * 0.9f * 255).roundToInt().coerceIn(0, 255), 255, 232, 171)
            native.drawCircle(x, y, r, scene.fill)
        }
    }
}
