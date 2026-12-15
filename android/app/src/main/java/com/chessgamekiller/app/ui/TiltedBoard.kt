package com.chessgamekiller.app.ui

import android.content.Context
import android.graphics.BitmapFactory
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.chessgamekiller.app.Progress
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import com.chessgamekiller.chess.fileOf
import com.chessgamekiller.chess.rankOf
import com.chessgamekiller.chess.squareName
import org.json.JSONObject
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * What the pieces on the tilted board are made of, as in the iPhone's Settings > Pieces
 * (Sculpted/PieceSet.swift): the same six sets, the same names and lines.
 */
enum class PieceSet(val id: String, val title: String, val blurb: String) {
    STONE("stone", "Stone", "The board's own carved stone"),
    BLACK_PEARL("blackPearl", "Black Pearl", "Mother of pearl and black pearl, in platinum"),
    JADE("jade", "Imperial Jade", "Pale jade and onyx, with gold and rubies"),
    CRYSTAL("crystal", "Crystal", "Clear and smoked crystal, in gold"),
    SOVEREIGN("sovereign", "Sovereign", "Polished gold against blackened silver"),
    PORCELAIN("porcelain", "Porcelain", "White porcelain painted in cobalt"),
}

/**
 * The iPhone's 3D board, drawn once on a Mac by the iPhone app itself (AndroidBoardArtTests) and
 * bundled in assets/board: the empty gilded board seen from each side, every piece of every set
 * standing on it with its shadow, and where each square lies on the picture. The Android board
 * lays those pictures out exactly where the iPhone's camera would see them.
 */
object BoardArt {
    class Side(
        val board: ImageBitmap,
        /** The 81 corners of the squares, rank by rank from a1's corner. */
        val corners: List<Offset>,
        /** Each square's middle (rank * 8 + file) and how much larger a piece stands there than on e4. */
        val centers: List<Offset>,
        val scales: List<Float>,
    ) {
        fun corner(file: Int, rank: Int) = corners[rank * 9 + file]
    }

    class Sprite(val image: ImageBitmap, val foot: Offset) {
        private val pixels by lazy { IntArray(image.width * image.height).also { image.readPixels(it) } }
        /** Whether the piece itself (not its shadow) is at this point of the picture. */
        fun solidAt(x: Int, y: Int): Boolean {
            if (x !in 0 until image.width || y !in 0 until image.height) return false
            return (pixels[y * image.width + x] ushr 24) > 235
        }
    }

    var width = 1f; private set
    var height = 1f; private set
    private var json: JSONObject? = null
    private val sides = HashMap<Boolean, Side>()
    private val sprites = HashMap<String, Sprite>()
    private lateinit var appContext: Context

    /** Whether the art is in the app. */
    fun load(context: Context): Boolean {
        if (json != null) return true
        appContext = context.applicationContext
        val text = runCatching { context.assets.open("board/board.json").bufferedReader().use { it.readText() } }.getOrNull() ?: return false
        val parsed = JSONObject(text)
        width = parsed.getDouble("width").toFloat()
        height = parsed.getDouble("height").toFloat()
        json = parsed
        return true
    }

    private fun bitmap(name: String): ImageBitmap =
        appContext.assets.open("board/$name").use { BitmapFactory.decodeStream(it) }.asImageBitmap()

    fun side(black: Boolean): Side = sides.getOrPut(black) {
        val name = if (black) "black" else "white"
        val info = json!!.getJSONObject("sides").getJSONObject(name)
        val corners = info.getJSONArray("corners").let { a -> List(a.length()) { a.getJSONArray(it).let { p -> Offset(p.getDouble(0).toFloat(), p.getDouble(1).toFloat()) } } }
        val squares = info.getJSONArray("squares")
        val centers = List(64) { squares.getJSONArray(it).let { p -> Offset(p.getDouble(0).toFloat(), p.getDouble(1).toFloat()) } }
        val scales = List(64) { squares.getJSONArray(it).getDouble(2).toFloat() }
        Side(bitmap("board_$name.png"), corners, centers, scales)
    }

    fun sprite(set: PieceSet, piece: Char, black: Boolean): Sprite = sprite(set.id, piece, black)

    /** One piece as the iPhone draws it: a set's id, or "clay" for Home's board of the day. */
    fun sprite(set: String, piece: Char, black: Boolean): Sprite {
        val key = "${set}_${if (piece.isUpperCase()) "w" else "b"}${piece.uppercaseChar()}_${if (black) "black" else "white"}".lowercase()
        return sprites.getOrPut(key) {
            val pieces = json!!.getJSONObject("pieces")
            val group = if (pieces.has(set)) pieces.getJSONObject(set) else pieces.getJSONObject(set.lowercase())
            val foot = group.getJSONObject(key)
            Sprite(bitmap("$key.png"), Offset(foot.getDouble("footX").toFloat(), foot.getDouble("footY").toFloat()))
        }
    }

    /** How wide e4 is in the art, where every piece was drawn: a sprite's size against a square. */
    val homeWidth: Float by lazy { squareWidth(side(false), 28) }

    /** Whether [set]'s pieces are in the app. */
    fun has(set: String): Boolean = json?.getJSONObject("pieces")?.let { it.has(set) || it.has(set.lowercase()) } == true
}

/** The tilted board's marks, in the iPhone's colors (SculptedLook). */
private object Marks {
    val accent = Color(0.37f, 0.56f, 1f)
    val lastMove = Color(0.851f, 0.663f, 0.169f)
    val check = Color(1f, 0.23f, 0.3f)
}

/**
 * The board as the iPhone shows it by default: its real 3D board, tilted, seen from your chair,
 * in the piece set chosen in You > Pieces. Tap a piece, then where it goes; moves glide (knights
 * hop), taken pieces fade, and the marks lie on the stone. Every square carries a test tag like
 * "square-e2" for the tap tests. Falls back to the flat board if the art is missing.
 */
@Composable
fun TiltedBoard(
    position: Position,
    modifier: Modifier = Modifier,
    flipped: Boolean = false,
    lastMove: Move? = null,
    arrows: List<BoardArrow> = emptyList(),
    interactive: Boolean = true,
    highlights: Set<Int> = emptySet(),
    onMove: (Move) -> Unit = {},
) {
    val context = LocalContext.current
    if (!remember { BoardArt.load(context) }) {
        ChessBoard(position, modifier, flipped, lastMove, arrows, interactive, highlights, onMove = onMove)
        return
    }
    val set = Progress.pieceSet
    val side = remember(flipped) { BoardArt.side(flipped) }

    var selected by remember { mutableStateOf<Int?>(null) }
    var promotion by remember { mutableStateOf<Pair<Int, Int>?>(null) }
    LaunchedEffect(position.fen) { selected = null }
    val legal = remember(position.fen) { position.legalMoves() }
    val targets = selected?.let { s -> legal.filter { it.from == s }.map { it.to }.toSet() } ?: emptySet()
    val checkSquare = if (position.inCheck) position.kingSquare(position.whiteToMove) else -1

    // The move under way: what stood where before, and the glide from there. The glide starts
    // on the very frame the position changes, so a piece never shows on its new square first.
    val follower = remember { GlideFollower(position) }
    val glides = remember(position.fen) { follower.take(position) }
    val glide = remember(position.fen) { Animatable(if (glides.isEmpty()) 1f else 0f) }
    // The piece in your hand: where it was picked up, and where the finger is now.
    var carried by remember { mutableStateOf<Int?>(null) }
    var carryPoint by remember { mutableStateOf<Offset?>(null) }
    LaunchedEffect(position.fen) {
        carried = null; carryPoint = null
        if (glide.value < 1f) glide.animateTo(1f, tween(if (glides.any { it.knight }) 460 else 380, easing = FastOutSlowInEasing))
    }
    val throb by rememberInfiniteTransition(label = "check").animateFloat(
        1f, 0.4f, infiniteRepeatable(tween(420), RepeatMode.Reverse), label = "throb",
    )

    fun tap(square: Int) {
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

    BoxWithConstraints(
        modifier.fillMaxWidth().aspectRatio(BoardArt.width / BoardArt.height).testTag("board"),
    ) {
        val density = LocalDensity.current
        val k = with(density) { maxWidth.toPx() } / BoardArt.width

        /** The square under a point: a move mark first, then a square with a piece, then a piece's head. */
        fun squareAt(point: Offset): Int? {
            val p = point / k
            val onStone = (0..63).firstOrNull { inside(side, it, p) }
            if (onStone != null && (onStone in targets || position[onStone] != '.')) return onStone
            val standing = (0..63).filter { position[it] != '.' }.sortedByDescending { side.centers[it].y }
            for (sq in standing) {
                val sprite = BoardArt.sprite(set, position[sq], flipped)
                val s = side.scales[sq]
                val x = ((p.x - side.centers[sq].x) / s + sprite.foot.x).roundToInt()
                val y = ((p.y - side.centers[sq].y) / s + sprite.foot.y).roundToInt()
                if (sprite.solidAt(x, y)) return sq
            }
            return onStone
        }

        /** The square whose stone lies under a point: where a carried piece would be set down. */
        fun stoneAt(point: Offset): Int? = (point / k).let { p -> (0..63).firstOrNull { inside(side, it, p) } }

        fun mine(square: Int?): Boolean =
            interactive && square != null && position[square] != '.' && position[square].isUpperCase() == position.whiteToMove

        // The finger: the piece under it is picked the moment it lands; a finger that travels
        // carries the piece, and it is set down on the square it is let go over.
        var fresh by remember { mutableStateOf(false) }
        val hands by rememberUpdatedState(
            BoardHands(
                down = { at ->
                    val square = squareAt(at)
                    if (square != null && mine(square)) {
                        fresh = selected != square
                        selected = square
                        true
                    } else false
                },
                tap = { at ->
                    val square = squareAt(at)
                    when {
                        square == null -> selected = null
                        mine(square) -> if (!fresh) selected = null
                        else -> tap(square)
                    }
                },
                carry = { start, now ->
                    if (carried == null) carried = squareAt(start)?.takeIf { mine(it) }
                    if (carried != null) carryPoint = now
                },
                drop = { at ->
                    val from = carried
                    val to = stoneAt(at)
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
        val hover = carryPoint?.let { stoneAt(it) }?.takeIf { it in targets }

        Canvas(
            Modifier.fillMaxSize().pointerInput(flipped, set) {
                boardTouches(
                    onDown = { hands.down(it) },
                    onTap = { hands.tap(it) },
                    onCarry = { start, now -> hands.carry(start, now) },
                    onDrop = { _, at -> hands.drop(at) },
                    onCancel = { hands.cancel() },
                )
            },
        ) {
            drawImage(side.board, dstSize = IntSize(size.width.roundToInt(), size.height.roundToInt()), filterQuality = FilterQuality.High)
            withTransform({ scale(k, k, Offset.Zero) }) {
                if (lastMove != null) for (sq in listOf(lastMove.from, lastMove.to)) drawPath(quad(side, sq), Marks.lastMove.copy(alpha = 0.4f))
                for (sq in highlights) drawPath(quad(side, sq), Palette.info.copy(alpha = 0.35f))
                selected?.let { drawPath(quad(side, it), Marks.accent.copy(alpha = 0.3f)) }
                if (checkSquare >= 0) {
                    drawPath(quad(side, checkSquare, inset = -0.2f), Marks.check.copy(alpha = 0.55f * throb))
                    drawPath(quad(side, checkSquare), Marks.check.copy(alpha = throb), style = Stroke(width = 4f))
                }
                for (t in targets) drawTarget(side, t, capture = position[t] != '.')
                hover?.let { drawPath(quad(side, it, inset = 0.04f), Marks.accent, style = Stroke(width = 5f)) }

                // The pieces, back to front, the moving ones on their way.
                val moving = glides.associateBy { it.to }
                val fading = glides.mapNotNull { it.taken?.let { taken -> it.to to taken } }
                data class Stand(val piece: Char, val at: Offset, val scale: Float, val alpha: Float)
                val stands = mutableListOf<Stand>()
                val inHand = carried?.takeIf { carryPoint != null && position[it] != '.' }
                for (sq in 0..63) {
                    val c = position[sq]
                    if (c == '.' || sq == inHand) continue
                    val g = moving[sq]
                    if (g != null && glide.value < 1f) {
                        val t = glide.value
                        val from = side.centers[g.from]; val to = side.centers[sq]
                        val s = side.scales[g.from] + (side.scales[sq] - side.scales[g.from]) * t
                        val hop = if (g.knight) sin(t * PI).toFloat() * 0.55f else sin(t * PI).toFloat() * 0.12f
                        stands += Stand(c, from + (to - from) * t - Offset(0f, hop * squareWidth(side, sq) * 0.64f), s, 1f)
                    } else {
                        val lift = if (sq == selected) 0.12f * 0.64f * squareWidth(side, sq) else 0f
                        stands += Stand(c, side.centers[sq] - Offset(0f, lift), side.scales[sq], 1f)
                    }
                }
                if (glide.value < 1f) for ((sq, c) in fading) stands += Stand(c, side.centers[sq], side.scales[sq], 1f - glide.value)
                for (stand in stands.sortedBy { it.at.y }) {
                    val sprite = BoardArt.sprite(set, stand.piece, flipped)
                    val w = sprite.image.width * stand.scale
                    val h = sprite.image.height * stand.scale
                    drawImage(
                        sprite.image,
                        dstOffset = IntOffset((stand.at.x - sprite.foot.x * stand.scale).roundToInt(), (stand.at.y - sprite.foot.y * stand.scale).roundToInt()),
                        dstSize = IntSize(w.roundToInt(), h.roundToInt()),
                        alpha = stand.alpha,
                        filterQuality = FilterQuality.High,
                    )
                }
                for (a in arrows) drawArrow(side, a)
                // The piece in your hand, a little larger, standing just above the finger.
                val point = carryPoint
                if (inHand != null && point != null) {
                    val sprite = BoardArt.sprite(set, position[inHand], flipped)
                    val scale = side.scales[inHand] * 1.18f
                    val foot = point / k - Offset(0f, squareWidth(side, inHand) * 0.35f)
                    drawImage(
                        sprite.image,
                        dstOffset = IntOffset((foot.x - sprite.foot.x * scale).roundToInt(), (foot.y - sprite.foot.y * scale).roundToInt()),
                        dstSize = IntSize((sprite.image.width * scale).roundToInt(), (sprite.image.height * scale).roundToInt()),
                        filterQuality = FilterQuality.High,
                    )
                }
            }
        }

        // The squares, for the tap tests and screen readers: each sits on its square.
        for (sq in 0..63) {
            val c = side.centers[sq] * k
            val w = squareWidth(side, sq) * k * 0.7f
            val h = w * 0.7f
            val piece = position[sq]
            Box(
                Modifier
                    .offset { IntOffset((c.x - w / 2).roundToInt(), (c.y - h / 2).roundToInt()) }
                    .size(with(density) { w.toDp() }, with(density) { h.toDp() })
                    .testTag("square-${squareName(sq)}")
                    .semantics {
                        contentDescription = squareName(sq) + if (piece != '.') ", " + pieceWords(piece) else ""
                        onClick { tap(sq); true }
                    },
            )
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
                            painterResource(pieceDrawable(c)),
                            contentDescription = pieceWords(c),
                            modifier = Modifier.size(56.dp).testTag("promote-$p").clickable { promotion = null; onMove(Move(from, to, p)) },
                        )
                    }
                }
            },
            confirmButton = {},
        )
    }
}

private fun pieceWords(c: Char): String {
    val color = if (c.isUpperCase()) "White" else "Black"
    val kind = when (c.lowercaseChar()) {
        'k' -> "king"; 'q' -> "queen"; 'r' -> "rook"; 'b' -> "bishop"; 'n' -> "knight"; else -> "pawn"
    }
    return "$color $kind"
}

private fun squareWidth(side: BoardArt.Side, sq: Int): Float {
    val f = fileOf(sq); val r = rankOf(sq)
    val a = side.corner(f, r); val b = side.corner(f + 1, r); val c = side.corner(f + 1, r + 1); val d = side.corner(f, r + 1)
    return ((b - a).getDistance() + (c - d).getDistance()) / 2
}

/** A point inside a square, from (0, 0) at its a1-most corner to (1, 1). */
private fun at(side: BoardArt.Side, sq: Int, u: Float, v: Float): Offset {
    val f = fileOf(sq); val r = rankOf(sq)
    val a = side.corner(f, r); val b = side.corner(f + 1, r); val c = side.corner(f + 1, r + 1); val d = side.corner(f, r + 1)
    val near = a + (b - a) * u
    val far = d + (c - d) * u
    return near + (far - near) * v
}

private fun quad(side: BoardArt.Side, sq: Int, inset: Float = 0f): Path = Path().apply {
    val lo = inset; val hi = 1 - inset
    val p = listOf(at(side, sq, lo, lo), at(side, sq, hi, lo), at(side, sq, hi, hi), at(side, sq, lo, hi))
    moveTo(p[0].x, p[0].y); for (i in 1..3) lineTo(p[i].x, p[i].y); close()
}

private fun inside(side: BoardArt.Side, sq: Int, p: Offset): Boolean {
    val f = fileOf(sq); val r = rankOf(sq)
    val pts = listOf(side.corner(f, r), side.corner(f + 1, r), side.corner(f + 1, r + 1), side.corner(f, r + 1))
    var sign = 0
    for (i in 0..3) {
        val a = pts[i]; val b = pts[(i + 1) % 4]
        val cross = (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
        val s = if (cross > 0) 1 else if (cross < 0) -1 else 0
        if (s != 0) { if (sign == 0) sign = s else if (s != sign) return false }
    }
    return true
}

/** Where the picked-up piece can go, as on the iPhone: a dot, or four corner wedges on a piece to take. */
private fun DrawScope.drawTarget(side: BoardArt.Side, sq: Int, capture: Boolean) {
    val rim = Color.Black.copy(alpha = 0.35f)
    val fill = Marks.accent.copy(alpha = 0.92f)
    if (capture) {
        val leg = 0.22f
        for ((cu, cv, du, dv) in listOf(listOf(0f, 0f, 1f, 1f), listOf(1f, 0f, -1f, 1f), listOf(1f, 1f, -1f, -1f), listOf(0f, 1f, 1f, -1f))) {
            for ((grow, color) in listOf(0.03f to rim, 0f to fill)) {
                val l = leg + grow * 1.414f
                val path = Path().apply {
                    val p0 = at(side, sq, cu, cv); val p1 = at(side, sq, cu + l * du, cv); val p2 = at(side, sq, cu, cv + l * dv)
                    moveTo(p0.x, p0.y); lineTo(p1.x, p1.y); lineTo(p2.x, p2.y); close()
                }
                drawPath(path, color)
            }
        }
    } else {
        for ((radius, color) in listOf(0.2f to rim, 0.17f to fill)) {
            val path = Path()
            for (i in 0..32) {
                val a = i / 32f * 2f * PI.toFloat()
                val p = at(side, sq, 0.5f + radius * cos(a), 0.5f + radius * sin(a))
                if (i == 0) path.moveTo(p.x, p.y) else path.lineTo(p.x, p.y)
            }
            path.close()
            drawPath(path, color)
        }
    }
}

/** Leo's and the coach's arrows, lying on the stone from square to square. */
private fun DrawScope.drawArrow(side: BoardArt.Side, a: BoardArrow) {
    val color = when (a.tone) {
        BoardArrow.Tone.GOOD -> Palette.good
        BoardArrow.Tone.BAD -> Palette.bad
        BoardArrow.Tone.INFO -> Palette.info
        BoardArrow.Tone.BEST -> Palette.gold
    }.copy(alpha = 0.85f)
    val start = side.centers[a.from]; val end = side.centers[a.to]
    val s = (squareWidth(side, a.from) + squareWidth(side, a.to)) / 2
    val angle = atan2(end.y - start.y, end.x - start.x)
    val head = s * 0.42f
    val lift = Offset(cos(angle) * s * 0.3f, sin(angle) * s * 0.3f)
    val shaftEnd = Offset(end.x - cos(angle) * head * 0.8f, end.y - sin(angle) * head * 0.8f)
    if (abs(end.x - start.x) + abs(end.y - start.y) < 1f) return
    drawLine(color, start + lift, shaftEnd, strokeWidth = s * 0.16f, cap = StrokeCap.Round)
    val path = Path().apply {
        moveTo(end.x, end.y)
        lineTo(end.x - cos(angle - 0.5f) * head, end.y - sin(angle - 0.5f) * head)
        lineTo(end.x - cos(angle + 0.5f) * head, end.y - sin(angle + 0.5f) * head)
        close()
    }
    drawPath(path, color)
}


/** The game's board: the tilted 3D board (the iPhone's default), or the flat one, as You > Board says. */
@Composable
fun GameBoard(
    position: Position,
    modifier: Modifier = Modifier,
    flipped: Boolean = false,
    lastMove: Move? = null,
    arrows: List<BoardArrow> = emptyList(),
    interactive: Boolean = true,
    highlights: Set<Int> = emptySet(),
    onMove: (Move) -> Unit = {},
) {
    if (Progress.tilted) TiltedBoard(position, modifier, flipped, lastMove, arrows, interactive, highlights, onMove)
    else ChessBoard(position, modifier, flipped, lastMove, arrows, interactive, highlights, onMove = onMove)
}
