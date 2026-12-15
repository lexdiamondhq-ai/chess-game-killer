package com.chessgamekiller.app

import com.chessgamekiller.app.game.Grade
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.game.Verdict
import com.chessgamekiller.app.engine.SimpleEngine
import com.chessgamekiller.app.games.DeepReview
import com.chessgamekiller.app.games.DeepReviewEvent
import com.chessgamekiller.app.games.DeepReviewPart
import com.chessgamekiller.app.games.DeepReviewRequest
import com.chessgamekiller.app.games.GameImportBuilder
import com.chessgamekiller.app.games.GameImportException
import com.chessgamekiller.app.games.GameImportGrader
import com.chessgamekiller.app.games.GameImporter
import com.chessgamekiller.app.games.GameResult
import com.chessgamekiller.app.games.ImportedGame
import com.chessgamekiller.app.games.LineExplorer
import com.chessgamekiller.app.games.OnlineGameSource
import com.chessgamekiller.app.games.OnlineGames
import com.chessgamekiller.app.games.OnlineSite
import com.chessgamekiller.app.games.Pgn
import com.chessgamekiller.app.games.GameReel
import com.chessgamekiller.app.games.QuietGrader
import com.chessgamekiller.app.games.ReelKind
import com.chessgamekiller.app.games.ReelScene
import com.chessgamekiller.app.games.RewindNote
import com.chessgamekiller.app.games.SavedGame
import com.chessgamekiller.app.games.SavedMoment
import com.chessgamekiller.app.games.Vault
import com.chessgamekiller.app.games.footText
import com.chessgamekiller.app.games.whenPlayed
import kotlinx.coroutines.runBlocking
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Base64

/** Your games: the kept game, its moments and line, Rewind's notes and Leo's deep review. */
class GamesTest {
    /** Scholar's mate, with White's queen move graded a mistake and the mate at the end. */
    private val mateUci = listOf("e2e4", "e7e5", "d1h5", "b8c6", "f1c4", "g8f6", "h5f7")

    private fun mateGame(): SavedGame {
        val bare = SavedGame.build(
            id = "mate", date = 1_000L, opponent = "The Cub", rival = Rival.CUB.name, playerIsWhite = true,
            result = GameResult.WIN, accuracy = 71, uci = mateUci, moments = emptyList(),
        )
        val moments = listOf(
            SavedMoment(1, Grade.BEST, "e4", "e2e4", true, bare.positions[0], bare.positions[1], before = 0.05, after = 0.05),
            SavedMoment(
                3, Grade.MISTAKE, "Qh5", "d1h5", true, bare.positions[2], bare.positions[3],
                best = "Nf3", bestUci = "g1f3", bestLine = listOf("g1f3", "b8c6"), reply = "b8c6", before = 0.08, after = -0.2,
            ),
            SavedMoment(5, Grade.GOOD, "Bc4", "f1c4", true, bare.positions[4], bare.positions[5], before = -0.2, after = -0.15),
            SavedMoment(7, Grade.CHECKMATE, bare.moves[6], "h5f7", true, bare.positions[6], bare.positions[7], before = 1.0, after = 1.0),
        )
        return bare.copy(moments = moments)
    }

    @Test fun aGameIsBuiltFromItsMoves() {
        val game = mateGame()
        assertEquals(8, game.positions.size)
        assertEquals(listOf("e4", "e5", "Qh5", "Nc6", "Bc4", "Nf6"), game.moves.take(6))
        assertTrue(game.moves[6].startsWith("Qxf7"))
        assertEquals(4, game.moveCount)
        assertEquals("4 moves", game.movesLabel)
        assertEquals("e2e4", game.uciAt(1))
        assertEquals("h5f7", game.uciAt(7))
        assertNull(game.uciAt(0))
        assertEquals("2. Qh5", game.moveName(3))
        assertEquals("1... e5", game.moveName(2))
        assertEquals(Rival.CUB, game.theRival)
        assertTrue(game.isPlayersOwn)
        assertFalse(game.isImported)
        // A move that isn't legal ends the game there, and never crashes.
        val cut = SavedGame.build(date = 1, opponent = "x", rival = null, playerIsWhite = true, result = GameResult.DRAW, accuracy = null, uci = listOf("e2e4", "e2e4"), moments = emptyList())
        assertEquals(1, cut.moves.size)
    }

    @Test fun aGameComesBackFromItsFileTheSame() {
        val game = mateGame().copy(rewritten = setOf(3), opponentRating = 800)
        assertEquals(game, SavedGame.from(JSONObject(game.json().toString())))
        val text = JSONArray().put(game.json()).put(JSONObject().put("junk", true)).toString()
        assertEquals(listOf(game), Vault.parse(text))
    }

    @Test fun theMomentsToRewriteAndToBeProudOf() {
        val game = mateGame()
        assertEquals(listOf(3), game.toRewrite.map { it.ply })
        assertTrue(game.highlights.any { it.ply == 7 })
        assertEquals(listOf(3, 7), game.keyMoments.map { it.ply })
        assertEquals(1, game.leftToRewrite)
        assertEquals("1 moment to rewrite", footText(game))
        val fixed = game.copy(rewritten = setOf(3))
        assertEquals(0, fixed.leftToRewrite)
        assertEquals("All rewritten", footText(fixed))
        val clean = game.copy(moments = game.moments.filter { it.ply != 3 })
        assertTrue(footText(clean).startsWith("Checkmate · 4. Qxf7"))
        assertEquals("2. Qh5", game.moments[1].numbered)
    }

    @Test fun theLineRunsFromTheStartToTheEnd() {
        val game = mateGame()
        val line = game.lifeline
        assertEquals(0 to 0.0, line.first())
        assertTrue(line.all { it.second in -1.0..1.0 })
        assertEquals(line.map { it.first }.sorted(), line.map { it.first })
        // After the mistake the line dips, and it ends at the top with the mate.
        assertTrue(game.valueAt(3) < 0)
        assertEquals(1.0, game.valueAt(7), 0.0001)
        // Between two points it is a straight walk.
        val mid = game.valueAt(2)
        assertTrue(mid < game.valueAt(1) && mid > game.valueAt(3))
    }

    @Test fun aVerdictBecomesAMoment() {
        val v = Verdict(
            ply = 2, grade = Grade.MISTAKE, played = "Qh5", playedUci = "d1h5", best = "Nf3", bestUci = "g1f3",
            fenBefore = mateGame().positions[2], fenAfter = mateGame().positions[3], before = 0.1, after = -0.2,
            bestLine = listOf("g1f3"), reply = "b8c6",
        )
        val m = SavedMoment.of(v, playWhite = true)
        assertEquals(3, m.ply)
        assertEquals("2. Qh5", m.numbered)
        assertEquals(0.3, m.loss, 0.0001)
        assertTrue(m.isSlip)
        assertEquals(m, SavedMoment.from(JSONObject(m.json().toString())))
    }

    @Test fun rewindNamesAMissedMate() {
        val game = mateGame()
        // On move four White plays a quiet knight move with mate on the board.
        val missed = SavedMoment(
            7, Grade.BLUNDER, "Nf3", "g1f3", true, game.positions[6], game.positions[6],
            best = "Qxf7#", bestUci = "h5f7", bestLine = listOf("h5f7"), before = 1.0, after = 0.1,
        )
        val note = RewindNote.make(missed)
        assertEquals("Missed mate", note.tag)
        assertTrue(note.isLesson)
        assertTrue(note.detail.contains("Qxf7#"))
        // A good move is no lesson.
        assertFalse(RewindNote.make(game.moments[0]).isLesson)
        assertTrue(RewindNote.make(game.moments[1]).isLesson)
    }

    @Test fun aLineIsWalkedMoveByMove() {
        val start = mateGame().positions[0]
        val steps = LineExplorer.steps(listOf("e2e4", "e7e5", "zzzz", "g1f3"), start, 0, 10)
        assertEquals(listOf("e4", "e5"), steps.map { it.san })
        assertEquals(listOf("1. e4", "1... e5"), steps.map { it.numbered })
        assertEquals(listOf(true, false), steps.map { it.byWhite })
        assertEquals(start, steps[0].fenBefore)
        assertEquals(steps[0].fenAfter, steps[1].fenBefore)
        assertEquals(1, LineExplorer.steps(listOf("e2e4", "e7e5"), start, 0, 1).size)
    }

    /** Sixteen plies of a Ruy Lopez, every White move graded. */
    private fun longGame(): SavedGame {
        val uci = listOf("e2e4", "e7e5", "g1f3", "b8c6", "f1b5", "a7a6", "b5a4", "g8f6", "e1g1", "f8e7", "f1e1", "b7b5", "a4b3", "d7d6", "c2c3", "e8g8")
        val bare = SavedGame.build(id = "long", date = 5, opponent = "The Hunter", rival = Rival.HUNTER.name, playerIsWhite = true, result = GameResult.DRAW, accuracy = 90, uci = uci, moments = emptyList())
        assertEquals(16, bare.moves.size)
        val moments = (0 until 8).map { i ->
            val ply = i * 2 + 1
            SavedMoment(
                ply, if (i == 3) Grade.INACCURACY else Grade.BEST, bare.moves[ply - 1], uci[ply - 1], true, bare.positions[ply - 1], bare.positions[ply],
                best = if (i == 3) "d3" else null, bestUci = if (i == 3) "d2d3" else null, bestLine = if (i == 3) listOf("d2d3", "f8e7") else emptyList(),
                before = 0.1234567, after = 0.1,
            )
        }
        return bare.copy(moments = moments)
    }

    @Test fun theReviewRequestCarriesTheGradedGame() {
        assertFalse(DeepReviewRequest.offered(mateGame()))
        assertNull(DeepReviewRequest.body(mateGame(), true))
        val game = longGame()
        assertTrue(DeepReviewRequest.offered(game))
        val body = DeepReviewRequest.body(game, voice = true)!!
        assertEquals(1, body.getInt("v"))
        assertEquals("white", body.getString("player"))
        assertEquals("draw", body.getString("result"))
        assertEquals(16, body.getJSONArray("moves").length())
        assertTrue(body.getBoolean("voice"))
        assertEquals(Rival.HUNTER.title, body.getString("rival"))
        assertFalse(body.has("start"))
        val graded = body.getJSONArray("graded")
        assertEquals(8, graded.length())
        val slip = graded.getJSONObject(3)
        assertEquals(7, slip.getInt("ply"))
        assertEquals("inaccuracy", slip.getString("grade"))
        assertEquals("d3", slip.getString("best"))
        assertEquals("d3", slip.getJSONArray("line").getString(0))
        assertEquals(0.123, slip.getDouble("before"), 0.00001)
        assertFalse(graded.getJSONObject(0).has("best"))
        // A game against a person is not offered until Leo has graded it, and never names the person.
        assertFalse(DeepReviewRequest.offered(game.copy(rival = null)))
        val person = DeepReviewRequest.body(game.copy(rival = null, graded = true), false)!!
        assertFalse(person.has("rival"))
    }

    @Test fun theReviewStreamIsRead() {
        val review = """{"type":"review","coach":"leo","parts":[
            {"label":"The opening","kind":"intro","ply":null,"text":"You came out well."},
            {"label":"The slip","kind":"mistake","ply":7,"text":"Here the bishop wanted another square."},
            {"label":"The slip","kind":"somethingNew","ply":9,"text":"Then you castled."},
            {"label":"Empty","kind":"moment","ply":3,"text":"  "}]}""".replace("\n", " ")
        val read = (DeepReviewEvent.decode(review) as DeepReviewEvent.Review).review
        assertEquals("leo", read.coach)
        assertEquals(3, read.parts.size)
        assertEquals(listOf("The opening", "The slip"), read.chapters)
        assertNull(read.parts[0].ply)
        assertEquals("moment", read.parts[2].kind)
        assertEquals(read, DeepReview.from(JSONObject(read.json().toString())))

        val audio = Base64.getEncoder().encodeToString(byteArrayOf(1, 2, 3))
        val voice = DeepReviewEvent.decode("""{"type":"voice","part":1,"audio":"$audio"}""") as DeepReviewEvent.Voice
        assertEquals(1, voice.part)
        assertEquals(listOf<Byte>(1, 2, 3), voice.mp3!!.toList())
        assertNull((DeepReviewEvent.decode("""{"type":"voice","part":2,"audio":null}""") as DeepReviewEvent.Voice).mp3)
        assertNull(DeepReviewEvent.decode("""{"type":"voice"}"""))
        assertEquals(DeepReviewEvent.Done, DeepReviewEvent.decode("""{"type":"done"}"""))
        assertEquals(DeepReviewEvent.Failed("upstream"), DeepReviewEvent.decode("""{"type":"error","error":"upstream"}"""))
        assertEquals(DeepReviewEvent.Failed("internal"), DeepReviewEvent.decode("""{"type":"review","parts":[]}"""))
        assertNull(DeepReviewEvent.decode(""))
        assertNull(DeepReviewEvent.decode("not json"))
        assertNull(DeepReviewEvent.decode("""{"type":"ping"}"""))
    }

    @Test fun aPartPutsTheBoardWhereItTalks() {
        val game = longGame()
        // A mistake is shown from before it was played; anything else, once it is on the board.
        assertEquals(6, DeepReviewPart("a", "mistake", 7, "x").boardPly(game))
        assertEquals(7, DeepReviewPart("a", "praise", 7, "x").boardPly(game))
        assertNull(DeepReviewPart("a", "intro", null, "x").boardPly(game))
        assertNull(DeepReviewPart("a", "moment", 99, "x").boardPly(game))
        val part = DeepReviewPart("a", "moment", 1, "one two three four five six seven eight nine ten eleven twelve thirteen fourteen")
        assertEquals(14, part.wordCount)
        assertEquals(5000L, part.readingMs)
        assertEquals(3000L, DeepReviewPart("a", "moment", 1, "Short.").readingMs)
    }

    @Test fun whenAGameWasPlayedIsSaidPlainly() {
        val now = 1_000_000_000_000L
        val minute = 60_000L
        assertEquals("just now", whenPlayed(now - 5_000, now))
        assertEquals("1 minute ago", whenPlayed(now - minute, now))
        assertEquals("3 hours ago", whenPlayed(now - 3 * 60 * minute, now))
        assertEquals("yesterday", whenPlayed(now - 30 * 60 * minute, now))
        assertEquals("3 days ago", whenPlayed(now - 3 * 24 * 60 * minute, now))
        assertEquals("2 weeks ago", whenPlayed(now - 15 * 24 * 60 * minute, now))
        assertEquals("last month", whenPlayed(now - 40 * 24 * 60 * minute, now))
    }

    @Test fun theVaultKeepsCountsAndStars() {
        val week = 7L * 24 * 3600 * 1000
        val now = 10 * week
        val fresh = mateGame().copy(id = "a", date = now - 1000)
        val fixed = mateGame().copy(id = "b", date = now - 2000, rewritten = setOf(3))
        val old = mateGame().copy(id = "c", date = now - 2 * week)
        try {
            Vault.pose(listOf(fresh, fixed, old), stars = setOf("b"))
            assertEquals(1, Vault.rewrittenThisWeek(now))
            assertEquals(1, Vault.leftThisWeek(now))
            assertEquals(listOf("b"), Vault.starredGames.map { it.id })
            assertEquals(listOf("a", "c"), Vault.unstarredGames.map { it.id })
            Vault.markRewritten(3, "a")
            assertEquals(2, Vault.rewrittenThisWeek(now))
            assertEquals(0, Vault.game("a")!!.leftToRewrite)
            Vault.toggleStar("a")
            assertTrue(Vault.isStarred("a"))
            // The same game kept again keeps what was rewritten and when it was played.
            Vault.record(mateGame().copy(id = "a", date = now, accuracy = 80))
            assertEquals(setOf(3), Vault.game("a")!!.rewritten)
            assertEquals(now - 1000, Vault.game("a")!!.date)
            assertEquals(80, Vault.game("a")!!.accuracy)
            // A new one goes to the top.
            Vault.record(mateGame().copy(id = "d", date = now))
            assertEquals("d", Vault.games.first().id)
            Vault.delete("d")
            assertNull(Vault.game("d"))
            assertNotNull(Vault.game("c"))
        } finally {
            Vault.pose(null)
        }
    }

    // Games brought in from Chess.com and Lichess

    private val pgn = "[Event \"Live Chess\"]\n[White \"Alex\"]\n\n" +
        "1. e4 {[%clk 0:02:59]} 1... e5 {[%clk 0:02:58]} 2. Qh5 (2. Nf3 Nc6) 2... Nc6 \$1 3.Bc4 Nf6?? 4. Qxf7# 1-0\n"

    @Test fun aPgnGivesItsMoves() {
        assertEquals(listOf("e4", "e5", "Qh5", "Nc6", "Bc4", "Nf6??", "Qxf7#"), Pgn.moves(pgn))
        assertEquals(listOf("e4", "e5"), Pgn.moves("1. e4 e5 1/2-1/2"))
        assertEquals(emptyList<String>(), Pgn.moves("[Result \"*\"]\n\n*"))
        // The moves replay into the same game the app would have kept, marks and all.
        assertEquals(mateUci, GameImportBuilder.replay(Pgn.moves(pgn)))
        assertEquals(listOf("e1g1"), GameImportBuilder.replay(listOf("0-0"), com.chessgamekiller.chess.Position.fromFen("4k3/8/8/8/8/8/8/4K2R w K - 0 1")!!))
        assertNull(GameImportBuilder.replay(listOf("e4", "Ke7")))
        assertEquals("O-O-O", GameImportBuilder.cleanSan("0-0-0!?"))
    }

    @Test fun usernamesAreCheckedBeforeAnythingIsAsked() {
        assertEquals("Alex_1-b", OnlineGames.cleaned("Alex_1-b"))
        assertEquals("trimmed", OnlineGames.cleaned("  trimmed "))
        assertNull(OnlineGames.cleaned("a"))
        assertNull(OnlineGames.cleaned("has space"))
        assertNull(OnlineGames.cleaned("ünï"))
        assertNull(OnlineGames.cleaned("a/b"))
        assertNull(OnlineGames.lichessUrl("a/b", 10))
        assertTrue(OnlineGames.lichessUrl("Alex", 10)!!.startsWith("https://lichess.org/api/games/user/Alex?max=10&"))
        assertEquals("https://api.chess.com/pub/player/alex/games/archives", OnlineGames.chessComArchivesUrl("Alex"))
        assertTrue(OnlineGames.isStandardStart("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 3 9"))
        assertFalse(OnlineGames.isStandardStart("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR b KQkq - 0 1"))
    }

    @Test fun lichessGamesAreRead() {
        val lines = listOf(
            """{"id":"abc","variant":"standard","status":"mate","createdAt":1700000000000,"lastMoveAt":1700000300000,"players":{"white":{"user":{"name":"Alex"},"rating":1500},"black":{"aiLevel":3}},"winner":"white","moves":"e4 e5 Qh5 Nc6 Bc4 Nf6 Qxf7#"}""",
            """{"id":"var","variant":"chess960","status":"mate","players":{"white":{},"black":{}},"moves":"e4"}""",
            """{"id":"live","variant":"standard","status":"started","players":{"white":{},"black":{}},"moves":"e4"}""",
            """{"id":"empty","variant":"standard","status":"resign","players":{"white":{},"black":{}},"moves":""}""",
            "not json",
        )
        val games = OnlineGames.parseLichess(lines.joinToString("\n"))
        assertEquals(1, games.size)
        val game = games[0]
        assertEquals(OnlineSite.LICHESS, game.site)
        assertEquals("lichess:abc", game.sourceId)
        assertEquals("Alex", game.white)
        assertEquals("Stockfish level 3", game.black)
        assertEquals(1500, game.whiteRating)
        assertNull(game.blackRating)
        assertEquals(true, game.whiteWon)
        assertEquals(1700000300000L, game.date)
        assertEquals(7, game.moves.size)
        assertEquals(true, game.playerIsWhite("alex"))
        assertNull(game.playerIsWhite("nobody"))
    }

    @Test fun chessComGamesAreRead() {
        fun player(name: String, rating: Int, result: String) = JSONObject().put("username", name).put("rating", rating).put("result", result)
        val month = JSONObject().put("games", JSONArray()
            .put(JSONObject().put("uuid", "u1").put("rules", "chess").put("end_time", 1700000000).put("pgn", pgn)
                .put("white", player("Alex", 1200, "win")).put("black", player("Bo", 1250, "checkmated")))
            .put(JSONObject().put("uuid", "u2").put("rules", "chess960").put("end_time", 1700000900).put("pgn", pgn)
                .put("white", player("Alex", 1200, "win")).put("black", player("Bo", 1250, "checkmated")))
            .put(JSONObject().put("url", "https://www.chess.com/game/live/777").put("end_time", 1700000500).put("pgn", "1. e4 e5 1/2-1/2")
                .put("white", player("Cy", 900, "agreed")).put("black", player("Alex", 1210, "agreed")))
            .put(JSONObject().put("uuid", "u4").put("end_time", 1700000950).put("pgn", "1. e4 e5 *")
                .put("white", player("Alex", 1200, "")).put("black", player("Bo", 1250, ""))),
        ).toString()
        val games = OnlineGames.parseChessComMonth(month)
        assertEquals(listOf("777", "u1"), games.map { it.gameId })
        assertNull(games[0].whiteWon)
        assertEquals(false, games[0].playerIsWhite("ALEX"))
        assertEquals(true, games[1].whiteWon)
        assertEquals(1700000000000L, games[1].date)
        assertEquals(1250, games[1].blackRating)
        assertEquals("chess.com:u1", games[1].sourceId)
        assertEquals(7, games[1].moves.size)
        assertEquals(emptyList<ImportedGame>(), OnlineGames.parseChessComMonth("oops"))
        val archives = """{"archives":["https://api.chess.com/pub/player/alex/games/2026/11","https://elsewhere.example/x"]}"""
        assertEquals(listOf("https://api.chess.com/pub/player/alex/games/2026/11"), OnlineGames.parseChessComArchives(archives))
    }

    private val online = ImportedGame(OnlineSite.LICHESS, "abc", "Alex", "Bo", 1500, 1480, true, 1_700_000_000_000, listOf("e4", "e5", "Qh5", "Nc6", "Bc4", "Nf6??", "Qxf7#"))

    @Test fun anOnlineGameIsGraded() = runBlocking {
        val grader = GameImportGrader(SimpleEngine())
        val game = grader.grade(online, "alex")!!
        assertEquals("Bo", game.opponent)
        assertTrue(game.playerIsWhite)
        assertEquals(GameResult.WIN, game.result)
        assertTrue(game.isImported)
        assertTrue(game.isPlayersOwn)
        assertFalse(game.awaitsGrading)
        assertEquals("lichess:abc", game.sourceId)
        assertEquals(1480, game.opponentRating)
        assertEquals("Nf6", game.moves[5])
        assertEquals(listOf(1, 3, 5, 7), game.moments.map { it.ply })
        assertTrue(game.moments.all { it.byWhite })
        assertEquals(Grade.CHECKMATE, game.moments.last().grade)
        assertNotNull(game.accuracy)
        assertEquals(game, SavedGame.from(JSONObject(game.json().toString())))

        val asBlack = grader.grade(online, "Bo")!!
        assertEquals(GameResult.LOSS, asBlack.result)
        assertEquals("Alex", asBlack.opponent)
        assertEquals(1500, asBlack.opponentRating)
        assertEquals(listOf(2, 4, 6), asBlack.moments.map { it.ply })
        assertTrue(asBlack.moments.none { it.byWhite })

        assertNull(grader.grade(online, "nobody"))
        assertNull(grader.grade(online.copy(moves = listOf("e4", "Ke7")), "alex"))
        // A game kept without grades (one against a person) is graded in place.
        val bare = mateGame().copy(rival = null, moments = emptyList(), accuracy = null)
        assertTrue(bare.awaitsGrading)
        val read = grader.grade(bare)!!
        assertEquals(bare.id, read.id)
        assertEquals(true, read.graded)
        assertEquals(listOf(1, 3, 5, 7), read.moments.map { it.ply })
    }

    @Test fun theImporterBringsInOnlyNewGames() = runBlocking {
        val source = object : OnlineGameSource {
            override suspend fun recentGames(site: OnlineSite, username: String, count: Int) =
                listOf(online, online.copy(gameId = "def", date = online.date + 1000))
        }
        val missing = object : OnlineGameSource {
            override suspend fun recentGames(site: OnlineSite, username: String, count: Int): List<ImportedGame> =
                throw GameImportException.noSuchPlayer(site, username)
        }
        try {
            Vault.pose(emptyList())
            GameImporter.reset()
            GameImporter.run(OnlineSite.LICHESS, " Alex ", SimpleEngine(), null, source)
            assertEquals(GameImporter.Phase.Finished(2), GameImporter.phase)
            assertEquals(listOf("lichess:def", "lichess:abc"), Vault.games.map { it.sourceId })
            assertEquals(GameImporter.Account(OnlineSite.LICHESS, "Alex"), GameImporter.account)
            // Asked again, nothing is brought in twice.
            GameImporter.run(OnlineSite.LICHESS, "Alex", SimpleEngine(), null, source)
            assertEquals(GameImporter.Phase.Finished(0), GameImporter.phase)
            assertEquals(2, Vault.games.size)
            GameImporter.run(OnlineSite.LICHESS, "no good", SimpleEngine(), null, source)
            assertTrue((GameImporter.phase as GameImporter.Phase.Failed).message.contains("username"))
            GameImporter.run(OnlineSite.CHESS_COM, "Alex", SimpleEngine(), null, missing)
            assertEquals(GameImporter.Phase.Failed("Chess.com has no player called Alex."), GameImporter.phase)
        } finally {
            Vault.pose(null)
            GameImporter.reset()
        }
    }

    @Test fun theReelPicksTheStoryOfTheGame() {
        val reel = GameReel.make(mateGame())
        // The mistake, then the mate: a mate takes the best move's place, and nothing crossed sides in between.
        assertEquals(listOf(ReelKind.BLUNDER to 3, ReelKind.FINISH to 7), reel.highlights.map { it.kind to it.moment.ply })
        assertEquals("The Cub", reel.opponent)
        assertEquals(GameResult.WIN, reel.result)
        assertEquals("A win. Well played.", reel.endLine)
        assertEquals(4, reel.moveCount)
        assertEquals(3.2 + 2 * 6.5 + 4.0, reel.length, 1e-9)
    }

    @Test fun theReelKnowsItsScenes() {
        val reel = GameReel.make(mateGame())
        assertTrue(reel.scene(1.0) is ReelScene.Intro)
        val first = reel.scene(3.2 + 2.5) as ReelScene.Highlight
        assertEquals(0, first.index)
        assertEquals(2.5, first.time, 1e-9)
        assertTrue(first.time >= GameReel.MOVE_LANDS_AT)
        assertEquals(1, (reel.scene(3.2 + 6.5 + 1.0) as ReelScene.Highlight).index)
        val end = reel.scene(reel.length) as ReelScene.Outro
        assertEquals(1.0, end.progress, 1e-9)
    }

    @Test fun aTurningPointIsTheMoveThatCrossedSides() {
        val game = mateGame()
        // The bishop move now swings the game from losing to winning, and the mate is taken out.
        val moments = game.moments.filter { it.grade != Grade.CHECKMATE }.map { if (it.ply == 5) it.copy(grade = Grade.GOOD, before = -0.2, after = 0.4) else it }
        val reel = GameReel.make(game.copy(moments = moments, result = GameResult.DRAW))
        assertEquals(listOf(ReelKind.BLUNDER to 3, ReelKind.TURNING_POINT to 5), reel.highlights.map { it.kind to it.moment.ply })
        assertEquals("Honours even. A fair result.", reel.endLine)
    }

    @Test fun aQuietGameHasNoReel() {
        val game = mateGame()
        val quiet = game.copy(moments = game.moments.filter { it.grade == Grade.BEST || it.grade == Grade.GOOD })
        assertTrue(GameReel.make(quiet).highlights.isEmpty())
    }

    @Test fun aGameAgainstAPersonIsReadQuietly() = runBlocking {
        // Kept the moment it ended, with no grades.
        val bare = SavedGame.build(
            id = "people-x", date = 5_000L, opponent = "Sam", rival = null, playerIsWhite = true,
            result = GameResult.LOSS, accuracy = null, uci = mateUci.take(6), moments = emptyList(),
        )
        assertTrue(bare.awaitsGrading)
        assertEquals("Ready to replay", footText(bare))
        try {
            Vault.pose(listOf(bare, mateGame()))
            assertEquals(1, QuietGrader.run(SimpleEngine()))
            val read = Vault.game("people-x")!!
            assertEquals(true, read.graded)
            assertFalse(read.awaitsGrading)
            assertTrue(read.moments.all { it.byWhite })
            // The rival game was never waiting, and a second go finds nothing left.
            assertEquals(0, QuietGrader.run(SimpleEngine()))
        } finally {
            Vault.pose(null)
        }
    }
}
