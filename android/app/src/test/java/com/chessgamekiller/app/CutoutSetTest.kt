package com.chessgamekiller.app

import com.chessgamekiller.app.ui.CutoutSet
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The flat board's cut-out pieces on Gilded marble: sized as on the iPhone, and never out of their squares. */
class CutoutSetTest {
    @Test fun thePiecesAreSizedAsOnTheIPhone() {
        assertEquals(0.92f * 1.13f, CutoutSet.span('K'), 0.0001f)
        assertEquals(0.92f * 1.10f, CutoutSet.span('q'), 0.0001f)
        assertEquals(0.92f * 1.22f, CutoutSet.span('R'), 0.0001f)
        assertEquals(0.92f * 1.22f, CutoutSet.span('n'), 0.0001f)
        assertEquals(0.92f * 1.19f, CutoutSet.span('B'), 0.0001f)
        assertEquals(0.92f * 1.19f, CutoutSet.span('p'), 0.0001f)
        // Both colours of a piece are the same size.
        for (c in "kqrbnp") assertEquals(CutoutSet.span(c), CutoutSet.span(c.uppercaseChar()), 0f)
    }

    /**
     * How far each drawing reaches from the middle of its picture, as a share of the picture
     * (measured from the art, the wider colour of each): at its size on the board no piece
     * leaves its square.
     */
    @Test fun noPieceLeavesItsSquare() {
        val reach = mapOf('k' to 0.408f, 'q' to 0.438f, 'r' to 0.395f, 'b' to 0.404f, 'n' to 0.395f, 'p' to 0.404f)
        for ((piece, half) in reach) {
            val onBoard = half * CutoutSet.span(piece)
            assertTrue("$piece reaches $onBoard of a square from its middle", onBoard < 0.5f)
            // And it fills its square well: at least 85% of it across.
            assertTrue("$piece is drawn too small", onBoard > 0.425f - 0.001f)
        }
    }

    @Test fun theShadowFallsDownAndToTheRight() {
        assertTrue(CutoutSet.SHADOW_X > 0f && CutoutSet.SHADOW_Y > CutoutSet.SHADOW_X)
        assertTrue(CutoutSet.SHADOW_ALPHA in 0.3f..0.5f)
    }
}
