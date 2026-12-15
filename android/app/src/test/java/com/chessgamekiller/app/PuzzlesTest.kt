package com.chessgamekiller.app

import com.chessgamekiller.app.engine.EngineLine
import com.chessgamekiller.app.engine.Eval
import com.chessgamekiller.app.learn.BoardScan
import com.chessgamekiller.app.learn.CandidateJudge
import com.chessgamekiller.app.learn.CandidateRound
import com.chessgamekiller.app.learn.CandidateVerdict
import com.chessgamekiller.app.learn.LevelBand
import com.chessgamekiller.app.learn.LevelEstimator
import com.chessgamekiller.app.learn.PuzzleLibrary
import com.chessgamekiller.app.learn.PuzzleReviewQueue
import com.chessgamekiller.app.learn.PuzzleTheme
import com.chessgamekiller.app.learn.ThinkPicker
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import kotlin.math.abs
import kotlin.random.Random

/** The Lichess puzzle pack and the rooms that live on it: picking, review, candidates and the level check. */
class PuzzlesTest {
    /** Two real puzzles from the pack: a two-move fork and a mate in one. */
    private val csv = "id,fen,moves,rating,themes\n" +
        "hCcuC,r3k2r/p3qppp/2p2n2/3p1b2/Q2P4/2N1P3/PP1nBPPP/R4RK1 b kq - 1 14,d2f1 a4c6 f5d7 c6a8,951,fork middlegame\n" +
        "Fdgpr,8/8/2q2kpp/5p2/3Q4/6P1/5KP1/8 b - - 9 64,f6g5 d4h4,1150,endgame mateIn1 queenEndgame\n"
    private val small by lazy { PuzzleLibrary.parse(csv.toByteArray()) }

    private fun playThrough(fen: String, moves: List<String>) {
        var at = Position.fromFen(fen) ?: error("bad fen $fen")
        for (uci in moves) {
            val move = Move.fromUci(uci)?.let { at.normalize(it) }
            assertNotNull("bad move $uci", move)
            assertTrue("illegal $uci in ${at.fen}", at.isLegal(move!!))
            at = at.play(move)
        }
    }

    @Test fun aSmallPackReadsInRatingOrder() {
        assertEquals(2, small.size)
        assertEquals(951, small.ratingAt(0))
        assertEquals(1150, small.ratingAt(1))
        val fork = small.puzzle("hCcuC")
        assertNotNull(fork)
        assertEquals(2, fork!!.length)
        assertEquals(listOf("fork", "middlegame"), fork.themes)
        assertEquals(1, small.puzzle("Fdgpr")?.mateIn)
        assertNull(small.puzzle("nope"))
        assertEquals("Fdgpr", small.pick(1150, PuzzleTheme.ALL, emptySet(), Random(1))?.id)
        // Everything near was played: a repeat and not nothing.
        assertNotNull(small.pick(1150, PuzzleTheme.ALL, setOf("Fdgpr", "hCcuC"), Random(1)))
    }

    @Test fun theShippedPackReadsAndItsPuzzlesPlay() {
        val pack = File("src/main/assets/lichess-puzzles.pack").inputStream().use { PuzzleLibrary.read(it) }
        assertTrue("only ${pack.size} puzzles", pack.size > 100_000)
        val random = Random(7)
        for (rating in listOf(600, 1000, 1500, 2200)) {
            val puzzle = pack.pick(rating, PuzzleTheme.ALL, emptySet(), random)
            assertNotNull(puzzle)
            assertTrue("${puzzle!!.rating} is far from $rating", abs(puzzle.rating - rating) <= 75)
            playThrough(puzzle.fen, puzzle.moves)
        }
        // The rooms that pick their own find something to show.
        val candidate = ThinkPicker.candidatePosition(pack, 1200, emptySet(), random)
        assertNotNull(candidate)
        assertTrue(ThinkPicker.suitsCandidates(candidate!!))
        assertTrue((ThinkPicker.seeAheadPuzzle(pack, 1000, 3, emptySet(), random)?.length ?: 0) >= 4)
        assertTrue((ThinkPicker.levelPuzzle(pack, 1200, emptySet(), random)?.length ?: 9) <= 2)
        val scans = BoardScan.exercises(pack, BoardScan.Mode.MIXED, 1000, emptySet(), random = random)
        assertTrue("only ${scans.size} scans", scans.isNotEmpty())
    }

    @Test fun missedPuzzlesComeBackOnSchedule() {
        var queue = PuzzleReviewQueue().missed("a", 10, 0)
        assertTrue(queue.due(10).isEmpty())
        assertEquals(listOf("a"), queue.due(11).map { it.id })
        // A clean review sends it three days on; a miss brings it back tomorrow.
        val (later, result) = queue.reviewed("a", true, 11, 0)
        assertEquals(3, result?.days)
        assertEquals(14L, later.items.first().due)
        val (again, missed) = later.reviewed("a", false, 14, 0)
        assertEquals(1, missed?.days)
        assertEquals(15L, again.items.first().due)
        // Clean every time, it is learned and leaves.
        queue = PuzzleReviewQueue().missed("b", 0, 0)
        var day = 1L
        var last: PuzzleReviewQueue.Result? = null
        repeat(4) {
            val (next, outcome) = queue.reviewed("b", true, day, 0)
            queue = next
            last = outcome
            day += 30
        }
        assertNotNull(last)
        assertNull(last?.days)
        assertTrue(queue.items.isEmpty())
        assertEquals(1, queue.learned)
    }

    @Test fun thePickersFollowTheIPhonesRules() {
        val random = Random(3)
        assertEquals("hCcuC", ThinkPicker.candidatePosition(small, 1000, emptySet(), random)?.id)
        assertEquals("Fdgpr", ThinkPicker.levelPuzzle(small, 1200, emptySet(), random)?.id)
        assertEquals("hCcuC", ThinkPicker.levelPuzzle(small, 1400, setOf("Fdgpr"), random)?.id)
        assertNull(ThinkPicker.levelPuzzle(small, 1400, setOf("Fdgpr", "hCcuC"), random))
        assertEquals("hCcuC", ThinkPicker.seeAheadPuzzle(small, 1000, 1, emptySet(), random)?.id)
        assertNull(ThinkPicker.seeAheadPuzzle(small, 1000, 2, emptySet(), random))
    }

    @Test fun candidatesAreScoredLikeTheIPhone() {
        val puzzle = small.puzzle("hCcuC")!!
        val start = Position.fromFen(puzzle.fen)!!
        val faced = start.play(start.normalize(Move.fromUci(puzzle.moves[0])!!))
        // Without the engine the winner still counts.
        val first = CandidateJudge.report(faced, "a4c6", listOf("a4c6"), emptyList())
        assertEquals(3, first.points)
        assertEquals(0, first.foundAt)
        assertEquals("Qxc6+", first.rows.first().san)
        assertEquals(CandidateVerdict.WINS, first.rows.first().verdict)
        assertTrue(first.takeaway, first.takeaway.startsWith("You saw Qxc6+ at once"))
        val second = CandidateJudge.report(faced, "a4c6", listOf("g1f1", "a4c6"), emptyList())
        assertEquals(2, second.points)
        assertTrue(second.takeaway, second.takeaway.startsWith("You found it as your second candidate"))
        val missed = CandidateJudge.report(faced, "a4c6", listOf("g1f1"), emptyList())
        assertEquals(0, missed.points)
        assertNull(missed.foundAt)
        assertTrue(missed.takeaway, missed.takeaway.startsWith("The winner was Qxc6+. Look at every check"))
        // With the engine's lines, a listed move in its top three earns a point too.
        val lines = listOf(
            EngineLine(listOf("a4c6", "f5d7"), Eval(cp = 420), 18),
            EngineLine(listOf("g1f1"), Eval(cp = 150), 18),
            EngineLine(listOf("e2f1"), Eval(cp = -300), 18),
        )
        val both = CandidateJudge.report(faced, "a4c6", listOf("g1f1", "a4c6"), lines)
        assertEquals(3, both.points)
        assertEquals(1, both.otherMatches)
        assertEquals(listOf("a4c6", "g1f1", "e2f1"), both.rows.map { it.uci })
        assertEquals(CandidateVerdict.EDGE, both.rows[1].verdict)
        assertEquals(CandidateVerdict.LOSES_MATERIAL, both.rows[2].verdict)
        assertTrue(both.rows[1].isMatch)
        // A move outside the lines gets its word from the extra search.
        val extra = CandidateJudge.report(faced, "a4c6", listOf("h2h3"), lines, mapOf("h2h3" to Eval(mate = -2)))
        assertEquals(CandidateVerdict.ALLOWS_MATE, extra.rows.last().verdict)
        assertEquals(0, extra.points)
        // Two promotions on the same squares are one move.
        assertTrue(CandidateJudge.same("e7e8q", "e7e8n"))
        assertTrue(!CandidateJudge.same("e7e8q", "e7d8q"))
        // A round is five positions.
        var round = CandidateRound()
        repeat(6) { round = round.add(first) }
        assertTrue(round.isFinished)
        assertEquals(15, round.points)
        assertEquals("Five winners out of five. Your list never let you down.", round.summary)
    }

    @Test fun theLevelCheckClimbsAndFalls() {
        val fresh = LevelEstimator()
        assertEquals(1200, fresh.nextRating)
        val up = fresh.record(1200, true)
        val down = fresh.record(1200, false)
        assertTrue(up.estimate > fresh.estimate)
        assertTrue(down.estimate < fresh.estimate)
        assertTrue(up.nextRating > 1200)
        assertTrue(down.nextRating < 1200)
        assertTrue(up.uncertainty < fresh.uncertainty)
        var strong = fresh
        repeat(12) { strong = strong.record(strong.nextRating, true) }
        assertTrue(strong.isDone)
        assertEquals(LevelEstimator.QUESTIONS, strong.answers.size)
        assertTrue("a perfect run only reached ${strong.estimate}", strong.estimate >= 1900)
        var weak = fresh
        repeat(10) { weak = weak.record(weak.nextRating, false) }
        assertTrue("ten misses still gave ${weak.estimate}", weak.estimate <= 800)
        assertEquals(LevelBand.BEGINNER, LevelBand.of(400))
        assertEquals(LevelBand.CLUB, LevelBand.of(1500))
        assertEquals(LevelBand.EXPERT, LevelBand.of(2600))
    }
}
