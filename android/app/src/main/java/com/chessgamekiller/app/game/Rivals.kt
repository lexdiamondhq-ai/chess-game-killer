package com.chessgamekiller.app.game

import androidx.compose.ui.graphics.Color
import com.chessgamekiller.app.R

/** One needle on a rival's page: "Aggression", "Wild", most of the way along (iOS RivalCharacter.Dial). */
class RivalDial(val name: String, val word: String, val amount: Float)

/**
 * The six rivals, as on the iPhone (Views/Rivals.swift, RivalCharacter and MatchController.Level):
 * the same names, pictures, words and Stockfish settings, after Lichess's calibrated levels. The
 * Apprentice came in before a gentler Cub on 2026-12-06.
 */
enum class Rival(
    val title: String,
    val shortName: String,
    val elo: String,
    val blurb: String,
    val skill: Int,
    val depth: Int?,
    val thinkTimeMs: Int,
    /** The rival's bronze coin: its face on the iPhone's cards. */
    val portrait: Int,
    val hue: Color,
    /** The still from its welcome film, 9:16. */
    val still: Int,
    /** The film's name and one line on how it plays, as in the rivals' hall. */
    val film: String,
    val lore: String,
    /** Its strength, for your rating. */
    val strength: Int,
    /** "Club", "Expert": the level's own name, beside its rating on the game screen. */
    val levelName: String,
    /** The rival carved as a stone bust, for the Trophy Hall. */
    val bust: Int,
    /** Where a square crop starts down the still, so it sits on the rider's face. */
    val faceTop: Float = 0.07f,
) {
    APPRENTICE("The Apprentice", "Apprentice", "~600",
        "Still learning, and nervous about it. He runs from every fight, and leaves his pieces behind.",
        0, 1, 30, R.drawable.rival_600s_coin, Color(0xFFF0D6B4),
        R.drawable.rival_600s_card, "By lantern light", "Writes down every move. Runs before the fight begins.", 600,
        "First steps", R.drawable.rival_600s_bust, 0.2f),
    CUB("The Cub", "Cub", "~800",
        "Still learning the hunt. He grabs what he can reach, and forgets his own king.",
        2, 3, 50, R.drawable.rival_1000s_coin, Color(0xFFEBD3A0),
        R.drawable.rival_1000s_card, "Out of the birches", "Wears the fox. Still learning the hunt.", 800,
        "Beginner", R.drawable.rival_1000s_bust),
    HUNTER("The Hunter", "Hunter", "~1200",
        "Stalks with his knights and hides his king early. He loses the trail in a long game.",
        6, 5, 100, R.drawable.rival_1200s_coin, Color(0xFFE6C483),
        R.drawable.rival_1200s_card, "Out of the snow", "Wears the wolf. Knows the trail, then loses the scent.", 1200,
        "Casual", R.drawable.rival_1200s_bust),
    BERSERKER("The Berserker", "Berserker", "~1600",
        "All attack. He throws pawns and pieces at your king, and falls apart in the endgame.",
        10, 5, 200, R.drawable.rival_1600s_coin, Color(0xFFDDB46A),
        R.drawable.rival_1600s_card, "Through the storm", "Wears the bear. Charges in, then slips when it counts.", 1600,
        "Club", R.drawable.rival_1600s_bust),
    LIONHEART("The Lionheart", "Lionheart", "~2000",
        "Takes the middle and gives nothing away. He trades down, then squeezes.",
        14, 5, 300, R.drawable.rival_2000s_coin, Color(0xFFD6A24A),
        R.drawable.rival_2000s_card, "Down from the throne", "Wears the lion. Rules by the hammer, and never yields a square.", 2000,
        "Expert", R.drawable.rival_2000s_bust),
    ASHEN_KING("The Ashen King", "Ashen King", "unknown",
        "The masters' openings, then the machine's moves. He has no weakness to learn.",
        20, null, 1500, R.drawable.rival_masters_coin, Color(0xFFF2DCA8),
        R.drawable.rival_masters_card, "The storm throne", "Crowned in bone and ash. Plays the masters' moves, then the machine's.", 2500,
        "Grandmaster", R.drawable.rival_masters_bust, 0.2f),
    ;

    /** "1200", without the "~"; "Unknown" for the Ashen King, whose rating stays a mystery. */
    val eloPlain: String get() = if (elo == "unknown") "Unknown" else elo.removePrefix("~")
    /** "the Hunter", for the middle of a line. */
    val lowerName: String get() = "the " + title.removePrefix("The ")
    /** "Face the Hunter". */
    val faceLabel: String get() = "Face $lowerName"
    /** "Play the Hunter". */
    val playLabel: String get() = "Play $lowerName"
    /** "Rival 2 of 6". */
    val place: String get() = "Rival ${ordinal + 1} of ${entries.size}"
    /** "I" to "VI". */
    val numeral: String get() = listOf("I", "II", "III", "IV", "V", "VI")[ordinal]
    /** Undo, hints and the engine's lines: the Ashen King allows none of them. */
    val allowsHelp: Boolean get() = this != ASHEN_KING

    /** Aggression, Risk, Patience, Endgames, in that order on every page. */
    val dials: List<RivalDial> get() = when (this) {
        APPRENTICE -> dials("Shy" to 0.1f, "Careless" to 0.82f, "Short" to 0.14f, "Lost" to 0.06f)
        CUB -> dials("Eager" to 0.62f, "Careless" to 0.7f, "Short" to 0.22f, "Lost" to 0.12f)
        HUNTER -> dials("Steady" to 0.45f, "Careful" to 0.28f, "Long" to 0.66f, "Shaky" to 0.36f)
        BERSERKER -> dials("Wild" to 0.94f, "Reckless" to 0.86f, "None" to 0.1f, "Weak" to 0.24f)
        LIONHEART -> dials("Measured" to 0.5f, "Low" to 0.14f, "Deep" to 0.88f, "Strong" to 0.84f)
        ASHEN_KING -> dials("Exact" to 0.78f, "None" to 0.04f, "Endless" to 0.97f, "Perfect" to 0.99f)
    }

    /** Three things he does on the board, in plain words. */
    val habits: List<String> get() = when (this) {
        APPRENTICE -> listOf("Pulls his pieces back home", "Runs from a fight", "Never thinks to hide his king")
        CUB -> listOf("Takes anything he can reach", "Brings his queen out too early", "Forgets to hide his king")
        HUNTER -> listOf("Hunts with his knights", "Hides his king early, then waits", "Loses the trail in a long endgame")
        BERSERKER -> listOf("Throws his pawns at your king", "Gives up a piece to break in", "Falls apart if you survive to the endgame")
        LIONHEART -> listOf("Takes the middle and keeps it", "Never gives a piece away", "Trades down, then squeezes you in the endgame")
        ASHEN_KING -> listOf("Knows every opening the masters played", "Never gives you a second chance", "Plays the endgame like a machine")
    }

    companion object {
        private fun dials(a: Pair<String, Float>, r: Pair<String, Float>, p: Pair<String, Float>, e: Pair<String, Float>) = listOf(
            RivalDial("Aggression", a.first, a.second), RivalDial("Risk", r.first, r.second),
            RivalDial("Patience", p.first, p.second), RivalDial("Endgames", e.first, e.second),
        )

        /** The rating that opens a rival without beating the one before: its own. Never the Ashen King. */
        fun ratingThatOpens(rival: Rival): Int? = when (rival) {
            APPRENTICE, CUB, ASHEN_KING -> null
            else -> rival.strength
        }

        /**
         * Whether a free player may face [rival]: the Apprentice and the Cub always, the others once
         * the rival before is beaten or your best rating reached theirs (iOS RivalLadder.isOpen).
         */
        fun open(rival: Rival, beaten: Set<String>, bestRating: Int = 0): Boolean {
            ratingThatOpens(rival)?.let { if (bestRating >= it) return true }
            if (rival.ordinal <= CUB.ordinal) return true
            return entries[rival.ordinal - 1].name in beaten
        }

        /**
         * The rival up next: the first open one not yet beaten, counting from where the climb
         * started ([start], the welcome's pick: the rivals below it were passed over, not lost to),
         * never back to the Apprentice once anyone above him is beaten (iOS RivalLadder.current).
         */
        fun current(beaten: Set<String>, bestRating: Int = 0, allOpen: Boolean = false, start: Rival? = null): Rival {
            val open = entries.filter { allOpen || open(it, beaten, bestRating) }
            val climbed = entries.any { it != APPRENTICE && it.name in beaten }
            val unbeaten = open.filter { it.name !in beaten && !(it == APPRENTICE && climbed) }
            val from = start?.ordinal ?: 0
            return unbeaten.firstOrNull { it.ordinal >= from } ?: unbeaten.firstOrNull() ?: open.lastOrNull() ?: APPRENTICE
        }

        /** What opens a locked rival: "Beat the Hunter or reach 1600". */
        fun lockWords(rival: Rival): String {
            val before = entries.getOrNull(rival.ordinal - 1) ?: return ""
            val rating = ratingThatOpens(rival) ?: return "Beat ${before.lowerName}"
            return "Beat ${before.lowerName} or reach $rating"
        }
    }
}
