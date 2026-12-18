package com.chessgamekiller.app

import com.chessgamekiller.app.online.ChatLine
import com.chessgamekiller.app.online.GameState
import com.chessgamekiller.app.online.blockedIn
import com.chessgamekiller.app.online.newPlayerKey
import com.chessgamekiller.app.online.visibleChat
import com.chessgamekiller.app.online.clockText
import com.chessgamekiller.app.online.describeClock
import com.chessgamekiller.app.online.resultWords
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The game server's GameState, read the way PROTOCOL.md writes it. */
class OnlineTest {
    private val sample = """
        {"code":"7KQ2XM","status":"active","createdAt":1,"updatedAt":2,"clock":{"initial":600,"increment":0},
         "days":null,"deadline":null,"creator":"white","look":"classic",
         "white":{"name":"Alex","seated":true,"online":true,"away":null,"claimableAt":null,"screenshots":0,"recordings":0,"reaction":null},
         "black":{"name":"Sam","seated":true,"online":false,"away":5,"claimableAt":70000,"screenshots":0,"recordings":0,"reaction":{"kind":"gg","at":9}},
         "moves":["e2e4","e7e5"],"san":["e4","e5"],
         "fen":"rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2","turn":"white",
         "clocks":{"white":590000,"black":600000,"running":"white","since":1000},
         "drawOffer":"black","chat":[{"seat":"black","text":"hi","at":3}],"rematch":null,"result":null,
         "leaveGraceMs":60000,"now":2000}
    """.trimIndent()

    @Test fun readsEveryPart() {
        val s = GameState.from(JSONObject(sample))
        assertEquals("7KQ2XM", s.code)
        assertEquals(listOf("e2e4", "e7e5"), s.moves)
        assertEquals("Sam", s.black.name)
        assertEquals("gg", s.black.reaction)
        assertEquals("black", s.drawOffer)
        assertEquals("hi", s.chat.single().text)
        assertEquals("10+0", describeClock(s))
        assertNull(s.winner)
    }

    @Test fun theRunningClockCountsDown() {
        val s = GameState.from(JSONObject(sample))
        // White's clock started at server time 1000 with 590 s; 1 s after the reply arrived, the server is at 3000.
        val left = s.timeLeft("white", s.receivedAt + 1000)!!
        assertEquals(588_000L, left)
        assertEquals(600_000L, s.timeLeft("black", s.receivedAt + 1000))
        assertEquals("9:48", clockText(left))
        assertEquals("4.5", clockText(4_500))
    }

    @Test fun resultsFromYourSide() {
        val over = JSONObject(sample).put("status", "over").put("result", JSONObject().put("winner", "white").put("reason", "checkmate"))
        val s = GameState.from(over)
        assertEquals("You won by checkmate", resultWords(s, "white"))
        assertEquals("You lost by checkmate", resultWords(s, "black"))
        val draw = GameState.from(JSONObject(sample).put("status", "over").put("result", JSONObject().put("winner", JSONObject.NULL).put("reason", "agreement")))
        assertTrue(resultWords(draw, "white")!!.startsWith("Draw by agreement"))
    }

    @Test fun aBlockedPlayersChatIsHidden() {
        val chat = listOf(ChatLine("white", "hello", 1), ChatLine("black", "rude words", 2), ChatLine("white", "bye", 3))
        assertEquals(chat, visibleChat(chat, "white", blocked = false))
        assertEquals(listOf("hello", "bye"), visibleChat(chat, "white", blocked = true).map { it.text })
    }

    @Test fun blockedGamesAreRememberedByCode() {
        val one = blockedIn(emptySet(), "7KQ2XM", true)
        assertEquals(setOf("7KQ2XM"), one)
        assertEquals(one, blockedIn(one, "7KQ2XM", true))
        assertEquals(emptySet<String>(), blockedIn(one, "7KQ2XM", false))
        // Old games drop off: at most 200 are kept.
        val many = (1..250).fold(emptySet<String>()) { all, n -> blockedIn(all, "G$n", true) }
        assertEquals(200, many.size)
        assertTrue("G250" in many)
    }

    @Test fun aNewPlayerKeyIsWhatTheServerAsksFor() {
        val key = newPlayerKey()
        assertTrue(Regex("^[0-9a-f]{32}$").matches(key))
        assertTrue(key != newPlayerKey())
    }

    @Test fun everyAiNoticeSaysWhoGetsTheData() {
        for (notice in AiNotice.entries) {
            assertTrue(notice.name, notice.message.contains("Anthropic"))
            assertTrue(notice.name, notice.message.contains("AI company"))
            assertTrue(notice.title.isNotBlank())
        }
        assertTrue(AiNotice.TALK.message.contains("ElevenLabs"))
        assertEquals(3, AiNotice.entries.map { it.key }.toSet().size)
    }
}
