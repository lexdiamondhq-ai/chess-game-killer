package com.chessgamekiller.app

import com.chessgamekiller.app.show.Curtain
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The castle doors and the kintsugi knight between screens: the new screen is set up while it is covered. */
class CurtainTest {
    @Test fun theDoorsSwingShutHoldAndSwingOpen() {
        assertEquals(90f, Curtain.doorAngle(0f), 0.001f)
        assertEquals(0f, Curtain.doorAngle(Curtain.doorsShutAt), 0.001f)
        assertEquals(0f, Curtain.doorAngle(0.4f), 0.001f)
        assertEquals(-95f, Curtain.doorAngle(1f), 0.001f)
        // They only ever close, then only ever open.
        var last = 90f
        for (step in 0..100) {
            val now = Curtain.doorAngle(step / 100f)
            assertTrue("the doors swung back at $step", now <= last + 0.0001f)
            last = now
        }
    }

    @Test fun theRoomIsSetUpWhileTheDoorsAreShut() {
        val swap = Curtain.Kind.DOORS.midpoint
        assertTrue(swap > Curtain.doorsShutAt && swap < Curtain.doorsOpenFrom)
        assertEquals(0f, Curtain.doorAngle(swap), 0.001f)
    }

    @Test fun theScreenChangesBehindTheVeilAtItsDarkest() {
        for (kind in listOf(Curtain.Kind.FAST, Curtain.Kind.HERO)) {
            assertEquals(0.94f, Curtain.veil(kind.midpoint), 0.001f)
            assertEquals(1f, Curtain.knightShown(kind.midpoint), 0.001f)
        }
        assertEquals(0f, Curtain.veil(0f), 0.001f)
        assertEquals(0f, Curtain.veil(1f), 0.001f)
        assertEquals(0f, Curtain.knightShown(0f), 0.001f)
        assertEquals(0f, Curtain.knightShown(1f), 0.001f)
    }

    @Test fun theRoomsTakeLongerThanTheDoorsOnHome() {
        assertTrue(Curtain.Kind.FAST.seconds < Curtain.Kind.HERO.seconds)
        assertTrue(Curtain.Kind.HERO.seconds < Curtain.Kind.DOORS.seconds)
    }
}
