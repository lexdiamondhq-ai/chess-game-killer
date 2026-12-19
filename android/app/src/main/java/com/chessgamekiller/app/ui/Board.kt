package com.chessgamekiller.app.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.offset
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.IntOffset
import kotlin.math.roundToInt
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.R
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import com.chessgamekiller.chess.fileOf
import com.chessgamekiller.chess.rankOf
import com.chessgamekiller.chess.squareName
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin

/** An arrow drawn on the board: good (green), bad (red), info (the coach's blue) or best (gold). */
data class BoardArrow(val from: Int, val to: Int, val tone: Tone = Tone.INFO) {
    enum class Tone { GOOD, BAD, INFO, BEST }
}

fun pieceDrawable(c: Char): Int = when (c) {
    'K' -> R.drawable.piece_wk; 'Q' -> R.drawable.piece_wq; 'R' -> R.drawable.piece_wr
    'B' -> R.drawable.piece_wb; 'N' -> R.drawable.piece_wn; 'P' -> R.drawable.piece_wp
    'k' -> R.drawable.piece_bk; 'q' -> R.drawable.piece_bq; 'r' -> R.drawable.piece_br
    'b' -> R.drawable.piece_bb; 'n' -> R.drawable.piece_bn; else -> R.drawable.piece_bp
}

/** The flat board's own pieces: the iPhone's Floating Cut-outs, which go with its Gilded marble. */
fun cutoutDrawable(c: Char): Int = when (c) {
    'K' -> R.drawable.cutout_wk; 'Q' -> R.drawable.cutout_wq; 'R' -> R.drawable.cutout_wr
    'B' -> R.drawable.cutout_wb; 'N' -> R.drawable.cutout_wn; 'P' -> R.drawable.cutout_wp
    'k' -> R.drawable.cutout_bk; 'q' -> R.drawable.cutout_bq; 'r' -> R.drawable.cutout_br
    'b' -> R.drawable.cutout_bb; 'n' -> R.drawable.cutout_bn; else -> R.drawable.cutout_bp
}

private fun cutoutShadowDrawable(c: Char): Int = when (c.lowercaseChar()) {
    'k' -> R.drawable.cutout_shadow_k; 'q' -> R.drawable.cutout_shadow_q; 'r' -> R.drawable.cutout_shadow_r
    'b' -> R.drawable.cutout_shadow_b; 'n' -> R.drawable.cutout_shadow_n; else -> R.drawable.cutout_shadow_p
}

/**
 * A cut-out piece filling the square it is given, with its soft shadow down and to the right, at
 * the iPhone's size for that piece (CutoutSet). [modifier] sets the square.
 */
@Composable
private fun CutoutPiece(piece: Char, modifier: Modifier = Modifier) {
    val span = CutoutSet.span(piece)
    Box(modifier) {
        Image(
            painterResource(cutoutShadowDrawable(piece)),
            contentDescription = null,
            modifier = Modifier.fillMaxSize().graphicsLayer {
                scaleX = span; scaleY = span
                translationX = size.width * CutoutSet.SHADOW_X; translationY = size.height * CutoutSet.SHADOW_Y
                alpha = CutoutSet.SHADOW_ALPHA
            },
        )
        Image(
            painterResource(cutoutDrawable(piece)),
            contentDescription = null,
            modifier = Modifier.fillMaxSize().graphicsLayer { scaleX = span; scaleY = span },
        )
    }
}

private fun pieceName(c: Char): String {
    val color = if (c.isUpperCase()) "White" else "Black"
    val kind = when (c.lowercaseChar()) {
        'k' -> "king"; 'q' -> "queen"; 'r' -> "rook"; 'b' -> "bishop"; 'n' -> "knight"; else -> "pawn"
    }
    return "$color $kind"
}

/**
 * The flat board, in the iPhone's default look: Gilded marble (cream and rich brown stone with
 * dark veins) under the Floating Cut-out pieces. Tap a piece, then tap where it goes. With [onSquareTap] set it only reports taps
 * (the piece editor). Every square carries a test tag like "square-e2" for the tap tests.
 */
@Composable
fun ChessBoard(
    position: Position,
    modifier: Modifier = Modifier,
    flipped: Boolean = false,
    lastMove: Move? = null,
    arrows: List<BoardArrow> = emptyList(),
    interactive: Boolean = true,
    highlights: Set<Int> = emptySet(),
    /** Squares tinted by a lesson or drill: green found, red wrong, yellow a hint. */
    marks: Map<Int, Color> = emptyMap(),
    /** Small words on squares, from a lesson ("3", "x"). */
    labels: Map<Int, String> = emptyMap(),
    onMove: (Move) -> Unit = {},
    onSquareTap: ((Int) -> Unit)? = null,
    /** Letters and numbers on the edge squares; off on a small board. */
    coordinates: Boolean = com.chessgamekiller.app.Progress.coordinatesOn,
    /** Square tags for the tap tests; off on a small board so they stay unique. */
    tagged: Boolean = true,
) {
    var selected by remember { mutableStateOf<Int?>(null) }
    var promotion by remember { mutableStateOf<Pair<Int, Int>?>(null) }
    // The move under way glides from its old square (the iPhone's snappy 0.22 s), starting on
    // the very frame the position changes. A piece set down by hand is already there.
    val follower = remember { GlideFollower(position) }
    val glides = remember(position.fen) { follower.take(position) }
    val glide = remember(position.fen) { Animatable(if (glides.isEmpty()) 1f else 0f) }
    // The piece in your hand: where it was picked up, and where the finger is now.
    var carried by remember { mutableStateOf<Int?>(null) }
    var carryPoint by remember { mutableStateOf<Offset?>(null) }
    var fresh by remember { mutableStateOf(false) }
    LaunchedEffect(position.fen) {
        selected = null; carried = null; carryPoint = null
        if (glide.value < 1f) glide.animateTo(1f, tween(220, easing = FastOutSlowInEasing))
    }

    val legal = remember(position.fen) { position.legalMoves() }
    val targets = selected?.let { s -> legal.filter { it.from == s }.map { it.to }.toSet() } ?: emptySet()
    val checkSquare = if (position.inCheck) position.kingSquare(position.whiteToMove) else -1

    fun tap(square: Int) {
        if (onSquareTap != null) { onSquareTap(square); return }
        if (!interactive) return
        val piece = position[square]
        val mine = piece != '.' && piece.isUpperCase() == position.whiteToMove
        val from = selected
        when {
            from != null && square in targets -> {
                if (position.needsPromotion(from, square)) promotion = from to square
                else onMove(Move(from, square))
                selected = null
            }
            mine -> selected = if (selected == square) null else square
            else -> selected = null
        }
    }

    fun mine(square: Int?): Boolean =
        interactive && onSquareTap == null && square != null && position[square] != '.' && position[square].isUpperCase() == position.whiteToMove

    /** The square under a point on a board [width] wide. */
    fun squareAt(point: Offset, width: Float): Int? {
        val col = (point.x / (width / 8f)).toInt()
        val row = (point.y / (width / 8f)).toInt()
        if (point.x < 0f || point.y < 0f || col !in 0..7 || row !in 0..7) return null
        return (if (flipped) row else 7 - row) * 8 + (if (flipped) 7 - col else col)
    }

    // The finger: the piece under it is picked the moment it lands; a finger that travels
    // carries the piece, and it is set down on the square it is let go over.
    var boardWidth by remember { mutableStateOf(0f) }
    val hands by rememberUpdatedState(
        BoardHands(
            down = { at ->
                val square = squareAt(at, boardWidth)
                if (square != null && mine(square)) {
                    fresh = selected != square
                    selected = square
                    true
                } else false
            },
            tap = { at ->
                val square = squareAt(at, boardWidth)
                when {
                    square == null -> selected = null
                    mine(square) -> if (!fresh) selected = null
                    else -> tap(square)
                }
            },
            carry = { start, now ->
                if (carried == null) carried = squareAt(start, boardWidth)?.takeIf { mine(it) }
                if (carried != null) carryPoint = now
            },
            drop = { at ->
                val from = carried
                val to = squareAt(at, boardWidth)
                carried = null; carryPoint = null
                if (from != null && to != null && legal.any { it.from == from && it.to == to }) {
                    if (position.needsPromotion(from, to)) promotion = from to to
                    else { follower.placed = from; onMove(Move(from, to)) }
                    selected = null
                }
            },
            cancel = { carried = null; carryPoint = null },
        ),
    )
    val hover = carryPoint?.let { squareAt(it, boardWidth) }?.takeIf { it in targets }
    val inHand = carried?.takeIf { carryPoint != null && position[it] != '.' }
    val landing = glides.map { it.to }.toSet()

    BoxWithConstraints(
        modifier
            .fillMaxWidth()
            .aspectRatio(1f)
            .clip(RoundedCornerShape(6.dp))
            .border(1.dp, Palette.gold.copy(alpha = 0.45f), RoundedCornerShape(6.dp))
            .then(if (tagged) Modifier.testTag("board") else Modifier)
            .pointerInput(Unit) {
                boardTouches(
                    onDown = { boardWidth = size.width.toFloat(); hands.down(it) },
                    onTap = { hands.tap(it) },
                    onCarry = { start, now -> hands.carry(start, now) },
                    onDrop = { _, at -> hands.drop(at) },
                    onCancel = { hands.cancel() },
                )
            },
    ) {
        val cell = maxWidth / 8
        // The Gilded marble under the squares. Seen from Black's side the stone turns with the
        // board, which keeps the light and dark squares where they belong.
        Image(
            painterResource(R.drawable.board_gilded),
            contentDescription = null,
            contentScale = androidx.compose.ui.layout.ContentScale.FillBounds,
            modifier = Modifier.fillMaxSize().background(Palette.darkSquare).graphicsLayer { rotationZ = if (flipped) 180f else 0f },
        )
        Column(Modifier.fillMaxSize()) {
            for (row in 0..7) {
                Row(Modifier.fillMaxWidth().weight(1f)) {
                    for (col in 0..7) {
                        val file = if (flipped) 7 - col else col
                        val rank = if (flipped) row else 7 - row
                        val sq = rank * 8 + file
                        val light = (file + rank) % 2 == 1
                        val piece = position[sq]
                        Box(
                            Modifier
                                .weight(1f)
                                .fillMaxSize()
                                .background(
                                    when {
                                        sq == selected -> Palette.selected
                                        sq in marks -> marks.getValue(sq).copy(alpha = 0.5f)
                                        sq in highlights -> Palette.info.copy(alpha = 0.35f)
                                        lastMove != null && (sq == lastMove.from || sq == lastMove.to) -> Palette.lastMove
                                        else -> Color.Transparent
                                    },
                                )
                                .then(if (tagged) Modifier.testTag("square-${squareName(sq)}") else Modifier)
                                .then(if (sq == hover) Modifier.border(3.dp, Palette.hintDot) else Modifier)
                                .semantics(mergeDescendants = true) {
                                    contentDescription = squareName(sq) + if (piece != '.') ", " + pieceName(piece) else ""
                                    onClick { tap(sq); true }
                                },
                            contentAlignment = Alignment.Center,
                        ) {
                            if (sq == checkSquare) {
                                Box(Modifier.fillMaxSize().background(
                                    androidx.compose.ui.graphics.Brush.radialGradient(
                                        listOf(Palette.check.copy(alpha = 0.85f), Color.Transparent),
                                    ),
                                ))
                            }
                            if (piece != '.') {
                                CutoutPiece(
                                    piece,
                                    modifier = Modifier.fillMaxSize().then(
                                        when {
                                            // In your hand: a faint print stays on its square.
                                            sq == inHand -> Modifier.alpha(0.3f)
                                            // On its way here: the gliding copy stands in until it lands.
                                            sq in landing -> Modifier.graphicsLayer { alpha = if (glide.value < 1f) 0f else 1f }
                                            else -> Modifier
                                        },
                                    ),
                                )
                            }
                            labels[sq]?.let { word ->
                                Box(
                                    Modifier.align(Alignment.Center).clip(RoundedCornerShape(50))
                                        .background(Color(0xCC1A140F)).padding(horizontal = 5.dp, vertical = 1.dp),
                                ) { Text(word, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Palette.goldTop) }
                            }
                            if (sq in targets) {
                                if (piece == '.') Box(Modifier.size(cell * 0.3f).clip(CircleShape).background(Palette.hintDot))
                                else Box(Modifier.fillMaxSize().padding(2.dp).border(3.dp, Palette.hintDot, CircleShape))
                            }
                            // Coordinates on the edge squares.
                            if (coordinates && col == 0) Text(
                                "${'1' + rank}",
                                fontSize = 9.sp, fontWeight = FontWeight.SemiBold,
                                color = if (light) Palette.labelOnLight else Palette.labelOnDark,
                                modifier = Modifier.align(Alignment.TopStart).padding(start = 2.dp, top = 1.dp),
                            )
                            if (coordinates && row == 7) Text(
                                "${'a' + file}",
                                fontSize = 9.sp, fontWeight = FontWeight.SemiBold,
                                color = if (light) Palette.labelOnLight else Palette.labelOnDark,
                                modifier = Modifier.align(Alignment.BottomEnd).padding(end = 3.dp, bottom = 1.dp),
                            )
                        }
                    }
                }
            }
        }
        // The pieces on their way: each slides from its old square, and a taken piece fades under it.
        fun corner(sq: Int): Offset {
            val col = if (flipped) 7 - fileOf(sq) else fileOf(sq)
            val row = if (flipped) rankOf(sq) else 7 - rankOf(sq)
            return Offset(col.toFloat(), row.toFloat())
        }
        for (g in glides) {
            val piece = position[g.to]
            if (piece == '.') continue
            val from = corner(g.from); val to = corner(g.to)
            g.taken?.let { taken ->
                CutoutPiece(
                    taken,
                    modifier = Modifier
                        .offset { IntOffset((to.x * cell.toPx()).roundToInt(), (to.y * cell.toPx()).roundToInt()) }
                        .size(cell)
                        .graphicsLayer { alpha = (1f - glide.value).coerceIn(0f, 1f) },
                )
            }
            CutoutPiece(
                piece,
                modifier = Modifier
                    .offset {
                        val at = from + (to - from) * glide.value
                        IntOffset((at.x * cell.toPx()).roundToInt(), (at.y * cell.toPx()).roundToInt())
                    }
                    .size(cell)
                    .graphicsLayer { alpha = if (glide.value < 1f) 1f else 0f },
            )
        }
        // The piece in your hand, a little larger, riding just above the finger.
        val point = carryPoint
        if (inHand != null && point != null) {
            val big = cell * 1.5f
            CutoutPiece(
                position[inHand],
                modifier = Modifier
                    .offset { IntOffset((point.x - big.toPx() / 2).roundToInt(), (point.y - big.toPx() * 0.85f).roundToInt()) }
                    .size(big),
            )
        }
        if (arrows.isNotEmpty()) {
            Canvas(Modifier.fillMaxSize()) {
                val s = size.width / 8
                fun center(sq: Int): Offset {
                    val col = if (flipped) 7 - fileOf(sq) else fileOf(sq)
                    val row = if (flipped) rankOf(sq) else 7 - rankOf(sq)
                    return Offset(col * s + s / 2, row * s + s / 2)
                }
                for (a in arrows) {
                    val color = when (a.tone) {
                        BoardArrow.Tone.GOOD -> Palette.good
                        BoardArrow.Tone.BAD -> Palette.bad
                        BoardArrow.Tone.INFO -> Palette.info
                        BoardArrow.Tone.BEST -> Palette.gold
                    }.copy(alpha = 0.85f)
                    val start = center(a.from)
                    val end = center(a.to)
                    val angle = atan2(end.y - start.y, end.x - start.x)
                    val head = s * 0.42f
                    // Start at the piece's edge, not its middle, so the piece stays visible.
                    val lift = Offset(cos(angle) * s * 0.3f, sin(angle) * s * 0.3f)
                    val shaftEnd = Offset(end.x - cos(angle) * head * 0.8f, end.y - sin(angle) * head * 0.8f)
                    drawLine(color, start + lift, shaftEnd, strokeWidth = s * 0.16f, cap = StrokeCap.Round)
                    val path = Path().apply {
                        moveTo(end.x, end.y)
                        lineTo(end.x - cos(angle - 0.5f) * head, end.y - sin(angle - 0.5f) * head)
                        lineTo(end.x - cos(angle + 0.5f) * head, end.y - sin(angle + 0.5f) * head)
                        close()
                    }
                    drawPath(path, color)
                }
            }
        }
    }

    promotion?.let { (from, to) ->
        val white = position.whiteToMove
        AlertDialog(
            onDismissRequest = { promotion = null },
            containerColor = Palette.card,
            title = { Text("Promote to", style = Type.heading) },
            text = {
                Row(horizontalArrangement = Arrangement.SpaceEvenly, modifier = Modifier.fillMaxWidth()) {
                    for (p in "qrbn") {
                        val c = if (white) p.uppercaseChar() else p
                        Image(
                            painterResource(cutoutDrawable(c)),
                            contentDescription = pieceName(c),
                            modifier = Modifier
                                .size(56.dp)
                                .testTag("promote-$p")
                                .clickable { promotion = null; onMove(Move(from, to, p)) },
                        )
                    }
                }
            },
            confirmButton = {},
        )
    }
}
