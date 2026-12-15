package com.chessgamekiller.app.games

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.game.Grade
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.Type
import kotlin.math.abs
import kotlin.math.roundToInt

/** Rewind's colors: gold for the good, a warm tone for moves to fix, and red for the ones that hurt. */
object RewindColors {
    val gold: Color get() = Palette.gold
    val amber: Color get() = if (Palette.dark) Color(0xFFF0AE5A) else Color(0xFFB8731A)
    val coral: Color get() = if (Palette.dark) Color(0xFFEF7B6E) else Color(0xFFC2473A)

    fun of(moment: SavedMoment, rewritten: Boolean): Color = when {
        rewritten -> gold
        moment.grade == Grade.BLUNDER -> coral
        moment.grade == Grade.MISTAKE || moment.grade == Grade.INACCURACY -> amber
        else -> gold
    }

    fun of(result: GameResult): Color = when (result) {
        GameResult.WIN -> gold
        GameResult.LOSS -> coral
        else -> Palette.inkSoft
    }
}

/** A smooth line through the points. */
private fun curve(points: List<Offset>): Path = Path().apply {
    val first = points.firstOrNull() ?: return@apply
    moveTo(first.x, first.y)
    for (i in 1 until points.size) {
        val a = points[i - 1]; val b = points[i]
        val mid = (a.x + b.x) / 2
        cubicTo(mid, a.y, mid, b.y, b.x, b.y)
    }
}

/**
 * The whole game as one line (Rewind/Lifeline.swift): up when you were winning, down when the
 * other side was. Drag along it to move through the game; tap a dot to jump to that moment.
 */
@Composable
fun Lifeline(
    game: SavedGame,
    ply: Int,
    modifier: Modifier = Modifier,
    /** Where a better line branches off: from this ply, up to this value. */
    ghost: Pair<Int, Double>? = null,
    onPly: (Int) -> Unit,
    onMoment: (SavedMoment) -> Unit,
) {
    val total = maxOf(1, game.moves.size)
    val line = game.lifeline
    val moments = game.keyMoments
    val currentGame by rememberUpdatedState(game)
    val pick by rememberUpdatedState(onPly)
    val jump by rememberUpdatedState(onMoment)
    val gold = RewindColors.gold
    val coral = RewindColors.coral
    val ink = Palette.ink
    val page = Palette.night

    Box(
        modifier
            .semantics { contentDescription = if (ply == 0) "Game line, the start" else "Game line, $ply of ${game.moves.size} moves played" }
            .testTag("rewind-line")
            .pointerInput(game.id, game.moves.size) {
                val inset = 16.dp.toPx()
                fun plyAt(x: Float): Int = ((x - inset) / maxOf(1f, size.width - inset * 2) * total).roundToInt().coerceIn(0, total)
                detectTapGestures { at ->
                    val g = currentGame
                    val amplitude = size.height / 2f - 18.dp.toPx()
                    // A tap on a dot goes to that moment; anywhere else, to that point of the game.
                    val near = g.keyMoments.minByOrNull { m -> abs(inset + (size.width - inset * 2) * m.ply / total - at.x) }
                    val hit = near?.takeIf { m ->
                        val x = inset + (size.width - inset * 2) * m.ply / total
                        val y = size.height / 2f - g.valueAt(m.ply).coerceIn(-1.0, 1.0).toFloat() * amplitude
                        abs(x - at.x) <= 20.dp.toPx() && abs(y - at.y) <= 24.dp.toPx()
                    }
                    if (hit != null) jump(hit) else pick(plyAt(at.x))
                }
            }
            .pointerInput(game.id, game.moves.size) {
                val inset = 16.dp.toPx()
                detectHorizontalDragGestures { change, _ ->
                    pick(((change.position.x - inset) / maxOf(1f, size.width - inset * 2) * total).roundToInt().coerceIn(0, total))
                }
            },
    ) {
        Canvas(Modifier.fillMaxSize()) {
            val inset = 16.dp.toPx()
            val mid = size.height / 2
            val amplitude = mid - 18.dp.toPx()
            fun x(at: Int) = inset + (size.width - inset * 2) * at / total
            fun y(value: Double) = mid - value.coerceIn(-1.0, 1.0).toFloat() * amplitude
            val points = line.map { Offset(x(it.first), y(it.second)) }
            val playX = x(ply)

            // Even.
            drawLine(ink.copy(alpha = 0.14f), Offset(inset, mid), Offset(size.width - inset, mid), 1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(), 5.dp.toPx())))

            // The tint between the line and even.
            if (points.size > 1) {
                val area = curve(points).apply {
                    lineTo(points.last().x, mid); lineTo(points.first().x, mid); close()
                }
                drawPath(area, Brush.verticalGradient(listOf(gold.copy(alpha = 0.16f), Color.Transparent, coral.copy(alpha = 0.14f)), 0f, size.height))
            }

            // What could have been, dotted, from the moment up to where the better line stands.
            ghost?.let { (at, value) ->
                val from = Offset(x(at), y(currentGame.valueAt(at)))
                val to = Offset(minOf(size.width - inset, from.x + maxOf(44.dp.toPx(), size.width * 0.22f)), y(value))
                val path = Path().apply {
                    moveTo(from.x, from.y)
                    cubicTo((from.x + to.x) / 2, from.y, (from.x + to.x) / 2, to.y, to.x, to.y)
                }
                drawPath(path, gold, style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round, pathEffect = PathEffect.dashPathEffect(floatArrayOf(1.dp.toPx(), 6.dp.toPx()))))
                drawCircle(gold, 3.5.dp.toPx(), to)
            }

            // What hasn't happened yet at this point of the game sits back.
            val whole = curve(points)
            drawPath(whole, ink.copy(alpha = 0.28f), style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            clipRect(right = playX.coerceAtLeast(0f)) {
                drawPath(whole, Brush.verticalGradient(listOf(gold, ink.copy(alpha = 0.9f), coral), 0f, size.height), style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            }

            for (m in moments) {
                val center = Offset(x(m.ply), y(currentGame.valueAt(m.ply)))
                val current = m.ply == ply || m.ply == ply + 1
                val rewritten = m.ply in currentGame.rewritten
                val color = RewindColors.of(m, rewritten)
                val r = (if (current) 9 else 6).dp.toPx()
                drawCircle(page, r, center)
                drawCircle(color, r - (if (current) 1.5f else 1f).dp.toPx(), center, style = Stroke((if (current) 3 else 2).dp.toPx()))
                if (rewritten) drawCircle(color, r - (if (current) 6 else 4).dp.toPx(), center)
            }

            // Where the board is.
            drawRect(ink.copy(alpha = 0.55f), Offset(playX - 0.5.dp.toPx(), 8.dp.toPx()), Size(1.dp.toPx(), size.height - 16.dp.toPx()))
        }
        // Who is up and who is down, both from the same left edge.
        val label = Type.small.copy(fontSize = 10.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.2.sp, color = Palette.inkSoft)
        Column(Modifier.fillMaxSize().padding(start = 16.dp, top = 2.dp, bottom = 2.dp)) {
            Text("YOU", style = label)
            Spacer(Modifier.weight(1f))
            Text(game.opponent.uppercase(), style = label, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** A small version of the line, for the list of games. */
@Composable
fun LifelineSpark(game: SavedGame, color: Color, modifier: Modifier = Modifier) {
    val line = game.lifeline
    val total = maxOf(1, game.moves.size)
    val ink = Palette.ink
    Canvas(modifier) {
        val mid = size.height / 2
        drawLine(ink.copy(alpha = 0.12f), Offset(0f, mid), Offset(size.width, mid), 1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(), 4.dp.toPx())))
        val points = line.map { Offset(size.width * it.first / total, mid - it.second.coerceIn(-1.0, 1.0).toFloat() * (mid - 2.dp.toPx())) }
        if (points.size > 1) drawPath(curve(points), color, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}
