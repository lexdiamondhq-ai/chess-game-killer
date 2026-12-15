package com.chessgamekiller.app.ui

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.PointerInputScope
import androidx.compose.ui.input.pointer.changedToUpIgnoreConsumed
import androidx.compose.ui.unit.dp
import com.chessgamekiller.chess.Position

/**
 * One finger on a board, as the iPhone reads it (BoardView's single drag gesture): the piece
 * under the finger is picked the moment the finger lands, a touch that lifts where it landed is
 * a tap, and a finger that travels carries the piece with it.
 *
 * [onDown] says whether a piece of yours is under the finger. Only then can the touch become a
 * carry, and only then is the finger's travel kept from the page, so the screen never scrolls
 * with a piece in hand. A touch on anything else is left for the page to scroll.
 */
suspend fun PointerInputScope.boardTouches(
    onDown: (Offset) -> Boolean,
    onTap: (Offset) -> Unit,
    onCarry: (start: Offset, now: Offset) -> Unit,
    onDrop: (start: Offset, at: Offset) -> Unit,
    onCancel: () -> Unit,
) {
    // The iPhone's flat board starts a drag at 8 points and its 3D board at 10.
    val lift = 9.dp.toPx()
    awaitEachGesture {
        val down = awaitFirstDown(requireUnconsumed = false)
        val mine = onDown(down.position)
        var travelled = false
        var finished = false
        while (true) {
            val event = awaitPointerEvent()
            val change = event.changes.firstOrNull { it.id == down.id } ?: break
            if (change.changedToUpIgnoreConsumed()) {
                // A finger that travelled over empty squares was the page scrolling, not a tap.
                if (mine && travelled) onDrop(down.position, change.position)
                else if (!travelled) onTap(down.position)
                change.consume()
                finished = true
                break
            }
            if (!change.pressed) break
            if (!travelled && (change.position - down.position).getDistance() >= lift) travelled = true
            if (mine) {
                if (travelled) onCarry(down.position, change.position)
                change.consume()
            }
        }
        if (!finished && mine && travelled) onCancel()
    }
}

/** What a board does with the finger; made new on every draw so it always reads today's position. */
class BoardHands(
    val down: (Offset) -> Boolean,
    val tap: (Offset) -> Unit,
    val carry: (start: Offset, now: Offset) -> Unit,
    val drop: (Offset) -> Unit,
    val cancel: () -> Unit,
)

/**
 * Remembers the position a board last drew, so the next one can glide what moved. A piece set
 * down by hand ([placed]) is already on its square and does not glide again.
 */
class GlideFollower(start: Position) {
    private var last = start
    var placed: Int? = null

    fun take(position: Position): List<Glide> {
        val byHand = placed
        placed = null
        val moves = if (position.fen == last.fen) emptyList() else glidesBetween(last, position).filter { it.from != byHand }
        last = position
        return moves
    }
}

/** One piece moving from one square to another; [taken] is the piece it lands on. */
data class Glide(val from: Int, val to: Int, val knight: Boolean, val taken: Char?)

/** The pieces that moved between two positions: the mover, and the rook in a castle. */
fun glidesBetween(a: Position, b: Position): List<Glide> {
    val left = (0..63).filter { a[it] != '.' && a[it] != b[it] }
    val arrived = (0..63).filter { b[it] != '.' && a[it] != b[it] }
    if (left.size > 4 || arrived.size > 2) return emptyList()
    val out = mutableListOf<Glide>()
    val used = mutableSetOf<Int>()
    for (to in arrived) {
        val c = b[to]
        // A promotion lands a new piece: it glides from where its pawn stood.
        val from = left.firstOrNull { it !in used && a[it] == c }
            ?: left.firstOrNull { it !in used && a[it].lowercaseChar() == 'p' && a[it].isUpperCase() == c.isUpperCase() }
            ?: continue
        used += from
        out += Glide(from, to, c.lowercaseChar() == 'n', a[to].takeIf { it != '.' })
    }
    return out
}
