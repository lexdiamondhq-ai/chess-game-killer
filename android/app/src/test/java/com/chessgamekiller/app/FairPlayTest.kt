package com.chessgamekiller.app

import com.chessgamekiller.app.engine.Eval
import com.chessgamekiller.app.game.GameResult
import com.chessgamekiller.app.game.Grade
import com.chessgamekiller.app.game.Judge
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.game.ShownHints
import com.chessgamekiller.chess.GameStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Fairness and truth, as on the iPhone (FairPlayTests.swift): what a win with a hint in it is
 * worth, what the Ashen King allows, and when a sacrifice may be called a mistake.
 */
class FairPlayTest {
    private fun cp(value: Int) = Eval(cp = value)

    // MARK: A win with a hint in it

    @Test fun aHelpedWinMovesTheRatingHalfAsFar() {
        // 1200 against the Berserker (1600): a win is worth +36, and +18 with help.
        val plain = FairPlay.ratingAfter(1200, 1600, 1.0, gamesBefore = 0, helped = false)
        val helped = FairPlay.ratingAfter(1200, 1600, 1.0, gamesBefore = 0, helped = true)
        assertEquals(1236, plain)
        assertEquals(1218, helped)
        // Later games move it less, and help still halves the gain.
        assertEquals(1222, FairPlay.ratingAfter(1200, 1600, 1.0, gamesBefore = 10, helped = false))
        assertEquals(1211, FairPlay.ratingAfter(1200, 1600, 1.0, gamesBefore = 10, helped = true))
    }

    @Test fun helpNeverSoftensALossOrADraw() {
        for (score in listOf(0.0, 0.5)) {
            assertEquals(
                FairPlay.ratingAfter(1500, 1200, score, gamesBefore = 3, helped = false),
                FairPlay.ratingAfter(1500, 1200, score, gamesBefore = 3, helped = true),
            )
        }
        assertTrue(FairPlay.ratingAfter(1500, 1200, 0.0, gamesBefore = 3, helped = true) < 1500)
    }

    @Test fun aHelpedWinDoesNotBeatTheRival() {
        assertTrue(FairPlay.beats(1.0, helped = false))
        assertFalse("won with help: the next rival stays shut", FairPlay.beats(1.0, helped = true))
        assertFalse(FairPlay.beats(0.5, helped = false))
        assertFalse(FairPlay.beats(0.0, helped = false))
        // The ladder then reads it as before: the Hunter opens only once the Cub is beaten.
        assertFalse(Rival.open(Rival.HUNTER, beaten = emptySet(), bestRating = 0))
        assertTrue(Rival.open(Rival.HUNTER, beaten = setOf(Rival.CUB.name), bestRating = 0))
    }

    @Test fun theScoreboardSaysSoGently() {
        val rival = Rival.CUB
        val helped = GameResult.of(rival, playWhite = true, GameStatus.CHECKMATE, resigned = false, whiteWon = true, lastSan = "Qxf7#", firstWin = true, helped = true)
        assertEquals("You win", helped.title)
        assertEquals("Checkmate with Qxf7#. Won with help: half rating.", helped.detail)
        assertFalse("he is not beaten yet", helped.detail.contains("first win"))
        // A loss with hints is a plain loss: nothing to add.
        val lost = GameResult.of(rival, playWhite = true, GameStatus.CHECKMATE, resigned = false, whiteWon = false, lastSan = "Qh4#", firstWin = true, helped = true)
        assertEquals("Checkmate with Qh4#.", lost.detail)
        val alone = GameResult.of(rival, playWhite = true, GameStatus.CHECKMATE, resigned = false, whiteWon = true, lastSan = "Qxf7#", firstWin = true)
        assertTrue(alone.detail.contains("first win"))
    }

    @Test fun onlyAMoveAHintWasShowingCountsAsPlayed() {
        val start = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
        val later = "rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2"
        val shown = ShownHints()
        assertFalse(shown.shown(start, "e2e4"))
        shown.note(start, "e2e4")
        shown.note(start, "d2d4")
        assertTrue(shown.shown(start, "e2e4"))
        assertTrue(shown.shown(start, "d2d4"))
        assertFalse("their own move, though a hint was showing", shown.shown(start, "g1f3"))
        assertFalse("a hint for another position", shown.shown(later, "e2e4"))
        shown.note(later, "g1f3")
        assertFalse("the old position's hints are gone", shown.shown(start, "e2e4"))
        shown.clear()
        assertFalse(shown.shown(later, "g1f3"))
    }

    // MARK: The Ashen King

    @Test fun onlyTheAshenKingAllowsNoHelp() {
        assertFalse(Rival.ASHEN_KING.allowsHelp)
        assertTrue(Rival.entries.filter { it != Rival.ASHEN_KING }.all { it.allowsHelp })
    }

    // MARK: Sound sacrifices

    @Test fun aMoveWithinHalfAPawnOfTheBestIsNeverAMistakeOrABlunder() {
        // A bishop sacrifice at +3.2 where the engine's move is +3.5.
        assertEquals(Grade.INACCURACY, Judge.grade(cp(350), cp(320), playedBest = false, materialLoss = 3))
        // The Greek gift: +1.2 against a best move of +1.5.
        assertEquals(Grade.INACCURACY, Judge.grade(cp(150), cp(120), playedBest = false, materialLoss = 2))
        for (material in 0..9) for (drop in 0..50 step 5) for (before in listOf(-600, -150, 0, 80, 300, 900)) {
            val grade = Judge.grade(cp(before), cp(before - drop), playedBest = false, materialLoss = material)
            assertFalse("$before to ${before - drop}, $material down, was called $grade", grade == Grade.MISTAKE || grade == Grade.BLUNDER)
        }
    }

    @Test fun aRealBlunderIsStillABlunder() {
        assertEquals(Grade.BLUNDER, Judge.grade(cp(50), cp(-250), playedBest = false, materialLoss = 3))
        assertEquals(Grade.BLUNDER, Judge.grade(cp(-1009), cp(-1204), playedBest = false, materialLoss = 3))
        // Walking into a forced mate is a blunder however close the numbers look.
        assertEquals(Grade.BLUNDER, Judge.grade(cp(-1990), Eval(mate = -2), playedBest = false))
    }
}
