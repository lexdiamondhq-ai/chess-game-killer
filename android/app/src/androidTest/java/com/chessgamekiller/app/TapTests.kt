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
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.semantics.SemanticsActions
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import androidx.compose.ui.semantics.SemanticsProperties
import com.chessgamekiller.app.learn.PuzzleLibrary
import com.chessgamekiller.app.learn.PuzzleReviewQueue
import com.chessgamekiller.app.learn.Puzzles
import com.chessgamekiller.app.learn.Repertoire
import com.chessgamekiller.app.learn.Think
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
        // A capture that lands in the middle of a layout pass fails now and then: let the screen settle and take it once more.
        val bitmap = runCatching { roots[count - 1].captureToImage() }.getOrElse {
            Thread.sleep(400)
            rule.waitForIdle()
            roots[count - 1].captureToImage()
        }.asAndroidBitmap()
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

    /** You is a small panel now; the look and the rest are behind its Settings row. */
    private fun settings(body: () -> Unit) {
        tap("tab-you")
        waitForTag("you-panel")
        tap("you-settings")
        waitForTag("page-you")
        body()
        tap("settings-done")
        rule.onNodeWithTag("home-title").assertIsDisplayed()
    }

    @Test fun homeLooksLikeTheIPhone() {
        rule.onNodeWithTag("home-title").assertIsDisplayed()
        rule.onNodeWithTag("day-board").assertIsDisplayed()
        rule.onNodeWithTag("bar-play").assertIsDisplayed()
        // The Apprentice is the first rival now, before a gentler Cub.
        rule.onNodeWithTag("rival-apprentice").assertExists()
        rule.onNodeWithTag("home-ribbon").assertExists()
        rule.onNodeWithTag("home-dna").assertExists()
        Thread.sleep(2500) // the board of the day plays its first move
        snap("01-home-today")
        rule.onNodeWithTag("home-dna").performScrollTo()
        snap("01b-home-dna")
        rule.onNodeWithTag("game-of-the-day").performScrollTo()
        // Home has no For today box, as on the iPhone: Today's Move is on the knight's vine.
        check(rule.onAllNodesWithTag("tile-daily", useUnmergedTree = true).fetchSemanticsNodes().isEmpty()) { "The For today card is still on Home" }
        snap("02-home-for-today")
        // Rooms rises as a sheet of four doors with Your army under them.
        tap("tab-rooms")
        rule.onNodeWithTag("page-rooms").assertIsDisplayed()
        rule.onNodeWithTag("door-trophy-hall", useUnmergedTree = true).assertExists()
        rule.onNodeWithTag("door-dungeon", useUnmergedTree = true).assertExists()
        Thread.sleep(300)
        snap("03-rooms")
        tap("rooms-close")
        tap("tab-learn")
        rule.onNodeWithTag("learn-today").assertIsDisplayed()
        snap("04-learn")
        tap("learn-done")
        rule.onNodeWithTag("home-title").assertIsDisplayed()
        tap("tab-you")
        waitForTag("you-panel")
        snap("05-you")
        tap("you-settings")
        waitForTag("page-you")
        snap("05b-settings")
        // The same screens by night.
        rule.onNodeWithTag("appearance-dark").performScrollTo().performClick()
        snap("06-you-dark")
        tap("settings-done")
        rule.onNodeWithTag("home-title").assertIsDisplayed()
        snap("07-home-today-dark")
        rule.onNodeWithTag("home-dna").performScrollTo()
        snap("07b-home-dna-dark")
        rule.onNodeWithTag("game-of-the-day").performScrollTo()
        snap("08-home-for-today-dark")
        tap("tab-rooms")
        Thread.sleep(300)
        snap("09-rooms-dark")
        tap("rooms-close")
        tap("tab-you")
        waitForTag("you-panel")
        snap("09a-you-dark")
        // The portrait row opens the picker, as on the iPhone; a tap outside the panel goes back to Today.
        tap("you-portrait")
        waitForTag("portrait-page")
        tap("portrait-done")
        waitForTag("you-panel")
        tap("tab-today")
        rule.onNodeWithTag("home-title").assertIsDisplayed()
        // A game by night: the Berserker's storm behind his card.
        challenge("berserker", snapHall = "09b-rivals-hall", snapPage = "09c-rival-page")
        face()
        rule.onNodeWithTag("rival-card").assertIsDisplayed()
        rule.onNodeWithTag("rival-strength", useUnmergedTree = true).assertIsDisplayed()
        snap("18-game-dark")
        tap("game-hints")
        Thread.sleep(1200)
        snap("18b-game-hints")
        tap("game-back")
        settings { rule.onNodeWithTag("appearance-automatic").performScrollTo().performClick() }
    }

    /** A rival's picture on Home opens his own page: how he plays, and one gold Play. */
    @Test fun aRivalsPageThenPlay() {
        press("rival-page-apprentice")
        waitForTag("rival-page")
        rule.onNode(hasTestTag("rival-page-name") and hasText("THE APPRENTICE"), useUnmergedTree = true).assertIsDisplayed()
        rule.onNode(hasText("HOW HE PLAYS"), useUnmergedTree = true).assertExists()
        snap("09d-rival-page-apprentice")
        tap("rival-page-close")
        rule.onNodeWithTag("home-title").assertIsDisplayed()
        press("rival-page-apprentice")
        waitForTag("rival-page")
        press("rival-page-play")
        face()
        rule.onNodeWithTag("board").assertIsDisplayed()
        tap("game-back")
    }

    /** A free player sees the rivals above the Cub locked, with what opens each. */
    @Test fun lockedRivalsSayWhatOpensThem() {
        val premium = com.chessgamekiller.app.premium.Premium
        premium.pose(false, com.chessgamekiller.app.premium.MapCounts())
        try {
            tap("tab-rooms")
            press("door-new-game")
            waitForTag("rivals-hall")
            tap("hall-tick-berserker")
            rule.waitForIdle()
            waitForTag("face-berserker")
            rule.onNode(hasText("Beat the Hunter or reach 1600", substring = true), useUnmergedTree = true).assertExists()
            Thread.sleep(400)
            snap("09e-rivals-hall-locked")
            press("face-berserker")
            waitForTag("rival-page")
            rule.onNodeWithTag("rival-page-locked", useUnmergedTree = true).assertExists()
            snap("09f-rival-page-locked")
            press("rival-page-locked")
            waitForTag("premium-offer")
            tap("premium-close")
            tap("rival-page-close")
            tap("hall-close")
            rule.onNodeWithTag("home-title").assertIsDisplayed()
        } finally {
            premium.pose(null)
        }
    }

    /** The Ashen King allows no takebacks and no hints. */
    @Test fun theAshenKingAllowsNoHelp() {
        challenge("ashen_king")
        face()
        rule.onNodeWithTag("board").assertIsDisplayed()
        rule.onNodeWithTag("game-no-takebacks", useUnmergedTree = true).assertIsDisplayed()
        tap("game-hints")
        Thread.sleep(600)
        check(rule.onAllNodesWithTag("game-hint", useUnmergedTree = true).fetchSemanticsNodes().isEmpty()) { "The King gave a hint" }
        snap("18c-game-ashen-king")
        tap("game-back")
    }

    @Test fun playAMoveAndTheApprenticeAnswers() {
        press("play-apprentice")
        face()
        rule.onNodeWithTag("board").assertIsDisplayed()
        tap("square-e2")
        snap("10-game-selected")
        tap("square-e4")
        // The Apprentice replies, and it is the player's move again with 1. e4 on the list.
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

    /** The gold knight grows its four doors: Training, Today's Move, Puzzles and A friend. */
    @Test fun theGoldKnightOpensItsDoors() {
        tap("bar-play")
        waitForTag("knight-menu")
        for (door in listOf("knight-training", "knight-daily", "knight-puzzles", "knight-friend")) {
            rule.onNodeWithTag(door, useUnmergedTree = true).assertIsDisplayed()
        }
        // A gold dot glows on Today's Move until it has been played.
        val dots = rule.onAllNodesWithTag("knight-dot", useUnmergedTree = true).fetchSemanticsNodes().size
        val played = com.chessgamekiller.app.learn.Training.playedDailyToday
        check(dots == (if (played) 0 else 1)) { "Today's Move played: $played, but $dots dots on the vine" }
        Thread.sleep(300)
        snap("09-knight-menu")
        tap("knight-daily")
        waitForTag("daily")
        press("learn-back")
        rule.onNodeWithTag("home-title").assertIsDisplayed()
        // A tap anywhere else puts the doors away.
        tap("bar-play")
        waitForTag("knight-menu")
        tap("knight-scrim")
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("knight-training", useUnmergedTree = true).fetchSemanticsNodes().isEmpty() }
    }

    /** Play on the Next game card opens the rival's welcome, then the game with his words and your line. */
    @Test fun playOpensTheWelcomeThenTheGame() {
        press("play-apprentice")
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
        press("play-apprentice")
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
        // Review game is Rewind, as on the iPhone; back comes back to the scoreboard.
        tap("end-review")
        waitForTag("rewind")
        waitForTag("rewind-position")
        snap("12b-game-review")
        tap("rewind-back")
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
            press("play-apprentice")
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

    /**
     * The scoreboard's other doors, with an engine that calls 1. a3 a blunder: ☆ Save keeps the game,
     * Highlights plays Leo's short story of it, and Analyze › Your games steps through it move by move.
     * The Chess DNA page lists it under Recent games.
     */
    @Test fun aFinishedGameIsSavedWatchedAndAnalyzed() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val real = com.chessgamekiller.app.engine.Engines.get(context)
        val vault = com.chessgamekiller.app.games.Vault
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
            vault.pose(emptyList())
            press("play-apprentice")
            face()
            Thread.sleep(600)
            tap("square-a2"); tap("square-a3")
            waitForText("Blunder", 15_000)
            rule.waitUntil(15_000) {
                rule.onAllNodes(hasTestTag("game-status") and hasText("Your move")).fetchSemanticsNodes().isNotEmpty()
            }
            tap("game-more")
            tap("resign")
            tap("resign-confirm")
            waitForTag("end-sheet")

            // ☆ Save keeps the game for good.
            waitForTag("end-save")
            tap("end-save")
            waitForText("★ Saved")
            val id = vault.games.first().id
            check(vault.isStarred(id)) { "the game was not saved for analysis" }

            // Highlights: the reel plays by itself. The clock is held to look at the blunder as it lands.
            waitForTag("end-highlights")
            snap("85-scoreboard-save-highlights")
            rule.mainClock.autoAdvance = false
            tap("end-highlights")
            rule.mainClock.advanceTimeBy(6_600)
            waitForTag("reel-highlight")
            waitForText("The one that hurt".uppercase())
            waitForText("e4 was the move.")
            snap("86-highlights-moment")
            rule.mainClock.autoAdvance = true
            waitForTag("reel-outro", 30_000)
            waitForText("Not this time.")
            snap("87-highlights-end")
            tap("reel-close")
            waitForTag("end-sheet")
            tap("end-home")
            waitForTag("home-title")

            // Analyze › Your games: the saved game sits on top and opens on the analysis board.
            tap("bar-analyze")
            press("analyze-games")
            waitForTag("analyze-games-page")
            waitForTag("analyze-game-$id")
            snap("88-analyze-your-games")
            tap("analyze-game-$id")
            waitForTag("analyze-game-move")
            press("analyze-game-prev")
            rule.waitForIdle()
            snap("89-analyze-a-game")
            tap("analyze-back")
            waitForTag("analyze-games-page")
            tap("learn-back")
            waitForTag("home-title")

            // The Chess DNA page lists it too, a tap from Rewind, with the way to bring games in.
            tap("tab-learn")
            press("door-dna")
            waitForTag("dna-page")
            press("recent-game-$id")
            waitForTag("rewind")
            tap("rewind-back")
            waitForTag("dna-page")
            press("dna-import")
            waitForTag("import-page")
            snap("90-import-games")
        } finally {
            rule.mainClock.autoAdvance = true
            com.chessgamekiller.app.engine.Engines.install(real)
            vault.pose(null, context = context)
        }
    }

    /** Settings: the coach's switches, how deep the game review looks, and the feel of the board. Each one is kept. */
    @Test fun settingsHoldTheNewSwitches() {
        settings {
            press("toggle-coordinates")
            check(!Progress.coordinatesOn) { "Coordinates stayed on" }
            press("toggle-coordinates")
            check(Progress.coordinatesOn) { "Coordinates did not come back" }
            press("toggle-runner-up")
            check(!Progress.runnerUp) { "Runner-up stayed on" }
            press("toggle-runner-up")
            press("toggle-grades")
            check(!Progress.moveGrades) { "Move grades stayed on" }
            press("toggle-grades")
            press("review-grandmaster")
            // The line under the three choices says what the pick does; it may sit just below the fold.
            rule.onNodeWithTag("review-blurb", useUnmergedTree = true).performScrollTo()
            rule.onNodeWithTag("review-blurb", useUnmergedTree = true).assertExists()
            snap("91-settings-coach")
            press("review-club")
            press("toggle-banter")
            check(!Progress.banterOn) { "Rival banter stayed on" }
            press("toggle-banter")
            press("toggle-haptics")
            check(!Progress.hapticsOn) { "Haptics stayed on" }
            press("toggle-haptics")
            snap("92-settings-feel")
        }
    }

    /** How it works, from Settings: the gestures, the rules, tips again, and the welcome's four pages once more. */
    @Test fun howItWorksAndTheWelcomeAgain() {
        com.chessgamekiller.app.first.Welcome.rehearsal = true
        try {
            tap("tab-you")
            waitForTag("you-panel")
            tap("you-settings")
            waitForTag("page-you")
            press("settings-guide")
            waitForTag("guide-page")
            rule.onNodeWithTag("gesture-coach", useUnmergedTree = true).assertIsDisplayed()
            snap("93-how-it-works")
            press("rule-king")
            press("guide-tips")
            waitForText("Tips will show again")
            press("guide-welcome")
            waitForTag("welcome-flow")
            snap("94-welcome-hello")
            tap("welcome-next")
            waitForTag("welcome-level-casual")
            press("welcome-level-casual")
            snap("95-welcome-level")
            tap("welcome-next")
            waitForTag("welcome-board")
            press("welcome-view-flat")
            check(!Progress.tilted) { "Flat was not picked" }
            press("welcome-view-3d")
            check(Progress.tilted) { "3D was not picked" }
            snap("96-welcome-board")
            // Back goes one page back, and Continue comes forward again.
            tap("welcome-back")
            waitForTag("welcome-level-casual")
            tap("welcome-next")
            waitForTag("welcome-board")
            tap("welcome-next")
            waitForTag("rule-help")
            snap("97-welcome-rules")
            // Replayed from Settings there is no game to start: the last button says Done.
            rule.onNode(hasAnyAncestor(hasTestTag("welcome-next")) and hasText("Done"), useUnmergedTree = true).assertIsDisplayed()
            check(rule.onAllNodesWithTag("welcome-look-around", useUnmergedTree = true).fetchSemanticsNodes().isEmpty()) { "A replay offered to look around" }
            tap("welcome-next")
            rule.waitUntil(8000) { rule.onAllNodesWithTag("welcome-flow", useUnmergedTree = true).fetchSemanticsNodes().isEmpty() }
            waitForTag("guide-page")
            check(com.chessgamekiller.app.first.Welcome.lastAnswer == com.chessgamekiller.app.first.Experience.CASUAL) { "The welcome did not end on the level that was tapped" }
            tap("guide-done")
            waitForTag("page-you")
            tap("settings-done")
            rule.onNodeWithTag("home-title").assertIsDisplayed()
        } finally {
            com.chessgamekiller.app.first.Welcome.rehearsal = false
        }
    }

    /** Your portrait: a picture from the Vault shows on the You panel, and Remove takes it off again. */
    @Test fun aPortraitFromTheVault() {
        tap("tab-you")
        waitForTag("you-panel")
        tap("you-portrait")
        waitForTag("portrait-page")
        rule.onNode(hasTestTag("portrait-current") and hasText("No portrait yet"), useUnmergedTree = true).assertIsDisplayed()
        press("portrait-wolf")
        rule.onNode(hasTestTag("portrait-current") and hasText("Wolf Knight"), useUnmergedTree = true).assertIsDisplayed()
        check(com.chessgamekiller.app.you.Portraits.serverName == "wolf") { "Friends would not be sent the Wolf Knight" }
        snap("98-portrait-vault")
        press("portrait-jade")
        rule.onNode(hasTestTag("portrait-current") and hasText("Imperial Jade"), useUnmergedTree = true).assertIsDisplayed()
        tap("portrait-done")
        waitForTag("you-panel")
        snap("99-you-with-portrait")
        tap("you-portrait")
        waitForTag("portrait-page")
        press("portrait-remove")
        rule.onNode(hasTestTag("portrait-current") and hasText("No portrait yet"), useUnmergedTree = true).assertIsDisplayed()
        check(com.chessgamekiller.app.you.Portraits.serverName == null) { "The portrait was not removed" }
        tap("portrait-done")
        waitForTag("you-panel")
        tap("tab-today")
        rule.onNodeWithTag("home-title").assertIsDisplayed()
    }

    /** A tip is one line over the game's dock: a tap puts it away. */
    @Test fun aTipShowsOnceAndGoesWithATap() {
        com.chessgamekiller.app.first.TipBook.pose(com.chessgamekiller.app.first.Tip.COACH)
        try {
            press("play-apprentice")
            face()
            rule.onNodeWithTag("board").assertIsDisplayed()
            waitForTag("tip-coach")
            snap("99b-game-tip")
            tap("tip-coach")
            rule.waitUntil(5000) { rule.onAllNodesWithTag("tip-coach", useUnmergedTree = true).fetchSemanticsNodes().isEmpty() }
        } finally {
            com.chessgamekiller.app.first.TipBook.pose(null)
        }
    }

    @Test fun optionsPicksASideAndPlays() {
        press("options-apprentice")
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
        press("game-of-the-day")
        rule.onNodeWithTag("replay").assertIsDisplayed()
        tap("replay-next")
        snap("16-replay")
        tap("replay-back")
        rule.onNodeWithTag("home-title").assertIsDisplayed()
    }

    @Test fun leoIsInTheGame() {
        challenge("hunter")
        face()
        tap("coach-orb")
        // The circle opens the whole coach; the talk box is behind Talk it through.
        rule.onNodeWithTag("coach-panel").assertIsDisplayed()
        tap("coach-talk")
        rule.onNodeWithTag("leo-input").assertIsDisplayed()
        rule.onNodeWithTag("leo-mic").assertIsDisplayed()
        snap("17-game-leo")
    }

    private fun waitForYourMove() = rule.waitUntil(20_000) {
        rule.onAllNodes(hasTestTag("game-status") and hasText("Your move")).fetchSemanticsNodes().isNotEmpty()
    }

    /** A finger down on one square, carried to another, and let go. */
    private fun carry(from: String, to: String) {
        val board = rule.onNodeWithTag("board", useUnmergedTree = true)
        val origin = board.fetchSemanticsNode().boundsInRoot.topLeft
        fun at(square: String) = rule.onNodeWithTag("square-$square", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.center - origin
        val start = at(from)
        val end = at(to)
        // In three parts, so the board draws between them as it does under a real finger.
        board.performTouchInput { down(start); moveTo(start + (end - start) * 0.25f, delayMillis = 16) }
        rule.waitForIdle()
        board.performTouchInput { for (i in 3..8) moveTo(start + (end - start) * (i / 8f), delayMillis = 16) }
        rule.waitForIdle()
        board.performTouchInput { up() }
        rule.waitForIdle()
    }

    /** The circle in a game opens the coach: the grade, the score, Leo's picks, and a pick played for you. */
    @Test fun theCircleOpensTheWholeCoach() {
        press("play-apprentice")
        face()
        rule.onNodeWithTag("board").assertIsDisplayed()
        tap("coach-orb")
        rule.onNodeWithTag("coach-panel").assertIsDisplayed()
        rule.onNode(hasTestTag("coach-detail") and hasText("Play a move", substring = true), useUnmergedTree = true).assertIsDisplayed()
        tap("coach-close")
        check(rule.onAllNodesWithTag("coach-panel", useUnmergedTree = true).fetchSemanticsNodes().isEmpty()) { "The grabber did not close the coach" }

        tap("square-e2"); tap("square-e4")
        waitForYourMove()
        // The grade of 1. e4 lands on the circle's face, and the open coach says it in words.
        waitForTag("orb-grade", 20_000)
        tap("coach-orb")
        rule.onNode(hasTestTag("coach-detail") and hasText("e4", substring = true), useUnmergedTree = true).assertIsDisplayed()
        waitForTag("coach-score", 20_000)
        tap("coach-show-picks")
        waitForTag("coach-pick-0", 20_000)
        Thread.sleep(300)
        snap("77-game-coach")
        // Leo plays his first pick for you: the coach closes and the game goes on.
        tap("coach-play-0")
        rule.waitUntil(20_000) {
            rule.onAllNodes(hasTestTag("game-title") and hasText("Move 3")).fetchSemanticsNodes().isNotEmpty()
        }
        check(rule.onAllNodesWithTag("coach-panel", useUnmergedTree = true).fetchSemanticsNodes().isEmpty()) { "The coach stayed open after a pick was played" }
        waitForYourMove()
        tap("coach-orb")
        tap("coach-resign")
        rule.onNodeWithTag("resign-confirm").assertIsDisplayed()
    }

    /** The opening, Slow Motion Gold, held still at two moments: the knight in the words, and settled. */
    @Test fun theOpeningInGoldDust() {
        val still = com.chessgamekiller.app.show.OpeningStill
        try {
            for ((seconds, picture) in listOf(1.3f to "99k-opening-through-the-words", 3.1f to "99l-opening-settled")) {
                rule.runOnUiThread { still.drawn = false; still.at = seconds }
                waitForTag("opening")
                rule.waitUntil(20_000) { still.drawn }
                snap(picture)
                rule.runOnUiThread { still.at = null }
                rule.waitUntil(8000) { rule.onAllNodesWithTag("opening", useUnmergedTree = true).fetchSemanticsNodes().isEmpty() }
            }
        } finally {
            rule.runOnUiThread { still.at = null }
        }
        rule.onNodeWithTag("home-title").assertIsDisplayed()
    }

    /** Into a room of the castle through its doors, and into the rivals' hall behind the kintsugi knight. */
    @Test fun theDoorsAndTheKnightBetweenScreens() {
        com.chessgamekiller.app.show.Curtain.rehearsal = true
        fun gone(tag: String) = rule.waitUntil(8000) { rule.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isEmpty() }
        try {
            tap("tab-rooms")
            waitForTag("page-rooms")
            // The clock is held to look at the doors once they have shut.
            rule.mainClock.autoAdvance = false
            press("door-trophy-hall")
            rule.mainClock.advanceTimeBy(390)
            waitForTag("castle-doors")
            snap("99i-castle-doors")
            rule.mainClock.autoAdvance = true
            waitForTag("trophy-hall")
            gone("castle-doors")
            tap("trophy-close")

            tap("tab-rooms")
            waitForTag("page-rooms")
            rule.mainClock.autoAdvance = false
            press("door-new-game")
            rule.mainClock.advanceTimeBy(300)
            waitForTag("kintsugi-knight")
            snap("99j-kintsugi-knight")
            rule.mainClock.autoAdvance = true
            waitForTag("rivals-hall")
            gone("kintsugi-knight")
        } finally {
            rule.mainClock.autoAdvance = true
            com.chessgamekiller.app.show.Curtain.rehearsal = false
        }
    }

    /** Every checkmate ends by torchlight, then the summary opens: on the 3D board. */
    @Test fun checkmateEndsByTorchlight() = torchlight(tilted = true, picture = "99f-torchlight-3d", summary = "99g-torchlight-summary")

    /** And on the flat board, which also closes in on the king. */
    @Test fun checkmateEndsByTorchlightOnTheFlatBoard() = torchlight(tilted = false, picture = "99h-torchlight-flat", summary = null)

    private fun torchlight(tilted: Boolean, picture: String, summary: String?) {
        val was = Progress.tilted
        val games = Progress.games
        // The game starts one move from mate: 1. e4 e5 2. Qh5 Nc6 3. Bc4 Nf6, and Qxf7 is mate.
        com.chessgamekiller.app.game.GameRehearsal.opening = listOf("e2e4", "e7e5", "d1h5", "b8c6", "f1c4", "g8f6")
        try {
            rule.runOnUiThread { Progress.chooseTilted(tilted) }
            press("play-apprentice")
            face()
            rule.onNodeWithTag("board").assertIsDisplayed()
            // For now: the finale's layers come on one by one, each named in the phone's log.
            val probe = com.chessgamekiller.app.game.TorchProbe
            fun mark(what: String) { android.util.Log.i("TorchProbe", what); Thread.sleep(700) }
            rule.runOnUiThread { probe.parts = 0 }
            mark("board up, tilted=$tilted")
            tap("square-h5")
            mark("queen on h5")
            // The clock is held to look at the torch before the summary opens.
            rule.mainClock.autoAdvance = false
            tap("square-f7")
            mark("mate played, nothing drawn")
            rule.mainClock.advanceTimeBy(1_900)
            rule.waitForIdle()
            mark("1.9 s in, nothing drawn")
            var on = 0
            for ((part, name) in listOf(probe.NIGHT to "night", probe.TORCH to "torch", probe.EMBERS to "embers", probe.WORDS to "words", probe.WORDS_BACK to "words background", probe.SHADOW to "words shadow")) {
                on = on or part
                mark("turning on: $name")
                rule.runOnUiThread { probe.parts = on }
                rule.mainClock.advanceTimeBy(32)
                rule.waitForIdle()
                Thread.sleep(700)
                mark("alive with: $name")
            }
            waitForTag("torch-finale")
            waitForText("CHECKMATE")
            waitForText("The king has fallen.")
            check(rule.onAllNodesWithTag("end-sheet", useUnmergedTree = true).fetchSemanticsNodes().isEmpty()) { "The summary opened before the torchlight was over" }
            snap(picture)
            rule.mainClock.autoAdvance = true
            waitForTag("end-sheet", 15_000)
            rule.onNode(hasTestTag("end-line") and hasText("You win", substring = true), useUnmergedTree = true).assertExists()
            check(Progress.games == games) { "A rehearsed game was counted" }
            if (summary != null) snap(summary)
        } finally {
            rule.mainClock.autoAdvance = true
            rule.runOnUiThread { com.chessgamekiller.app.game.TorchProbe.parts = 63 }
            com.chessgamekiller.app.game.GameRehearsal.opening = null
            rule.runOnUiThread { Progress.chooseTilted(was) }
        }
    }

    /** A piece can be picked up and carried to its square, on the 3D board and on the flat one. */
    @Test fun piecesCanBeCarried() {
        press("play-apprentice")
        face()
        rule.onNodeWithTag("board").assertIsDisplayed()
        waitForYourMove()
        carry("e2", "e4")
        rule.waitUntil(8000) {
            rule.onAllNodes(hasTestTag("move-list") and hasText("1. e4", substring = true)).fetchSemanticsNodes().isNotEmpty()
        }
        waitForYourMove()
        tap("game-flat")
        rule.waitForIdle()
        try {
            carry("d2", "d4")
            rule.waitUntil(8000) {
                rule.onAllNodes(hasTestTag("move-list") and hasText("2. d4", substring = true)).fetchSemanticsNodes().isNotEmpty()
            }
            waitForYourMove()
            // A piece let go where it cannot move goes back: no move is played.
            carry("g1", "g5")
            check(rule.onAllNodes(hasTestTag("move-list") and hasText("3. ", substring = true)).fetchSemanticsNodes().isEmpty()) { "A piece moved to a square it cannot reach" }
            snap("78-game-flat-carried")
        } finally {
            // Back to 3D for the tests after this one.
            tap("game-tilted")
        }
    }

    /** Scrolls to a button and presses it, even where the floating bottom bar sits over it. */
    private fun press(tag: String) {
        val node = rule.onNodeWithTag(tag, useUnmergedTree = true)
        runCatching { node.performScrollTo() }
        // A card answers the click itself; a gold button's tag sits on the frame around its button.
        if (SemanticsActions.OnClick in node.fetchSemanticsNode().config) node.performSemanticsAction(SemanticsActions.OnClick)
        else node.performClick()
    }

    /**
     * Rooms, the New game door, that rival's poster, its gold button, then Play on his own page:
     * the rival's welcome opens.
     */
    private fun challenge(rival: String, snapHall: String? = null, snapPage: String? = null) {
        tap("tab-rooms")
        waitForTag("page-rooms")
        press("door-new-game")
        waitForTag("rivals-hall")
        tap("hall-tick-$rival")
        rule.waitForIdle()
        waitForTag("face-$rival")
        if (snapHall != null) { Thread.sleep(400); snap(snapHall) }
        press("face-$rival")
        waitForTag("rival-page")
        if (snapPage != null) { Thread.sleep(300); snap(snapPage) }
        press("rival-page-play")
    }

    /** The picture doors in Rooms open the rivals' hall and Famous Games, and each closes back to Home. */
    @Test fun theDoorsOpenTheirRooms() {
        tap("tab-rooms")
        waitForTag("page-rooms")
        press("door-famous-games")
        waitForTag("famous-page")
        snap("03b-famous-games")
        tap("famous-close")
        rule.onNodeWithTag("home-title").assertIsDisplayed()
        tap("tab-rooms")
        waitForTag("page-rooms")
        press("door-new-game")
        waitForTag("rivals-hall")
        Thread.sleep(400)
        snap("03c-rivals-hall")
        tap("hall-tick-ashen_king")
        rule.waitForIdle()
        waitForTag("face-ashen_king")
        snap("03d-rivals-hall-king")
        tap("hall-close")
        rule.onNodeWithTag("home-title").assertIsDisplayed()
    }

    /** The Trophy Hall door: every rival's bust under glass, the ones you beat lit, and your records. */
    @Test fun theTrophyHallShowsTheBusts() {
        val was = Triple(Progress.beaten, Progress.firstWins, Progress.bestWins)
        val day = java.time.LocalDate.of(2026, 12, 12).toEpochDay()
        val wins = listOf(Win("CUB", day + 1, 31, 91), Win("APPRENTICE", day, 24, 88))
        rule.runOnUiThread { Progress.poseTrophies(setOf("APPRENTICE", "CUB"), wins.associateBy { it.rival }, wins) }
        try {
            tap("tab-rooms")
            waitForTag("page-rooms")
            press("door-trophy-hall")
            waitForTag("trophy-hall")
            // The hall opens on the newest bust carved.
            waitForTag("trophy-cub")
            rule.onNode(hasTestTag("trophy-count") and hasText("2 of 6 rivals beaten", substring = true), useUnmergedTree = true).assertExists()
            rule.onNode(hasText("Beaten Dec 13 · 31 moves"), useUnmergedTree = true).assertExists()
            Thread.sleep(500)
            snap("70-trophy-hall")
            tap("trophy-close")
            rule.onNodeWithTag("home-title").assertIsDisplayed()
        } finally {
            rule.runOnUiThread { Progress.poseTrophies(was.first, was.second, was.third) }
        }
    }

    /** The Dungeon door: today's cell, then inside it one good move counts toward the door. */
    @Test fun theDungeonHoldsACell() {
        // The first day of 2026 is cell 1, Square of the pawn: Black's king must step into the pawn's square.
        rule.runOnUiThread { com.chessgamekiller.app.rooms.Dungeon.pose(java.time.LocalDate.of(2026, 1, 1)) }
        try {
            tap("tab-rooms")
            waitForTag("page-rooms")
            press("door-dungeon")
            waitForTag("dungeon")
            rule.onNode(hasTestTag("dungeon-today") and hasText("TODAY'S CELL · 1 · Basic"), useUnmergedTree = true).assertExists()
            rule.onNode(hasTestTag("dungeon-count") and hasText("0 of 9 cells escaped"), useUnmergedTree = true).assertExists()
            Thread.sleep(400)
            snap("71-dungeon")
            press("dungeon-enter")
            waitForTag("cell")
            rule.onNode(hasTestTag("cell-title") and hasText("Square of the pawn"), useUnmergedTree = true).assertExists()
            tap("square-g5")
            tap("square-f6")
            rule.waitUntil(25_000) {
                rule.onAllNodes(hasTestTag("cell-held") and hasText("Held 1 of 10"), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
            }
            Thread.sleep(900)
            snap("72-dungeon-cell")
            tap("cell-close")
            waitForTag("dungeon")
            tap("dungeon-close")
            rule.onNodeWithTag("home-title").assertIsDisplayed()
        } finally {
            rule.runOnUiThread { com.chessgamekiller.app.rooms.Dungeon.pose() }
        }
    }

    /** Your army from Rooms: sixteen pieces on a strip of the Noir board, the gold name plate, a piece's own record, and the menu. */
    @Test fun yourArmyPageShowsEveryPiece() {
        val was = com.chessgamekiller.app.army.Army.records
        val seen = com.chessgamekiller.app.army.Army.filmSeen
        val posed = mapOf(
            com.chessgamekiller.app.army.ArmySlot.QUEEN to com.chessgamekiller.app.army.PieceRecord(name = "Vesper", games = 14, wins = 9, survivedWins = 7, captures = 22, captureValue = 61, mates = 4, xp = 132, honors = 5),
            com.chessgamekiller.app.army.ArmySlot.KINGS_KNIGHT to com.chessgamekiller.app.army.PieceRecord(name = "Talon", games = 14, wins = 9, survivedWins = 5, captures = 11, captureValue = 24, mates = 1, xp = 58, honors = 2),
            com.chessgamekiller.app.army.ArmySlot.E_PAWN to com.chessgamekiller.app.army.PieceRecord(games = 14, wins = 9, survivedWins = 2, captures = 6, captureValue = 8, promotions = 1, xp = 21),
        )
        rule.runOnUiThread { com.chessgamekiller.app.army.Army.pose(posed, filmSeen = true) }
        try {
            tap("tab-rooms")
            waitForTag("page-rooms")
            press("rooms-army")
            waitForTag("page-army")
            waitForTag("army-quest")
            waitForTag("army-a-pawn")
            waitForTag("army-kingside-rook")
            // The army stands on a strip of the Noir board; the most decorated piece shines first,
            // with its name on the gold plate under the board.
            waitForTag("army-board")
            rule.onNode(hasTestTag("army-nameplate-name") and hasText("VESPER"), useUnmergedTree = true).assertExists()
            rule.onNode(hasTestTag("army-nameplate-line") and hasText("Elite · Queen · 9 wins"), useUnmergedTree = true).assertExists()
            Thread.sleep(400)
            snap("73-army")
            // One tap on another piece shows its plate, and the plate opens its story.
            press("army-kingside-knight")
            rule.onNode(hasTestTag("army-nameplate-name") and hasText("TALON"), useUnmergedTree = true).assertExists()
            check(rule.onAllNodesWithTag("army-piece-name", useUnmergedTree = true).fetchSemanticsNodes().isEmpty()) { "One tap opened the story; it should only pick the piece" }
            press("army-nameplate")
            waitForTag("army-piece-name")
            rule.onNode(hasTestTag("army-piece-name") and hasText("Talon"), useUnmergedTree = true).assertExists()
            tap("army-piece-done")
            // A tap picks the Queen, a second tap on her opens her story.
            press("army-queen")
            rule.onNode(hasTestTag("army-nameplate-name") and hasText("VESPER"), useUnmergedTree = true).assertExists()
            press("army-queen")
            waitForTag("army-piece-name")
            rule.onNode(hasTestTag("army-piece-name") and hasText("Vesper"), useUnmergedTree = true).assertExists()
            rule.onNode(hasText("132 XP"), useUnmergedTree = true).assertExists()
            rule.onNode(hasText("168 to Legend"), useUnmergedTree = true).assertExists()
            snap("74-army-piece")
            tap("army-piece-done")
            tap("army-more")
            waitForTag("army-retire")
            tap("army-menu-close")
            tap("army-done")
            rule.onNodeWithTag("home-title").assertIsDisplayed()
        } finally {
            rule.runOnUiThread { com.chessgamekiller.app.army.Army.pose(was, filmSeen = seen) }
        }
    }

    /** A kept game of sixteen plies against the Hunter: every White move graded, and 4. Ba4 a mistake with Bxc6 to find. */
    private fun keptGame(): com.chessgamekiller.app.games.SavedGame {
        val uci = listOf("e2e4", "e7e5", "g1f3", "b8c6", "f1b5", "a7a6", "b5a4", "g8f6", "e1g1", "f8e7", "f1e1", "b7b5", "a4b3", "d7d6", "c2c3", "e8g8")
        val bare = com.chessgamekiller.app.games.SavedGame.build(
            id = "kept", date = System.currentTimeMillis() - 3_600_000, opponent = "The Hunter", rival = "HUNTER", playerIsWhite = true,
            result = com.chessgamekiller.app.games.GameResult.WIN, accuracy = 88, uci = uci, moments = emptyList(),
        )
        val moments = (0 until 8).map { i ->
            val ply = i * 2 + 1
            val slip = ply == 7
            com.chessgamekiller.app.games.SavedMoment(
                ply, if (slip) com.chessgamekiller.app.game.Grade.MISTAKE else com.chessgamekiller.app.game.Grade.BEST,
                bare.moves[ply - 1], uci[ply - 1], true, bare.positions[ply - 1], bare.positions[ply],
                best = if (slip) "Bxc6" else null, bestUci = if (slip) "b5c6" else null,
                bestLine = if (slip) listOf("b5c6", "d7c6", "e1g1") else emptyList(),
                before = if (slip) 0.3 else 0.1, after = if (slip) 0.0 else 0.1,
            )
        }
        return bare.copy(moments = moments)
    }

    /**
     * Your games from the You panel: the list with its week card, Rewind on a kept game (steps, the
     * moment's word, Show me and its line), Take it back to find the better move, and Leo's deep review
     * from a stand-in server, the board following his words.
     */
    @Test fun yourGamesRewindAndLeosReview() {
        val server = com.chessgamekiller.app.games.DeepReviewServer.live
        val words = "Here the bishop stepped back, and the knight on c6 was there for the taking. " +
            "Taking it doubles the pawns and leaves the pawn on e5 short of a friend, which is a small thing that grows. " +
            "Look for the capture first, every time, before a quiet move."
        val standIn = com.chessgamekiller.app.games.DeepReviewTransport {
            kotlinx.coroutines.flow.flow {
                emit(com.chessgamekiller.app.games.DeepReviewEvent.Review(com.chessgamekiller.app.games.DeepReview("leo", listOf(
                    com.chessgamekiller.app.games.DeepReviewPart("The opening", "intro", null, "You came out well, with every piece finding a good square before the fight began, and that is how a game should start."),
                    com.chessgamekiller.app.games.DeepReviewPart("The knight on c6", "mistake", 7, words),
                    com.chessgamekiller.app.games.DeepReviewPart("One habit", "habit", null, "Look at every capture before you move."),
                ))))
                for (part in 0..2) emit(com.chessgamekiller.app.games.DeepReviewEvent.Voice(part, null))
                emit(com.chessgamekiller.app.games.DeepReviewEvent.Done)
            }
        }
        rule.runOnUiThread {
            com.chessgamekiller.app.games.Vault.pose(listOf(keptGame()))
            com.chessgamekiller.app.games.DeepReviews.pose(null)
            com.chessgamekiller.app.games.DeepReviewServer.live = standIn
        }
        try {
            tap("tab-you")
            waitForTag("you-panel")
            waitForText("1 to rewind")
            tap("you-games")
            waitForTag("games")
            waitForTag("games-week")
            check(textOf("games-week-left") == "1") { "one moment is left this week, the card says ${textOf("games-week-left")}" }
            check(textOf("game-foot-kept") == "1 moment to rewrite") { textOf("game-foot-kept") }
            waitForText("8 moves")
            Thread.sleep(300)
            snap("80-your-games")

            // Rewind opens on the first moment to fix, from before it was played.
            tap("game-card-kept")
            waitForTag("rewind")
            check(textOf("rewind-position") == "Move 4 of 8") { textOf("rewind-position") }
            check(textOf("rewind-tag") == "Free piece missed") { textOf("rewind-tag") }
            check(textOf("rewind-moments") == "1 of 1 moments") { textOf("rewind-moments") }
            snap("81-rewind")
            press("rewind-prev")
            check(textOf("rewind-position") == "Move 3 of 8") { textOf("rewind-position") }
            press("rewind-next")
            check(textOf("rewind-position") == "Move 4 of 8") { textOf("rewind-position") }

            // Show me walks the better line; every move of it can be tapped.
            press("rewind-show")
            waitForTag("explorer-card")
            waitForTag("explorer-step-3")
            press("explorer-step-1")
            waitForText("Bxc6")
            check(textOf("explorer-sentence").isNotBlank()) { "the line says nothing about Bxc6" }
            Thread.sleep(300)
            snap("82-rewind-line")

            // Try it myself: the position from the game, and the better move to find.
            press("explorer-try")
            waitForTag("chance")
            waitForTag("drill-prompt")
            snap("83-second-chance")
            tap("square-b5"); tap("square-c6")
            waitForTag("chance-rewritten")
            press("chance-done")
            waitForTag("rewind")
            check(textOf("rewind-tag") == "Rewritten") { textOf("rewind-tag") }
            check(com.chessgamekiller.app.games.Vault.game("kept")?.leftToRewrite == 0) { "the moment was not kept as rewritten" }

            // Leo's deep review: his words in parts, the board going to the move he talks about.
            press("rewind-next"); press("rewind-next")
            check(textOf("rewind-position") == "Move 5 of 8") { textOf("rewind-position") }
            press("rewind-deep")
            waitForTag("deep-card")
            waitForText("You came out well")
            check(textOf("deep-chapter") == "The opening") { textOf("deep-chapter") }
            press("deep-next")
            waitForText("the bishop stepped back")
            check(textOf("deep-chapter") == "The knight on c6") { textOf("deep-chapter") }
            rule.waitUntil(5000) { textOf("rewind-position") == "Move 4 of 8" }
            check(textOf("deep-count") == "2 of 3") { textOf("deep-count") }
            snap("84-deep-review")
            press("deep-close")
            waitForTag("rewind-deep")
            press("rewind-back")
            waitForTag("games")
            check(textOf("game-foot-kept") == "All rewritten") { textOf("game-foot-kept") }
            check(textOf("games-week-fixed") == "1") { textOf("games-week-fixed") }
            tap("learn-back")
            rule.onNodeWithTag("home-title").assertIsDisplayed()
        } finally {
            rule.runOnUiThread {
                com.chessgamekiller.app.games.DeepReviewServer.live = server
                com.chessgamekiller.app.games.Vault.pose(null, context = InstrumentationRegistry.getInstrumentation().targetContext)
                com.chessgamekiller.app.games.DeepReviews.start(InstrumentationRegistry.getInstrumentation().targetContext)
            }
        }
    }

    /** Today's Move is on the knight's vine; Home has no card for it. */
    private fun openTodaysMove() {
        tap("bar-play")
        waitForTag("knight-menu")
        tap("knight-daily")
    }

    /**
     * Lets [ms] go by for the app. A wait inside a screen runs on the test's own clock, which a
     * sleeping test does not move, so the clock is moved as well.
     */
    private fun letPass(ms: Long) {
        Thread.sleep(minOf(ms, 700))
        rule.mainClock.advanceTimeBy(ms)
        rule.waitForIdle()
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
        // The Traffic Light opens to its three questions.
        press("lessons-habit")
        waitForText("What are they threatening?")
        snap("22b-lessons-traffic-light")
        // Forks is in the Tactics unit, further down the spine: open it first.
        press("unit-tactics")
        waitForTag("lesson-forks")
        press("lesson-forks")
        waitForTag("drill-prompt")
        Thread.sleep(500)
        tap("square-b5"); tap("square-c7")
        waitForText("Fork!")
        snap("23-lesson-fork-found")
        press("lesson-continue")
        rule.onNodeWithTag("lesson-say").assertIsDisplayed()
    }

    /** What a tagged line of words says right now. */
    private fun textOf(tag: String): String =
        rule.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().config[SemanticsProperties.Text].joinToString("") { it.text }

    /** Two real puzzles from the pack, so a test knows the answers: a two-move fork (Qxc6+, then Qxa8+) and a mate in one (Qh4). */
    private val twoPuzzles = "id,fen,moves,rating,themes\n" +
        "hCcuC,r3k2r/p3qppp/2p2n2/3p1b2/Q2P4/2N1P3/PP1nBPPP/R4RK1 b kq - 1 14,d2f1 a4c6 f5d7 c6a8,951,fork middlegame\n" +
        "Fdgpr,8/8/2q2kpp/5p2/3Q4/6P1/5KP1/8 b - - 9 64,f6g5 d4h4,1150,endgame mateIn1 queenEndgame\n"

    /** Runs [body] with only those two puzzles in the app, then gives the real pack back. */
    private fun withTwoPuzzles(reviews: PuzzleReviewQueue = PuzzleReviewQueue(), body: () -> Unit) {
        val pack = PuzzleLibrary.parse(twoPuzzles.toByteArray())
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        // The phone's own record is read first: read after the pose, it would take the pose's place.
        rule.runOnUiThread { Puzzles.load(context); Think.load(context); Puzzles.pose(pack, 1000, reviews); Think.pose() }
        try { body() } finally { rule.runOnUiThread { Puzzles.pose(null) } }
    }

    /** Rated puzzles from the Lichess pack, then a Puzzle Rush started and ended from the same room. */
    @Test fun puzzlesPlayAndGoOn() {
        tap("tab-learn")
        press("door-puzzles")
        waitForTag("puzzles-page")
        snap("24-puzzles")
        press("puzzles-start")
        waitForTag("puzzle-room")
        // The pack is read once, in the background.
        waitForTag("drill-prompt", 40_000)
        waitForEnabled("drill-show")
        snap("25-puzzle")
        press("drill-show")
        waitForTag("puzzle-next", 20_000)
        rule.onNodeWithTag("puzzle-change", useUnmergedTree = true).assertExists()
        snap("26-puzzle-shown")
        press("puzzle-next")
        waitForEnabled("drill-show")
        tap("puzzle-mode-rush")
        waitForTag("rush-card")
        snap("26c-rush-start")
        press("rush-start")
        waitForTag("rush-bar")
        waitForTag("drill-prompt")
        Thread.sleep(700)
        snap("26d-rush")
        tap("rush-end")
        waitForTag("rush-end-confirm")
        tap("rush-end-confirm")
        waitForTag("rush-over")
        snap("26e-rush-over")
        tap("puzzles-close")
        waitForTag("puzzles-page")
    }

    /** A missed puzzle comes back in Review and is solved; then Cycles starts a set of twenty. */
    @Test fun reviewAndCyclesPlay() {
        withTwoPuzzles(PuzzleReviewQueue().missed("Fdgpr", Puzzles.today - 1, 0)) {
            tap("tab-learn")
            press("door-puzzles")
            waitForTag("puzzles-page")
            press("puzzles-review")
            waitForTag("review-room")
            waitForTag("drill-prompt")
            waitForText("1 of 1")
            waitForEnabled("drill-show") // their move plays first
            tap("square-d4"); tap("square-h4")
            waitForTag("review-result")
            snap("27-review")
            press("review-next")
            waitForTag("review-done")
            snap("27b-review-done")
            press("review-finish")
            waitForTag("puzzles-page")
        }
        try {
            // Cycles needs the whole pack: it reads again now.
            press("puzzles-cycles")
            waitForTag("cycles-room")
            waitForTag("cycles-start", 40_000)
            snap("28-cycles-start")
            press("cycles-begin")
            waitForTag("cycles-count", 30_000)
            waitForText("1 of 20")
            waitForEnabled("drill-show")
            snap("28b-cycles")
            press("drill-show")
            waitForTag("cycles-next", 20_000)
            press("cycles-next")
            waitForText("2 of 20")
            tap("cycles-close")
            waitForTag("puzzles-page")
        } finally {
            rule.runOnUiThread { Puzzles.pose(null) }
        }
    }

    /** The Openings door: a family, a line, a first move played, and the line added to the repertoire. */
    @Test fun openingsLearnALine() {
        try {
            tap("tab-learn")
            press("door-openings")
            waitForTag("openings-page")
            snap("29-openings")
            press("opening-family-italian-game")
            waitForTag("opening-family-page")
            snap("29b-opening-family")
            rule.onAllNodesWithTag("opening-line", useUnmergedTree = true)[0].performClick()
            waitForTag("opening-line-page")
            Thread.sleep(600)
            tap("square-e2"); tap("square-e4")
            Thread.sleep(1000)
            snap("29c-opening-line")
            press("opening-add")
            waitForText("Added")
            press("learn-back")
            waitForTag("opening-family-page")
            press("learn-back")
            waitForTag("openings-page")
            snap("29d-openings-repertoire")
        } finally {
            rule.runOnUiThread { Repertoire.pose(emptyList()) }
        }
    }

    /** The Calculation door: Coordinates takes the square asked for, Board scan shows a position, Guess the Move opens a game. */
    @Test fun calculationRoomsPlay() {
        tap("tab-learn")
        press("door-calculation")
        waitForTag("calculation-page")
        snap("30-calculation")
        press("calc-coordinates")
        waitForTag("coordinates-room")
        snap("30b-coordinates")
        press("coordinates-start")
        waitForTag("coordinates-target", 12_000)
        tap("coord-${textOf("coordinates-target")}")
        waitForText("✓ 1")
        snap("30c-coordinates-playing")
        tap("coordinates-close")
        waitForTag("calculation-page")

        press("calc-scan")
        waitForTag("scan-room")
        waitForEnabled("scan-begin", 40_000)
        snap("30d-scan-start")
        press("scan-begin")
        waitForTag("scan-kind", 40_000)
        waitForEnabled("scan-done", 12_000)
        snap("30e-scan")
        press("scan-done")
        waitForTag("scan-next")
        snap("30f-scan-shown")
        tap("scan-close")
        waitForTag("calculation-page")

        press("calc-guess")
        waitForTag("guess-page")
        snap("30g-guess-games")
        rule.onAllNodesWithTag("guess-game", useUnmergedTree = true)[0].performClick()
        waitForTag("guess-screen")
        Thread.sleep(600)
        snap("30h-guess-the-move")
        tap("guess-close")
        waitForTag("guess-page")
        press("learn-back")
        waitForTag("calculation-page")
    }

    /** Find my level from Today's card, then Candidate moves and See ahead, each with a known answer. */
    @Test fun theLevelCheckCandidatesAndSeeAhead() {
        withTwoPuzzles {
            tap("tab-learn")
            press("learn-level-check")
            waitForTag("level-intro")
            snap("31-level-intro")
            waitForEnabled("level-start")
            press("level-start")
            waitForTag("level-message")
            letPass(1500) // their move plays first
            tap("square-d4"); tap("square-h4")
            waitForText("Solved.")
            snap("31b-level-solved")
            // The second puzzle is passed. The pack of two is then out, so the result shows.
            waitForText("Find the best move", 10_000)
            waitForEnabled("level-pass")
            Thread.sleep(900)
            snap("31c-level-puzzle")
            press("level-pass")
            waitForTag("level-result", 12_000)
            snap("31d-level-result")
            press("level-done")
            waitForTag("learn-today")

            press("door-calculation")
            waitForTag("calculation-page")
            press("calc-candidates")
            waitForTag("candidates-room")
            waitForText("Which moves deserve a closer look", 20_000)
            tap("square-a4"); tap("square-c6")
            waitForTag("candidate-0")
            snap("32-candidates-list")
            press("candidates-check")
            waitForTag("candidates-verdict", 40_000)
            rule.onNode(hasText("Winner on your list +2", substring = true), useUnmergedTree = true).assertExists()
            snap("32b-candidates-verdict")
            press("candidates-line")
            waitForText("The winning line", 20_000)
            snap("32c-candidates-line")
            tap("candidates-close")
            waitForTag("calculation-page")

            press("calc-see-ahead")
            waitForTag("ahead-room")
            waitForTag("ahead-line", 20_000)
            snap("33-see-ahead")
            tap("square-c6"); tap("square-a8")
            waitForText("Yes, Qxa8+")
            snap("33b-see-ahead-right")
            tap("ahead-close")
            waitForTag("calculation-page")
        }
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
        openTodaysMove()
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
        rule.onNodeWithTag("dna-radar", useUnmergedTree = true).assertExists()
        rule.onNode(hasTestTag("dna-caption") and hasText("Each point is one part of your game", substring = true), useUnmergedTree = true).assertExists()
        snap("29-chess-dna")
    }

    /** Today's Move has a calendar of past Moves: a month of marks, and any past day played again for practice. */
    @Test fun pastMovesOnTheCalendar() {
        openTodaysMove()
        waitForTag("daily")
        press("daily-calendar")
        waitForTag("daily-calendar-page")
        // It opens on this month with today picked, and today's card offers today's Move.
        rule.onNodeWithTag("calendar-tally", useUnmergedTree = true).assertExists()
        rule.onNodeWithTag("calendar-card", useUnmergedTree = true).assertExists()
        check(rule.onAllNodesWithTag("calendar-after", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()) { "No way to step a month" }
        Thread.sleep(300)
        snap("99c-calendar")
        val today = java.time.LocalDate.now()
        val first = com.chessgamekiller.app.learn.DailyCalendar.epoch
        // A past day, when there is one: yesterday, in this month or the one before.
        if (today > first) {
            val yesterday = today.minusDays(1)
            if (yesterday.month != today.month) {
                press("calendar-before")
                rule.waitForIdle()
            }
            press("calendar-day-${yesterday.dayOfMonth}")
            waitForTag("calendar-play")
            rule.onNode(hasAnyAncestor(hasTestTag("calendar-play")) and hasText("Play it for practice"), useUnmergedTree = true).assertExists()
            snap("99d-calendar-past-day")
            press("calendar-play")
            waitForTag("daily")
            // A past Move has no calendar link of its own, and playing it never marks today as done.
            check(rule.onAllNodesWithTag("daily-calendar", useUnmergedTree = true).fetchSemanticsNodes().isEmpty()) { "A past Move offered the calendar again" }
            val before = com.chessgamekiller.app.learn.Training.playedDailyToday
            Thread.sleep(600)
            snap("99e-past-move")
            press("learn-back")
            waitForTag("daily-calendar-page")
            check(com.chessgamekiller.app.learn.Training.playedDailyToday == before) { "A past Move changed today's record" }
        }
        press("learn-back")
        waitForTag("daily")
    }

    /** Learn's Endgames door: the library, then one position played against the perfect defender. */
    @Test fun endgamesHoldADraw() {
        tap("tab-learn")
        press("door-endgames")
        waitForTag("endgames-page")
        rule.onNode(hasTestTag("endgames-next") and hasText("Queen mate"), useUnmergedTree = true).assertExists()
        snap("75-endgames")
        press("endgame-square")
        waitForTag("cell")
        rule.onNode(hasTestTag("cell-title") and hasText("Square of the pawn"), useUnmergedTree = true).assertExists()
        tap("square-g5")
        tap("square-f6")
        rule.waitUntil(25_000) {
            rule.onAllNodes(hasTestTag("cell-held") and hasText("Held 1 of 10"), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
        }
        Thread.sleep(900)
        snap("76-endgame")
        tap("cell-close")
        waitForTag("endgames-page")
    }

    /** The Premium page from You, and a free player meeting it at the sixth lesson. */
    @Test fun premiumPageAndTheFreeLessons() {
        val premium = com.chessgamekiller.app.premium.Premium
        premium.pose(false, com.chessgamekiller.app.premium.MapCounts())
        try {
            tap("tab-you")
            waitForTag("you-panel")
            tap("you-premium")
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
            // The sixth lesson is the first of Checkmate Patterns: open that stop on the spine.
            press("unit-mates")
            waitForTag("lesson-$sixth")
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
        // Home now keeps the game on its shelf of glass pedestals, lit because it is your move.
        tap("friend-back")
        waitForTag("people-hub")
        tap("people-back")
        rule.onNodeWithTag("home-title").assertIsDisplayed()
        waitForTag("home-shelf")
        waitForTag("home-game-$code")
        Thread.sleep(600)
        snap("33b-home-shelf")
        press("home-game-$code")
        waitForText("Your move", 20_000)
        runBlocking { PlayServer.act(code, "resign", friend.token) }
        waitForText("You won", 20_000)
        snap("34-friend-game-won")
    }

    /**
     * The Google Play pictures: the rivals' hall, each rival's welcome, a real fight on the tilted
     * board, Leo in the game, Chess DNA with a few read games behind it, Learn and a friend game,
     * by day (5x) and by night (6x). The games behind Chess DNA are example ones, set for the picture
     * and taken away again.
     */
    @Test fun storePictures() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val dnaPrefs = context.getSharedPreferences("dna", android.content.Context.MODE_PRIVATE)
        val dnaBefore = dnaPrefs.getString("games", null)
        fun game(id: Int, rival: String, score: Double, o: List<Int>, c: List<Int>, slips: String) =
            """{"id":$id,"rival":"$rival","white":true,"moves":["e2e4","e7e5","g1f3","b8c6","f1c4","f8c5","c2c3","g8f6","d2d4","e5d4"],"score":$score,"day":20000,""" +
                """"grade":{"o":$o,"c":$c,"s":[$slips]}}"""
        val slipA = """["r1bqkb1r/pppp1ppp/2n2n2/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4","b1c3","f3g5","mistake",70]"""
        val slipB = """["r1bq1rk1/pppp1ppp/2n2n2/2b1p3/2B1P3/2NP1N2/PPP2PPP/R1BQK2R w KQ - 5 6","h2h3","c1g5","mistake",60]"""
        val slipC = """["6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 30","g1f1","d1d8","missedMate",900]"""
        dnaPrefs.edit().putString("games", "[" + listOf(
            game(1, "CUB", 1.0, listOf(200, 10, 500, 22, 300, 6), listOf(0, 0, 0, 0, 14, 38), ""),
            game(2, "CUB", 1.0, listOf(150, 10, 620, 25, 420, 8), listOf(0, 1, 0, 0, 17, 43), slipC),
            game(3, "HUNTER", 1.0, listOf(220, 10, 700, 24, 380, 7), listOf(1, 0, 0, 0, 15, 41), slipA),
            game(4, "HUNTER", 0.5, listOf(180, 10, 560, 26, 520, 9), listOf(0, 0, 0, 0, 16, 45), ""),
            game(5, "BERSERKER", 0.0, listOf(260, 10, 900, 21, 400, 5), listOf(0, 0, 1, 0, 11, 36), slipB),
            game(6, "BERSERKER", 1.0, listOf(190, 10, 640, 27, 380, 5), listOf(0, 0, 0, 0, 19, 42), ""),
        ).joinToString(",") + "]").commit()
        com.chessgamekiller.app.learn.Dna.resetForTests()
        com.chessgamekiller.app.learn.Dna.load(context)

        // An Italian game, move for move: the stand-in engine answers from the book and calls each of your moves the best one.
        val mine = listOf("e2e4", "g1f3", "f1c4", "c2c3", "d2d4", "c3d4")
        val theirs = listOf("e7e5", "b8c6", "f8c5", "g8f6", "e5d4", "c5b6")
        val theirSan = listOf("e5", "Nc6", "Bc5", "Nf6", "exd4", "Bb6")
        val real = com.chessgamekiller.app.engine.Engines.get(context)
        com.chessgamekiller.app.engine.Engines.install(object : com.chessgamekiller.app.engine.ChessEngine {
            override val isReal = false
            private fun turn(fen: String) = (fen.trim().split(" ").last().toIntOrNull() ?: 1) - 1
            private fun whiteToMove(fen: String) = fen.split(" ").getOrNull(1) == "w"
            override suspend fun analyze(fen: String, depth: Int, lines: Int, maxTimeMs: Int) = listOf(
                if (whiteToMove(fen)) com.chessgamekiller.app.engine.EngineLine(listOfNotNull(mine.getOrNull(turn(fen)) ?: "a2a3"), com.chessgamekiller.app.engine.Eval(cp = 45), 14)
                else com.chessgamekiller.app.engine.EngineLine(listOfNotNull(theirs.getOrNull(turn(fen)) ?: "a7a6"), com.chessgamekiller.app.engine.Eval(cp = -45), 14),
            )
            override suspend fun chooseMove(fen: String, skill: Int, depth: Int?, thinkTimeMs: Int): String? = theirs.getOrNull(turn(fen))
        })

        val failed = mutableListOf<String>()
        fun part(name: String, body: () -> Unit) {
            runCatching(body).onFailure { e ->
                // Where it came from, so a failure can be told apart from a slow emulator.
                val root = generateSequence(e) { it.cause }.last()
                val frames = root.stackTrace.filter { "chessgamekiller" in it.className || "compose" in it.className }.take(8).joinToString("\n") { "    at $it" }
                failed += "$name: ${e.message?.take(200)}\n$frames"
            }
        }
        fun home() {
            // Whatever screen a part stopped on, come back to Today.
            repeat(4) {
                if (rule.onAllNodesWithTag("home-title").fetchSemanticsNodes().isNotEmpty()) return
                for (back in listOf("rival-not-today", "rival-page-close", "game-back", "friend-back", "people-back", "learn-back", "premium-close", "hall-close", "famous-close", "guide-done", "portrait-done", "settings-done", "rooms-close", "learn-done")) {
                    if (rule.onAllNodesWithTag(back, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()) { runCatching { tap(back) }; rule.waitForIdle(); break }
                }
                runCatching { tap("tab-today") }
                rule.waitForIdle()
            }
        }
        try {
            for (night in listOf(false, true)) {
                val p = if (night) "6" else "5"
                part("look-$p") {
                    home()
                    settings { press(if (night) "appearance-dark" else "appearance-light") }
                    rule.onNodeWithTag("home-title").assertIsDisplayed()
                    Thread.sleep(2500)
                    snap("${p}0-home")
                }
                part("hall-$p") {
                    home(); tap("tab-rooms")
                    rule.onNodeWithTag("page-rooms").assertIsDisplayed()
                    press("door-new-game")
                    waitForTag("rivals-hall")
                    tap("hall-tick-lionheart")
                    rule.waitForIdle()
                    waitForTag("face-lionheart")
                    Thread.sleep(400)
                    snap("${p}1-hall")
                    tap("hall-tick-ashen_king")
                    rule.waitForIdle()
                    waitForTag("face-ashen_king")
                    Thread.sleep(400)
                    snap("${p}1b-hall-king")
                    tap("hall-close")
                }
                if (!night) for (rival in listOf("apprentice", "cub", "hunter", "berserker", "lionheart", "ashen_king")) part("welcome-$rival") {
                    home()
                    challenge(rival)
                    waitForTag("rival-welcome-name")
                    Thread.sleep(700)
                    snap("52-welcome-$rival")
                    tap("rival-not-today")
                    rule.waitForIdle()
                }
                part("fight-$p") {
                    home()
                    challenge("berserker")
                    face()
                    rule.onNodeWithTag("board").assertIsDisplayed()
                    Thread.sleep(700)
                    for (i in mine.indices) {
                        tap("square-${mine[i].substring(0, 2)}"); tap("square-${mine[i].substring(2, 4)}")
                        waitForText(theirSan[i], 20_000)
                        rule.waitUntil(15_000) {
                            rule.onAllNodes(hasTestTag("game-status") and hasText("Your move")).fetchSemanticsNodes().isNotEmpty()
                        }
                        Thread.sleep(500)
                    }
                    Thread.sleep(1500)
                    snap("${p}3-fight")
                    tap("coach-orb")
                    tap("coach-talk")
                    rule.onNodeWithTag("leo-input").assertIsDisplayed()
                    Thread.sleep(500)
                    snap("${p}4-fight-leo")
                }
                part("dna-$p") {
                    home(); tap("tab-learn")
                    rule.onNodeWithTag("learn-today").assertIsDisplayed()
                    snap("${p}6-learn")
                    press("door-dna")
                    waitForTag("dna-page")
                    Thread.sleep(600)
                    snap("${p}5-dna")
                    press("learn-back")
                    press("learn-vine")
                    waitForTag("vine-page")
                    snap("${p}7-vine")
                    press("learn-back")
                }
                part("friend-$p") {
                    home()
                    press("home-friends")
                    waitForTag("people-hub")
                    press("people-challenge")
                    waitForTag("people-challenge-page")
                    press("side-white")
                    press("challenge-link")
                    waitForTag("friend-code", 20_000)
                    // The code on the screen, since older games are still in the list.
                    val code = rule.onNodeWithTag("friend-code", useUnmergedTree = true).fetchSemanticsNode()
                        .config[androidx.compose.ui.semantics.SemanticsProperties.Text].first().text
                    val friend = runBlocking { PlayServer.join(code, "Maya", "e".repeat(30) + if (night) "62" else "52") }
                    waitForText("Your move", 20_000)
                    tap("square-e2"); tap("square-e4")
                    waitForTag("confirm-play")
                    tap("confirm-play")
                    waitForText("Their move", 20_000)
                    runBlocking { PlayServer.move(code, "e7e5", 1, friend.token) }
                    rule.waitUntil(20_000) {
                        rule.onAllNodes(hasText("e5", substring = true), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() &&
                            rule.onAllNodes(hasText("Your move"), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
                    }
                    Thread.sleep(600)
                    snap("${p}8-friend")
                    runBlocking { PlayServer.act(code, "resign", friend.token) }
                    waitForText("You won", 20_000)
                    tap("friend-back")
                    rule.waitForIdle()
                }
            }
        } finally {
            com.chessgamekiller.app.engine.Engines.install(real)
            dnaPrefs.edit().apply { if (dnaBefore == null) remove("games") else putString("games", dnaBefore) }.commit()
            com.chessgamekiller.app.learn.Dna.resetForTests()
            com.chessgamekiller.app.learn.Dna.load(context)
            runCatching {
                home()
                settings { rule.onNodeWithTag("appearance-automatic").performScrollTo().performClick() }
            }
        }
        if (failed.isNotEmpty()) throw AssertionError("Store pictures not taken: " + failed.joinToString(" | "))
    }
}
