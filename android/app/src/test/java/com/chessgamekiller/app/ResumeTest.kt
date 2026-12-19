package com.chessgamekiller.app

import com.chessgamekiller.app.game.Grade
import com.chessgamekiller.app.game.KeptGame
import com.chessgamekiller.app.game.KeptGames
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.game.Verdict
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The rival game under way, as it is written to the phone after every move and read back for Resume. */
class ResumeTest {
    private val grade = Verdict(
        ply = 0, grade = Grade.GOOD, played = "e4", playedUci = "e2e4", best = "d4", bestUci = "d2d4",
        fenBefore = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
        fenAfter = "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1",
        before = 0.1, after = 0.05, bestLine = listOf("d2d4", "d7d5"), reply = "e5",
    )
    private val kept = KeptGame(
        id = "game-1", rival = Rival.HUNTER.name, playWhite = true, uci = listOf("e2e4", "e7e5", "g1f3"),
        helped = true, gameNumber = 7, verdicts = listOf(grade), at = 1234,
    )

    @Test fun aGameComesBackAsItWasWritten() {
        val back = KeptGames.read(KeptGames.write(listOf(kept)))
        assertEquals(listOf(kept), back)
        assertEquals(Rival.HUNTER, back.single().theRival)
        assertEquals("Move 2", back.single().moveText)
    }

    @Test fun itsMovesReplayOnTheBoard() {
        val game = kept.replay()
        assertEquals(listOf("e2e4", "e7e5", "g1f3"), game.moves.map { it.move.uci })
        assertTrue(!game.position.whiteToMove)
        // A move that no longer plays ends the replay there, without throwing.
        assertEquals(1, kept.copy(uci = listOf("e2e4", "e2e4", "g1f3")).replay().moves.size)
    }

    @Test fun whatCannotBeReadIsLeftOut() {
        assertEquals(emptyList<KeptGame>(), KeptGames.read("not json"))
        assertEquals(emptyList<KeptGame>(), KeptGames.read(null))
        // A rival this app does not know, or a game with no moves, is not offered.
        assertNull(KeptGame.from(kept.json().put("rival", "DRAGON")))
        assertNull(KeptGame.from(kept.json().put("uci", JSONArray())))
        // A grade a newer app wrote differently is dropped; the game itself is kept.
        val odd = kept.json().put("verdicts", JSONArray().put(JSONObject().put("ply", 0).put("grade", "SUPERB")))
        assertEquals(emptyList<Verdict>(), KeptGame.from(odd)!!.verdicts)
        assertEquals(kept.uci, KeptGame.from(odd)!!.uci)
    }
}
