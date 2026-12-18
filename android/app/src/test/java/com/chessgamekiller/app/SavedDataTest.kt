package com.chessgamekiller.app

import com.chessgamekiller.app.game.Grade
import com.chessgamekiller.app.game.KeptGames
import com.chessgamekiller.app.games.GameResult
import com.chessgamekiller.app.games.Vault
import com.chessgamekiller.app.online.Online
import org.json.JSONArray
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File
import java.nio.file.Files

/**
 * What the phone has saved survives an update: a game written by another build still loads, one
 * broken game doesn't cost the others, and nothing this build couldn't read is written over.
 */
class SavedDataTest {
    private lateinit var folder: File

    @Before fun makeFolder() { folder = Files.createTempDirectory("saved").toFile() }
    @After fun removeFolder() { folder.deleteRecursively() }

    private val start = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
    private val afterE4 = "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1"
    private val afterE5 = "rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2"

    /** A game with only what a game had from the start: no bestLine, rewritten, source or graded. */
    private fun early(id: String): JSONObject = JSONObject()
        .put("id", id).put("date", 1_700_000_000_000L).put("opponent", "The Cub").put("rival", "CUB")
        .put("playerIsWhite", true).put("result", "WIN").put("accuracy", 88)
        .put("positions", JSONArray(listOf(start, afterE4, afterE5))).put("moves", JSONArray(listOf("e4", "e5")))
        .put("moments", JSONArray().put(
            JSONObject().put("ply", 1).put("grade", "BEST").put("san", "e4").put("uci", "e2e4")
                .put("fenBefore", start).put("fenAfter", afterE4),
        ))

    private val day = 1_797_626_580_000L // 2026-12-18 20:43:00 UTC

    // Games from other builds

    @Test fun gamesFromAnEarlyBuildAllLoad() {
        val file = File(folder, "games.json")
        file.writeText(JSONArray().put(early("a")).put(early("b")).toString())
        val games = Vault.read(file)
        assertEquals(listOf("a", "b"), games.map { it.id })
        val game = games.first()
        assertEquals(GameResult.WIN, game.result)
        assertEquals(88, game.accuracy)
        assertEquals(emptySet<Int>(), game.rewritten)
        assertNull(game.source)
        assertNull(game.graded)
        assertEquals(1, game.moments.size)
        assertTrue("White was to move in the position before", game.moments[0].byWhite)
        assertEquals(emptyList<String>(), game.moments[0].bestLine)
        assertEquals(0.0, game.moments[0].after, 0.0)
        assertTrue("Everything read: nothing to keep aside", SetAside.asides(file).isEmpty())
    }

    @Test fun aGameFromANewerBuildStillLoads() {
        val newer = early("n").put("result", "ABANDONED").put("tags", JSONArray(listOf("sharp")))
        newer.getJSONArray("moments").getJSONObject(0).put("grade", "BRILLIANT").put("nodes", 123)
        val games = Vault.parse(JSONArray().put(newer).toString())
        assertEquals(1, games.size)
        assertEquals("A result this build doesn't know counts for nothing", GameResult.UNFINISHED, games[0].result)
        assertEquals(Grade.GOOD, games[0].moments[0].grade)
    }

    // A game that can't be read

    @Test fun oneBrokenGameKeepsTheOthersAndTheWholeFileIsCopiedAside() {
        val file = File(folder, "games.json")
        val broken = early("broken").also { it.remove("moves") }
        val original = JSONArray().put(early("a")).put(broken).put(early("c")).toString()
        file.writeText(original)

        val games = Vault.read(file)
        assertEquals(listOf("a", "c"), games.map { it.id })
        val asides = SetAside.asides(file)
        assertEquals(1, asides.size)
        assertTrue(asides[0].name, asides[0].name.startsWith("games.unreadable-") && asides[0].name.endsWith(".json"))
        assertEquals(original, asides[0].readText())
        assertEquals("The games file itself is left as it was", original, file.readText())

        // Opening the app again without a save in between keeps no second copy.
        Vault.read(file)
        assertEquals(1, SetAside.asides(file).size)

        // The next save writes the shorter list, and the copy still holds all three.
        file.writeText(JSONArray(games.map { it.json() }).toString())
        assertEquals(2, Vault.read(file).size)
        assertEquals(1, SetAside.asides(file).size)
        assertEquals(original, asides[0].readText())
    }

    @Test fun oneBrokenMoveKeepsTheGameAndTheFileIsCopiedAside() {
        val file = File(folder, "games.json")
        val game = early("a")
        game.getJSONArray("moments").put(JSONObject().put("ply", 2).put("san", "e5"))
        val original = JSONArray().put(game).toString()
        file.writeText(original)
        val games = Vault.read(file)
        assertEquals(1, games.size)
        assertEquals(1, games[0].moments.size)
        assertEquals(1, Vault.skipped(original, games))
        assertEquals(listOf(original), SetAside.asides(file).map { it.readText() })
    }

    // A file that can't be read

    @Test fun aBrokenFileIsMovedAsideAndNeverWrittenOver() {
        val file = File(folder, "games.json")
        file.writeText("not the games")
        assertEquals(emptyList<Any>(), Vault.read(file))
        assertFalse(file.exists())
        assertEquals(listOf("not the games"), SetAside.asides(file).map { it.readText() })

        // The next save starts a fresh file, and a second broken file is kept beside the first.
        file.writeText(JSONArray().put(early("a")).toString())
        assertEquals(1, Vault.read(file).size)
        file.writeText("{\"games\":\"in a shape from the future\"}")
        assertEquals(emptyList<Any>(), Vault.read(file))
        assertEquals(
            setOf("not the games", "{\"games\":\"in a shape from the future\"}"),
            SetAside.asides(file).map { it.readText() }.toSet(),
        )
    }

    @Test fun noFileReadsAsNoGamesAndLeavesNothingBehind() {
        val file = File(folder, "games.json")
        assertEquals(emptyList<Any>(), Vault.read(file))
        assertEquals(emptySet<String>(), Vault.readStarred(File(folder, "games.saved.json")))
        assertEquals(emptyList<String>(), folder.list()?.toList())
    }

    @Test fun theSavedForAnalysisListIsSetAsideWhenItCantBeRead() {
        val file = File(folder, "games.saved.json")
        file.writeText("[\"a\",\"b\"]")
        assertEquals(setOf("a", "b"), Vault.readStarred(file))
        file.writeText("oops")
        assertEquals(emptySet<String>(), Vault.readStarred(file))
        assertFalse(file.exists())
        assertEquals(listOf("oops"), SetAside.asides(file).map { it.readText() })
    }

    // Files and saved text kept aside

    @Test fun everyFileSetAsideKeepsItsOwnName() {
        val file = File(folder, "games.json")
        file.writeText("first")
        assertEquals("games.unreadable-20261218-204300.json", SetAside.move(file, day)?.name)
        file.writeText("second")
        assertEquals("games.unreadable-20261218-204300-2.json", SetAside.move(file, day)?.name)
        file.writeText("third")
        assertEquals("games.unreadable-20261219-204300.json", SetAside.copy(file, day + 86_400_000)?.name)
        assertEquals("The same bytes are never kept twice", "games.unreadable-20261219-204300.json", SetAside.copy(file, day + 90_000_000)?.name)
        assertEquals(3, SetAside.asides(file).size)
        assertTrue(file.exists())
    }

    @Test fun savedTextIsKeptUnderADatedKeyOnce() {
        val kept = mutableMapOf<String, Any?>("state" to "broken", "other" to 3)
        val first = SetAside.keyFor(kept, "state", "broken", day)
        assertEquals("state.unreadable-20261218-204300", first)
        kept[first!!] = "broken"
        assertNull("Already kept: no second copy", SetAside.keyFor(kept, "state", "broken", day + 5_000))
        assertEquals("state.unreadable-20261218-204300-2", SetAside.keyFor(kept, "state", "broken again", day))
        assertEquals("records.unreadable-20261218-204300", SetAside.keyFor(kept, "records", "broken", day))
    }

    // The smaller lists

    @Test fun aKeptGameThatCantBeReadIsCounted() {
        val good = JSONObject().put("id", "g").put("rival", "CUB").put("playWhite", true).put("uci", JSONArray(listOf("e2e4")))
        val text = JSONArray().put(good).put(JSONObject().put("id", "from a newer build")).toString()
        assertEquals(1, KeptGames.read(text).size)
        assertEquals(2, KeptGames.entries(text))
        assertTrue("Text that isn't a list holds more than was read", KeptGames.entries("not json") > KeptGames.read("not json").size)
    }

    @Test fun oneFriendGameThatCantBeReadKeepsTheOthers() {
        val good = JSONObject().put("code", "ABCD").put("seat", "white").put("token", "t")
        val text = JSONArray().put(good).put(JSONObject().put("code", "EFGH")).toString()
        assertEquals(listOf("ABCD"), Online.readGames(text).map { it.code })
    }
}
