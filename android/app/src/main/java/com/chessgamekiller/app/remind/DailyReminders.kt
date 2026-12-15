package com.chessgamekiller.app.remind

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.chessgamekiller.app.MainActivity
import com.chessgamekiller.app.R
import com.chessgamekiller.app.army.Army
import com.chessgamekiller.app.games.Vault
import com.chessgamekiller.app.learn.Library
import com.chessgamekiller.app.learn.Training
import com.chessgamekiller.app.online.Alerts
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId

// Reminders from your army (Daily/DailyReminders.swift): at most one a day, at the hour you
// usually play, only on a day not done yet. They are planned ahead on this phone for the next
// three days and planned again whenever the app is opened. So once three in a row go unanswered,
// nothing more comes until the app is opened again. Nothing goes through a server.

/** What the reminders can talk about, gathered from the army, the games and Today's Move. */
data class ReminderFacts(
    val doneToday: Boolean = false,
    /** The army's best piece, by name ("Seraphine") or title ("Your queen"), and its kind ("queen"). */
    val hero: String? = null,
    val heroKind: String? = null,
    /** Days since the last game, if there was one. */
    val daysSinceGame: Int? = null,
    /** Today's Move, as a chess column says it: "White to play and mate in two." */
    val puzzleHeadline: String? = null,
)

/** One reminder, as it will show. */
data class PlannedReminder(val at: LocalDateTime, val title: String, val body: String)

object DailyReminders {
    /** Days planned ahead. Three unanswered and they stop until the app is opened. */
    const val DAYS_AHEAD = 3
    /** Early evening, until there is something to go on. */
    const val DEFAULT_HOUR = 19
    const val CHANNEL = "daily"
    private const val HOURS_KEPT = 9

    // MARK: Planning

    /**
     * The reminders for the next days at [hour]: none today once the day is done (or the hour
     * has passed), then one a day. Each day says something different.
     */
    fun plan(now: LocalDateTime, hour: Int, facts: ReminderFacts): List<PlannedReminder> {
        val plans = mutableListOf<PlannedReminder>()
        for (offset in 0..DAYS_AHEAD) {
            if (plans.size >= DAYS_AHEAD) break
            val at = now.toLocalDate().plusDays(offset.toLong()).atTime(LocalTime.of(hour.coerceIn(0, 23), 0))
            if (offset == 0 && facts.doneToday) continue
            // Not in the next quarter of an hour: you are here now.
            if (!at.isAfter(now.plusMinutes(15))) continue
            val (title, body) = message(offset, facts, plans.size)
            plans += PlannedReminder(at, title, body)
        }
        return plans
    }

    /** What one reminder says. [daysAway] is how far ahead it is; [index] picks among the things worth saying, so the days don't repeat each other. */
    fun message(daysAway: Int, facts: ReminderFacts, index: Int): Pair<String, String> {
        val options = mutableListOf<Pair<String, String>>()
        val idle = facts.daysSinceGame?.plus(daysAway)
        if (facts.hero != null && idle != null && idle >= 2) {
            options += "${facts.hero} hasn't fought in $idle days" to "Your ${facts.heroKind ?: "army"} is ready when you are."
        }
        // Then the everyday ones, three of them, so the days never say the same thing twice.
        val puzzle = facts.puzzleHeadline?.let { "Today's Move: $it" } ?: "A new puzzle is waiting."
        options += "Today's Move is ready" to (if (daysAway == 0) puzzle else "A new puzzle every day. It takes a minute.")
        options += "A minute for chess?" to "Today's Move is the same for everyone. See how you do."
        options += "Your rivals are waiting" to "From the Apprentice to the Ashen King, each one fights his own way. Pick one."
        return options[minOf(index, options.size - 1)]
    }

    /** The hour you usually play Today's Move (the middle of the recent ones), kept between 9 in the morning and 9 at night. */
    fun usualHour(hours: List<Int>): Int {
        if (hours.isEmpty()) return DEFAULT_HOUR
        return hours.sorted()[hours.size / 2].coerceIn(9, 21)
    }

    // MARK: The phone

    private var prefs: SharedPreferences? = null

    /** Settings: reminders on or off. On by default; nothing shows until alerts are allowed. */
    var on by mutableStateOf(true)
        private set

    fun load(context: Context) {
        val store = context.applicationContext.getSharedPreferences("remind", Context.MODE_PRIVATE)
        prefs = store
        on = store.getBoolean("on", true)
    }

    fun choose(context: Context, value: Boolean) {
        on = value
        prefs?.edit()?.putBoolean("on", value)?.apply()
        refresh(context)
    }

    private fun hours(): List<Int> =
        prefs?.getString("hours", null).orEmpty().split(',').mapNotNull { it.trim().toIntOrNull() }

    /** Today's Move was just played: its hour joins the ones the reminder aims for, and today's reminder is taken back. */
    fun notePlayed(context: Context, hour: Int = LocalTime.now().hour) {
        prefs?.edit()?.putString("hours", (hours() + hour).takeLast(HOURS_KEPT).joinToString(","))?.apply()
        refresh(context)
    }

    private fun facts(context: Context): ReminderFacts {
        val champion = runCatching { Army.champion }.getOrNull()
        val last = Vault.games.maxOfOrNull { it.date }
        return ReminderFacts(
            doneToday = Training.playedDailyToday,
            hero = champion?.let { Army.displayName(it) },
            heroKind = champion?.let { kindWord(it.kind) },
            daysSinceGame = last?.let { ((System.currentTimeMillis() - it) / 86_400_000L).toInt().coerceAtLeast(0) },
            puzzleHeadline = runCatching { Library.get(context).dailyPuzzle()?.headline }.getOrNull(),
        )
    }

    private fun kindWord(kind: Char): String = when (kind) {
        'Q' -> "queen"; 'K' -> "king"; 'R' -> "rook"; 'B' -> "bishop"; 'N' -> "knight"; else -> "pawn"
    }

    /** Replaces the planned reminders with fresh ones; with reminders off or alerts not allowed, clears them. */
    fun refresh(context: Context) {
        val app = context.applicationContext
        runCatching {
            val alarms = app.getSystemService(AlarmManager::class.java) ?: return
            for (slot in 0 until DAYS_AHEAD) alarms.cancel(pending(app, slot, null))
            // Never under the tap tests: an alert must not land over a screen being pictured.
            if (!on || !Alerts.allowed(app) || com.chessgamekiller.app.show.UnderTest.on) return
            makeChannel(app)
            plan(LocalDateTime.now(), usualHour(hours()), facts(app)).forEachIndexed { slot, reminder ->
                val at = reminder.at.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
                // Close to the hour is close enough: no exact-alarm permission is asked for.
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending(app, slot, reminder))
            }
        }
    }

    private fun pending(context: Context, slot: Int, reminder: PlannedReminder?): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java)
        if (reminder != null) intent.putExtra("title", reminder.title).putExtra("body", reminder.body)
        return PendingIntent.getBroadcast(context, 7100 + slot, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    private fun makeChannel(context: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL) != null) return
        manager.createNotificationChannel(NotificationChannel(CHANNEL, "Daily reminder", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "One reminder a day, at the hour you usually play, on a day you haven't played yet."
        })
    }

    /** Shows one reminder now. A tap opens Today's Move. */
    fun show(context: Context, title: String, body: String) {
        if (!Alerts.allowed(context)) return
        makeChannel(context)
        val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP).putExtra("link", "daily")
        val tap = PendingIntent.getActivity(context, 7100, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val note = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_alert)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(tap)
            .build()
        runCatching { NotificationManagerCompat.from(context).notify("daily", 2, note) }
    }
}

/** The alarm's door into the app: the hour has come, show the reminder that was planned for it. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val title = intent.getStringExtra("title") ?: return
        val body = intent.getStringExtra("body") ?: return
        // The switch may have been turned off since this one was planned.
        val on = context.applicationContext.getSharedPreferences("remind", Context.MODE_PRIVATE).getBoolean("on", true)
        if (on) DailyReminders.show(context, title, body)
    }
}
