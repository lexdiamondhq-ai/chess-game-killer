package com.chessgamekiller.app.show

import android.graphics.BitmapFactory
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * Between screens on the big jumps, as on the iPhone (KintsugiTransition.swift and
 * CastleDoorsTransition.swift): the black stone knight with gold seams rises over an obsidian veil
 * and the next screen shows through as it lifts; into a room of the castle, two tall wooden doors
 * with gold trim swing shut and open again onto the room. The new screen is set up while the
 * screen is covered. The tabs, the You panel and Play keep their own moves.
 */
object Curtain {
    enum class Kind(val seconds: Float, val midpoint: Float) {
        /** A door on Home to its screen: Your games, the army. */
        FAST(0.46f, 0.45f),
        /** Into the rivals' hall. */
        HERO(0.72f, 0.45f),
        /** Into Trophy Hall, Famous Games or the Dungeon. */
        DOORS(1.1f, 0.38f),
    }

    class Run(val kind: Kind, val swap: () -> Unit)

    /** The move on the screen now, if any. */
    var run by mutableStateOf<Run?>(null)
        private set

    /** The tap tests go straight to the next screen, unless one of them asks to see the move. */
    var rehearsal = false

    /** The doors are shut from here until they open. */
    const val doorsShutAt = 0.3f
    const val doorsOpenFrom = 0.46f

    fun knight(hero: Boolean = false, swap: () -> Unit) = play(if (hero) Kind.HERO else Kind.FAST, swap)

    fun castleDoors(swap: () -> Unit) = play(Kind.DOORS, swap)

    /** While one move is up a second jump just happens, without a second knight. */
    private fun play(kind: Kind, swap: () -> Unit) {
        if (run != null || (UnderTest.on && !rehearsal)) { swap(); return }
        run = Run(kind, swap)
    }

    internal fun finished(which: Run) { if (run === which) run = null }

    fun smooth(x: Float): Float { val t = x.coerceIn(0f, 1f); return t * t * (3 - 2 * t) }
    fun easeOut(x: Float): Float { val t = x.coerceIn(0f, 1f); return 1 - (1 - t).pow(3) }
    fun easeInOut(x: Float): Float { val t = x.coerceIn(0f, 1f); return if (t < 0.5f) 4 * t * t * t else 1 - (-2 * t + 2).pow(3) / 2 }

    /** How far the doors stand open, in degrees: 90 before they swing in, 0 shut, -95 swung out of the way. */
    fun doorAngle(p: Float): Float = when {
        p < doorsShutAt -> 90f * (1 - easeOut(p / doorsShutAt))
        p < doorsOpenFrom -> 0f
        else -> -95f * easeInOut((p - doorsOpenFrom) / (1 - doorsOpenFrom))
    }

    /** How dark the knight's veil is. */
    fun veil(p: Float): Float = when {
        p < 0.25f -> smooth(p / 0.25f) * 0.94f
        p < 0.62f -> 0.94f
        else -> (1 - smooth((p - 0.62f) / 0.38f)) * 0.94f
    }

    /** How much of the knight shows. */
    fun knightShown(p: Float): Float = when {
        p < 0.18f -> smooth(p / 0.18f)
        p < 0.68f -> 1f
        else -> 1 - smooth((p - 0.68f) / 0.32f)
    }
}

private val Obsidian = Color(0xFF0D0E11)
private val Champagne = Color(0xFFE9CF8F)
private val KintsugiGold = Color(0xFFD4AF37)
private val DoorGold = Color(0xFFC9A35C)
private val WoodDark = Color(0xFF22180F)
private val WoodLight = Color(0xFF3A2A1A)
private val WoodMid = Color(0xFF2A1F14)
private val DoorLight = Color(0xFFFFC773)

/** Draws the move over everything: the last thing in the app's root. */
@Composable
fun CurtainHost() {
    val context = LocalContext.current
    // The knight's two pictures are read off the main thread, well before the first jump.
    val knight by produceState<ImageBitmap?>(null) {
        value = withContext(Dispatchers.IO) { runCatching { BitmapFactory.decodeResource(context.resources, R.drawable.kintsugi_knight)?.asImageBitmap() }.getOrNull() }
    }
    val veins by produceState<ImageBitmap?>(null) {
        value = withContext(Dispatchers.IO) { runCatching { BitmapFactory.decodeResource(context.resources, R.drawable.kintsugi_knight_veins)?.asImageBitmap() }.getOrNull() }
    }
    val run = Curtain.run ?: return
    // A rehearsed move is shown in full, whatever the phone says about motion.
    val still = remember(run) { reducedMotion(context) && !Curtain.rehearsal }
    val haptics = LocalHapticFeedback.current
    var progress by remember(run) { mutableFloatStateOf(0f) }
    var swapped by remember(run) { mutableStateOf(false) }

    LaunchedEffect(run) {
        val seconds = if (still) (if (run.kind == Curtain.Kind.DOORS) 0.3f else 0.24f) else run.kind.seconds
        val midpoint = if (still) 0.5f else run.kind.midpoint
        var thudded = false
        val start = withFrameNanos { it }
        while (progress < 1f) {
            val p = ((withFrameNanos { it } - start) / 1_000_000_000f / seconds).coerceIn(0f, 1f)
            if (run.kind == Curtain.Kind.DOORS && !thudded && !still && p >= Curtain.doorsShutAt) {
                thudded = true
                if (Progress.hapticsOn) haptics.performHapticFeedback(HapticFeedbackType.LongPress)
            }
            if (!swapped && p >= midpoint) { swapped = true; run.swap() }
            progress = p
        }
        if (!swapped) { swapped = true; run.swap() }
        Curtain.finished(run)
    }

    Box(
        Modifier
            .fillMaxSize()
            .testTag(if (run.kind == Curtain.Kind.DOORS) "castle-doors" else "kintsugi-knight")
            // Until the new screen is there, a finger lands on the curtain; from then on, on the screen.
            .then(if (swapped) Modifier else Modifier.pointerInput(run) { detectTapGestures { } }),
    ) {
        when {
            run.kind == Curtain.Kind.DOORS && still -> Canvas(Modifier.fillMaxSize()) {
                // A short plain fade through dark wood.
                drawRect(WoodDark.copy(alpha = if (progress < 0.5f) progress / 0.5f else (1 - progress) / 0.5f))
            }
            run.kind == Curtain.Kind.DOORS -> CastleDoors(progress)
            else -> KintsugiKnight(progress, hero = run.kind == Curtain.Kind.HERO, still = still, knight = knight, veins = veins)
        }
    }
}

@Composable
private fun CastleDoors(p: Float) {
    val angle = Curtain.doorAngle(p)
    val opening = if (p > Curtain.doorsOpenFrom) (p - Curtain.doorsOpenFrom) / (1 - Curtain.doorsOpenFrom) else 0f
    val density = LocalDensity.current.density
    Box(Modifier.fillMaxSize()) {
        // Warm light spills through the gap as the doors part.
        Canvas(Modifier.fillMaxSize()) {
            val glow = 0.35f * sin(min(opening * 2.2f, 1f) * PI.toFloat())
            if (glow > 0f) drawRect(DoorLight.copy(alpha = glow.coerceIn(0f, 1f)), blendMode = BlendMode.Plus)
        }
        // They fade out at the very end so no edge lingers at the sides.
        Row(Modifier.fillMaxSize().graphicsLayer { alpha = 1 - Curtain.smooth((p - 0.9f) / 0.1f) }) {
            DoorLeaf(
                left = true,
                modifier = Modifier.weight(1f).fillMaxHeight().graphicsLayer {
                    rotationY = -angle
                    transformOrigin = TransformOrigin(0f, 0.5f)
                    cameraDistance = 26f * density
                },
            )
            DoorLeaf(
                left = false,
                modifier = Modifier.weight(1f).fillMaxHeight().graphicsLayer {
                    rotationY = angle
                    transformOrigin = TransformOrigin(1f, 0.5f)
                    cameraDistance = 26f * density
                },
            )
        }
    }
}

/** One leaf: dark wood in planks, a gold arch inlaid, an iron ring by the seam. */
@Composable
private fun DoorLeaf(left: Boolean, modifier: Modifier) {
    Canvas(modifier) {
        val w = size.width; val h = size.height
        drawRect(Brush.horizontalGradient(if (left) listOf(WoodDark, WoodLight, WoodMid) else listOf(WoodMid, WoodLight, WoodDark)))
        // Planks.
        for (i in 1..4) drawRect(Color.Black.copy(alpha = 0.18f), topLeft = Offset(w * i / 4f - 1.dp.toPx(), 0f), size = Size(1.dp.toPx(), h))
        // The gold arch inlaid in each leaf.
        val inset = 18.dp.toPx()
        val arch = Rect(inset, inset + 30.dp.toPx(), w - inset, h - inset - 24.dp.toPx())
        val top = min(w * 0.42f, arch.width / 2)
        val foot = 6.dp.toPx()
        drawPath(
            Path().apply { addRoundRect(RoundRect(arch, topLeft = CornerRadius(top), topRight = CornerRadius(top), bottomRight = CornerRadius(foot), bottomLeft = CornerRadius(foot))) },
            DoorGold.copy(alpha = 0.85f),
            style = Stroke(width = 2.dp.toPx()),
        )
        // The iron ring by the seam.
        val ring = 10.dp.toPx()
        val x = if (left) w - 14.dp.toPx() - ring else 14.dp.toPx() + ring
        drawCircle(DoorGold, radius = ring - 1.5.dp.toPx(), center = Offset(x, h / 2), style = Stroke(width = 3.dp.toPx()))
        // The seam where the two leaves meet.
        val seam = 1.5.dp.toPx()
        drawRect(DoorGold.copy(alpha = 0.9f), topLeft = Offset(if (left) w - seam else 0f, 0f), size = Size(seam, h))
    }
}

@Composable
private fun KintsugiKnight(p: Float, hero: Boolean, still: Boolean, knight: ImageBitmap?, veins: ImageBitmap?) {
    val side: Dp = if (hero) 240.dp else 196.dp
    val enter = Curtain.smooth(min(p / 0.35f, 1f))
    val exit = Curtain.smooth(max((p - 0.68f) / 0.32f, 0f))
    val sheen = Curtain.smooth(((p - 0.14f) / 0.56f).coerceIn(0f, 1f))
    val ring = Curtain.smooth(((p - 0.18f) / 0.64f).coerceIn(0f, 1f))
    val density = LocalDensity.current.density
    BoxWithConstraints(Modifier.fillMaxSize()) {
        Canvas(Modifier.fillMaxSize()) { drawRect(Obsidian.copy(alpha = Curtain.veil(p))) }
        Canvas(
            Modifier
                .align(Alignment.Center)
                .offset(y = if (still) 0.dp else (-12f * exit).dp)
                .size(side)
                .graphicsLayer {
                    alpha = Curtain.knightShown(p)
                    if (!still) {
                        val s = 0.88f + 0.12f * enter + 0.06f * exit
                        scaleX = s; scaleY = s
                        rotationY = -11f * (1 - enter) + 6f * exit
                        cameraDistance = 14f * density
                    }
                },
        ) {
            val box = IntSize(size.width.roundToInt(), size.height.roundToInt())
            if (!still) {
                // The hairline gold ring under the knight's collar, opening out like an iris.
                val w = size.width * (0.44f + 2.8f * ring)
                val h = size.height * (0.095f + 0.62f * ring)
                val centre = Offset(size.width * 0.482f, size.height * 0.942f)
                drawOval(
                    Brush.horizontalGradient(listOf(Champagne.copy(alpha = 0.85f), KintsugiGold.copy(alpha = 0.45f), Champagne.copy(alpha = 0.85f)), startX = centre.x - w / 2, endX = centre.x + w / 2),
                    topLeft = Offset(centre.x - w / 2, centre.y - h / 2),
                    size = Size(w, h),
                    alpha = ((1 - exit) * (1 - 0.55f * ring)).coerceIn(0f, 1f),
                    style = Stroke(width = max(0.8f, 1.6f - 0.7f * ring) * density),
                )
            }
            if (knight != null) drawImage(knight, dstSize = box)
            if (veins != null && !still) {
                // The gold seams, collar and eyes, with a warm light running through them.
                drawIntoCanvas { canvas ->
                    val paint = Paint().apply {
                        blendMode = BlendMode.Plus
                        alpha = (0.92f * (1 - exit * 0.4f)).coerceIn(0f, 1f)
                    }
                    canvas.saveLayer(Rect(Offset.Zero, size), paint)
                    drawImage(veins, dstSize = box)
                    val a = max(0f, sheen * 1.4f - 0.45f)
                    val b = (sheen * 1.4f - 0.15f).coerceIn(a, 1f)
                    val c = min(1f, sheen * 1.4f + 0.15f).coerceAtLeast(b)
                    drawRect(
                        Brush.linearGradient(
                            a to Color.Transparent, b to Champagne.copy(alpha = 0.95f), c to Color.Transparent,
                            start = Offset(0f, size.height), end = Offset(size.width, 0f),
                        ),
                        blendMode = BlendMode.SrcAtop,
                    )
                    canvas.restore()
                }
            }
        }
    }
}
