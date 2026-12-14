package com.chessgamekiller.app

import com.chessgamekiller.app.army.Army
import com.chessgamekiller.app.army.ArmyRank
import com.chessgamekiller.app.army.ArmySlot
import com.chessgamekiller.app.army.PieceLedger
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.chess.Game
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** Your army on Android: each piece's own record from game to game, by the iPhone's rules. */
class ArmyTest {
    @Before fun aCleanArmy() { Army.pose() }
    @After fun cleanAgain() { Army.pose() }

    private fun game(vararg moves: String): Game = Game().also { g -> moves.forEach { assertNotNull("$it is a legal move", g.playUci(it)) } }

    /** 1. e4 e5 2. Qh5 Nc6 3. Bc4 Nf6 4. Qxf7#. */
    private val scholars = arrayOf("e2e4", "e7e5", "d1h5", "b8c6", "f1c4", "g8f6", "h5f7")

    @Test fun theLedgerFollowsEachPieceFromItsOwnSquare() {
        val ledger = PieceLedger.of(game(*scholars).moves, endedInMate = true)
        val queen = ledger.stats(ArmySlot.QUEEN.square(white = true))
        assertEquals(2, queen.moves)
        assertEquals(1, queen.captures)
        assertEquals(1, queen.captureValue)
        assertTrue(queen.gaveMate)
        assertFalse(queen.fell)
        // Black's f-pawn fell; White's bishop moved once and took nothing.
        assertTrue(ledger.stats(ArmySlot.F_PAWN.square(white = false)).fell)
        val bishop = ledger.stats(ArmySlot.KINGS_BISHOP.square(white = true))
        assertEquals(1, bishop.moves)
        assertEquals(0, bishop.captures)
    }

    @Test fun castlingCountsForTheKingAndKeepsTheRook() {
        // 1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. O-O
        val ledger = PieceLedger.of(game("e2e4", "e7e5", "g1f3", "b8c6", "f1c4", "f8c5", "e1g1").moves, endedInMate = false)
        assertEquals(1, ledger.stats(ArmySlot.KING.square(white = true)).moves)
        assertEquals(0, ledger.stats(ArmySlot.KINGS_ROOK.square(white = true)).moves)
        // The rook now stands on f1 and is still the kingside rook.
        assertEquals(ArmySlot.KINGS_ROOK.square(white = true), ledger.origins[5])
    }

    @Test fun aMatingQueenEarnsANameAndIsPieceOfTheMatch() {
        val news = Army.recordGame(game(*scholars).moves, playWhite = true, won = true, endedInMate = true, rival = Rival.CUB, assisted = false)
        val queen = Army.record(ArmySlot.QUEEN)
        // 1 for playing, 3 for the win, 2 for standing, 2 for the pawn, 20 for the mate, 5 as Piece of the Match.
        assertEquals(33, queen.xp)
        assertEquals(ArmyRank.VETERAN, queen.rank)
        assertNotNull(queen.name)
        assertEquals(1, queen.mates)
        assertEquals(1, queen.honors)
        assertEquals(ArmySlot.QUEEN, Army.lastHero?.slot)
        assertEquals(listOf(ArmySlot.QUEEN), news.map { it.slot })
        assertEquals(ArmySlot.QUEEN, Army.champion)
        assertEquals(1, Army.gamesPlayed)
        // A pawn that only stood there: 1 for playing, 3 for the win, 2 for standing.
        assertEquals(6, Army.record(ArmySlot.A_PAWN).xp)
        assertNull(Army.record(ArmySlot.A_PAWN).name)
    }

    @Test fun helpHalvesAndAStrongerRivalPaysMore() {
        Army.recordGame(game(*scholars).moves, playWhite = true, won = true, endedInMate = true, rival = Rival.CUB, assisted = true)
        assertEquals(17, Army.record(ArmySlot.QUEEN).xp)
        Army.pose()
        Army.recordGame(game(*scholars).moves, playWhite = true, won = true, endedInMate = true, rival = Rival.LIONHEART, assisted = false)
        assertEquals(66, Army.record(ArmySlot.QUEEN).xp)
    }

    @Test fun aLossStillCountsTheGame() {
        // The same game from Black's chair: you were mated.
        Army.recordGame(game(*scholars).moves, playWhite = false, won = false, endedInMate = true, rival = Rival.CUB, assisted = false)
        assertEquals(1, Army.record(ArmySlot.KING).games)
        assertEquals(0, Army.record(ArmySlot.KING).wins)
        assertEquals(1, Army.record(ArmySlot.F_PAWN).falls)
        assertEquals(1, Army.record(ArmySlot.F_PAWN).xp)
    }
}
