package com.chessgamekiller.app

import com.chessgamekiller.app.engine.Eval
import com.chessgamekiller.app.rooms.Dungeon
import com.chessgamekiller.app.rooms.Referee
import com.chessgamekiller.chess.Position
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

/** The Dungeon on Android: the iPhone's nine cells, the same cell on the same day, and its judge. */
class DungeonTest {
    @After fun theRealDay() { Dungeon.pose() }

    @Test fun nineCellsEasiestFirstAndEveryOneIsARealPosition() {
        assertEquals(9, Dungeon.cells.size)
        assertEquals(Dungeon.cells.map { it.level }.sorted(), Dungeon.cells.map { it.level })
        assertEquals(9, Dungeon.cells.map { it.id }.toSet().size)
        for (cell in Dungeon.cells) {
            val position = Position.fromFen(cell.fen)
            assertNotNull("${cell.id} has a board", position)
            assertEquals("${cell.id}: the prisoner moves first", cell.white, position!!.whiteToMove)
            assertTrue("${cell.id} has a move to play", position.legalMoves().isNotEmpty())
        }
    }

    /** The iPhone showed cell 5, Wrong-coloured bishop, on 2026-12-13: Android must agree day by day. */
    @Test fun theCellOfTheDayMatchesTheIPhone() {
        assertEquals(0, Dungeon.dayNumber(LocalDate.of(2026, 1, 1)))
        assertEquals("square", Dungeon.today(LocalDate.of(2026, 1, 1)).id)
        val cell = Dungeon.today(LocalDate.of(2026, 12, 13))
        assertEquals("wrong-bishop", cell.id)
        assertEquals(5, Dungeon.number(cell))
        assertEquals("Classic", cell.levelName)
        assertEquals("Black", cell.sideName)
        // The day after is the next cell, and the tenth day comes back to the first.
        assertEquals("short-side", Dungeon.today(LocalDate.of(2026, 12, 14)).id)
        assertEquals("square", Dungeon.today(LocalDate.of(2026, 1, 10)).id)
    }

    @Test fun anEscapeCountsOnceForItsDay() {
        val day = LocalDate.of(2026, 1, 1)
        Dungeon.pose(day)
        assertFalse(Dungeon.escapedToday())
        Dungeon.markEscaped(Dungeon.today())
        Dungeon.markEscaped(Dungeon.today())
        assertTrue(Dungeon.escapedToday())
        assertEquals(1, Dungeon.escapedCount)
        assertEquals(setOf("square"), Dungeon.escapedCells)
        Dungeon.pose(day.plusDays(1), Dungeon.escapes)
        assertFalse("a new cell opens the next day", Dungeon.escapedToday())
        assertEquals("rook-pawn", Dungeon.today().id)
    }

    @Test fun theJudgeKnowsASlipFromAHold() {
        // The tablebase speaks for the jailer, who is to move after yours.
        assertTrue(Dungeon.givesItAway("win"))
        assertTrue(Dungeon.givesItAway("maybe-win"))
        assertFalse(Dungeon.givesItAway("draw"))
        assertFalse("a win the 50-move rule stops is still held", Dungeon.givesItAway("cursed-win"))
        assertFalse(Dungeon.givesItAway("loss"))
        // Without it, the engine's scores for you before and after the move.
        assertTrue(Dungeon.looksGivenAway(before = -20, after = -600))
        assertFalse("already bad, and no worse", Dungeon.looksGivenAway(before = -280, after = -300))
        assertFalse("a small drift", Dungeon.looksGivenAway(before = 0, after = -150))
    }

    /** Learn's Endgames are judged the same way, and a win has to stay a win. */
    @Test fun aWinMustStayAWin() {
        // The tablebase's word is for the other side: they lose, so you still win.
        assertEquals(1, Referee.result("loss"))
        assertEquals(0, Referee.result("draw"))
        assertEquals("a win the 50-move rule stops is only a draw", 0, Referee.result("blessed-loss"))
        assertEquals(-1, Referee.result("win"))
        // The engine's word, from your side: +9 falling to level is a slip, +9 to +6 is not, and mating never is.
        assertTrue(Referee.isSlip(win = true, before = Eval(cp = 900), after = Eval(cp = 0)))
        assertFalse(Referee.isSlip(win = true, before = Eval(cp = 900), after = Eval(cp = 600)))
        assertFalse(Referee.isSlip(win = true, before = Eval(cp = 900), after = Eval(mate = 4)))
        assertTrue(Referee.isSlip(win = true, before = Eval(cp = 900), after = Eval(mate = -2)))
        assertFalse("a level game drifting a little is still a draw", Referee.isSlip(win = false, before = Eval(cp = 0), after = Eval(cp = -120)))
    }
}
