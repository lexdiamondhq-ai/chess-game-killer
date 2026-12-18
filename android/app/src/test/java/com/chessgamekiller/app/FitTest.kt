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
}
