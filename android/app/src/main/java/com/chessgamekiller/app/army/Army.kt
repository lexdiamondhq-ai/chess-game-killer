package com.chessgamekiller.app.army

import com.chessgamekiller.app.readOrSetAside
import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.chess.PlayedMove
import com.chessgamekiller.chess.Position
import com.chessgamekiller.chess.isWhitePiece
import org.json.JSONObject
import kotlin.math.roundToInt

/**
 * One of the sixteen pieces in your army, named by where it starts (iOS ArmySlot). The same piece
 * whether you take White or Black.
 */
enum class ArmySlot(val title: String, val kind: Char) {
    QUEENS_ROOK("Queenside Rook", 'R'), QUEENS_KNIGHT("Queenside Knight", 'N'), QUEENS_BISHOP("Queenside Bishop", 'B'),
    QUEEN("Queen", 'Q'), KING("King", 'K'),
    KINGS_BISHOP("Kingside Bishop", 'B'), KINGS_KNIGHT("Kingside Knight", 'N'), KINGS_ROOK("Kingside Rook", 'R'),
    A_PAWN("a-Pawn", 'P'), B_PAWN("b-Pawn", 'P'), C_PAWN("c-Pawn", 'P'), D_PAWN("d-Pawn", 'P'),
    E_PAWN("e-Pawn", 'P'), F_PAWN("f-Pawn", 'P'), G_PAWN("g-Pawn", 'P'), H_PAWN("h-Pawn", 'P');

    /** Column from a (0) to h (7). */
    val file: Int get() = ordinal % 8
    val isPawn: Boolean get() = ordinal >= 8

    /** The square this piece starts on. */
    fun square(white: Boolean): Int {
        val rank = if (white) (if (isPawn) 1 else 0) else (if (isPawn) 6 else 7)
        return rank * 8 + file
    }

    /** The piece's letter as the board draws it: upper case for White. */
    fun piece(white: Boolean): Char = if (white) kind else kind.lowercaseChar()

    companion object {
        fun startingOn(square: Int, white: Boolean): ArmySlot? = entries.firstOrNull { it.square(white) == square }
    }
}

/** How far a piece has come. Each rank adds to how it looks. */
enum class ArmyRank(val title: String, val threshold: Int, val reward: String) {
    RECRUIT("Recruit", 0, "Every piece starts here."),
    VETERAN("Veteran", 25, "Earns a name."),
    ELITE("Elite", 100, "Earns a battle scar."),
    LEGEND("Legend", 300, "Earns a gold name.");

    val next: ArmyRank? get() = entries.getOrNull(ordinal + 1)

    companion object {
        fun forXp(xp: Int): ArmyRank = entries.last { xp >= it.threshold }
    }
}

/** One piece's record across every game. */
data class PieceRecord(
    val name: String? = null,
    val games: Int = 0,
    val wins: Int = 0,
    /** Wins where this piece was still standing at the end. */
    val survivedWins: Int = 0,
    val captures: Int = 0,
    val captureValue: Int = 0,
    val mates: Int = 0,
    val promotions: Int = 0,
    val falls: Int = 0,
    val xp: Int = 0,
    /** Games where this piece was the Piece of the Match. */
    val honors: Int = 0,
) {
    val rank: ArmyRank get() = ArmyRank.forXp(xp)

    fun json(): JSONObject = JSONObject().put("name", name ?: JSONObject.NULL).put("games", games).put("wins", wins)
        .put("survivedWins", survivedWins).put("captures", captures).put("captureValue", captureValue).put("mates", mates)
        .put("promotions", promotions).put("falls", falls).put("xp", xp).put("honors", honors)

    companion object {
        fun from(o: JSONObject) = PieceRecord(
            if (o.isNull("name")) null else o.optString("name").takeIf { it.isNotBlank() },
            o.optInt("games"), o.optInt("wins"), o.optInt("survivedWins"), o.optInt("captures"), o.optInt("captureValue"),
            o.optInt("mates"), o.optInt("promotions"), o.optInt("falls"), o.optInt("xp"), o.optInt("honors"),
        )
    }
}

/** What one piece did in one game. */
class PieceGameStats {
    var moves = 0
    var captures = 0
    /** Pawns' worth of material it took (pawn 1, knight 3, ... queen 9). */
    var captureValue = 0
    /** What it took, in the order it took them (upper case letters). */
    val taken = mutableListOf<Char>()
    var fell = false
    var gaveMate = false
    var promoted = false
}

/**
 * Follows every piece of one game back to the square it started on (iOS PieceLedger), so each of
 * your pieces keeps its own record from game to game. It handles castling, en passant and
 * promotion by comparing the board before and after each move.
 */
class PieceLedger {
    /** Where each piece now on the board started: current square to starting square. */
    val origins = HashMap<Int, Int>().apply { for (sq in 0 until 64) if (sq < 16 || sq >= 48) put(sq, sq) }
    private val stats = HashMap<Int, PieceGameStats>()

    fun stats(start: Int): PieceGameStats = stats.getOrPut(start) { PieceGameStats() }

    fun record(before: Position, after: Position, endedInMate: Boolean) {
        val white = before.whiteToMove
        fun mine(c: Char) = c != '.' && isWhitePiece(c) == white
        fun theirs(c: Char) = c != '.' && isWhitePiece(c) != white
        val left = (0 until 64).filter { mine(before[it]) && after[it] != before[it] }.toMutableList()
        val arrived = (0 until 64).filter { mine(after[it]) && after[it] != before[it] }
        val fallen = (0 until 64).filter { theirs(before[it]) && after[it] != before[it] }

        // Pair each piece that arrived with the one that left: the same kind first, then a pawn for a promoted piece.
        class Moved(val start: Int, val to: Int, val promoted: Boolean)
        val moved = mutableListOf<Moved>()
        for (to in arrived) {
            val piece = after[to]
            var index = left.indexOfFirst { before[it] == piece }
            if (index < 0) index = left.indexOfFirst { before[it].uppercaseChar() == 'P' }
            if (index < 0) continue
            val from = left[index]
            val start = origins[from] ?: continue
            moved += Moved(start, to, before[from] != piece)
            left.removeAt(index)
        }
        // The piece that made the move: the king when castling.
        val main = moved.firstOrNull { after[it.to].uppercaseChar() == 'K' && moved.size > 1 } ?: moved.firstOrNull()

        for (sq in fallen) {
            val start = origins[sq] ?: continue
            stats(start).fell = true
            // Usually the piece that landed on its square; en passant lands next to it.
            val capturer = moved.firstOrNull { it.to == sq } ?: main ?: continue
            val kind = before[sq].uppercaseChar()
            stats(capturer.start).apply { captures += 1; captureValue += VALUES[kind] ?: 0; taken += kind }
        }
        for (sq in 0 until 64) if (before[sq] != '.' && after[sq] != before[sq]) origins.remove(sq)
        for (m in moved) {
            origins[m.to] = m.start
            if (m.promoted) stats(m.start).promoted = true
        }
        if (main != null) {
            stats(main.start).moves += 1
            if (endedInMate) stats(main.start).gaveMate = true
        }
    }

    companion object {
        val VALUES = mapOf('P' to 1, 'N' to 3, 'B' to 3, 'R' to 5, 'Q' to 9, 'K' to 0)

        /** The ledger of a whole game played from the usual start. */
        fun of(moves: List<PlayedMove>, endedInMate: Boolean): PieceLedger {
            val ledger = PieceLedger()
            var before = Position.start()
            moves.forEachIndexed { i, played ->
                ledger.record(before, played.after, endedInMate && i == moves.lastIndex)
                before = played.after
            }
            return ledger
        }
    }
}

/** Something worth telling you about a piece after a game: it reached a new rank. */
class ArmyNews(val slot: ArmySlot, val rank: ArmyRank, val name: String) {
    val label: String get() = rank.title.uppercase()
    val headline: String get() = when (rank) {
        ArmyRank.VETERAN -> "Your ${slot.title.lowercase()} earned a name: $name"
        ArmyRank.ELITE -> "$name earned a battle scar"
        ArmyRank.LEGEND -> "$name became a Legend"
        ArmyRank.RECRUIT -> name
    }
}

/** The piece that did the most in one game, and what it did. */
class MatchHero(val slot: ArmySlot, val name: String, val line: String, val xp: Int)

/**
 * Your army, as on the iPhone (Army/ArmyStore.swift): every piece's record, saved on this phone.
 * Only games against a rival count. Each piece earns experience for playing, winning, taking
 * material, promoting and giving mate, more against a stronger rival and half when Undo or a
 * hint helped; at 25 it earns a name, at 100 a battle scar, at 300 a gold name.
 */
object Army {
    private var prefs: SharedPreferences? = null

    var records by mutableStateOf<Map<ArmySlot, PieceRecord>>(emptyMap())
        private set
    /** The Piece of the Match of the last game recorded, and what that game earned the army. */
    var lastHero by mutableStateOf<MatchHero?>(null)
        private set
    var lastNews by mutableStateOf<List<ArmyNews>>(emptyList())
        private set
    /** The army's film has been watched: Home's Meet your army card goes. */
    var filmSeen by mutableStateOf(false)
        private set

    const val HERO_XP = 5

    val names = listOf(
        "Vesper", "Orion", "Halcyon", "Cipher", "Lumen", "Merlin", "Talon", "Zephyr",
        "Atlas", "Bastion", "Kestrel", "Sable", "Tempest", "Umbra", "Volt", "Zenith",
        "Aegis", "Cobalt", "Drake", "Eclipse", "Gambit", "Helix", "Iris", "Nova",
        "Raven", "Saber", "Comet", "Lyric", "Mako", "Quill", "Echo", "Flint",
    )

    fun load(context: Context) {
        if (prefs != null) return
        val p = context.getSharedPreferences("army", Context.MODE_PRIVATE)
        prefs = p
        filmSeen = p.getBoolean("filmSeen", false)
        records = p.readOrSetAside("records", "{}") { text ->
            val o = JSONObject(text)
            ArmySlot.entries.mapNotNull { slot -> o.optJSONObject(slot.name)?.let { slot to PieceRecord.from(it) } }.toMap()
        } ?: emptyMap()
    }

    /** For the tests: a clean army, kept in memory only. */
    fun pose(records: Map<ArmySlot, PieceRecord> = emptyMap(), filmSeen: Boolean = false) {
        prefs = null
        this.records = records
        this.filmSeen = filmSeen
        lastHero = null
        lastNews = emptyList()
    }

    private fun save() {
        val p = prefs ?: return
        val o = JSONObject()
        for ((slot, record) in records) o.put(slot.name, record.json())
        p.edit().putString("records", o.toString()).apply()
    }

    fun markFilmSeen() {
        filmSeen = true
        prefs?.edit()?.putBoolean("filmSeen", true)?.apply()
    }

    fun record(slot: ArmySlot): PieceRecord = records[slot] ?: PieceRecord()

    /** The piece's name, or "Your kingside knight" when it hasn't earned one. */
    fun displayName(slot: ArmySlot, capitalized: Boolean = true): String =
        record(slot).name ?: "${if (capitalized) "Your" else "your"} ${slot.title.lowercase()}"

    /** Games the army has fought together. */
    val gamesPlayed: Int get() = records.values.maxOfOrNull { it.games } ?: 0

    /** The piece with the most experience: the army's face. Null before any game. */
    val champion: ArmySlot? get() = ArmySlot.entries.filter { record(it).xp > 0 }.maxByOrNull { record(it).xp }

    /** How far the piece is toward its next rank, 0 to 1. */
    fun rankProgress(slot: ArmySlot): Float {
        val r = record(slot)
        val next = r.rank.next ?: return 1f
        val from = r.rank.threshold
        return ((r.xp - from).toFloat() / (next.threshold - from)).coerceIn(0f, 1f)
    }

    /** A few things the piece has done, the proudest first, for under its name. */
    fun deeds(slot: ArmySlot, limit: Int = 2): List<String> {
        val r = record(slot)
        val deeds = mutableListOf<String>()
        if (r.mates > 0) deeds += if (r.mates == 1) "Gave checkmate once" else "${r.mates} checkmates"
        if (r.captures > 0) deeds += if (r.captures == 1) "Took 1 piece" else "Took ${r.captures} pieces"
        if (r.survivedWins > 0) deeds += if (r.survivedWins == 1) "1 win standing" else "${r.survivedWins} wins standing"
        if (r.promotions > 0) deeds += if (r.promotions == 1) "Promoted once" else "Promoted ${r.promotions} times"
        if (r.honors > 0) deeds += if (r.honors == 1) "Piece of the Match once" else "Piece of the Match ${r.honors} times"
        if (deeds.isEmpty()) deeds += if (r.games == 1) "1 game played" else "${r.games} games played"
        return deeds.take(limit)
    }

    /** Today's quest: the piece nearest its next rank, and how far it has to go. */
    fun quest(): Pair<ArmySlot, String>? {
        if (gamesPlayed == 0) return null
        val best = ArmySlot.entries.mapNotNull { slot ->
            val r = record(slot)
            val next = r.rank.next ?: return@mapNotNull null
            if (r.games == 0) null else Triple(slot, next, next.threshold - r.xp)
        }.minWithOrNull(compareBy({ it.third }, { -record(it.first).xp })) ?: return null
        val (slot, next, left) = best
        return slot to "${displayName(slot)} is ${left.coerceAtLeast(1)} XP from ${next.title}. Win with ${record(slot).name ?: "it"} standing."
    }

    /** How much a game against this rival is worth to the army. */
    fun multiplier(rival: Rival): Double = when (rival) {
        Rival.APPRENTICE -> 0.75; Rival.CUB -> 1.0; Rival.HUNTER -> 1.25
        Rival.BERSERKER -> 1.5; Rival.LIONHEART -> 2.0; Rival.ASHEN_KING -> 3.0
    }

    /** Experience for one game: a little for playing, more for winning, taking material, promoting and giving mate. */
    fun baseXp(game: PieceGameStats, won: Boolean?, survived: Boolean): Int {
        var xp = 1
        if (won == true) xp += 3 + (if (survived) 2 else 0)
        xp += game.captureValue * 2
        if (game.promoted) xp += 10
        if (game.gaveMate) xp += 20
        return xp
    }

    private fun heroSlot(ledger: PieceLedger, white: Boolean): ArmySlot? {
        val best = ArmySlot.entries.map { slot ->
            val g = ledger.stats(slot.square(white))
            Triple(slot, g.captureValue * 2 + (if (g.promoted) 10 else 0) + (if (g.gaveMate) 20 else 0), g.moves)
        }.maxWithOrNull(compareBy({ it.second }, { it.third })) ?: return null
        return if (best.second > 0) best.first else null
    }

    private fun heroLine(name: String, stats: PieceGameStats, rival: Rival): String {
        if (stats.gaveMate) return "$name delivered checkmate."
        if (stats.promoted) return "$name marched all the way and promoted."
        val biggest = stats.taken.maxByOrNull { PieceLedger.VALUES[it] ?: 0 } ?: 'P'
        val word = mapOf('P' to "pawn", 'N' to "knight", 'B' to "bishop", 'R' to "rook", 'Q' to "queen", 'K' to "king")[biggest]
        val others = stats.taken.size - 1
        return "$name took ${rival.lowerName}'s $word${if (others > 0) " and $others more" else ""}."
    }

    private fun freshName(slot: ArmySlot, taken: Set<String>): String {
        val start = slot.ordinal * 2
        for (step in names.indices) {
            val name = names[(start + step * 5) % names.size]
            if (name !in taken) return name
        }
        return slot.title
    }

    /**
     * A finished game against a rival: every piece's share. [won] is null for a draw. [assisted]
     * means Undo or a hint helped, so the game is worth half.
     */
    fun recordGame(moves: List<PlayedMove>, playWhite: Boolean, won: Boolean?, endedInMate: Boolean, rival: Rival, assisted: Boolean): List<ArmyNews> {
        val ledger = PieceLedger.of(moves, endedInMate)
        val standing = ledger.origins.values.toSet()
        val hero = heroSlot(ledger, playWhite)
        val scale = { xp: Int -> maxOf(1, (xp * multiplier(rival) * (if (assisted) 0.5 else 1.0)).roundToInt()) }
        val news = mutableListOf<ArmyNews>()
        val next = records.toMutableMap()
        for (slot in ArmySlot.entries) {
            val start = slot.square(playWhite)
            val game = ledger.stats(start)
            var r = next[slot] ?: PieceRecord()
            val before = r.rank
            val survived = start in standing
            var earned = baseXp(game, won, survived)
            if (slot == hero) earned += HERO_XP
            r = r.copy(
                games = r.games + 1,
                wins = r.wins + (if (won == true) 1 else 0),
                survivedWins = r.survivedWins + (if (won == true && survived) 1 else 0),
                xp = r.xp + scale(earned),
                captures = r.captures + game.captures,
                captureValue = r.captureValue + game.captureValue,
                mates = r.mates + (if (game.gaveMate) 1 else 0),
                promotions = r.promotions + (if (game.promoted) 1 else 0),
                falls = r.falls + (if (game.fell) 1 else 0),
                honors = r.honors + (if (slot == hero) 1 else 0),
            )
            if (r.rank >= ArmyRank.VETERAN && r.name == null) r = r.copy(name = freshName(slot, next.values.mapNotNull { it.name }.toSet()))
            next[slot] = r
            if (r.rank > before) r.name?.let { news += ArmyNews(slot, r.rank, it) }
        }
        records = next
        lastHero = hero?.let { slot ->
            val name = displayName(slot)
            MatchHero(slot, name, heroLine(name, ledger.stats(slot.square(playWhite)), rival), scale(HERO_XP))
        }
        lastNews = news.sortedByDescending { it.rank.ordinal }
        save()
        return lastNews
    }

    /** Retire the whole army: every record and name goes, and sixteen recruits take their places. */
    fun retireAll() {
        records = emptyMap()
        lastHero = null
        lastNews = emptyList()
        save()
    }

    fun rename(slot: ArmySlot, name: String) {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return
        records = records + (slot to record(slot).copy(name = trimmed.take(20)))
        save()
    }
}
