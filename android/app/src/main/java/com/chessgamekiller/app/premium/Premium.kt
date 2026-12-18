package com.chessgamekiller.app.premium

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.chessgamekiller.app.Progress
import com.chessgamekiller.app.game.Rival
import com.chessgamekiller.app.show.UnderTest
import org.json.JSONArray
import org.json.JSONObject
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.TemporalAdjusters

/** How many uses, and over how long. */
data class Allowance(val uses: Int, val period: Period) {
    enum class Period { DAY, WEEK }

    companion object {
        fun perDay(uses: Int) = Allowance(uses, Period.DAY)
        fun perWeek(uses: Int) = Allowance(uses, Period.WEEK)
    }
}

/**
 * What Premium adds on Android, with the iPhone's own rules (Premium/PremiumFeature.swift) for
 * the parts Android has. The free app keeps the whole game; Premium opens everything at once.
 *
 * Two kinds: counted ones, which free players can use a few times a day or week ([free] is
 * set), and locked ones, which only Premium opens ([free] is null). A feature that costs money
 * each time keeps Premium's fair-use guard ([premium]), far above normal play.
 */
enum class PremiumFeature(val free: Allowance?, val premium: Allowance?, val title: String, val limitLine: String, val premiumLimitLine: String? = null) {
    TALK(
        Allowance.perWeek(3), Allowance.perDay(50), "Talk It Through",
        "That's your 3 free talks this week. Premium gives you up to 50 talks a day.",
        "That's a lot of talking for one day: Leo needs a rest. He's back tomorrow.",
    ),
    SCAN(
        Allowance.perWeek(3), Allowance.perDay(30), "Photo scans",
        "That's your 3 free photo scans this week. Premium scans up to 30 a day. Setting up by hand is always free.",
        "That's a lot of scans for one day. More tomorrow, and setting up by hand is always free.",
    ),
    PUZZLE(
        Allowance.perDay(15), null, "Rated puzzles",
        "That's today's 15 free puzzles. More tomorrow, or unlimited with Premium.",
    ),
    LESSONS(null, null, "Every lesson", "The first 5 lessons are free. Premium opens all 15, and every new pack."),
    RIVALS(null, null, "Every rival", "Beat each rival to meet the next. Premium opens all six from day one."),
    // The training rooms, with the iPhone's own lines.
    PUZZLE_RUSH(Allowance.perDay(1), null, "Puzzle Rush", "That's today's free Puzzle Rush. Premium rushes as often as you like."),
    OPENING_DRILL(Allowance.perDay(1), null, "Opening drills", "That's today's free opening drill. Premium drills all 3,865 openings."),
    CALCULATION_DRILL(Allowance.perDay(1), null, "Calculation drills", "That's today's free See ahead. Premium has no limit."),
    PUZZLE_CYCLES(null, null, "Puzzle Cycles", "Cycles, the Woodpecker method, comes with Premium."),
    PUZZLE_REVIEW(null, null, "Puzzle Review", "Your review queue of missed puzzles comes with Premium."),
    TRAINING_ROOMS(null, null, "Every training room", "Candidate moves and Guess the Move come with Premium."),
    ALL_OPENINGS(null, null, "Every opening", "The popular openings are free. Premium opens all 3,865 named lines and search."),
    MASTER_GAMES(null, null, "Master games", "Browsing master games, and how players at your level answer, come with Premium."),
    // Your games, with the iPhone's own lines.
    FULL_REWIND(Allowance.perDay(1), null, "Full Rewind", "Today's free full Rewind is used. The line and key moments stay free for every game."),
    DEEP_REVIEW(
        null, Allowance.perDay(20), "Deep reviews",
        "The line and key moments are free for every game. With Premium your coach talks you through the whole game, up to 20 games a day.",
        "That's a lot of reviews for one day: your coach needs a rest. More tomorrow, and the ones you've heard are yours to hear again.",
    ),
    ;

    val isLocked: Boolean get() = free == null
}

/** Where the counts are kept: the phone's settings, or a plain map in the tests. */
interface Counts {
    fun read(key: String): String?
    fun write(key: String, value: String?)
}

class MapCounts : Counts {
    private val map = HashMap<String, String>()
    override fun read(key: String) = map[key]
    override fun write(key: String, value: String?) { if (value == null) map.remove(key) else map[key] = value }
}

private class PrefCounts(val prefs: SharedPreferences) : Counts {
    override fun read(key: String): String? = prefs.getString(key, null)
    override fun write(key: String, value: String?) { prefs.edit().apply { if (value == null) remove(key) else putString(key, value) }.apply() }
}

/**
 * Counts uses of the counted features, per day or per week, on this phone (the iPhone's
 * AllowanceLedger). A new day or week starts the count again. A use can carry a key: the same
 * key again in the same period is free.
 */
class AllowanceLedger(private val counts: Counts) {
    private data class Entry(val start: Long, val count: Int, val keys: List<String>)

    /** The first day of the period that holds [day]; weeks start on Monday. */
    fun periodStart(period: Allowance.Period, day: LocalDate): Long = when (period) {
        Allowance.Period.DAY -> day.toEpochDay()
        Allowance.Period.WEEK -> day.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY)).toEpochDay()
    }

    private fun current(feature: PremiumFeature, allowance: Allowance, day: LocalDate): Entry {
        val start = periodStart(allowance.period, day)
        val saved = counts.read(KEY + feature.name)?.let { text ->
            runCatching {
                val o = JSONObject(text)
                val k = o.optJSONArray("keys") ?: JSONArray()
                Entry(o.getLong("start"), o.getInt("count"), (0 until k.length()).map { k.getString(it) })
            }.getOrNull()
        }
        return saved?.takeIf { it.start == start } ?: Entry(start, 0, emptyList())
    }

    private fun save(feature: PremiumFeature, e: Entry) {
        counts.write(KEY + feature.name, JSONObject().put("start", e.start).put("count", e.count).put("keys", JSONArray(e.keys)).toString())
    }

    fun used(feature: PremiumFeature, allowance: Allowance, day: LocalDate = LocalDate.now()): Int = current(feature, allowance, day).count

    fun remaining(feature: PremiumFeature, allowance: Allowance, day: LocalDate = LocalDate.now()): Int =
        (allowance.uses - used(feature, allowance, day)).coerceAtLeast(0)

    fun alreadyUsed(feature: PremiumFeature, key: String, allowance: Allowance, day: LocalDate = LocalDate.now()): Boolean =
        key in current(feature, allowance, day).keys

    /** Takes one use if there is one left. False when the allowance is spent. */
    fun take(feature: PremiumFeature, key: String? = null, allowance: Allowance, day: LocalDate = LocalDate.now()): Boolean {
        val e = current(feature, allowance, day)
        if (key != null && key in e.keys) return true
        if (e.count >= allowance.uses) return false
        save(feature, e.copy(count = e.count + 1, keys = if (key != null) e.keys + key else e.keys))
        return true
    }

    /** Hands back a use whose request never came through (no connection, a busy server). */
    fun giveBack(feature: PremiumFeature, key: String? = null, allowance: Allowance, day: LocalDate = LocalDate.now()) {
        val e = current(feature, allowance, day)
        if (e.count <= 0) return
        save(feature, e.copy(count = e.count - 1, keys = if (key != null) e.keys - key else e.keys))
    }

    fun reset() { PremiumFeature.entries.forEach { counts.write(KEY + it.name, null) } }

    companion object { const val KEY = "premium.allowance." }
}

/**
 * Whether the player has Premium, and the free allowances (the iPhone's Premium.swift). Gates
 * call [use] for a counted feature (it takes one use, or says the allowance is spent) and
 * [opens] for a locked one. When either says no, the screen calls [offer] and the Premium page
 * comes up. Buying goes through Google Play ([PlayStore]).
 */
object Premium {
    private var prefs: SharedPreferences? = null
    var ledger = AllowanceLedger(MapCounts())
        private set

    /** Remembered, so the app knows straight away at launch; Google Play confirms it a moment later. */
    var isPremium by mutableStateOf(false)
        private set
    /** Everything open and uncounted: the tap tests, which play far more than a free day allows. */
    var unlimited by mutableStateOf(false)
        private set
    /** Goes up with every use, so a screen showing what's left redraws. */
    var uses by mutableIntStateOf(0)
        private set
    /** The Premium page is up, and what brought it there (null: the player opened it themselves). */
    var offering by mutableStateOf(false)
        private set
    var offeredFor by mutableStateOf<PremiumFeature?>(null)
        private set

    fun load(context: Context) {
        if (prefs != null) return
        val p = context.getSharedPreferences("premium", Context.MODE_PRIVATE)
        prefs = p
        ledger = AllowanceLedger(PrefCounts(p))
        isPremium = p.getBoolean("active", false)
        unlimited = UnderTest.on
    }

    /** Google Play's word on the subscription. */
    fun setActive(active: Boolean) {
        if (isPremium == active) return
        isPremium = active
        prefs?.edit()?.putBoolean("active", active)?.apply()
    }

    /** For the tests only: stand as a free player (false) or a Premium one (true); null is everything open. Nothing is saved. */
    fun pose(premium: Boolean?, counts: Counts? = null) {
        unlimited = premium == null
        isPremium = premium ?: false
        if (counts != null) ledger = AllowanceLedger(counts)
    }

    /** Brings the Premium page up. */
    fun offer(feature: PremiumFeature? = null) { offeredFor = feature; offering = true }
    fun closeOffer() { offering = false; offeredFor = null }

    /** The allowance that applies to this player now. Null: unlimited. */
    fun allowance(feature: PremiumFeature): Allowance? = if (unlimited) null else if (isPremium) feature.premium else feature.free

    /** Whether a locked feature is open. */
    fun opens(feature: PremiumFeature): Boolean = unlimited || isPremium || !feature.isLocked

    /** Uses left now. Null: unlimited. Zero for a locked feature without Premium. */
    fun remaining(feature: PremiumFeature): Int? {
        @Suppress("UNUSED_VARIABLE") val redraw = uses
        if (feature.isLocked && !opens(feature)) return 0
        val allowance = allowance(feature) ?: return null
        return ledger.remaining(feature, allowance)
    }

    /** Whether a counted feature can be used now, without taking a use. */
    fun canUse(feature: PremiumFeature, key: String? = null): Boolean {
        @Suppress("UNUSED_VARIABLE") val redraw = uses
        if (feature.isLocked && !opens(feature)) return false
        val allowance = allowance(feature) ?: return true
        if (key != null && ledger.alreadyUsed(feature, key, allowance)) return true
        return ledger.remaining(feature, allowance) > 0
    }

    /** Takes one use of a counted feature. False when it's spent: show the offer instead. */
    fun use(feature: PremiumFeature, key: String? = null): Boolean {
        if (feature.isLocked && !opens(feature)) return false
        val allowance = allowance(feature) ?: return true
        val took = ledger.take(feature, key, allowance)
        if (took) uses += 1
        return took
    }

    /** Gives back a use whose request failed, so a dropped connection never costs a free try. */
    fun giveBack(feature: PremiumFeature, key: String? = null) {
        val allowance = allowance(feature) ?: return
        ledger.giveBack(feature, key, allowance)
        uses += 1
    }

    /** Where this feature stops for this player: the free limit, or Premium's own daily cap (never a sales pitch). */
    fun limitLine(feature: PremiumFeature): String =
        if (isPremium) feature.premiumLimitLine ?: feature.limitLine else feature.limitLine

    // MARK: What is free

    /** Free players watch the course's first five lessons, in the order the course teaches them. */
    const val FREE_LESSONS = 5

    fun lessonOpen(courseOrder: List<String>, id: String): Boolean =
        opens(PremiumFeature.LESSONS) || id in courseOrder.take(FREE_LESSONS)

    /**
     * Free players climb the rivals in order: the Apprentice and the Cub are always open, and each
     * rival above opens once the one before is beaten or your rating reaches theirs.
     */
    fun rivalOpen(rival: Rival, beaten: Set<String> = Progress.beaten, bestRating: Int = Progress.bestRating): Boolean =
        opens(PremiumFeature.RIVALS) || Rival.open(rival, beaten, bestRating)
}

/**
 * A free trial's length in the store's own words, from the days Google Play reports: whole weeks
 * read as weeks ("1 week", as the product page says), anything else as days ("3 days").
 */
fun trialSpan(days: Int): String = when {
    days > 0 && days % 7 == 0 -> (days / 7).let { if (it == 1) "1 week" else "$it weeks" }
    days == 1 -> "1 day"
    else -> "$days days"
}

/** The same before "free trial": "1-week", "3-day". */
fun trialAdjective(days: Int): String = if (days > 0 && days % 7 == 0) "${days / 7}-week" else "$days-day"
