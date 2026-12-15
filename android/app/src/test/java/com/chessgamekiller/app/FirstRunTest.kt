package com.chessgamekiller.app

import com.chessgamekiller.app.first.Experience
import com.chessgamekiller.app.first.HouseRule
import com.chessgamekiller.app.first.Tip
import com.chessgamekiller.app.first.TipBook
import com.chessgamekiller.app.first.Welcome
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.you.VaultPortrait
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FirstRunTest {
    @Test fun eachAnswerPicksItsFirstRivalAndRating() {
        assertEquals(Rival.APPRENTICE, Experience.NEW.rival)
        assertEquals(Rival.CUB, Experience.CASUAL.rival)
        assertEquals(Rival.HUNTER, Experience.REGULAR.rival)
        assertEquals(Rival.BERSERKER, Experience.CLUB.rival)
        assertEquals(listOf(800, 1200, 1500, 1800), Experience.entries.map { it.startingRating })
        // Only a beginner starts with Leo's picks ready.
        assertEquals(listOf(Experience.NEW), Experience.entries.filter { it.showsHints })
        assertTrue(Experience.NEW.detail.contains("Hints on"))
        assertEquals(Experience.CLUB, Experience.named("CLUB"))
        assertNull(Experience.named("nobody"))
        assertNull(Experience.named(null))
    }

    /** The rating each answer starts from opens the rival it picks, so the welcome's Play never meets a lock. */
    @Test fun theStartingRatingOpensTheFirstRival() {
        for (answer in Experience.entries) {
            assertTrue("${answer.name} cannot face ${answer.rival.name}", Rival.open(answer.rival, emptySet(), answer.startingRating))
        }
    }

    @Test fun aReplayOnlySavesALevelYouChanged() {
        // The first run always saves, even when Skip was pressed on the first page.
        assertTrue(Welcome.saves(Experience.NEW, replayingFrom = null, firstRun = true, touched = false))
        // Paging through it again from How it works changes nothing.
        assertFalse(Welcome.saves(Experience.NEW, replayingFrom = null, firstRun = false, touched = false))
        assertFalse(Welcome.saves(Experience.CASUAL, replayingFrom = Experience.CASUAL, firstRun = false, touched = true))
        // A different level, tapped, is saved.
        assertTrue(Welcome.saves(Experience.CLUB, replayingFrom = Experience.CASUAL, firstRun = false, touched = true))
    }

    @Test fun theRulesAreTheOnesTrueOnThisPhone() {
        assertEquals(listOf(HouseRule.HELP, HouseRule.KING), HouseRule.entries.toList())
        assertTrue(HouseRule.HELP.text.contains("half the XP"))
        assertFalse(Rival.ASHEN_KING.allowsHelp)
    }

    @Test fun tipsComeInOrderAndOnlyOnce() {
        val seen = mutableSetOf<Tip>()
        fun next(moves: Int, undid: Boolean) = TipBook.next(moves, undid) { it !in seen }
        // Nothing before your first move.
        assertNull(next(0, false))
        // After it: what the circle is.
        assertEquals(Tip.COACH, next(1, false))
        seen += Tip.COACH
        assertNull(next(2, false))
        // The first Undo: what it costs. The rule comes before the gesture.
        seen.clear()
        assertEquals(Tip.UNDO, next(1, true))
        seen += Tip.UNDO
        assertEquals(Tip.COACH, next(1, true))
        seen += Tip.COACH
        assertNull(next(5, true))
    }

    @Test fun aPortraitIsKnownByItsServerName() {
        assertEquals(VaultPortrait.WOLF, VaultPortrait.named("wolf"))
        assertEquals(VaultPortrait.PEARL, VaultPortrait.named("pearl"))
        assertNull(VaultPortrait.named("photo"))
        assertNull(VaultPortrait.named(null))
        // The names the iPhone sends (play/PROTOCOL.md): four heroes, six piece sets.
        assertEquals(
            listOf("wolf", "dragonqueen", "sellsword", "shieldmaiden", "stone", "porcelain", "sovereign", "jade", "crystal", "pearl"),
            VaultPortrait.entries.map { it.id },
        )
        assertEquals(4, VaultPortrait.entries.count { it.set == null })
    }
}
