package com.chessgamekiller.app

import com.chessgamekiller.app.game.GameRehearsal
import com.chessgamekiller.app.game.TorchFinale
import com.chessgamekiller.chess.Game
import com.chessgamekiller.chess.GameStatus
import com.chessgamekiller.chess.Position
import com.chessgamekiller.chess.squareIndex
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The torchlight ending: which king it lights, whose he is, and where things sit on the board. */
class TorchTest {
    private fun foolsMate(): Game = Game().also { g ->
        listOf("f2f3", "e7e5", "g2g4", "d8h4").forEach { assertNotNull("$it should be legal", g.playUci(it)) }
    }

    @Test fun aMateLightsTheMatedKing() {
        val game = foolsMate()
        assertEquals(GameStatus.CHECKMATE, game.status)

        val lost = TorchFinale.of(game.position, game.status, playWhite = true)
        assertNotNull(lost)
        assertEquals(squareIndex("e1"), lost!!.king)
        assertTrue("White was mated, and the player is White", lost.yours)
        assertEquals("Your king has fallen.", lost.line)

        val won = TorchFinale.of(game.position, game.status, playWhite = false)
        assertNotNull(won)
        assertEquals(squareIndex("e1"), won!!.king)
        assertFalse(won.yours)
        assertEquals("The king has fallen.", won.line)
    }

    @Test fun onlyAMateGetsTheTorch() {
        assertNull(TorchFinale.of(Position.start(), GameStatus.ONGOING, playWhite = true))
        assertNull(TorchFinale.of(Position.start(), GameStatus.STALEMATE, playWhite = true))
        assertNull(TorchFinale.of(Position.start(), GameStatus.REPETITION, playWhite = false))
    }

    @Test fun theKingIsFoundOnTheFlatBoardFromEitherSide() {
        val e1 = squareIndex("e1")!!
        val plain = TorchFinale.flatSpot(e1, flipped = false)
        assertEquals(4.5f / 8f, plain.x, 0.0001f)
        assertEquals(7.5f / 8f, plain.y, 0.0001f)
        val turned = TorchFinale.flatSpot(e1, flipped = true)
        assertEquals(3.5f / 8f, turned.x, 0.0001f)
        assertEquals(0.5f / 8f, turned.y, 0.0001f)
    }

    @Test fun theFlatBoardClosesInAndStops() {
        assertEquals(1f, TorchFinale.zoomAt(0f), 0.0001f)
        assertEquals(TorchFinale.zoom, TorchFinale.zoomAt(TorchFinale.zoomTime), 0.0001f)
        assertEquals(TorchFinale.zoom, TorchFinale.zoomAt(9f), 0.0001f)
        var last = 1f
        for (step in 1..22) {
            val now = TorchFinale.zoomAt(step / 10f)
            assertTrue("the zoom never goes back", now >= last)
            last = now
        }
    }

    @Test fun theWordsStayOffTheKing() {
        assertEquals(74f, TorchFinale.wordsHeight(kingY = 10f, height = 100f), 0.0001f)
        assertEquals(26f, TorchFinale.wordsHeight(kingY = 90f, height = 100f), 0.0001f)
    }

    @Test fun theTorchBreathesGentlyAndRestsAtTheEnd() {
        for (step in 0..29) {
            val breath = TorchFinale.flicker(step / 10f)
            assertTrue(breath > 0.85f && breath < 1.15f)
        }
        assertEquals(1f, TorchFinale.flicker(TorchFinale.length), 0.0001f)
    }

    @Test fun aRehearsedGameStartsSomeMovesIn() {
        GameRehearsal.opening = listOf("e2e4", "e7e5", "d1h5", "b8c6", "f1c4", "g8f6")
        try {
            val game = GameRehearsal.game()
            assertEquals(6, game.moves.size)
            assertTrue(game.position.whiteToMove)
            assertNotNull(game.playUci("h5f7"))
            assertEquals(GameStatus.CHECKMATE, game.status)
            assertFalse(TorchFinale.of(game.position, game.status, playWhite = true)!!.yours)
        } finally {
            GameRehearsal.opening = null
        }
        assertEquals(0, GameRehearsal.game().moves.size)
    }
}
