package com.chessgamekiller.app

import com.chessgamekiller.app.show.GoldDust
import com.chessgamekiller.app.show.OpeningBeat
import com.chessgamekiller.app.show.OpeningLayout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

/** The opening, Kintsugi Resonance: where the knight is, how the dots lift and move through the glass, the dust and the sparks. */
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
        // The middle rows are "of", the gold word.
        val words = ByteArray(xs.size) { if (ys[it] in 180f..215f) 1 else if (ys[it] < 180f) 0 else 2 }
        return GoldDust(layout, xs.toFloatArray(), ys.toFloatArray(), words)
    }

    @Test fun theDesignIsTheIPhones() {
        assertEquals(1f, layout.scale, 0.0001f)
        assertEquals(264f, layout.knightHeight, 0.001f)
        assertEquals(729f / 1400f, layout.knightAspect, 0.0001f)
        assertEquals(844f * 0.594f, layout.landY, 0.001f)
        assertEquals(layout.landY + 264f * 0.482f, layout.floorY, 0.001f)
        assertEquals(1.95f, layout.gap, 0.0001f)
        assertEquals(0.78f, layout.dotRadius, 0.0001f)
        assertEquals(92f, layout.drop, 0.0001f)
        assertEquals(listOf(844f * 0.306f - 22f, 844f * 0.306f + 20f, 844f * 0.306f + 76f), layout.baselines)
        // The words settle above where the knight stands, and gather in the middle of the screen.
        assertTrue(layout.baselines[2] < layout.landY - layout.knightHeight / 2)
        assertTrue(layout.baselines[1] + layout.drop in 844f * 0.4f..844f * 0.5f)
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
        // It comes straight down, never turned, a little larger at the top than when it stands.
        assertEquals(0f, first.rotation, 0f)
        assertEquals(0f, layout.knight(1.4f).rotation, 0f)
        assertEquals(0f, landed.rotation, 0f)
        assertEquals(1.055f, first.scale, 0.0001f)
        assertEquals(1f, landed.scale, 0.0001f)
        assertEquals(layout.landY, layout.knight(9f).y, 0.01f)
    }

    @Test fun theCameraPushesInSlowly() {
        assertEquals(1f, OpeningBeat.zoom(0f), 0.0001f)
        assertEquals(1f + OpeningBeat.pushIn, OpeningBeat.zoom(OpeningBeat.dissolves + OpeningBeat.dissolveLength), 0.0001f)
        assertEquals(1f + OpeningBeat.pushIn, OpeningBeat.zoom(30f), 0.0001f)
        assertEquals(0.05f, OpeningBeat.pushIn, 0f)
    }

    @Test fun theDotsBulgeInTheGlassAndComeHome() {
        val dust = field()
        assertTrue(dust.count > 300)
        assertEquals(-1, dust.frameIndex(0.2f))
        assertEquals(0, dust.frameIndex(OpeningBeat.fallStarts))
        // Before the fall the words wait lower, in the middle of the screen; after the dots settle, every dot is at home.
        assertEquals(dust.homeX[5], dust.x(5, -1), 0f)
        assertEquals(dust.homeY[5] + layout.drop, dust.y(5, -1, 0.2f), 0f)
        assertEquals(dust.homeY[5], dust.y(5, -1, 3.4f), 0f)
        assertEquals(1f, dust.size(5, -1), 0f)
        // The first frame of the fall carries on from where they waited: no jump.
        assertEquals(dust.homeY[5] + layout.drop, dust.y(5, 0, OpeningBeat.fallStarts), 1f)
        assertTrue(dust.isGold(dust.count / 2))
        assertFalse(dust.isGold(0))
        assertFalse(dust.isGold(dust.count - 1))
        assertEquals(-1, dust.frameIndex(OpeningBeat.lands + GoldDust.settleAfterLanding + 0.1f))

        // While the knight is in the words, dots near it are larger and pushed away from home.
        var swollen = 0; var moved = 0
        var t = OpeningBeat.fallStarts
        while (t < OpeningBeat.lands) {
            val frame = dust.frameIndex(t)
            for (i in 0 until dust.count) {
                if (dust.size(i, frame) > 1.05f) swollen++
                if (abs(dust.x(i, frame) - dust.homeX[i]) > 3f) moved++
            }
            t += 0.1f
        }
        assertTrue("no dot ever swelled in the glass", swollen > 0)
        assertTrue("no dot was ever pushed aside", moved > 0)

        // By the last frame they are back where they started, at their own size.
        val end = dust.frameCount - 1
        for (i in 0 until dust.count) {
            assertEquals(dust.homeX[i], dust.x(i, end), 1f)
            assertEquals(dust.homeY[i], dust.y(i, end, 3.1f), 1f)
            assertEquals(1f, dust.size(i, end), 0.05f)
        }
    }

    @Test fun theDustFollowsTheFallAndFades() {
        val dust = field()
        assertTrue(dust.dustCount in 1195..1196)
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
            assertTrue(a.shade[i] >= 0.78f && a.shade[i] <= 1.08f)
        }
        for (i in 0 until a.dustCount step 101) for (part in 0..4) assertEquals(a.speck(i, part), b.speck(i, part), 0f)
        for (k in 0 until a.sparkCount) for (part in 0..4) assertEquals(a.spark(k, part), b.spark(k, part), 0f)
    }

    @Test fun theSparksRunOutOverTheFloorAsItLands() {
        val dust = field()
        assertEquals(36, dust.sparkCount)
        var before = 0
        dust.forEachSpark(OpeningBeat.lands - 0.01f) { _, _, _, _ -> before++ }
        assertEquals(0, before)

        var alive = 0
        dust.forEachSpark(OpeningBeat.lands + 0.3f) { x, y, r, bright ->
            alive++
            assertTrue(bright > 0f && bright <= 0.92f)
            assertTrue(r >= 0.8f && r <= 1.6f)
            // All around the knight, and flat on the floor.
            assertTrue(abs(x - 195f) <= 34f + 210f)
            assertTrue(abs(y - layout.floorY) <= (34f + 210f) * 0.18f)
        }
        assertEquals(36, alive)

        // The longest lives 0.84 s from the landing.
        var late = 0
        dust.forEachSpark(OpeningBeat.lands + 0.85f) { _, _, _, _ -> late++ }
        assertEquals(0, late)
    }

    @Test fun theWordsLiftIntoPlaceWhileTheKnightComesDown() {
        val dust = field()
        // A dot far out at the side, where the glass never reaches it at this height.
        val i = 0
        val early = dust.y(i, dust.frameIndex(0.6f), 0.6f)
        val late = dust.y(i, dust.frameIndex(2.3f), 2.3f)
        assertTrue("the words did not lift", early - late > layout.drop * 0.8f)
        assertEquals(dust.homeY[i], late, 1.5f)
    }
}
