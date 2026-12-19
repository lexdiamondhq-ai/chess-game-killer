package com.chessgamekiller.app

import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.game.RivalMood
import com.chessgamekiller.app.game.RivalTaunts
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** What the rivals say in a game, word for word as on the iPhone (Model/RivalTaunt.swift). */
class TauntsTest {
    /** The Ashen King's 17 lines of 2026-12-10: cold, bored and mocking, with no fire or ash left in them. */
    @Test fun theAshenKingSaysTheIPhonesLines() {
        assertEquals(
            listOf(
                "Is this all you have?",
                "Pathetic. Truly pathetic.",
                "I have crushed kings. You are less.",
                "Kneel. It will hurt less.",
                "You bore me. Hurry up and lose.",
                "You came here to lose. Good.",
            ),
            RivalTaunts.lines(Rival.ASHEN_KING, RivalMood.EVEN),
        )
        assertEquals(
            listOf(
                "Your army is dust in my hands.",
                "Is that the best you can do?",
                "Pathetic. You make this too easy.",
                "Look at you. Crumbling already.",
            ),
            RivalTaunts.lines(Rival.ASHEN_KING, RivalMood.AHEAD),
        )
        assertEquals(
            listOf(
                "Enjoy it. It will not last.",
                "You will regret that.",
                "A lucky cut. I will remember it.",
                "Careful. You are making me angry.",
            ),
            RivalTaunts.lines(Rival.ASHEN_KING, RivalMood.BEHIND),
        )
        assertEquals(
            listOf(
                "You think you have won? Fool.",
                "Remember this day. I will.",
                "Kneel? No. I will never kneel.",
            ),
            RivalTaunts.lines(Rival.ASHEN_KING, RivalMood.DOOMED),
        )
        val all = RivalMood.entries.flatMap { RivalTaunts.lines(Rival.ASHEN_KING, it) }
        assertEquals(17, all.size)
        for (old in listOf("burn", "ash", "fire", "kindling", "smoke")) {
            assertTrue("an old line is still here: $old", all.none { it.lowercase().contains(old) })
        }
    }

    /** Every rival has words for every turn of the fight, and each is short enough for two lines. */
    @Test fun everyRivalHasWordsForEveryMood() {
        for (rival in Rival.entries) for (mood in RivalMood.entries) {
            val lines = RivalTaunts.lines(rival, mood)
            assertTrue("$rival has nothing to say when $mood", lines.size >= 3)
            assertEquals(lines.size, lines.toSet().size)
            for (line in lines) assertTrue("too long for the card: $line", line.length <= 40)
            assertTrue(RivalTaunts.line(rival, game = 7, ply = 9, mood = mood) in lines)
        }
    }
}
