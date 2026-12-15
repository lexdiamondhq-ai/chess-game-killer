package com.chessgamekiller.app.game

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.show.reducedMotion
import com.chessgamekiller.app.ui.BoardArt
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.chess.GameStatus
import com.chessgamekiller.chess.Position
import com.chessgamekiller.chess.fileOf
import com.chessgamekiller.chess.rankOf
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * The fallen king by torchlight (the iPhone's TorchFinale.swift, Alex's pick of 2026-12-06): every
 * checkmate, won or lost. The board sinks into the dark, one warm torch glow is left on the mated
 * king, a war horn sounds, a few embers drift up and "Checkmate" appears as if carved in stone.
 * Three seconds in all, a tap skips it, then the summary opens.
 */
data class TorchFinale(
    /** Where the mated king stands. */
    val king: Int,
    /** The mated king is the player's own (defeat) rather than the opponent's (victory). */
    val yours: Boolean,
) {
    /** The line under "Checkmate". */
    val line: String get() = if (yours) "Your king has fallen." else "The king has fallen."

    companion object {
        /** From the dark starting to come in until the summary opens, in seconds. */
        const val length = 3.0f
        /** The embers start once the king is lit. */
        const val lead = 0.6f
        /** How long the dark takes to come in. */
        const val darkTime = 0.7f
        /** "Checkmate" fades in. */
        const val wordsAt = 0.95f
        /** How close the flat board comes in on the king. */
        const val zoom = 1.32f
        /** How long the flat board's zoom takes. */
        const val zoomTime = 2.2f

        /** The finale for a position, when it is checkmate: the side to move is the one mated. */
        fun of(position: Position, status: GameStatus, playWhite: Boolean): TorchFinale? {
            if (status != GameStatus.CHECKMATE) return null
            val king = position.kingSquare(position.whiteToMove)
            if (king !in 0..63) return null
            return TorchFinale(king, yours = position.whiteToMove == playWhite)
        }

        /** The middle of a square on the flat board, as parts of its width and height. */
        fun flatSpot(square: Int, flipped: Boolean): Offset {
            val col = if (flipped) 7 - fileOf(square) else fileOf(square)
            val row = if (flipped) rankOf(square) else 7 - rankOf(square)
            return Offset((col + 0.5f) / 8f, (row + 0.5f) / 8f)
        }

        fun ease(x: Float): Float { val t = x.coerceIn(0f, 1f); return t * t * (3 - 2 * t) }
        fun easeOut(x: Float): Float { val t = x.coerceIn(0f, 1f); return 1 - (1 - t).pow(3) }

        /** How far the flat board has come in on the king, [seconds] into the finale. */
        fun zoomAt(seconds: Float): Float = 1f + (zoom - 1f) * ease(seconds / zoomTime)

        /** The torch's breath, around 1: a few slow waves laid over each other. */
        fun flicker(seconds: Float): Float {
            if (seconds >= length) return 1f
            val wave = 0.5f * sin(seconds * 11.0f) + 0.3f * sin(seconds * 17.3f + 1.1f) + 0.2f * sin(seconds * 5.1f + 2.3f)
            return 1f + 0.12f * wave
        }

        /** The words sit on the half of the board away from the king, so they never cover him. */
        fun wordsHeight(kingY: Float, height: Float): Float = height * (if (kingY < height / 2) 0.74f else 0.26f)
    }
}

/**
 * How the night thins toward the king: clear at the middle, full night at the rim and beyond.
 * Painted once without the graphics chip, 0 to 1, so the finale only has to stretch a picture.
 */
private val NightFalloff: ImageBitmap by lazy {
    val side = 384
    val bitmap = android.graphics.Bitmap.createBitmap(side, side, android.graphics.Bitmap.Config.ARGB_8888)
    val night = Night.toArgb() and 0x00FFFFFF
    fun at(alpha: Float) = ((alpha * 255).roundToInt() shl 24) or night
    val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG or android.graphics.Paint.DITHER_FLAG)
    paint.shader = android.graphics.RadialGradient(
        side / 2f, side / 2f, side / 2f,
        intArrayOf(at(0f), at(0.11f), at(0.69f), at(1f)), floatArrayOf(0f, 0.18f, 0.42f, 1f),
        android.graphics.Shader.TileMode.CLAMP,
    )
    android.graphics.Canvas(bitmap).drawRect(0f, 0f, side.toFloat(), side.toFloat(), paint)
    bitmap.asImageBitmap()
}

private val Night = Color(0xFF050302)
private val VictoryTorch = Color(0xFFF5D076)
private val VictoryEmber = Color(0xFFF6DF9F)
private val VictoryEmberGlow = Color(0xFFD4AF37)
private val DefeatTorch = Color(0xFFFF7B3B)
private val DefeatEmber = Color(0xFFFFB067)
private val DefeatEmberGlow = Color(0xFFD93829)
private val VictoryStone = Color(0xFFF0DFB8)
private val DefeatStone = Color(0xFFE9D3A4)

/**
 * A board with the finale over it. While [finale] is set the dark comes in over [board], the flat
 * board closes in on the king, and [onDone] is called once: after three seconds or on a tap.
 */
@Composable
fun TorchStage(
    finale: TorchFinale?,
    flipped: Boolean,
    modifier: Modifier = Modifier,
    onDone: () -> Unit,
    board: @Composable () -> Unit,
) {
    val context = LocalContext.current
    // The tap tests' rehearsed mate is played in full, whatever the phone says about motion.
    val still = remember { reducedMotion(context) && !GameRehearsal.on }
    val tilted = Progress.tilted && remember { BoardArt.load(context) }
    var seconds by remember(finale) { mutableFloatStateOf(0f) }
    val done by rememberUpdatedState(onDone)

    LaunchedEffect(finale) {
        if (finale == null) return@LaunchedEffect
        val start = withFrameNanos { it }
        while (true) {
            val passed = (withFrameNanos { it } - start) / 1_000_000_000f
            // A tap set the time to the end: stop here.
            if (passed >= TorchFinale.length || seconds >= TorchFinale.length) break
            seconds = passed
        }
        seconds = TorchFinale.length
        done()
    }

    Box(modifier) {
        val spot = finale?.let { TorchFinale.flatSpot(it.king, flipped) }
        val closing = finale != null && !tilted && !still
        Box(
            if (closing && spot != null) {
                Modifier.clipToBounds().graphicsLayer {
                    val s = TorchFinale.zoomAt(seconds)
                    scaleX = s; scaleY = s
                    transformOrigin = TransformOrigin(spot.x, spot.y)
                }
            } else Modifier,
        ) {
            board()
        }
        // The finale lies over the board and does not close in with it, so the words keep their
        // size and place. The board closes in around the king's own square, so he stays put.
        if (finale != null) {
            TorchFinaleLayer(
                // Exactly the board's size: the board may sit in a scrolling column.
                modifier = Modifier.matchParentSize(),
                finale = finale,
                // Reduce Motion: once the dark is coming in, the finished picture stands still.
                seconds = if (still && seconds > 0.4f) TorchFinale.length else seconds,
                still = still,
                zoom = if (closing) TorchFinale.zoomAt(seconds) else 1f,
                // The flat board ends at its frame; the 3D board's picture has air above the far rank.
                framed = !tilted,
                project = { size ->
                    if (tilted) {
                        val k = size.width / BoardArt.width
                        val c = BoardArt.side(flipped).centers[finale.king]
                        // The king's body stands above the middle of his square.
                        Offset(c.x * k, c.y * k - size.width / 8.6f * 0.55f)
                    } else {
                        val s = TorchFinale.flatSpot(finale.king, flipped)
                        Offset(s.x * size.width, s.y * size.height)
                    }
                },
                unit = { size -> if (tilted) size.width / 8.6f else size.width / 8f },
                skip = { if (seconds < TorchFinale.length) { seconds = TorchFinale.length } },
            )
        }
    }
}

/** The finale drawn over a board: night, the torch, embers and the words. */
@Composable
private fun TorchFinaleLayer(
    modifier: Modifier,
    finale: TorchFinale,
    seconds: Float,
    still: Boolean,
    zoom: Float,
    framed: Boolean,
    project: (Size) -> Offset,
    unit: (Size) -> Float,
    skip: () -> Unit,
) {
    val torch = if (finale.yours) DefeatTorch else VictoryTorch
    val ember = if (finale.yours) DefeatEmber else VictoryEmber
    val emberGlow = if (finale.yours) DefeatEmberGlow else VictoryEmberGlow
    val stone = if (finale.yours) DefeatStone else VictoryStone

    BoxWithConstraints(
        modifier
            .testTag("torch-finale")
            .semantics { contentDescription = "Checkmate. ${finale.line} Tap to skip" }
            .pointerInput(finale) { detectTapGestures { skip() } },
    ) {
        val density = LocalDensity.current
        val size = with(density) { Size(maxWidth.toPx(), maxHeight.toPx()) }
        val king = project(size)
        val u = unit(size)

        // The light is as wide as the squares it falls on, which grow as the board closes in.
        Canvas(Modifier.fillMaxSize().then(if (framed) Modifier.clipToBounds() else Modifier)) {
            drawTorch(finale, seconds, still, king, u * zoom, torch, ember, emberGlow)
        }

        // "Checkmate", as if cut into stone, and the line under it.
        val shown = TorchFinale.easeOut((seconds - TorchFinale.wordsAt) / 0.6f)
        val y = TorchFinale.wordsHeight(king.y, size.height)
        val titleSize = with(density) { max(20.dp.toPx(), u * 0.62f).toSp() }
        val lineSize = with(density) { max(13.dp.toPx(), u * 0.30f).toSp() }
        Column(
            Modifier
                .align(Alignment.TopCenter)
                .offset { IntOffset(0, (y - u * 0.75f + (1 - shown) * 8f * density.density).roundToInt()) }
                .graphicsLayer { alpha = shown }
                .background(Brush.radialGradient(listOf(Night.copy(alpha = 0.55f), Night.copy(alpha = 0f)), radius = max(with(density) { 140.dp.toPx() }, u * 4f)))
                .padding(horizontal = with(density) { (u * 0.6f).toDp() }, vertical = with(density) { (u * 0.3f).toDp() }),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(with(density) { max(4.dp.toPx(), u * 0.12f).toDp() }),
        ) {
            Text(
                "CHECKMATE",
                maxLines = 1,
                softWrap = false,
                textAlign = TextAlign.Center,
                style = TextStyle(
                    fontFamily = Fonts.carved,
                    fontSize = titleSize,
                    letterSpacing = (titleSize.value * 0.2f).sp,
                    color = stone,
                    // Cut into the stone: the torch's warmth on the letters.
                    shadow = Shadow(color = torch.copy(alpha = 0.45f), offset = Offset(0f, 2f), blurRadius = 14f * density.density),
                ),
                modifier = Modifier.testTag("torch-title"),
            )
            Text(
                finale.line,
                maxLines = 1,
                softWrap = false,
                textAlign = TextAlign.Center,
                style = TextStyle(fontFamily = FontFamily.Serif, fontStyle = FontStyle.Italic, fontSize = lineSize, color = Color(0xFFC9BFAE)),
                modifier = Modifier.testTag("torch-line"),
            )
        }
    }
}

private fun DrawScope.drawTorch(
    finale: TorchFinale, seconds: Float, still: Boolean, king: Offset, unit: Float,
    torch: Color, ember: Color, emberGlow: Color,
) {
    val dark = TorchFinale.ease(seconds / TorchFinale.darkTime)
    val breath = if (still) 1f else TorchFinale.flicker(seconds)
    val nightStrength = if (finale.yours) 0.93f else 0.88f
    // The torch pool, a little wider as it breathes.
    val pool = unit * 1.62f * breath

    // 1. Night falls over everything but a pool of light around the king.
    // The falloff is a small picture stretched over the board, with plain night around it: a
    // four-step gradient drawn by the graphics chip stopped the test phone dead.
    run {
        val reach = max(pool * 3.6f, unit * 4f)
        val left = (king.x - reach).roundToInt(); val top = (king.y - reach).roundToInt()
        val side = (reach * 2f).roundToInt().coerceAtLeast(1)
        val strength = nightStrength * dark
        // The picture is wider than the board: it stays inside the board's own frame.
        clipRect {
            drawImage(
                NightFalloff, dstOffset = IntOffset(left, top), dstSize = IntSize(side, side),
                alpha = strength, filterQuality = FilterQuality.Medium,
            )
        }
        val night = Night.copy(alpha = strength)
        val right = (left + side).toFloat(); val bottom = (top + side).toFloat()
        if (left > 0) drawRect(night, Offset.Zero, Size(left.toFloat(), size.height))
        if (right < size.width) drawRect(night, Offset(right, 0f), Size(size.width - right, size.height))
        val from = max(0f, left.toFloat()); val to = minOf(size.width, right)
        if (to > from) {
            if (top > 0) drawRect(night, Offset(from, 0f), Size(to - from, top.toFloat()))
            if (bottom < size.height) drawRect(night, Offset(from, bottom), Size(to - from, size.height - bottom))
        }
    }

    // 2. The torch: warm champagne gold on a win, crimson and amber ember light on a loss.
    drawRect(
        Brush.radialGradient(
            listOf(torch.copy(alpha = (0.32f * dark * breath).coerceIn(0f, 1f)), torch.copy(alpha = (0.13f * dark * breath).coerceIn(0f, 1f)), torch.copy(alpha = 0f)),
            center = Offset(king.x, king.y - unit * 0.15f), radius = pool,
        ),
        blendMode = BlendMode.Plus,
    )

    // 3. Embers drifting up from the torch once the king is lit, gone by the end.
    val lit = seconds - TorchFinale.lead
    if (lit <= 0f || still) return
    val fadeOut = 1f - TorchFinale.ease((seconds - (TorchFinale.length - 0.5f)) / 0.5f)
    for (index in 0 until 18) {
        val seed = index.toFloat()
        val speed = 0.55f + 0.25f * (0.5f + 0.5f * sin(seed * 3.7f))
        // Each ember sets off a moment after the one before, so none pops in mid-air.
        val run = lit * speed - seed * 0.055f
        if (run <= 0f) continue
        val rise = run % 1f
        val sway = sin(seed * 2.1f + lit * 2.4f) * unit * 0.18f
        val x = king.x + sin(seed * 2.39996f) * unit * 0.85f + sway
        val y = king.y - unit * (0.1f + 2.3f * rise)
        val alpha = (sin(rise * PI.toFloat()) * 0.9f * fadeOut).coerceIn(0f, 1f)
        val r = max(1f, unit * (if (index % 3 == 0) 0.045f else 0.03f))
        drawCircle(emberGlow.copy(alpha = 0.30f * alpha), radius = r * 2.6f, center = Offset(x, y), blendMode = BlendMode.Plus)
        drawCircle(ember.copy(alpha = alpha), radius = r, center = Offset(x, y), blendMode = BlendMode.Plus)
    }
}
