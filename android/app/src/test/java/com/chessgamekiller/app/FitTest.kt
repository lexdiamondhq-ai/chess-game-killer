package com.chessgamekiller.app

import com.chessgamekiller.app.ui.Fit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Words that shrink to fit: a rival's name at the end of its film, and its words in a game. */
class FitTest {
    @Test fun wordsThatFitKeepTheirSize() {
        assertEquals(1f, Fit.scale(natural = 300f, room = 312f, least = 0.6f), 0f)
        assertEquals(1f, Fit.scale(natural = 312f, room = 312f, least = 0.6f), 0f)
        assertEquals(1f, Fit.scale(natural = 0f, room = 312f, least = 0.6f), 0f)
        assertEquals(1f, Fit.scale(natural = 300f, room = 0f, least = 0.6f), 0f)
    }

    /** "THE ASHEN KING" in the film's 34 sp letters is about 400 dp wide; a 360 dp phone leaves 312. */
    @Test fun aLongNameShrinksUntilAllOfItShows() {
        val share = Fit.scale(natural = 400f, room = 312f, least = 0.6f)
        assertEquals(0.78f, share, 0.0001f)
        assertTrue("the shrunk name still runs past its room", 400f * share <= 312f)
        assertFalse(Fit.mustWrap(natural = 400f, room = 312f, least = 0.6f))
    }

    @Test fun itNeverShrinksBelowTheLeastAndWrapsInstead() {
        // The largest text setting on a narrow phone.
        assertEquals(0.6f, Fit.scale(natural = 640f, room = 312f, least = 0.6f), 0f)
        assertTrue(Fit.mustWrap(natural = 640f, room = 312f, least = 0.6f))
        assertFalse(Fit.mustWrap(natural = 520f, room = 312f, least = 0.6f))
    }

    @Test fun wordsOnTwoLinesStepDownToTheFirstSizeThatFits() {
        assertEquals(1f, Fit.step(least = 0.8f) { true }, 0f)
        assertEquals(0.9f, Fit.step(least = 0.8f) { it <= 0.9001f }, 0.0001f)
        // Nothing fits: it stops at the least, and the tries end.
        var tries = 0
        assertEquals(0.8f, Fit.step(least = 0.8f) { tries++; false }, 0f)
        assertTrue(tries in 4..6)
    }

    /** Home's bar labels follow the font size a little, then stop, so they stay in their coins. */
    @Test fun barLabelsStopGrowingAtTheirCap() {
        assertEquals(1f, Fit.capShare(fontScale = 1f, most = 1.15f), 0f)
        assertEquals(1f, Fit.capShare(fontScale = 0.85f, most = 1.15f), 0f)
        assertEquals(1f, Fit.capShare(fontScale = 1.15f, most = 1.15f), 0f)
        // At 1.3 and 2.0 the label is drawn at 1.15 times its design size.
        assertEquals(1.15f, 1.3f * Fit.capShare(fontScale = 1.3f, most = 1.15f), 0.0001f)
        assertEquals(1.15f, 2f * Fit.capShare(fontScale = 2f, most = 1.15f), 0.0001f)
        assertEquals(1f, Fit.capShare(fontScale = 0f, most = 1.15f), 0f)
    }

    /** The game's dock and move line: as they were at the usual size, taller with larger text. */
    @Test fun barsThatHoldWordsGrowWithTheFontSize() {
        assertEquals(80f, Fit.barHeight(base = 80f, words = 73f, fontScale = 1f), 0f)
        assertEquals(80f, Fit.barHeight(base = 80f, words = 73f, fontScale = 0.85f), 0f)
        assertEquals(101.9f, Fit.barHeight(base = 80f, words = 73f, fontScale = 1.3f), 0.01f)
        assertEquals(153f, Fit.barHeight(base = 80f, words = 73f, fontScale = 2f), 0f)
        // Never past Android's largest setting.
        assertEquals(153f, Fit.barHeight(base = 80f, words = 73f, fontScale = 3f), 0f)
        // Four lines of the dock's words at 1.3 (two of 15 sp, two of 11.5 sp) fit in the taller dock.
        assertTrue(73f * 1.3f <= Fit.barHeight(base = 80f, words = 73f, fontScale = 1.3f))
    }
}
