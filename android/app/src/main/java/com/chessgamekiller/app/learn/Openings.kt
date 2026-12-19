package com.chessgamekiller.app.learn

import com.chessgamekiller.app.SetAside
import com.chessgamekiller.app.readOrSetAside
import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.chessgamekiller.chess.Move
import com.chessgamekiller.chess.Position
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

/** A named opening line from lichess-org/chess-openings (CC0), as on the iPhone (OpeningLine). */
class OpeningLine(val eco: String, val name: String, val moves: List<String>) {
    val id: String get() = name + "|" + moves.joinToString(" ")
    /** "Sicilian Defense" for "Sicilian Defense: Najdorf Variation". */
    val family: String = name.substringBefore(':')
    val variation: String get() = if (':' in name) name.substringAfter(':').trim() else "Main line"
    /** The side that plays the last move of the line, which is usually the side that chose it. */
    val whiteNatural: Boolean get() = moves.size % 2 == 1
}

class OpeningFamily(val name: String, val lines: List<OpeningLine>) {
    /** "For White · 187 lines". */
    val caption: String get() {
        val side = lines.firstOrNull()?.let { if (it.whiteNatural) "For White" else "For Black" }
        val count = if (lines.size == 1) "1 line" else "${lines.size} lines"
        return if (side == null) count else "$side · $count"
    }
}

/** Chess notation for a run of moves, for lists: "1. e4 e5 2. Nf3". */
object Notation {
    /** The moves in words, from a position, up to [limit] of them. Stops at a move that can't be played. */
    fun sanLine(moves: List<String>, from: Position = Position.start(), limit: Int = Int.MAX_VALUE): List<String> {
        var p = from
        val out = ArrayList<String>()
        for (uci in moves.take(limit)) {
            val m = Move.fromUci(uci)?.let { p.normalize(it) }?.takeIf { p.isLegal(it) } ?: break
            out.add(p.san(m))
            p = p.play(m)
        }
        return out
    }

    /** "1. e4 e5 2. Nf3", for a line that starts with White's move. */
    fun numbered(sans: List<String>): String = sans.withIndex().joinToString(" ") { (i, san) -> if (i % 2 == 0) "${i / 2 + 1}. $san" else san }

    /** One move in words in a position, or null when it can't be played there. */
    fun san(uci: String, position: Position): String? =
        Move.fromUci(uci)?.let { position.normalize(it) }?.takeIf { position.isLegal(it) }?.let { position.san(it) }

    /** The position after a run of moves, or null when one can't be played. */
    fun after(moves: List<String>, from: Position = Position.start()): Position? {
        var p = from
        for (uci in moves) {
            val m = Move.fromUci(uci)?.let { p.normalize(it) }?.takeIf { p.isLegal(it) } ?: return null
            p = p.play(m)
        }
        return p
    }
}

/** Every named opening line that ships with the app (assets/openings.tsv, the iPhone's file). */
object Openings {
    var lines: List<OpeningLine> = emptyList()
        private set
    /** Opening families in alphabetical order, each with its lines shortest first. */
    var families: List<OpeningFamily> = emptyList()
        private set
    /** Where most players start: a few for White, and Black's main answers. */
    var popular: List<OpeningFamily> = emptyList()
        private set

    fun parse(text: String): List<OpeningLine> = text.lineSequence().drop(1).mapNotNull { line ->
        val fields = line.split('\t')
        if (fields.size < 3) return@mapNotNull null
        val moves = fields[2].split(' ').filter { it.isNotBlank() }
        if (moves.isEmpty()) null else OpeningLine(fields[0], fields[1], moves)
    }.toList()

    private fun sorted(list: List<OpeningLine>) = list.sortedWith(compareBy({ it.moves.size }, { it.name }))

    /** Sets the library from the file's text: the app from its assets, the tests from a few lines. */
    fun use(all: List<OpeningLine>) {
        lines = all
        families = all.groupBy { it.family }.map { OpeningFamily(it.key, sorted(it.value)) }.sortedBy { it.name }
        fun shelf(name: String, belongs: (OpeningLine) -> Boolean = { it.family == name }) = OpeningFamily(name, sorted(all.filter(belongs)))
        popular = listOf(
            shelf("Italian Game"),
            shelf("Ruy Lopez"),
            // Each holds every line filed under it, so the Queen's Gambit has its Declined and Accepted lines too.
            shelf("Queen's Gambit") { it.family.startsWith("Queen's Gambit") },
            shelf("London System") { "London System" in it.name && "Defensive" !in it.name },
            shelf("English Opening"),
            shelf("Sicilian Defense"),
            shelf("French Defense"),
            shelf("Caro-Kann Defense"),
            shelf("Queen's Gambit Declined"),
            shelf("Slav Defense") { it.family == "Slav Defense" || it.family.startsWith("Semi-Slav Defense") },
            shelf("King's Indian Defense"),
            shelf("Scandinavian Defense"),
        ).filter { it.lines.isNotEmpty() }
    }

    fun load(context: Context) {
        if (lines.isNotEmpty()) return
        use(runCatching { parse(context.assets.open("openings.tsv").bufferedReader().use { it.readText() }) }.getOrDefault(emptyList()))
    }

    fun line(id: String): OpeningLine? = lines.firstOrNull { it.id == id }

    /** A family by the name it is listed under: one of the popular shelves first, then the A to Z list. */
    fun family(name: String): OpeningFamily? = popular.firstOrNull { it.name == name } ?: families.firstOrNull { it.name == name }

    /** Families whose name, a line's name or an ECO code holds the words typed. */
    fun search(query: String): List<OpeningFamily> {
        val q = query.trim()
        if (q.isEmpty()) return emptyList()
        return families.filter { f -> f.name.contains(q, true) || f.lines.any { it.name.contains(q, true) || it.eco.contains(q, true) } }
    }
}

/** One opening line the player is learning, on a spaced-repetition schedule (the iPhone's RepertoireEntry). */
data class RepertoireEntry(
    val lineId: String, val name: String, val moves: List<String>,
    /** The side the player plays in this line. */
    val white: Boolean,
    /** Leitner box: 0 is new; each clean review moves it up. */
    val box: Int = 0,
    /** The day it is next due, as a day number. */
    val due: Long = LocalDate.now().toEpochDay(),
) {
    val id: String get() = lineId + "|" + if (white) "w" else "b"
}

/** The player's opening repertoire and when each line is next due (the iPhone's RepertoireStore). */
object Repertoire {
    /** Days until the next review, by box, as in the coach's mistake reviews. */
    val gaps = listOf(0, 1, 3, 7, 16, 35)

    private var prefs: SharedPreferences? = null
    var entries by mutableStateOf<List<RepertoireEntry>>(emptyList())
        private set

    fun load(context: Context) {
        if (prefs != null) return
        val p = context.getSharedPreferences("repertoire", Context.MODE_PRIVATE)
        prefs = p
        entries = p.readOrSetAside("entries", "[]") { text ->
            // A line that can't be read is left out; the whole list is kept aside first, so a save can't drop it for good.
            read(text).also { if (it.size < JSONArray(text).length()) SetAside.keep(p, "entries") }
        } ?: emptyList()
    }

    /** For the tests: a repertoire as given, kept nowhere. */
    fun pose(list: List<RepertoireEntry>) {
        prefs = null
        entries = list
    }

    fun read(json: String): List<RepertoireEntry> {
        val a = JSONArray(json)
        return (0 until a.length()).mapNotNull { i ->
            val o = a.optJSONObject(i) ?: return@mapNotNull null
            val moves = o.optJSONArray("moves")?.let { m -> (0 until m.length()).map { m.getString(it) } } ?: emptyList()
            val id = o.optString("lineID")
            if (id.isBlank() || moves.isEmpty()) null
            else RepertoireEntry(id, o.optString("name"), moves, o.optString("side", "w") != "b", o.optInt("box"), o.optLong("due", LocalDate.now().toEpochDay()))
        }
    }

    fun write(list: List<RepertoireEntry>): String = JSONArray().apply {
        for (e in list) put(
            JSONObject().put("lineID", e.lineId).put("name", e.name).put("moves", JSONArray(e.moves))
                .put("side", if (e.white) "w" else "b").put("box", e.box).put("due", e.due),
        )
    }.toString()

    private fun save() { prefs?.edit()?.putString("entries", write(entries))?.apply() }

    fun due(today: Long = LocalDate.now().toEpochDay()): List<RepertoireEntry> = entries.filter { it.due <= today }.sortedBy { it.due }

    fun contains(line: OpeningLine, white: Boolean): Boolean = entries.any { it.lineId == line.id && it.white == white }

    fun add(line: OpeningLine, white: Boolean, today: Long = LocalDate.now().toEpochDay()) {
        if (contains(line, white)) return
        entries = entries + RepertoireEntry(line.id, line.name, line.moves, white, due = today)
        save()
    }

    fun remove(entry: RepertoireEntry) {
        entries = entries.filter { it.id != entry.id }
        save()
    }

    /** A clean run moves the line up a box; any slip sends it back to the start, due tomorrow. */
    fun reviewed(entry: RepertoireEntry, clean: Boolean, today: Long = LocalDate.now().toEpochDay()) {
        val box = if (clean) minOf(entry.box + 1, gaps.size - 1) else 0
        val days = if (clean) gaps[box] else 1
        entries = entries.map { if (it.id == entry.id) it.copy(box = box, due = today + days) else it }
        save()
    }

    /** "today", "tomorrow", "in 3 days". */
    fun whenDue(due: Long, today: Long = LocalDate.now().toEpochDay()): String = when (val days = due - today) {
        in Long.MIN_VALUE..0 -> "today"
        1L -> "tomorrow"
        else -> "in $days days"
    }
}

/**
 * How people really continue from each named-opening position (the iPhone's OpeningStats),
 * counted from the Lichess databases: top games between players rated 2400+ (masters-stats.tsv)
 * and Lichess rated games in five rating bands (club-stats.tsv). It ships with the app.
 */
object OpeningStats {
    /** One move from a position and how it turned out. */
    class Played(val uci: String, val games: Int, val whiteWins: Int, val draws: Int) {
        val blackWins: Int get() = maxOf(0, games - whiteWins - draws)
        val whiteShare: Double get() = if (games == 0) 0.0 else whiteWins.toDouble() / games
        val drawShare: Double get() = if (games == 0) 0.0 else draws.toDouble() / games
        val blackShare: Double get() = if (games == 0) 0.0 else blackWins.toDouble() / games
        /** The score for the side that plays it, 0 to 1: wins plus half the draws. */
        fun score(white: Boolean): Double = (if (white) whiteShare else blackShare) + drawShare / 2
    }

    /** The moves from one position, most played first. */
    class Entry(val moves: List<Played>) {
        val total: Int get() = moves.sumOf { it.games }
        /** How often a move is played here, 0 to 1. */
        fun share(uci: String): Double = moves.firstOrNull { it.uci == uci }?.let { if (total > 0) it.games.toDouble() / total else 0.0 } ?: 0.0
    }

    /** Lichess rating bands, by the average of the two players. */
    val bandFloors = listOf(0, 1200, 1500, 1800, 2100)

    /** "under 1200", "1500–1800", "2100+". */
    fun bandRange(band: Int): String = when (band) {
        0 -> "under 1200"
        bandFloors.size - 1 -> "2100+"
        else -> "${bandFloors[band]}–${bandFloors[band + 1]}"
    }

    /** The band for a puzzle rating. Puzzle ratings run about 200 points above game ratings. */
    fun bandFor(puzzleRating: Int): Int = bandFloors.indexOfLast { puzzleRating - 200 >= it }.coerceAtLeast(0)

    @Volatile private var table: Map<String, List<Played>> = emptyMap()
    @Volatile var loaded = false
        private set

    /** Lines of "key<TAB>book<TAB>uci games white draws,...", after a header line. */
    fun parse(text: String): Map<String, List<Played>> {
        val out = HashMap<String, List<Played>>()
        for (line in text.lineSequence().drop(1)) {
            val fields = line.split('\t')
            if (fields.size != 3) continue
            val moves = fields[2].split(',').mapNotNull { cell ->
                val parts = cell.split(' ')
                val games = parts.getOrNull(1)?.toIntOrNull() ?: return@mapNotNull null
                val white = parts.getOrNull(2)?.toIntOrNull() ?: return@mapNotNull null
                val draws = parts.getOrNull(3)?.toIntOrNull() ?: return@mapNotNull null
                if (parts.size != 4 || games <= 0) null else Played(parts[0], games, white, draws)
            }
            if (moves.isNotEmpty()) out[fields[0] + "\t" + fields[1]] = moves
        }
        return out
    }

    fun use(parsed: Map<String, List<Played>>) { table = parsed; loaded = true }

    /** Reads both files. They are about a megabyte, so call it off the main thread. */
    fun load(context: Context) {
        if (loaded) return
        val all = HashMap<String, List<Played>>()
        for (name in listOf("masters-stats.tsv", "club-stats.tsv")) {
            runCatching { parse(context.assets.open(name).bufferedReader().use { it.readText() }) }.getOrNull()?.let { part ->
                for ((k, v) in part) all.putIfAbsent(k, v)
            }
        }
        use(all)
    }

    /** A position's key in the files: where the pieces stand and whose move it is. */
    fun key(fen: String): String = fen.split(' ').take(2).joinToString(" ")

    /** What a book's players play in a position ("m" for masters, or a band's number), or null when too few games reached it. */
    fun entry(fen: String, book: String): Entry? = table[key(fen) + "\t" + book]?.let { Entry(it) }
}
