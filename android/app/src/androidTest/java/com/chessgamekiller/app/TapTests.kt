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
        tap("you-portrait")
        waitForTag("people-hub")
        tap("people-back")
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

    /** Your army from Rooms: sixteen pieces four to a row, a piece's own record, and the menu. */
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
            Thread.sleep(400)
            snap("73-army")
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
        rule.onNodeWithTag("dna-radar", useUnmergedTree = true).assertExists()
        rule.onNode(hasTestTag("dna-caption") and hasText("Each point is one part of your game", substring = true), useUnmergedTree = true).assertExists()
        snap("29-chess-dna")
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
                for (back in listOf("rival-not-today", "rival-page-close", "game-back", "friend-back", "people-back", "learn-back", "premium-close", "hall-close", "famous-close", "settings-done", "rooms-close", "learn-done")) {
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
