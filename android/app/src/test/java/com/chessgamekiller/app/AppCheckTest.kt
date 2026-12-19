package com.chessgamekiller.app

import com.chessgamekiller.app.analyze.Scanner
import com.chessgamekiller.app.games.DeepReviewPlayer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** What the app tells the servers about itself, and how it words their refusals (coach/src/guard.js). */
class AppCheckTest {
    @Test fun everyRequestSaysWhichAppAndVersion() {
        val sent = AppCheck.identity(version = "1.2.3", build = 45)
        assertEquals("android", sent["X-App-Platform"])
        assertEquals("1.2.3", sent["X-App-Version"])
        assertEquals("45", sent["X-App-Build"])
    }

    @Test fun theHashGooglePlaySignsIsTheServers() {
        // sha256("install\nchallenge") in hex, as integrityHash in coach/src/guard.js makes it.
        val hash = AppCheck.requestHash("0123456789abcdef0123456789abcdef", "abc.def")
        assertEquals(EXPECTED_HASH, hash)
    }

    @Test fun anInstallNameIsOneTheServerTakes() {
        val name = AppCheck.newInstall()
        assertTrue(Regex("^[A-Za-z0-9_-]{16,64}$").matches(name))
        assertFalse(name == AppCheck.newInstall())
    }

    @Test fun thePassGoesOnlyWhenThereIsOne() {
        assertTrue(AppCheck.proof("me", null, null, "").isEmpty())
        val sent = AppCheck.proof("me", "pass", "token", "")
        assertEquals("me", sent["X-App-Install"])
        assertEquals("pass", sent["X-App-Session"])
        assertEquals("token", sent["X-App-Premium"])
        assertNull(sent["X-App-Debug"])
        assertEquals("secret-for-tests", AppCheck.proof("me", null, null, "secret-for-tests")["X-App-Debug"])
    }

    @Test fun aPassIsAskedAgainBeforeItRunsOut() {
        assertTrue(AppCheck.passStands("pass", until = 200_000, now = 100_000))
        assertFalse(AppCheck.passStands("pass", until = 150_000, now = 100_000))
        assertFalse(AppCheck.passStands(null, until = 900_000, now = 100_000))
        assertTrue(AppCheck.passIsStale("unknown"))
        assertTrue(AppCheck.passIsStale("expired"))
        assertFalse(AppCheck.passIsStale("ok"))
        assertFalse(AppCheck.passIsStale(null))
        assertEquals("coach.chess-game-killer.workers.dev", AppCheck.host("https://coach.chess-game-killer.workers.dev"))
    }

    @Test fun aRefusalIsReadFromTheServersBody() {
        assertEquals("update_required" to "Please update.", AppCheck.refusal("""{"error":"update_required","message":"Please update."}"""))
        assertEquals("rate_limited" to null, AppCheck.refusal("""{"error":"rate_limited"}"""))
        assertEquals(null to null, AppCheck.refusal("error code: 1027"))
        assertEquals(null to null, AppCheck.refusal(null))
    }

    @Test fun sharedRefusalsAreSaidInTheServersWordsOrOurs() {
        assertEquals("Please update.", AppCheck.line("update_required", "Please update."))
        for (code in listOf("update_required", "app_check_failed", "device_limit", "free_limit", "premium_required", "network_limit")) {
            assertTrue(code, AppCheck.line(code)!!.isNotBlank())
        }
        assertTrue(AppCheck.line("premium_required")!!.contains("Premium"))
        // Each screen words the rest itself.
        assertNull(AppCheck.line("rate_limited", "Wait."))
        assertNull(AppCheck.line(null))
    }

    @Test fun theScannerTellsASpentDayFromABusyMinute() {
        assertEquals("The scanner is busy. Try again in a minute.", Scanner.problem(429, """{"error":"rate_limited","message":"x"}"""))
        assertEquals("The scanner is busy. Try again in a minute.", Scanner.problem(429, ""))
        assertEquals("The scanner has read all it can today. It's back tomorrow.", Scanner.problem(429, """{"error":"daily_limit"}"""))
        assertEquals("That's today's limit on this phone.", Scanner.problem(429, """{"error":"device_limit","message":"That's today's limit on this phone."}"""))
        assertTrue(Scanner.problem(426, """{"error":"update_required"}""").contains("update"))
        assertEquals("The scanner couldn't read that one. Try again.", Scanner.problem(502, """{"error":"upstream"}"""))
    }

    @Test fun theReviewSaysWhenTheAppIsTooOld() {
        assertTrue(DeepReviewPlayer.problem("update_required").contains("update"))
        assertEquals("Leo couldn't review this one. Try again.", DeepReviewPlayer.problem("internal"))
    }

    private companion object {
        const val EXPECTED_HASH = "d13ee1df63c9ce088f1932e8dcccde969771b8040ba9b3e731694a2cda0ba5d9"
    }
}
