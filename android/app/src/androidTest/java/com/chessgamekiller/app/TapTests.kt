package com.chessgamekiller.app

import android.graphics.Bitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.isEnabled
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.semantics.SemanticsActions
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import com.chessgamekiller.app.online.Online
import com.chessgamekiller.app.online.PlayServer
import kotlinx.coroutines.runBlocking

/**
 * Real taps on the real screens: each test taps what a player taps and checks what happens next.
 * Pictures of each step land in the app's files/screens folder for the pull request.
 */
@RunWith(AndroidJUnit4::class)
class TapTests {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    /** Alerts are allowed up front, so Android's own "Allow alerts?" window never covers the app mid-test. */
    @Before fun allowAlerts() {
        if (android.os.Build.VERSION.SDK_INT >= 33) {
            val instrumentation = InstrumentationRegistry.getInstrumentation()
            instrumentation.uiAutomation.grantRuntimePermission(instrumentation.targetContext.packageName, android.Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    private fun snap(name: String) {
        rule.waitForIdle()
        // With a dialog up there are two windows: take the top one.
        val roots = rule.onAllNodes(isRoot())
        val count = roots.fetchSemanticsNodes().size
        val bitmap = roots[count - 1].captureToImage().asAndroidBitmap()
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val dir = File(context.getExternalFilesDir(null), "screens").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    private fun tap(tag: String) = rule.onNodeWithTag(tag, useUnmergedTree = true).performClick()

    /** Every Play opens the rival's welcome first, as on the iPhone: Face starts the game. */
    private fun face() {
        rule.onNodeWithTag("rival-welcome").assertIsDisplayed()
        tap("rival-face")
    }

    @Test fun homeLooksLikeTheIPhone() {
        rule.onNodeWithTag("home-title").assertIsDisplayed()
        rule.onNodeWithTag("day-board").assertIsDisplayed()
        rule.onNodeWithTag("bar-play").assertIsDisplayed()
        rule.onNodeWithTag("rival-cub").assertIsDisplayed()
        Thread.sleep(2500) // the board of the day plays its first move
        snap("01-home-today")
        rule.onNodeWithTag("game-of-the-day").performScrollTo()
        snap("02-home-for-today")
        tap("tab-rooms")
        rule.onNodeWithTag("page-rooms").assertIsDisplayed()
        snap("03-rooms")
        tap("tab-learn")
        rule.onNodeWithTag("learn-today").assertIsDisplayed()
        snap("04-learn")
        tap("tab-you")
        snap("05-you")
        // The same screens by night.
        rule.onNodeWithTag("appearance-dark").performScrollTo().performClick()
        snap("06-you-dark")
        tap("tab-today")
        rule.onNodeWithTag("home-title").assertIsDisplayed()
        snap("07-home-today-dark")
        rule.onNodeWithTag("game-of-the-day").performScrollTo()
        snap("08-home-for-today-dark")
        tap("tab-rooms")
        snap("09-rooms-dark")
        // A game by night: the Berserker's storm behind his card.
        press("face-berserker")
        face()
        rule.onNodeWithTag("rival-card").assertIsDisplayed()
        snap("18-game-dark")
        tap("game-back")
        tap("tab-you")
        rule.onNodeWithTag("appearance-automatic").performScrollTo().performClick()
        tap("tab-today")
    }

    @Test fun playAMoveAndTheCubAnswers() {
        tap("play-cub")
        face()
        rule.onNodeWithTag("board").assertIsDisplayed()
        tap("square-e2")
        snap("10-game-selected")
        tap("square-e4")
        // The Cub replies, and it is the player's move again with 1. e4 on the list.
        rule.waitForIdle()
        rule.waitUntil(15_000) {
            rule.onAllNodes(hasTestTag("game-status") and hasText("Your move")).fetchSemanticsNodes().isNotEmpty()
        }
        rule.onNode(hasTestTag("move-list") and hasText("1. e4 ", substring = true)).assertIsDisplayed()
        snap("11-game-after-reply")
        tap("take-back")
        rule.waitUntil(5_000) {
            rule.onAllNodes(hasTestTag("move-list") and hasText("Tap a piece", substring = true)).fetchSemanticsNodes().isNotEmpty()
        }
    }

    @Test fun theGoldKnightPlaysTheRivalUpNext() {
        tap("bar-play")
        rule.onNodeWithTag("rival-welcome").assertIsDisplayed()
        // The name sits inside the welcome's tap-to-skip area, which merges what it holds.
        rule.onNodeWithTag("rival-welcome-name", useUnmergedTree = true).assertIsDisplayed()
        snap("09-rival-welcome")
        face()
        rule.onNodeWithTag("board").assertIsDisplayed()
        rule.onNodeWithTag("rival-taunt").assertIsDisplayed()
        rule.onNodeWithTag("game-status").assertIsDisplayed()
        tap("game-back")
        rule.onNodeWithTag("home-title").assertIsDisplayed()
    }

    @Test fun resignEndsTheGame() {
        tap("play-cub")
        face()
        tap("square-d2"); tap("square-d4")
        rule.waitForIdle()
        rule.waitUntil(15_000) {
            rule.onAllNodes(hasTestTag("game-status") and hasText("Your move")).fetchSemanticsNodes().isNotEmpty()
        }
        tap("game-more")
        tap("resign")
        tap("resign-confirm")
        // The scoreboard, as on the iPhone: the score, how it ended, Rematch, Home and Review game.
        waitForTag("end-sheet")
        rule.onNodeWithTag("end-play-again", useUnmergedTree = true).assertIsDisplayed()
        rule.onNode(hasTestTag("end-score") and hasText("0 – 1"), useUnmergedTree = true).assertIsDisplayed()
        rule.onNodeWithTag("end-home", useUnmergedTree = true).assertIsDisplayed()
        snap("12-game-resigned")
        // Review game steps through the moves on the same board, then comes back to the scoreboard.
        tap("end-review")
        waitForTag("review-prev")
        rule.onNode(hasTestTag("review-move") and hasText("2 of 2", substring = true), useUnmergedTree = true).assertIsDisplayed()
        tap("review-prev")
        rule.onNode(hasTestTag("review-move") and hasText("1. d4", substring = true), useUnmergedTree = true).assertIsDisplayed()
        snap("12b-game-review")
        press("review-done")
        waitForTag("end-sheet")
        tap("end-play-again")
        rule.onNodeWithTag("game-status").assertIsDisplayed()
    }

    /**
     * Blunder peek and the practice pill, with an engine that calls 1. a3 a blunder: the grade shows
     * under your line, a tap steps the board back to show the move you missed, and the scoreboard
     * counts it and offers it for practice.
     */
    @Test fun aBlunderCanBePeekedAndPracticed() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val real = com.chessgamekiller.app.engine.Engines.get(context)
        val start = com.chessgamekiller.chess.Position.start().fen
        com.chessgamekiller.app.engine.Engines.install(object : com.chessgamekiller.app.engine.ChessEngine {
            override val isReal = false
            override suspend fun analyze(fen: String, depth: Int, lines: Int, maxTimeMs: Int) = listOf(
                if (fen == start) com.chessgamekiller.app.engine.EngineLine(listOf("e2e4", "e7e5"), com.chessgamekiller.app.engine.Eval(cp = 30), 12)
                else com.chessgamekiller.app.engine.EngineLine(listOf("e7e5"), com.chessgamekiller.app.engine.Eval(cp = 400), 12),
            )
            override suspend fun chooseMove(fen: String, skill: Int, depth: Int?, thinkTimeMs: Int): String? = "e7e5"
        })
        try {
            tap("play-cub")
            face()
            Thread.sleep(600)
            tap("square-a2"); tap("square-a3")
            rule.waitUntil(15_000) {
                rule.onAllNodes(hasText("Blunder", substring = true), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
            }
            snap("14-game-blunder")
            tap("verdict")
            waitForTag("peek-caption")
            rule.onNode(hasTestTag("peek-caption") and hasText("Before a3"), useUnmergedTree = true).assertIsDisplayed()
            snap("15-game-blunder-peek")
            rule.waitUntil(15_000) {
                rule.onAllNodes(hasTestTag("game-status") and hasText("Your move")).fetchSemanticsNodes().isNotEmpty()
            }
            tap("game-more")
            tap("resign")
            tap("resign-confirm")
            waitForTag("end-practice")
            rule.onNode(hasText("1 position to practice"), useUnmergedTree = true).assertIsDisplayed()
            snap("16-game-scoreboard-practice")
            tap("end-practice")
            waitForTag("drill-prompt")
            waitForText("find a better move than a3")
            snap("16b-practice-your-blunder")
        } finally {
            com.chessgamekiller.app.engine.Engines.install(real)
        }
    }

    @Test fun optionsPicksASideAndPlays() {
        tap("options-cub")
        rule.onNodeWithTag("option-white").assertIsDisplayed()
        snap("13-options")
        tap("option-play")
        face()
        rule.onNodeWithTag("board").assertIsDisplayed()
    }

    @Test fun analyzeTheStartAndEditPieces() {
        tap("bar-analyze")
        snap("14-analyze-choice")
        tap("home-board")
        rule.waitUntil(15_000) {
            rule.onAllNodes(hasTestTag("engine-line-0"), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
        }
        snap("15-analyze")
        tap("rotate")
        tap("side-to-move")
        tap("edit-pieces")
        tap("brush-erase")
        tap("square-d8") // take Black's queen off
        tap("edit-pieces") // Done
        rule.onNodeWithTag("eval-bar", useUnmergedTree = true).assertIsDisplayed()
        tap("square-e2"); tap("square-e4")
        rule.onNodeWithTag("analyze-undo").performScrollTo().performClick()
    }

    @Test fun replayTheGameOfTheDay() {
        // Past it, so the card sits clear of the bottom bar.
        rule.onNodeWithTag("tile-leo").performScrollTo()
        tap("game-of-the-day")
        rule.onNodeWithTag("replay").assertIsDisplayed()
        tap("replay-next")
        snap("16-replay")
        tap("replay-back")
        rule.onNodeWithTag("home-title").assertIsDisplayed()
    }

    @Test fun leoIsInTheGame() {
        tap("tab-rooms")
        rule.onNodeWithTag("face-hunter").performScrollTo().performClick()
        face()
        tap("coach-orb")
        rule.onNodeWithTag("leo-input").assertIsDisplayed()
        rule.onNodeWithTag("leo-mic").assertIsDisplayed()
        snap("17-game-leo")
    }

    /** Scrolls to a button and presses it, even where the floating bottom bar sits over it. */
    private fun press(tag: String) {
        val node = rule.onNodeWithTag(tag, useUnmergedTree = true)
        runCatching { node.performScrollTo() }
        // A card answers the click itself; a gold button's tag sits on the frame around its button.
        if (SemanticsActions.OnClick in node.fetchSemanticsNode().config) node.performSemanticsAction(SemanticsActions.OnClick)
        else node.performClick()
    }

    private fun waitForTag(tag: String, ms: Long = 8000) =
        rule.waitUntil(ms) { rule.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }

    /** Waits until the button under this tag can be tapped (a drill's buttons rest while the board moves). */
    private fun waitForEnabled(tag: String, ms: Long = 8000) =
        rule.waitUntil(ms) {
            rule.onAllNodes(isEnabled() and hasClickAction() and (hasTestTag(tag) or hasAnyAncestor(hasTestTag(tag))), useUnmergedTree = true)
                .fetchSemanticsNodes().isNotEmpty()
        }

    private fun waitForText(text: String, ms: Long = 8000) =
        rule.waitUntil(ms) { rule.onAllNodes(hasText(text, substring = true), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }

    @Test fun learnStartsTodaysLessonWithLeo() {
        tap("tab-learn")
        rule.onNodeWithTag("learn-today").assertIsDisplayed()
        snap("20-learn-top")
        press("learn-start")
        waitForTag("lesson")
        waitForTag("lesson-say")
        snap("21-lesson-welcome")
        press("learn-back")
        rule.onNodeWithTag("learn-today").assertIsDisplayed()
    }

    @Test fun aLessonTaskTakesTheRightMove() {
        tap("tab-learn")
        press("door-lessons")
        waitForTag("lessons-page")
        snap("22-lessons")
        press("lesson-forks")
        waitForTag("drill-prompt")
        Thread.sleep(500)
        tap("square-b5"); tap("square-c7")
        waitForText("Fork!")
        snap("23-lesson-fork-found")
        press("lesson-continue")
        rule.onNodeWithTag("lesson-say").assertIsDisplayed()
    }

    @Test fun puzzlesPlayAndGoOn() {
        tap("tab-learn")
        press("door-puzzles")
        waitForTag("puzzles-page")
        snap("24-puzzles")
        press("puzzles-start")
        waitForTag("drill-prompt")
        waitForEnabled("drill-show")
        snap("25-puzzle")
        press("drill-show")
        waitForTag("drill-next", 10_000)
        snap("26-puzzle-shown")
        press("drill-next")
        waitForTag("drill-show")
        waitForEnabled("drill-show")
    }

    /** Blunder Shield: two cards, the ring, a pick, Leo's word on it, and the next position. */
    @Test fun blunderShieldTakesAPick() {
        tap("tab-learn")
        press("door-puzzles")
        waitForTag("puzzles-page")
        press("puzzles-shield")
        waitForTag("shield")
        waitForTag("shield-move-0", 30_000)
        rule.onNodeWithTag("shield-ring", useUnmergedTree = true).assertIsDisplayed()
        snap("26b-blunder-shield")
        tap("shield-move-0")
        waitForTag("shield-next", 15_000)
        rule.onNode(hasTestTag("shield-count") and hasText("Best", substring = true), useUnmergedTree = true).assertExists()
        snap("26c-blunder-shield-picked")
        press("shield-next")
        rule.waitUntil(30_000) {
            rule.onAllNodesWithTag("shield-next", useUnmergedTree = true).fetchSemanticsNodes().isEmpty() &&
                rule.onAllNodesWithTag("shield-move-0", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
        }
    }

    @Test fun todaysMoveVineAndChessDna() {
        press("tile-daily")
        waitForTag("daily")
        Thread.sleep(800)
        snap("27-todays-move")
        press("learn-back")
        tap("tab-learn")
        press("learn-vine")
        waitForTag("vine-page")
        snap("28-vine")
        press("learn-back")
        press("door-dna")
        waitForTag("dna-page")
        snap("29-chess-dna")
    }

    /** The Premium page from You, and a free player meeting it at the sixth lesson. */
    @Test fun premiumPageAndTheFreeLessons() {
        val premium = com.chessgamekiller.app.premium.Premium
        premium.pose(false, com.chessgamekiller.app.premium.MapCounts())
        try {
            tap("tab-you")
            press("you-premium")
            waitForTag("premium-offer")
            rule.onNodeWithTag("premium-plan-yearly", useUnmergedTree = true).assertExists()
            rule.onNodeWithTag("premium-plan-monthly", useUnmergedTree = true).assertExists()
            rule.onNodeWithTag("premium-buy", useUnmergedTree = true).assertExists()
            snap("40-premium")
            tap("premium-close")
            rule.waitUntil(5_000) { rule.onAllNodesWithTag("premium-offer", useUnmergedTree = true).fetchSemanticsNodes().isEmpty() }

            tap("tab-learn")
            press("door-lessons")
            waitForTag("lessons-page")
            val context = InstrumentationRegistry.getInstrumentation().targetContext
            val sixth = com.chessgamekiller.app.learn.Library.get(context).lessons[5].id
            press("lesson-$sixth")
            waitForTag("premium-why")
            rule.onNode(hasTestTag("premium-why") and hasText("first 5 lessons are free", substring = true), useUnmergedTree = true).assertExists()
            snap("41-premium-lesson")
            tap("premium-close")
            rule.onNodeWithTag("lessons-page").assertIsDisplayed()
        } finally {
            premium.pose(null)
        }
    }

    /**
     * A real game on the live server, as an iPhone friend would play it: Android makes the challenge,
     * a second player (the test, standing in for the iPhone) joins by the code, and the moves go both ways.
     */
    @Test fun playAFriendFromAndroid() {
        press("home-friends")
        waitForTag("people-hub")
        snap("30-play-people")
        press("people-challenge")
        waitForTag("people-challenge-page")
        press("side-white")
        snap("31-challenge")
        press("challenge-link")
        waitForTag("friend-code", 20_000)
        snap("32-challenge-waiting")
        val code = Online.games.first().code

        // The friend joins from "another phone" and plays Black.
        val friendKey = "f".repeat(31) + "1"
        val friend = runBlocking { PlayServer.join(code, "Test friend", friendKey) }
        waitForText("Your move", 20_000)
        tap("square-e2"); tap("square-e4")
        // Confirm moves: the move waits in your hand until the gold Play bar is pressed.
        waitForTag("confirm-play")
        rule.onNode(hasText("Play e4"), useUnmergedTree = true).assertIsDisplayed()
        snap("32b-confirm-move")
        tap("confirm-play")
        waitForText("Their move", 20_000)
        runBlocking { PlayServer.move(code, "e7e5", 1, friend.token) }
        rule.waitUntil(20_000) {
            rule.onAllNodes(hasText("e5", substring = true), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() &&
                rule.onAllNodes(hasText("Your move"), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
        }
        snap("33-friend-game")
        runBlocking { PlayServer.act(code, "resign", friend.token) }
        waitForText("You won", 20_000)
        snap("34-friend-game-won")
    }
}
