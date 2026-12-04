package com.chessgamekiller.app

import com.chessgamekiller.app.engine.ChessEngine
import com.chessgamekiller.app.engine.EngineLine
import com.chessgamekiller.app.engine.Eval
import com.chessgamekiller.app.game.GameResult
import com.chessgamekiller.app.game.Grade
import com.chessgamekiller.app.game.Judge
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.game.Verdict
import com.chessgamekiller.app.learn.Library
import com.chessgamekiller.app.learn.Shield
import com.chessgamekiller.app.learn.ShieldOutcome
import com.chessgamekiller.app.learn.Slip
import com.chessgamekiller.app.online.Clock
import com.chessgamekiller.app.online.isQuickGame
import com.chessgamekiller.chess.GameStatus
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import kotlin.random.Random

/** The parts Android took from the iPhone for the store: move grades, the scoreboard, Confirm moves, Blunder Shield. */
class LaunchListTest {
    private val library by lazy { Library.load { File("src/main/assets", it).readText() } }

    /** An engine that says what the test tells it to. */
    private class Scripted(val lines: Map<String, EngineLine>, val otherwise: EngineLine? = null) : ChessEngine {
        override val isReal = false
        var asked = 0
        override suspend fun analyze(fen: String, depth: Int, lines: Int, maxTimeMs: Int): List<EngineLine> {
            asked++
            return listOfNotNull(this.lines[fen] ?: otherwise)
        }
        override suspend fun chooseMove(fen: String, skill: Int, depth: Int?, thinkTimeMs: Int): String? = null
    }

    private fun cp(n: Int) = Eval(cp = n)

    // MARK: Grades

    @Test fun gradesFollowTheDropInWinningChances() {
        assertEquals(Grade.BEST, Judge.grade(cp(0), cp(-900), playedBest = true))
        assertEquals(Grade.EXCELLENT, Judge.grade(cp(0), cp(-10), playedBest = false))
        assertEquals(Grade.GOOD, Judge.grade(cp(0), cp(-40), playedBest = false))
        assertEquals(Grade.INACCURACY, Judge.grade(cp(0), cp(-100), playedBest = false))
        assertEquals(Grade.MISTAKE, Judge.grade(cp(0), cp(-150), playedBest = false))
        assertEquals(Grade.BLUNDER, Judge.grade(cp(0), cp(-200), playedBest = false))
    }

    @Test fun walkingIntoMateIsABlunder() {
        assertEquals(Grade.BLUNDER, Judge.grade(cp(-900), Eval(mate = -2), playedBest = false))
        // Already being mated: nothing more was lost.
        assertEquals(Grade.EXCELLENT, Judge.grade(Eval(mate = -3), Eval(mate = -2), playedBest = false))
    }

    @Test fun givingMaterialAwayCountsEvenWhenTheNumberBarelyMoves() {
        // Up a mountain either way, but a rook went: a mistake, not a blunder, while still winning.
        assertEquals(Grade.MISTAKE, Judge.grade(cp(1500), cp(1000), playedBest = false, materialLoss = 5))
        assertEquals(Grade.BLUNDER, Judge.grade(cp(200), cp(100), playedBest = false, materialLoss = 3))
        assertEquals(Grade.MISTAKE, Judge.grade(cp(200), cp(100), playedBest = false, materialLoss = 2))
        // The engine's number didn't drop: the material is a trade its lines see through.
        assertEquals(Grade.EXCELLENT, Judge.grade(cp(100), cp(95), playedBest = false, materialLoss = 3))
    }

    @Test fun materialLossComparesTheTwoLines() {
        val fen = "4k3/8/8/3q4/8/8/8/3QK3 w - - 0 1"
        assertEquals(9, Judge.materialLead(fen, listOf("d1d5", "e8e7")))
        assertEquals(-9, Judge.materialLead(fen, listOf("e1e2", "d5d1")))
        assertEquals(18, Judge.materialLoss(fen, listOf("d1d5", "e8e7"), listOf("e1e2", "d5d1")))
        assertNull(Judge.materialLoss(fen, listOf("d1d5"), listOf("e1e2", "d5d1")))
        assertNull(Judge.materialLead(fen, listOf("d1h8")))
    }

    @Test fun aMoveIsReadAgainstTheEnginesLine() = runBlocking {
        val start = Position.start()
        val before = EngineLine(listOf("e2e4", "e7e5"), cp(30), 12)
        val afterA3 = start.play(Move.fromUci("a2a3")!!).fen
        val engine = Scripted(mapOf(afterA3 to EngineLine(listOf("e7e5", "g1f3"), cp(400), 12)))

        val slip = Judge.read(engine, 0, start, Move.fromUci("a2a3")!!, before)!!
        assertEquals(Grade.BLUNDER, slip.grade)
        assertEquals("a3", slip.played)
        assertEquals("e4", slip.best)
        assertEquals("e2e4", slip.bestUci)
        assertEquals(start.fen, slip.fenBefore)
        assertEquals("e4 was the move.", slip.line)

        // The engine's own move needs no second look.
        val asked = engine.asked
        val best = Judge.read(engine, 0, start, Move.fromUci("e2e4")!!, before)!!
        assertEquals(Grade.BEST, best.grade)
        assertNull(best.bestUci)
        assertEquals(asked, engine.asked)

        // No line for the position: no grade, rather than a made-up one.
        assertNull(Judge.read(engine, 0, start, Move.fromUci("a2a3")!!, null))
    }

    @Test fun checkmateIsItsOwnGrade() = runBlocking {
        val p = Position.fromFen("rnbqkbnr/pppp1ppp/8/4p3/6P1/5P2/PPPPP2P/RNBQKBNR b KQkq - 0 2")!!
        val v = Judge.read(Scripted(emptyMap()), 3, p, Move.fromUci("d8h4")!!, null)!!
        assertEquals(Grade.CHECKMATE, v.grade)
        assertEquals("Qh4#", v.played)
    }

    @Test fun accuracyIsTheAverageOfTheGrades() {
        fun v(g: Grade) = Verdict(0, g, "e4", "e2e4", null, null, Position.start().fen)
        assertNull(Judge.accuracy(emptyList()))
        assertEquals(100, Judge.accuracy(listOf(v(Grade.BEST), v(Grade.CHECKMATE))))
        assertEquals(55, Judge.accuracy(listOf(v(Grade.BEST), v(Grade.BLUNDER))))
        assertTrue(Grade.BLUNDER.isSlip && Grade.MISTAKE.isSlip && Grade.INACCURACY.isSlip)
        assertFalse(Grade.GOOD.isSlip)
    }

    // MARK: The scoreboard

    @Test fun theScoreboardSaysHowItEnded() {
        val rival = Rival.entries.first()
        val resigned = GameResult.of(rival, playWhite = true, GameStatus.ONGOING, resigned = true, whiteWon = null, lastSan = null, firstWin = true)
        assertEquals("0 – 1", resigned.scoreline)
        assertEquals("You resigned", resigned.title)

        val firstWin = GameResult.of(rival, playWhite = false, GameStatus.CHECKMATE, resigned = false, whiteWon = false, lastSan = "Qh4#", firstWin = true)
        assertEquals("0 – 1", firstWin.scoreline)
        assertEquals("You win", firstWin.title)
        assertTrue(firstWin.detail.contains("first win"))

        val again = GameResult.of(rival, playWhite = true, GameStatus.CHECKMATE, resigned = false, whiteWon = true, lastSan = "Qxf7#", firstWin = false)
        assertEquals("1 – 0", again.scoreline)
        assertEquals("Checkmate with Qxf7#.", again.detail)

        val lost = GameResult.of(rival, playWhite = true, GameStatus.CHECKMATE, resigned = false, whiteWon = false, lastSan = "Qh4#", firstWin = true)
        assertEquals("${rival.title} wins", lost.title)

        val draw = GameResult.of(rival, playWhite = true, GameStatus.STALEMATE, resigned = false, whiteWon = null, lastSan = "Kf2", firstWin = true)
        assertEquals("½ – ½", draw.scoreline)
        assertEquals("Draw", draw.title)
    }

    // MARK: Confirm moves

    @Test fun blitzAndBulletSkipThePlayBar() {
        assertTrue(isQuickGame(Clock(60, 0)))
        assertTrue(isQuickGame(Clock(180, 2)))
        assertTrue(isQuickGame(Clock(300, 0)))
        assertFalse(isQuickGame(Clock(600, 0)))
        assertFalse(isQuickGame(Clock(900, 10)))
        // No clock, and daily games: always asked.
        assertFalse(isQuickGame(null))
    }

    // MARK: Blunder Shield

    @Test fun aSafeMoveHoldsThePosition() {
        assertTrue(Shield.holds(cp(0)))
        assertTrue(Shield.holds(cp(-150)))
        assertFalse(Shield.holds(cp(-151)))
        assertTrue(Shield.holds(Eval(mate = 3)))
        assertFalse(Shield.holds(Eval(mate = -3)))
    }

    @Test fun yourOwnMistakeBecomesAShieldPosition() {
        val start = Position.start().fen
        val made = Shield.from(Slip(start, "a2a3", "e2e4", "mistake", 0))!!
        assertTrue(made.yours)
        assertEquals("e2e4", made.safe)
        assertEquals("a2a3", made.blunder)
        assertTrue(made.moverWhite)
        // The same move twice, or a move that can't be played, makes no position.
        assertNull(Shield.from(Slip(start, "e2e4", "e2e4", "mistake", 0)))
        assertNull(Shield.from(Slip(start, "e2e5", "e2e4", "mistake", 0)))
        assertNull(Shield.from(Slip(start, "", "e2e4", "mistake", 0)))
    }

    @Test fun aPuzzlesBlunderSitsBesideTheEnginesMove() {
        val puzzle = library.daily.first()
        val p = Position.fromFen(puzzle.fen)!!
        val other = p.legalMoves().first { it.uci.take(4) != puzzle.moves.first().take(4) }.uci
        val made = Shield.from(puzzle, EngineLine(listOf(other), cp(20), 14))!!
        assertFalse(made.yours)
        assertEquals(other, made.safe)
        assertEquals(puzzle.moves.first(), made.blunder)
        // The engine picks the blunder itself, or the position was already lost: not a fair question.
        assertNull(Shield.from(puzzle, EngineLine(listOf(puzzle.moves.first()), cp(20), 14)))
        assertNull(Shield.from(puzzle, EngineLine(listOf(other), cp(-400), 14)))
        assertNull(Shield.from(puzzle, null))
    }

    @Test fun everyPuzzlesBlunderCanBeWrittenOnACard() {
        assertTrue(library.daily.size >= 1000)
        for (puzzle in library.daily) {
            val card = Shield.option(puzzle.fen, puzzle.moves.first(), isSafe = false)
            assertNotNull("puzzle ${puzzle.id}", card)
            assertTrue("puzzle ${puzzle.id}", card!!.words.isNotEmpty())
        }
    }

    @Test fun aCardSaysWhatTheMoveDoes() {
        val start = Position.start()
        assertEquals("pawn moves", Shield.words(start, Move.fromUci("e2e4")!!))
        assertEquals("knight moves", Shield.words(start, Move.fromUci("g1f3")!!))
        val mate = Position.fromFen("rnbqkbnr/pppp1ppp/8/4p3/6P1/5P2/PPPPP2P/RNBQKBNR b KQkq - 0 2")!!
        assertEquals("queen gives check", Shield.words(mate, Move.fromUci("d8h4")!!))
        val queens = Position.fromFen("4k3/8/8/3q4/8/8/8/3QK3 w - - 0 1")!!
        assertEquals("queen takes", Shield.words(queens, Move.fromUci("d1d5")!!))
        val castle = Position.fromFen("4k3/8/8/8/8/8/8/4K2R w K - 0 1")!!
        assertEquals("castles", Shield.words(castle, castle.normalize(Move.fromUci("e1g1")!!)))
        val promote = Position.fromFen("4k3/P7/8/8/8/8/8/4K3 w - - 0 1")!!
        assertEquals("pawn promotes", Shield.words(promote, Move.fromUci("a7a8q")!!))
    }

    @Test fun yourMistakesComeFirstThenThePack() = runBlocking {
        val start = Position.start().fen
        val own = ArrayDeque(listOf(Slip(start, "a2a3", "e2e4", "mistake", 0)))
        val used = HashSet<String>()
        // Whatever the puzzle, the engine names its first legal move that isn't the blunder.
        val engine = object : ChessEngine {
            override val isReal = false
            override suspend fun analyze(fen: String, depth: Int, lines: Int, maxTimeMs: Int): List<EngineLine> {
                val blunder = library.daily.first { it.fen == fen }.moves.first()
                val move = Position.fromFen(fen)!!.legalMoves().first { it.uci.take(4) != blunder.take(4) }
                return listOf(EngineLine(listOf(move.uci), Eval(cp = 0), 14))
            }
            override suspend fun chooseMove(fen: String, skill: Int, depth: Int?, thinkTimeMs: Int): String? = null
        }
        val first = Shield.find(engine, library, own, used, 1200, Random(1))!!
        assertTrue(first.yours)
        val second = Shield.find(engine, library, own, used, 1200, Random(1))!!
        assertFalse(second.yours)
        val third = Shield.find(engine, library, own, used, 1200, Random(1))!!
        assertTrue(third.id != second.id)
        // Today's Move is never given away.
        val today = library.dailyPuzzle()!!.id
        assertTrue(second.id != "lichess-$today" && third.id != "lichess-$today")
    }

    @Test fun leoHasAWordForEveryPickAndRound() {
        assertTrue(Shield.verdict(ShieldOutcome.SAFE, true, "e4", "a3").startsWith("Shielded."))
        assertTrue(Shield.verdict(ShieldOutcome.BLUNDERED, false, "e4", "a3").contains("e4 was the safe move"))
        assertTrue(Shield.verdict(ShieldOutcome.TIMED_OUT, false, "e4", "a3").startsWith("Time's up."))
        assertTrue(Shield.summary(10).startsWith("Ten out of ten"))
        assertTrue(Shield.summary(8).startsWith("Strong"))
        assertTrue(Shield.summary(5).startsWith("Good work"))
        assertTrue(Shield.summary(0).startsWith("Traps are sneaky"))
    }
}
