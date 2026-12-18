package com.chessgamekiller.app

import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.learn.isRated
import com.chessgamekiller.app.premium.Allowance
import com.chessgamekiller.app.premium.AllowanceLedger
import com.chessgamekiller.app.premium.MapCounts
import com.chessgamekiller.app.premium.PlayStore
import com.chessgamekiller.app.premium.Premium
import com.chessgamekiller.app.premium.PremiumFeature
import com.chessgamekiller.app.premium.PremiumPlan
import com.chessgamekiller.app.premium.trialAdjective
import com.chessgamekiller.app.premium.trialSpan
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

/** Premium's rules on Android: the iPhone's free limits, counted per day and per week. */
class PremiumTest {
    @After fun everythingOpenAgain() { Premium.pose(null, MapCounts()) }

    @Test fun theTrialIsNamedAsTheStoreNamesIt() {
        // Google Play reports the yearly plan's week as 7 days: the page says one week, never "7-day".
        assertEquals("1 week", trialSpan(7))
        assertEquals("1-week", trialAdjective(7))
        assertEquals("2 weeks", trialSpan(14))
        assertEquals("3 days", trialSpan(3))
        assertEquals("3-day", trialAdjective(3))
        assertEquals("1 day", trialSpan(1))
    }

    @Test fun theFreeLimitsAreTheIPhones() {
        assertEquals(Allowance.perWeek(3), PremiumFeature.TALK.free)
        assertEquals(Allowance.perDay(50), PremiumFeature.TALK.premium)
        assertEquals(Allowance.perWeek(3), PremiumFeature.SCAN.free)
        assertEquals(Allowance.perDay(30), PremiumFeature.SCAN.premium)
        assertEquals(Allowance.perDay(15), PremiumFeature.PUZZLE.free)
        assertNull(PremiumFeature.PUZZLE.premium)
        assertTrue(PremiumFeature.LESSONS.isLocked && PremiumFeature.RIVALS.isLocked)
        assertFalse(PremiumFeature.TALK.isLocked)
        // The plan is "Premium" everywhere, never "Pro".
        for (f in PremiumFeature.entries) assertFalse(f.name, "Pro " in f.limitLine || f.limitLine.endsWith("Pro."))
    }

    @Test fun theLedgerCountsByDayAndByWeek() {
        val ledger = AllowanceLedger(MapCounts())
        val monday = LocalDate.of(2026, 12, 7)
        val week = Allowance.perWeek(3)
        repeat(3) { assertTrue(ledger.take(PremiumFeature.TALK, allowance = week, day = monday.plusDays(it.toLong()))) }
        assertFalse(ledger.take(PremiumFeature.TALK, allowance = week, day = monday.plusDays(6)))
        assertEquals(0, ledger.remaining(PremiumFeature.TALK, week, monday.plusDays(6)))
        // A new week starts the count again.
        assertEquals(3, ledger.remaining(PremiumFeature.TALK, week, monday.plusDays(7)))
        assertTrue(ledger.take(PremiumFeature.TALK, allowance = week, day = monday.plusDays(7)))

        val day = Allowance.perDay(2)
        assertTrue(ledger.take(PremiumFeature.PUZZLE, allowance = day, day = monday))
        assertTrue(ledger.take(PremiumFeature.PUZZLE, allowance = day, day = monday))
        assertFalse(ledger.take(PremiumFeature.PUZZLE, allowance = day, day = monday))
        assertTrue(ledger.take(PremiumFeature.PUZZLE, allowance = day, day = monday.plusDays(1)))
    }

    @Test fun theSameKeyTwiceCountsOnceAndAFailedUseComesBack() {
        val ledger = AllowanceLedger(MapCounts())
        val day = LocalDate.of(2026, 12, 7)
        val one = Allowance.perDay(1)
        assertTrue(ledger.take(PremiumFeature.PUZZLE, "p1", one, day))
        assertTrue(ledger.take(PremiumFeature.PUZZLE, "p1", one, day))
        assertFalse(ledger.take(PremiumFeature.PUZZLE, "p2", one, day))
        ledger.giveBack(PremiumFeature.PUZZLE, "p1", one, day)
        assertEquals(1, ledger.remaining(PremiumFeature.PUZZLE, one, day))
        assertTrue(ledger.take(PremiumFeature.PUZZLE, "p2", one, day))
    }

    @Test fun aFreePlayerGetsThreeTalksThenTheOffer() {
        Premium.pose(false, MapCounts())
        repeat(3) { assertTrue(Premium.use(PremiumFeature.TALK)) }
        assertFalse(Premium.canUse(PremiumFeature.TALK))
        assertFalse(Premium.use(PremiumFeature.TALK))
        assertEquals(0, Premium.remaining(PremiumFeature.TALK))
        assertTrue(Premium.limitLine(PremiumFeature.TALK).contains("3 free talks"))
        // A talk that never got an answer is handed back.
        Premium.giveBack(PremiumFeature.TALK)
        assertEquals(1, Premium.remaining(PremiumFeature.TALK))
    }

    @Test fun premiumOpensEverythingAndKeepsItsOwnCap() {
        Premium.pose(true, MapCounts())
        assertTrue(Premium.opens(PremiumFeature.LESSONS))
        assertNull(Premium.remaining(PremiumFeature.PUZZLE))
        assertEquals(50, Premium.remaining(PremiumFeature.TALK))
        // Premium's own cap is never a sales pitch.
        assertFalse(Premium.limitLine(PremiumFeature.TALK).contains("Premium"))
    }

    @Test fun underTheTestsNothingIsCounted() {
        Premium.pose(null, MapCounts())
        repeat(40) { assertTrue(Premium.use(PremiumFeature.PUZZLE)) }
        assertNull(Premium.remaining(PremiumFeature.TALK))
        assertTrue(Premium.opens(PremiumFeature.RIVALS))
    }

    @Test fun freePlayersClimbTheRivalsInOrder() {
        Premium.pose(false, MapCounts())
        val rivals = Rival.entries
        assertEquals(6, rivals.size)
        // The Apprentice is a first step, never a lock: he and the Cub are always open.
        assertTrue(Premium.rivalOpen(Rival.APPRENTICE, emptySet(), 0))
        assertTrue(Premium.rivalOpen(Rival.CUB, emptySet(), 0))
        assertFalse(Premium.rivalOpen(Rival.HUNTER, emptySet(), 0))
        assertTrue(Premium.rivalOpen(Rival.HUNTER, setOf(Rival.CUB.name), 0))
        // Beating the Cub does not open the Berserker.
        assertFalse(Premium.rivalOpen(Rival.BERSERKER, setOf(Rival.CUB.name), 0))
        // Your rating opens a rival once it reaches theirs, but never the Ashen King.
        assertTrue(Premium.rivalOpen(Rival.BERSERKER, emptySet(), 1600))
        assertFalse(Premium.rivalOpen(Rival.BERSERKER, emptySet(), 1599))
        assertFalse(Premium.rivalOpen(Rival.ASHEN_KING, emptySet(), 3000))
        assertTrue(Premium.rivalOpen(Rival.ASHEN_KING, setOf(Rival.LIONHEART.name), 0))
        Premium.pose(true)
        assertTrue(Premium.rivalOpen(rivals.last(), emptySet(), 0))
    }

    @Test fun theNextRivalIsTheFirstOpenOneNotBeaten() {
        assertEquals(Rival.APPRENTICE, Rival.current(emptySet()))
        assertEquals(Rival.CUB, Rival.current(setOf(Rival.APPRENTICE.name)))
        // Someone who beat the Cub is past the Apprentice, and is never sent back to him.
        assertEquals(Rival.HUNTER, Rival.current(setOf(Rival.CUB.name)))
        assertEquals(Rival.ASHEN_KING, Rival.current(Rival.entries.map { it.name }.toSet()))
        // The climb counts from the welcome's rival: a first win over the Hunter or the Berserker
        // leads to the one above, not back down to the Cub (as on the iPhone).
        assertEquals(Rival.BERSERKER, Rival.current(setOf(Rival.HUNTER.name), bestRating = 1200, start = Rival.HUNTER))
        assertEquals(Rival.LIONHEART, Rival.current(setOf(Rival.BERSERKER.name), bestRating = 1600, start = Rival.BERSERKER))
        // With everyone above the start beaten, what is left below it comes next.
        assertEquals(Rival.CUB, Rival.current(Rival.entries.filter { it.ordinal >= Rival.HUNTER.ordinal }.map { it.name }.toSet(), start = Rival.HUNTER))
        assertEquals("Beat the Hunter or reach 1600", Rival.lockWords(Rival.BERSERKER))
        assertEquals("Beat the Lionheart", Rival.lockWords(Rival.ASHEN_KING))
    }

    @Test fun theFirstFiveLessonsAreFree() {
        Premium.pose(false, MapCounts())
        val course = (1..15).map { "lesson$it" }
        assertTrue(Premium.lessonOpen(course, "lesson1"))
        assertTrue(Premium.lessonOpen(course, "lesson5"))
        assertFalse(Premium.lessonOpen(course, "lesson6"))
        Premium.pose(true)
        assertTrue(Premium.lessonOpen(course, "lesson15"))
    }

    @Test fun onlyPuzzleSessionsCountTowardTheFreeFifteen() {
        assertTrue(isRated("mixed"))
        assertTrue(isRated("practice:forks|Forks"))
        assertFalse(isRated("today"))
        assertFalse(isRated("fix:ALL"))
        assertFalse(isRated("shield"))
    }

    @Test fun theYearlyNoteComesFromTheStoresOwnPrices() {
        val money = { v: Double -> "$" + (if (v % 1.0 == 0.0) v.toInt().toString() else String.format(java.util.Locale.US, "%.2f", v)) }
        assertEquals("Just $5 a month. Save 50%", PremiumPlan.yearlyNote(59_990_000, 9_990_000, money).replace("$5.00", "$5"))
        assertEquals("Just $10 a month", PremiumPlan.yearlyNote(120_000_000, 10_000_000, money))
        assertEquals("Just $10 a month", PremiumPlan.yearlyNote(120_000_000, 0, money))
        assertEquals(PremiumPlan.FALLBACK_YEARLY_NOTE, "Just $5 a month. Save 50%")
    }

    @Test fun aTrialsLengthIsReadInDays() {
        assertEquals(7, PlayStore.days("P1W"))
        assertEquals(7, PlayStore.days("P7D"))
        assertEquals(3, PlayStore.days("P3D"))
        assertEquals(30, PlayStore.days("P1M"))
        assertEquals(0, PlayStore.days("nonsense"))
    }
}
