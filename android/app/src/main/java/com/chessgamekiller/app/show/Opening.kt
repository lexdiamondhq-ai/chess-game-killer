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
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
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
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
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
import kotlin.math.abs

/** Whether the app runs under its tap tests: no films, no music, straight to the screens. */
object UnderTest {
    val on: Boolean by lazy {
        runCatching { Class.forName("androidx.test.platform.app.InstrumentationRegistry") }.isSuccess
    }
}

/** Whether the phone asks for less motion (Settings > Accessibility > Remove animations). */
fun reducedMotion(context: Context): Boolean =
    runCatching { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }.getOrDefault(false)

/** The app's golds, shared by the films and curtains. */
internal val Gold = Color(0xFFE8C27A)
internal val PaleGold = Color(0xFFFBEFCB)
internal val DeepGold = Color(0xFFB8893F)

/**
 * The opening as the app starts, on every open, as on the iPhone (App/GildedKnightOpening.swift):
 * "Kintsugi Resonance" (Alex's pick, 2026-12-14).
 *
 * On the dark obsidian stage, "Beauty / of / Chess" gathers in fine ivory dots ("of" in champagne
 * gold) in the middle of the screen, from left to right, then lifts into its place as the black
 * knight with gold seams comes straight down through it: as it passes, the dots around it bulge
 * outward as if the words were seen through a glass ball, then spring back, and gold dust drifts
 * up behind it. As it lands, a faint board floor shows in the pool of light under it, the gold
 * seams light from its foot to its head, a thin ring and 36 small sparks run out over the floor,
 * and there is a soft tap in the hand. The whole picture pushes in slowly like a film camera,
 * then dissolves into Home. 3.7 seconds; a tap skips it; with animations removed it shows the
 * settled picture briefly and dissolves.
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
    val view = LocalView.current
    val blur = with(LocalDensity.current) { 7.dp.toPx() }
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
                // As it dissolves the picture swells a little and softens (the softening needs Android 12).
                val away = if (still) 0f else 1f - cover.value
                val s = 1f + 0.055f * away
                scaleX = s; scaleY = s
                renderEffect = if (away > 0.02f) BlurEffect(blur * away, blur * away, TileMode.Clamp) else null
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
                    if (!done && Progress.hapticsOn) runCatching { view.performHapticFeedback(android.view.HapticFeedbackConstants.CONTEXT_CLICK) }
                }
                if (!done && t >= OpeningBeat.dissolves) finish((OpeningBeat.dissolveLength * 1000).toInt())
            }
        }

        if (scene != null) {
            Canvas(Modifier.fillMaxSize()) { drawOpening(scene, time) }
        }
        if (!still) {
            // A small gold diamond over the words, both faint.
            Column(
                Modifier
                    .align(Alignment.BottomCenter)
                    .navigationBarsPadding()
                    .padding(bottom = 18.dp)
                    .graphicsLayer { alpha = if (done) 0f else OpeningBeat.smoothstep(1.05f, 1.45f, time) * 0.44f },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Box(Modifier.size(4.5.dp).graphicsLayer { rotationZ = 45f }.background(OpeningChampagne.copy(alpha = 0.9f)))
                Text(
                    "TAP TO SKIP",
                    style = TextStyle(fontSize = 10.5.sp, fontWeight = FontWeight.Medium, letterSpacing = 1.8.sp, color = Color(0xFFF5EFE4)),
                )
            }
        }
    }
}

/** The tap tests hold the opening still at a moment, as the iPhone's previews do, to take its picture. */
object OpeningStill {
    var at by mutableStateOf<Float?>(null)
    /** The held picture is made and on the screen. */
    var drawn by mutableStateOf(false)
}

/** Everything the opening draws from: the dots and the dust, the knight's pictures, and the brushes' scratch space. */
internal class OpeningScene(val dust: GoldDust, val knight: ImageBitmap?, val veins: ImageBitmap?) {
    val layout: OpeningLayout get() = dust.layout
    // Dots are drawn in a few batches by brightness, as round points (ivory and gold apart); the ones in the glass one by one.
    val ivory = Array(DOT_BUCKETS) { FloatArray(dust.count * 2) }
    val gold = Array(DOT_BUCKETS) { FloatArray(dust.count * 2) }
    val ivoryFilled = IntArray(DOT_BUCKETS)
    val goldFilled = IntArray(DOT_BUCKETS)
    val points = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeCap = Paint.Cap.ROUND }
    val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
    val grid = Path()

    companion object {
        const val DOT_BUCKETS = 8

        fun make(context: Context, width: Float, height: Float): OpeningScene {
            val layout = OpeningLayout(width, height)
            val words = sampleWords(context, layout)
            val knight = runCatching { BitmapFactory.decodeResource(context.resources, R.drawable.opening_drop_knight)?.asImageBitmap() }.getOrNull()
            val veins = runCatching { BitmapFactory.decodeResource(context.resources, R.drawable.opening_drop_knight_veins)?.asImageBitmap() }.getOrNull()
            return OpeningScene(GoldDust(layout, words.first, words.second, words.third), knight, veins)
        }

        /**
         * "Beauty / of / Chess" in Cormorant Garamond ("of" in its italic), each word drawn once
         * and sampled on a fine grid: every sample inside a letter is a dot's home, and remembers
         * its word.
         */
        private fun sampleWords(context: Context, layout: OpeningLayout): Triple<FloatArray, FloatArray, ByteArray> {
            val s = layout.scale
            val w = ceil(layout.width).toInt()
            // Only the band the words are in is drawn.
            val h = min(ceil(layout.height), ceil(layout.baselines[2] + 40f * s)).toInt()
            if (w <= 0 || h <= 0) return Triple(FloatArray(0), FloatArray(0), ByteArray(0))
            val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = android.graphics.Canvas(bitmap)
            val upright = runCatching { context.resources.getFont(R.font.cormorant_semibold) }.getOrNull()
            val italic = runCatching { context.resources.getFont(R.font.cormorant_medium_italic) }.getOrNull()
            val lines = listOf(Triple("Beauty", upright, 78f), Triple("of", italic, 44f), Triple("Chess", upright, 78f))
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = android.graphics.Color.WHITE; textAlign = Paint.Align.CENTER }
            val pixels = IntArray(w * h)
            val xs = ArrayList<Float>(8192); val ys = ArrayList<Float>(8192); val words = ArrayList<Byte>(8192)
            for ((index, line) in lines.withIndex()) {
                bitmap.eraseColor(android.graphics.Color.TRANSPARENT)
                paint.typeface = line.second
                paint.textSize = line.third * s
                canvas.drawText(line.first, w / 2f, layout.baselines[index], paint)
                bitmap.getPixels(pixels, 0, w, 0, 0, w, h)
                var y = 0f
                while (y < h) {
                    val row = min(h - 1, y.roundToInt())
                    var x = 0f
                    while (x < w) {
                        val col = min(w - 1, x.roundToInt())
                        if ((pixels[row * w + col] ushr 24) > 108) { xs.add(x); ys.add(y); words.add(index.toByte()) }
                        x += layout.gap
                    }
                    y += layout.gap
                }
            }
            bitmap.recycle()
            return Triple(xs.toFloatArray(), ys.toFloatArray(), words.toByteArray())
        }
    }
}

private val StageEdge = Color(0xFF050508)
private val StageHeart = Color(0xFF13151B)
private val Obsidian = Color(0xFF0D0E11)
/** The champagne gold of the stage's light, the spine, the rings and the skip diamond. */
private val OpeningChampagne = Color(0xFFE8C27A)
private val FloorGold = Color(0xFFEECA82)
private val RingGold = Color(0xFFF2D08C)
private val GridGold = Color(0xFFECC880)
private val SparkGold = Color(1f, 0.88f, 0.55f)
// The dots: ivory for "Beauty" and "Chess", champagne for "of"; each brightens inside the glass.
private const val IVORY_R = 245; private const val IVORY_G = 239; private const val IVORY_B = 228
private const val IVORY_LENS_R = 255; private const val IVORY_LENS_G = 246; private const val IVORY_LENS_B = 224
private const val CHAMP_R = 236; private const val CHAMP_G = 198; private const val CHAMP_B = 122
private const val CHAMP_LENS_R = 255; private const val CHAMP_LENS_G = 236; private const val CHAMP_LENS_B = 185

private fun DrawScope.drawOpening(scene: OpeningScene, t: Float) {
    val layout = scene.layout
    if (size.width < 10f || size.height < 10f) return
    val cx = size.width / 2
    val s = layout.scale

    // The dark obsidian stage with a warm light overhead (it does not move with the camera).
    // Each round light has three colours at most: more than that stops the test phone.
    drawRect(StageEdge)
    drawRect(Brush.radialGradient(0f to StageHeart, 0.48f to Obsidian, 1f to StageEdge, center = Offset(cx, size.height * 0.48f), radius = size.height * 0.72f))
    drawRect(Brush.radialGradient(listOf(OpeningChampagne.copy(alpha = 0.075f), Color.Transparent), center = Offset(cx, size.height * 0.48f), radius = size.height * 0.56f))

    // The slow camera push-in, about the middle of the screen.
    val zoom = OpeningBeat.zoom(t)
    withTransform({ scale(zoom, zoom, Offset(cx, size.height * 0.50f)) }) {
        drawArchitecture(layout, t)
        drawDots(scene, t)

        val knight = layout.knight(t)
        if (!knight.visible) return@withTransform
        val kh = layout.knightHeight * knight.scale
        val kw = kh * layout.knightAspect
        val floorY = layout.floorY
        val box = IntSize(kw.roundToInt(), kh.roundToInt())
        val corner = IntOffset((-kw / 2).roundToInt(), (-kh / 2).roundToInt())
        val near = OpeningBeat.clamp((knight.y - (layout.landY - 210f * s)) / (210f * s))
        val lu = OpeningBeat.clamp((t - OpeningBeat.lands) / 0.85f)
        val veil = OpeningBeat.smoothstep(0.45f, 2.35f, t)

        // A warm halo behind the knight, so its black shape stands off the dark.
        if (veil > 0.005f) {
            val auraR = kh * 0.72f
            val a = 0.22f * veil
            drawCircle(
                Brush.radialGradient(0f to OpeningChampagne.copy(alpha = a), 0.45f to OpeningChampagne.copy(alpha = a * 0.32f), 1f to Color.Transparent, center = Offset(cx, knight.y), radius = auraR),
                radius = auraR, center = Offset(cx, knight.y),
            )
        }

        // A pool of gold light grows on the floor as the knight nears it, with a faint board floor in it.
        if (near > 0.005f) {
            val glowR = kh * 0.56f
            val pool = min(0.72f, 0.56f * near * near)
            withTransform({ translate(cx, floorY); scale(1f, 0.21f, Offset.Zero) }) {
                drawCircle(
                    Brush.radialGradient(0f to FloorGold.copy(alpha = pool), 0.48f to OpeningChampagne.copy(alpha = pool * 0.28f), 1f to Color.Transparent, center = Offset.Zero, radius = glowR),
                    radius = glowR, center = Offset.Zero,
                )
            }
            drawFloorGrid(scene, cx, floorY, glowR, near, s)
        }

        // One thin gold ring and 36 small sparks run out over the floor as it lands.
        if (t > OpeningBeat.lands && lu < 1f) {
            val rx = (50f + lu * 136f) * s
            drawOval(RingGold.copy(alpha = 0.56f * (1 - lu)), topLeft = Offset(cx - rx, floorY - rx * 0.16f), size = Size(rx * 2, rx * 0.32f), style = Stroke(width = 1.1f * s))
        }
        if (t > OpeningBeat.lands && t < OpeningBeat.lands + 0.85f) {
            scene.dust.forEachSpark(t) { x, y, r, bright -> drawCircle(SparkGold.copy(alpha = bright.coerceIn(0f, 1f)), radius = r, center = Offset(x, y)) }
        }

        // Its reflection in the glass floor, fading out below it.
        if (near > 0.005f && scene.knight != null && size.height > floorY) {
            drawIntoCanvas { canvas ->
                canvas.saveLayer(Rect(0f, floorY, size.width, size.height), androidx.compose.ui.graphics.Paint())
                clipRect(0f, floorY, size.width, size.height) {
                    withTransform({ translate(cx, floorY + (floorY - knight.y)); scale(1f, -1f, Offset.Zero) }) {
                        drawImage(scene.knight, dstOffset = corner, dstSize = box, alpha = 0.22f * near, filterQuality = FilterQuality.High)
                    }
                    drawRect(
                        Brush.verticalGradient(listOf(Color.Transparent, Color.Black), startY = floorY, endY = floorY + kh * 0.46f),
                        topLeft = Offset(0f, floorY), size = Size(size.width, size.height - floorY),
                        blendMode = BlendMode.DstOut,
                    )
                }
                canvas.restore()
            }
        }

        // A soft shadow where the foot meets the floor.
        if (near > 0.005f) {
            val occX = kw * 0.37f
            val occY = kw * 0.062f
            withTransform({ translate(cx, floorY); scale(1f, occY / max(occX, 1f), Offset.Zero) }) {
                drawCircle(Brush.radialGradient(listOf(Color.Black.copy(alpha = 0.68f * near * near), Color.Transparent), center = Offset.Zero, radius = occX), radius = occX, center = Offset.Zero)
            }
        }

        drawDust(scene, t)

        // The black knight with gold seams, upright all the way down.
        if (scene.knight != null) {
            withTransform({ translate(cx, knight.y) }) {
                drawImage(scene.knight, dstOffset = corner, dstSize = box, filterQuality = FilterQuality.High)

                // The gold seams light from the foot to the head as it lands, then ease a little.
                if (scene.veins != null && t >= OpeningBeat.ignitionStarts && t <= OpeningBeat.ignitionEnds) {
                    val wave = OpeningBeat.clamp((t - OpeningBeat.ignitionStarts) / 0.46f)
                    val tail = 1f - OpeningBeat.smoothstep(2.90f, OpeningBeat.ignitionEnds, t) * 0.42f
                    val frontY = kh / 2 - wave * kh
                    val band = kh * 0.18f
                    drawIntoCanvas { canvas ->
                        val paint = androidx.compose.ui.graphics.Paint().apply { blendMode = BlendMode.Plus; alpha = tail.coerceIn(0f, 1f) }
                        canvas.saveLayer(Rect(-kw / 2, -kh / 2, kw / 2, kh / 2), paint)
                        drawImage(scene.veins, dstOffset = corner, dstSize = box, filterQuality = FilterQuality.High)
                        // Lit below the front, brightest on it, barely there above it.
                        drawRect(
                            Brush.linearGradient(
                                0f to Color.Black.copy(alpha = 0.62f), 0.5f to Color.Black, 1f to Color.Black.copy(alpha = 0.12f),
                                start = Offset(0f, frontY + band), end = Offset(0f, frontY - band * 0.7f),
                            ),
                            topLeft = Offset(-kw / 2, -kh / 2), size = Size(kw, kh),
                            blendMode = BlendMode.DstIn,
                        )
                        canvas.restore()
                    }
                }
            }
        }
    }
}

/** The fine gold line the knight comes down, and two faint rings around the words and the knight. */
private fun DrawScope.drawArchitecture(layout: OpeningLayout, t: Float) {
    val s = layout.scale
    val cx = size.width / 2
    val axis = OpeningBeat.smoothstep(1.35f, 2.25f, t)
    if (axis > 0.005f) {
        // Above the words, and from under them down to the floor.
        val parts = listOf(
            floatArrayOf(108f * s, layout.baselines[0] - 54f * s, 0f, 0.14f * axis),
            floatArrayOf(layout.baselines[2] + 16f * s, layout.floorY, 0.14f * axis, 0.04f * axis),
        )
        for ((y0, y1, a0, a1) in parts) {
            if (y1 <= y0) continue
            drawRect(
                Brush.verticalGradient(listOf(OpeningChampagne.copy(alpha = a0), OpeningChampagne.copy(alpha = a1)), startY = y0, endY = y1),
                topLeft = Offset(cx - 0.35f * s, y0), size = Size(0.70f * s, y1 - y0),
            )
        }
    }
    val rings = OpeningBeat.smoothstep(0.65f, 2.35f, t)
    if (rings > 0.005f) {
        val centre = Offset(cx, size.height * 0.50f)
        drawCircle(OpeningChampagne.copy(alpha = 0.060f * rings), radius = 158f * s, center = centre, style = Stroke(width = 0.6f * s))
        drawCircle(OpeningChampagne.copy(alpha = 0.038f * rings), radius = 222f * s, center = centre, style = Stroke(width = 0.6f * s))
    }
}

/** A faint board floor in perspective under the knight, strongest in the middle of the pool of light. */
private fun DrawScope.drawFloorGrid(scene: OpeningScene, cx: Float, floorY: Float, glowR: Float, near: Float, s: Float) {
    val top = floorY - 34f * s
    val bottom = top + 170f * s
    val vanishY = floorY - 180f * s
    val path = scene.grid
    path.reset()
    for (col in -3..3) {
        val farX = cx + col * 40f * s
        val nearX = cx + (farX - cx) * ((floorY + 136f * s - vanishY) / (floorY - vanishY))
        path.moveTo(cx + (farX - cx) * 0.80f, floorY - 34f * s)
        path.lineTo(nearX, floorY + 136f * s)
    }
    for (row in floatArrayOf(-27f, -12f, 4f, 22f, 44f, 70f, 102f)) {
        val py = floorY + row * s
        val spread = 152f * s * ((py - vanishY) / (floorY - vanishY))
        path.moveTo(cx - spread, py)
        path.lineTo(cx + spread, py)
    }
    drawIntoCanvas { canvas ->
        canvas.saveLayer(Rect(0f, top, size.width, bottom), androidx.compose.ui.graphics.Paint())
        clipRect(0f, top, size.width, bottom) {
            drawPath(path, GridGold.copy(alpha = 0.11f * near), style = Stroke(width = 0.7f * s))
            val maskR = glowR * 0.90f
            withTransform({ translate(cx, floorY + 4f * s); scale(1f, 0.21f, Offset.Zero) }) {
                drawCircle(
                    Brush.radialGradient(0f to Color.Black, 0.45f to Color.Black.copy(alpha = 0.45f), 1f to Color.Transparent, center = Offset.Zero, radius = maskR),
                    radius = maskR, center = Offset.Zero, blendMode = BlendMode.DstIn,
                )
            }
        }
        canvas.restore()
    }
}

/**
 * The words: dots gather from left to right, twinkle a little, and bulge and brighten inside the
 * glass. Two short gold lines sit either side of "of" once the words are in place.
 */
private fun DrawScope.drawDots(scene: OpeningScene, t: Float) {
    val field = scene.dust
    val s = field.layout.scale
    val cx = size.width / 2

    val bracket = OpeningBeat.smoothstep(1.80f, 2.30f, t) * 0.48f
    if (bracket > 0.005f) {
        val by = field.layout.baselines[1] - 9f * s
        for (side in floatArrayOf(-1f, 1f)) {
            val inner = cx + side * 24f * s
            val outer = cx + side * 56f * s
            drawRect(
                Brush.horizontalGradient(listOf(OpeningChampagne.copy(alpha = bracket), Color.Transparent), startX = inner, endX = outer),
                topLeft = Offset(min(inner, outer), by - 0.4f * s), size = Size(abs(outer - inner), 0.8f * s),
            )
        }
    }

    val gather = OpeningBeat.clamp(t / OpeningBeat.wordsLength)
    val frame = field.frameIndex(t)
    val baseR = field.layout.dotRadius
    val width = size.width
    val buckets = OpeningScene.DOT_BUCKETS
    java.util.Arrays.fill(scene.ivoryFilled, 0)
    java.util.Arrays.fill(scene.goldFilled, 0)
    drawIntoCanvas { canvas ->
        val native = canvas.nativeCanvas
        for (i in 0 until field.count) {
            val delay = field.homeX[i] / width * 0.35f
            val appear = OpeningBeat.clamp(gather * 1.35f - delay)
            if (appear <= 0f) continue
            val twinkle = 0.86f + 0.14f * sin(t * 3.2f + field.phase[i])
            val alpha = min(1f, appear * twinkle * field.shade[i])
            val x = field.x(i, frame); val y = field.y(i, frame, t); val ds = field.size(i, frame)
            val gold = field.isGold(i)
            if (ds > 1.05f) {
                val lift = min(1f, (ds - 1f) * 0.5f) * 0.65f
                if (gold) scene.fill.setARGB(
                    (alpha * 255).roundToInt().coerceIn(0, 255),
                    (CHAMP_R + (CHAMP_LENS_R - CHAMP_R) * lift).roundToInt(),
                    (CHAMP_G + (CHAMP_LENS_G - CHAMP_G) * lift).roundToInt(),
                    (CHAMP_B + (CHAMP_LENS_B - CHAMP_B) * lift).roundToInt(),
                ) else scene.fill.setARGB(
                    (alpha * 255).roundToInt().coerceIn(0, 255),
                    (IVORY_R + (IVORY_LENS_R - IVORY_R) * lift).roundToInt(),
                    (IVORY_G + (IVORY_LENS_G - IVORY_G) * lift).roundToInt(),
                    (IVORY_B + (IVORY_LENS_B - IVORY_B) * lift).roundToInt(),
                )
                native.drawCircle(x, y, baseR * ds, scene.fill)
            } else {
                val b = (alpha * buckets).toInt().coerceIn(0, buckets - 1)
                val into = if (gold) scene.gold else scene.ivory
                val filled = if (gold) scene.goldFilled else scene.ivoryFilled
                val at = filled[b]
                into[b][at] = x
                into[b][at + 1] = y
                filled[b] = at + 2
            }
        }
        scene.points.strokeWidth = baseR * 2
        for (b in 0 until buckets) {
            val a = (((b + 0.5f) / buckets) * 255).roundToInt()
            if (scene.ivoryFilled[b] > 0) {
                scene.points.setARGB(a, IVORY_R, IVORY_G, IVORY_B)
                native.drawPoints(scene.ivory[b], 0, scene.ivoryFilled[b], scene.points)
            }
            if (scene.goldFilled[b] > 0) {
                scene.points.setARGB(a, CHAMP_R, CHAMP_G, CHAMP_B)
                native.drawPoints(scene.gold[b], 0, scene.goldFilled[b], scene.points)
            }
        }
    }
}

/** The gold dust the knight sheds as it falls: soft specks that drift upward and fade. */
private fun DrawScope.drawDust(scene: OpeningScene, t: Float) {
    drawIntoCanvas { canvas ->
        val native = canvas.nativeCanvas
        scene.dust.forEachDust(t) { x, y, r, life ->
            scene.fill.setARGB((life * 0.11f * 255).roundToInt().coerceIn(0, 255), 250, 214, 140)
            native.drawCircle(x, y, r * 2, scene.fill)
            scene.fill.setARGB((life * 0.90f * 255).roundToInt().coerceIn(0, 255), 255, 232, 171)
            native.drawCircle(x, y, r, scene.fill)
        }
    }
}
