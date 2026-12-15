package com.chessgamekiller.app.first

import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.show.UnderTest

/** How much chess you have played: the welcome's one question (Onboarding/Welcome.swift, Experience). */
enum class Experience(val title: String, val rival: Rival, val startingRating: Int) {
    NEW("I'm learning the moves", Rival.APPRENTICE, 800),
    CASUAL("I play now and then", Rival.CUB, 1200),
    REGULAR("I play most weeks", Rival.HUNTER, 1500),
    CLUB("I play in a club or online", Rival.BERSERKER, 1800);

    /** A beginner starts with Leo's picks ready in the coach. */
    val showsHints: Boolean get() = this == NEW

    val detail: String get() =
        if (showsHints) "First rival: ${rival.title}. Hints on to show you good moves."
        else "First rival: ${rival.title}, ${rival.elo}."

    companion object {
        fun named(name: String?): Experience? = entries.firstOrNull { it.name == name }
    }
}

/** The rules that cost something on this phone, told once in the welcome and kept in How it works. */
enum class HouseRule(val mark: String, val title: String, val text: String) {
    HELP(
        "✋", "Help halves the reward",
        "Undo and Leo's hints are always there. A game with either one earns your pieces half the XP.",
    ),
    KING(
        "♚", "The Ashen King allows no help",
        "Against the last rival there are no takebacks, no hints and no analysis until the game is over.",
    ),
}

object Welcome {
    const val PAGES = 4

    /** The first run: nobody has seen the welcome and no game was ever played here. Never in the tap tests, which start on Home. */
    fun shouldShow(): Boolean = !UnderTest.on && !Progress.welcomeSeen && Progress.games == 0

    /** The answer the pages last ended on. */
    var lastAnswer: Experience? = null
        private set

    /** For the tap tests: the pages run, but the answer is only remembered in [lastAnswer], never saved. */
    var rehearsal = false

    /**
     * Saves the answer and marks the welcome seen. The first run always saves. A replay from How
     * it works saves only when a level was tapped and it is a different one, so paging through the
     * welcome again never moves your rating or your hints.
     */
    fun finish(answer: Experience, replayingFrom: Experience?, firstRun: Boolean, touched: Boolean) {
        lastAnswer = answer
        if (rehearsal) return
        if (saves(answer, replayingFrom, firstRun, touched)) Progress.startFrom(answer.name, answer.rival, answer.startingRating, answer.showsHints)
        Progress.markWelcomeSeen()
    }

    /** Whether ending the pages on [answer] changes what is saved. */
    fun saves(answer: Experience, replayingFrom: Experience?, firstRun: Boolean, touched: Boolean): Boolean =
        firstRun || (touched && answer != replayingFrom)
}
