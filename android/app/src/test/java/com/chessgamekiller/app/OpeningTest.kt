package com.chessgamekiller.app

import com.chessgamekiller.app.show.GoldDust
import com.chessgamekiller.app.show.OpeningBeat
import com.chessgamekiller.app.show.OpeningLayout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

/** The opening, Slow Motion Gold: where the knight is, how the dots move through the glass, and the dust. */
class OpeningTest {
    private val layout = OpeningLayout(390f, 844f)

    /** A small block of dots where the words are, a dot every few points. */
    private fun field(): GoldDust {
        val xs = ArrayList<Float>(); val ys = ArrayList<Float>()
        var y = 110f
        while (y < 290f) {
            var x = 60f
            while (x < 330f) { xs.add(x); ys.add(y); x += 9f }
            y += 9f
        }
        return GoldDust(layout, xs.toFloatArray(), ys.toFloatArray())
    }

    @Test fun theDesignIsTheIPhones() {
        assertEquals(1f, layout.scale, 0.0001f)
        assertEquals(290f, layout.knightHeight, 0.001f)
        assertEquals(844f * 0.58f, layout.landY, 0.001f)
        assertEquals(3, layout.baselines.size)
        assertTrue(layout.baselines[0] < layout.baselines[1] && layout.baselines[1] < layout.baselines[2])
        // The words sit in the top third, above where the knight settles.
        assertTrue(layout.baselines[2] < 844f / 2.5f)
        // A wide tablet is laid out from its height, a narrow phone from its width.
        assertEquals(1f, OpeningLayout(1200f, 844f).scale, 0.0001f)
        assertEquals(0.5f, OpeningLayout(195f, 844f).scale, 0.0001f)
    }

    @Test fun theKnightGlidesDownAndSettles() {
        assertFalse(layout.knight(0.2f).visible)
        val first = layout.knight(OpeningBeat.fallStarts)
        assertTrue(first.visible)
        assertEquals(layout.startY, first.y, 0.01f)
        // It starts wholly above the screen.
        assertTrue(first.y + layout.knightHeight / 2 < 0f)
        var last = first.y
        var t = OpeningBeat.fallStarts
        while (t <= OpeningBeat.lands) {
            val now = layout.knight(t).y
            assertTrue("the knight never goes back up", now >= last - 0.001f)
            last = now
            t += 0.05f
        }
        val landed = layout.knight(OpeningBeat.lands)
        assertEquals(layout.landY, landed.y, 0.01f)
        assertEquals(0f, landed.rotation, 0.001f)
        assertEquals(layout.landY, layout.knight(9f).y, 0.01f)
    }

    @Test fun theCameraPushesInSlowly() {
        assertEquals(1f, OpeningBeat.zoom(0f), 0.0001f)
        assertEquals(1f + OpeningBeat.pushIn, OpeningBeat.zoom(OpeningBeat.dissolves + OpeningBeat.dissolveLength), 0.0001f)
        assertEquals(1f + OpeningBeat.pushIn, OpeningBeat.zoom(30f), 0.0001f)
    }

    @Test fun theDotsBulgeInTheGlassAndComeHome() {
        val dust = field()
        assertTrue(dust.count > 300)
        assertEquals(-1, dust.frameIndex(0.2f))
        assertEquals(0, dust.frameIndex(OpeningBeat.fallStarts))
        // Before the fall and after the dots settle, every dot is at home.
        assertEquals(dust.homeX[5], dust.x(5, -1), 0f)
        assertEquals(1f, dust.size(5, -1), 0f)
        assertEquals(-1, dust.frameIndex(OpeningBeat.lands + GoldDust.settleAfterLanding + 0.1f))

        // While the knight is in the words, dots near it are larger and pushed away from home.
        var swollen = 0; var moved = 0
        var t = OpeningBeat.fallStarts
        while (t < OpeningBeat.lands) {
            val frame = dust.frameIndex(t)
            for (i in 0 until dust.count) {
                if (dust.size(i, frame) > 1.05f) swollen++
                if (abs(dust.x(i, frame) - dust.homeX[i]) + abs(dust.y(i, frame) - dust.homeY[i]) > 3f) moved++
            }
            t += 0.1f
        }
        assertTrue("no dot ever swelled in the glass", swollen > 0)
        assertTrue("no dot was ever pushed aside", moved > 0)

        // By the last frame they are back where they started, at their own size.
        val end = dust.frameCount - 1
        for (i in 0 until dust.count) {
            assertEquals(dust.homeX[i], dust.x(i, end), 1f)
            assertEquals(dust.homeY[i], dust.y(i, end), 1f)
            assertEquals(1f, dust.size(i, end), 0.05f)
        }
    }

    @Test fun theDustFollowsTheFallAndFades() {
        val dust = field()
        assertTrue(dust.dustCount in 1241..1242)
        var before = 0
        dust.forEachDust(0.2f) { _, _, _, _ -> before++ }
        assertEquals(0, before)

        var alive = 0
        dust.forEachDust(1.5f) { x, _, r, life ->
            alive++
            assertTrue(life > 0f && life <= 1f)
            assertTrue(r > 0f)
            assertTrue("the dust stays around the knight", abs(x - 195f) < 200f)
        }
        assertTrue(alive > 100)

        // Long after the landing it has all faded.
        var late = 0
        dust.forEachDust(OpeningBeat.lands + 0.3f + GoldDust.dustLife + 0.1f) { _, _, _, _ -> late++ }
        assertEquals(0, late)
    }

    @Test fun everyOpenIsTheSame() {
        val a = field(); val b = field()
        for (i in 0 until a.count step 37) {
            assertEquals(a.phase[i], b.phase[i], 0f)
            assertEquals(a.shade[i], b.shade[i], 0f)
            assertTrue(a.shade[i] >= 0.75f && a.shade[i] <= 1.1f)
        }
        for (i in 0 until a.dustCount step 101) for (part in 0..4) assertEquals(a.speck(i, part), b.speck(i, part), 0f)
    }
}
