package com.chessgamekiller.app.learn

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.ui.Fonts
import com.chessgamekiller.app.ui.GoldButton
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.Type
import com.chessgamekiller.app.ui.card
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.TextStyle
import java.time.temporal.WeekFields
import java.util.Locale

/** How a day's Move stands on the calendar (Daily/DailyCalendarView.swift). */
enum class DayMark(val spoken: String) {
    /** Found on the first try: a gold coin. */
    FOUND("found"),
    /** Solved with a hint or on the second look: a gold ring. */
    HELPED("solved with help"),
    /** Not found: a small ember. */
    MISSED("missed"),
    /** A day that came and went without its Move: a faint ring. */
    UNPLAYED("not played"),
    /** Today, not played yet. */
    TODAY("today, not played yet"),
    /** A day still to come, or one from before the first Move: nothing to show or play. */
    NONE("no Move");

    companion object {
        fun of(outcome: Outcome): DayMark = when (outcome) {
            Outcome.FIRST_TRY -> FOUND
            Outcome.WITH_HINT, Outcome.AFTER_MISTAKE -> HELPED
            Outcome.MISSED -> MISSED
        }
    }
}

/** One month of the calendar, laid out in weeks. Plain data, so it can be tested without a screen. */
class CalendarMonth(val month: YearMonth, today: LocalDate, results: Map<Long, Outcome>, firstDay: DayOfWeek = WeekFields.of(Locale.getDefault()).firstDayOfWeek) {
    class Day(val date: LocalDate, val mark: DayMark, val isToday: Boolean) {
        val number: Int get() = date.dayOfMonth
        /** A day with a Move to show: any day from the first Move up to today. */
        val hasMove: Boolean get() = mark != DayMark.NONE
    }

    /** Empty places before the 1st, so it falls under its weekday. */
    val leading: Int = (month.atDay(1).dayOfWeek.value - firstDay.value + 7) % 7

    val days: List<Day> = (1..month.lengthOfMonth()).map { number ->
        val date = month.atDay(number)
        val isToday = date == today
        val mark = when {
            date < DailyCalendar.epoch || date > today -> DayMark.NONE
            else -> results[date.toEpochDay()]?.let(DayMark::of) ?: if (isToday) DayMark.TODAY else DayMark.UNPLAYED
        }
        Day(date, mark, isToday)
    }

    val found: Int get() = days.count { it.mark == DayMark.FOUND }
    val helped: Int get() = days.count { it.mark == DayMark.HELPED }
    val missed: Int get() = days.count { it.mark == DayMark.MISSED }

    /** Whether there is a month of Moves before ([by] -1) or after (+1) this one. */
    fun canStep(by: Int, today: LocalDate): Boolean {
        val other = month.plusMonths(by.toLong())
        return if (by > 0) other <= YearMonth.from(today) else other >= YearMonth.from(DailyCalendar.epoch)
    }
}

object DailyCalendar {
    /** The first Move: October 1, 2026 (the same day the iPhone counts from). */
    val epoch: LocalDate = LocalDate.of(2026, 10, 1)

    /** "Sat, Nov 14" for a day, by its count of days. */
    fun dayName(day: Long): String {
        val date = LocalDate.ofEpochDay(day)
        return "${date.dayOfWeek.getDisplayName(TextStyle.SHORT, Locale.getDefault())}, ${date.month.getDisplayName(TextStyle.SHORT, Locale.getDefault())} ${date.dayOfMonth}"
    }

    /** The weekday names in the order the phone's week runs. */
    fun weekdays(firstDay: DayOfWeek = WeekFields.of(Locale.getDefault()).firstDayOfWeek): List<String> =
        (0 until 7).map { firstDay.plus(it.toLong()).getDisplayName(TextStyle.SHORT, Locale.getDefault()) }
}

private val ember = Color(0xFFB8644A)

/**
 * The calendar of past Moves: a month, a small mark under each day for how its Move went, and a
 * tap shows that day's Move on a card, to play again for practice. A past Move never counts
 * toward the streak.
 */
@Composable
fun DailyCalendarPage(library: Library, onBack: () -> Unit, open: (String) -> Unit) {
    val today = LocalDate.ofEpochDay(Training.today)
    var shown by rememberSaveable { mutableStateOf(YearMonth.from(today).toString()) }
    var picked by rememberSaveable { mutableStateOf<Long?>(Training.today) }
    val month = CalendarMonth(YearMonth.parse(shown), today, Training.daily)

    RoomPage("Today's Move", "Past Moves", "daily-calendar-page", onBack) {
        Column(Modifier.padding(horizontal = 16.dp).padding(top = 8.dp).fillMaxWidth().card(padding = 16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            // "‹ ——  NOVEMBER  —— ›", carved like Home's title.
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Step(-1, month.canStep(-1, today)) { shown = month.month.minusMonths(1).toString(); picked = null }
                Hairline(leading = true, Modifier.weight(1f))
                val name = month.month.month.getDisplayName(TextStyle.FULL, Locale.getDefault()).uppercase()
                Text(
                    if (month.month.year == today.year) name else "$name ${month.month.year}",
                    style = androidx.compose.ui.text.TextStyle(fontFamily = Fonts.carved, fontWeight = FontWeight.Bold, fontSize = 19.sp, letterSpacing = 4.sp, color = Palette.gold),
                    maxLines = 1, modifier = Modifier.padding(horizontal = 10.dp).testTag("calendar-month"),
                )
                Hairline(leading = false, Modifier.weight(1f))
                Step(1, month.canStep(1, today)) { shown = month.month.plusMonths(1).toString(); picked = null }
            }
            // "6 FOUND | 1 WITH HELP | 1 MISSED"
            Row(
                Modifier.padding(top = 12.dp).semantics(mergeDescendants = true) { contentDescription = "${month.found} found, ${month.helped} with help, ${month.missed} missed" }.testTag("calendar-tally"),
                horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically,
            ) {
                Count(month.found, "found")
                Box(Modifier.size(1.dp, 12.dp).background(Palette.ink.copy(alpha = 0.14f)))
                Count(month.helped, "with help")
                Box(Modifier.size(1.dp, 12.dp).background(Palette.ink.copy(alpha = 0.14f)))
                Count(month.missed, "missed")
            }
            Row(Modifier.fillMaxWidth().padding(top = 20.dp)) {
                for (name in DailyCalendar.weekdays()) Text(
                    name.uppercase(), textAlign = TextAlign.Center,
                    style = Type.small.copy(fontSize = 10.sp, letterSpacing = 1.2.sp, color = Palette.inkSoft), modifier = Modifier.weight(1f),
                )
            }
            val cells: List<CalendarMonth.Day?> = List(month.leading) { null } + month.days
            Column(Modifier.padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                for (week in cells.chunked(7)) {
                    Row(Modifier.fillMaxWidth()) {
                        for (day in week) {
                            Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                                if (day != null) DayCell(day, on = picked == day.date.toEpochDay()) { picked = day.date.toEpochDay() }
                            }
                        }
                        repeat(7 - week.size) { Box(Modifier.weight(1f)) }
                    }
                }
            }
        }
        // The picked day's Move, on a card, to play.
        month.days.firstOrNull { it.date.toEpochDay() == picked && it.hasMove }?.let { day ->
            val puzzle = library.dailyPuzzle(day.date.toEpochDay())
            Column(Modifier.padding(horizontal = 16.dp).padding(top = 14.dp).fillMaxWidth().card(padding = 16.dp).testTag("calendar-card"), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    (if (day.isToday) "TODAY" else DailyCalendar.dayName(day.date.toEpochDay()).uppercase()) + (puzzle?.let { "  ·  NO. ${it.number}" } ?: ""),
                    style = Type.small.copy(fontSize = 10.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.4.sp, color = Palette.gold),
                )
                Text(puzzle?.headline ?: "Today's Move", style = Type.heading.copy(fontSize = 19.sp))
                Text(
                    listOfNotNull(puzzle?.difficulty, day.mark.spoken.replaceFirstChar { it.uppercase() }).joinToString(" · "),
                    style = Type.small.copy(fontSize = 13.sp), modifier = Modifier.testTag("calendar-card-mark"),
                )
                Spacer(Modifier.height(6.dp))
                // Today's is played as today's (once); any other day is practice.
                val todays = day.isToday
                GoldButton(
                    when {
                        todays && day.mark == DayMark.TODAY -> "Play today's Move"
                        todays -> "See today's Move"
                        else -> "Play it for practice"
                    },
                    modifier = Modifier.fillMaxWidth().testTag("calendar-play"),
                ) { if (todays) onBack() else open("daily-day:${day.date.toEpochDay()}") }
            }
        }
        Text(
            "Past Moves never count toward the streak.", textAlign = TextAlign.Center,
            style = Type.small.copy(fontSize = 12.sp, color = Palette.inkFaint), modifier = Modifier.fillMaxWidth().padding(top = 14.dp),
        )
    }
}

@Composable
private fun Step(by: Int, open: Boolean, onClick: () -> Unit) {
    Box(
        Modifier.size(width = 36.dp, height = 44.dp).clickable(enabled = open, onClickLabel = if (by < 0) "Month before" else "Month after", onClick = onClick)
            .testTag(if (by < 0) "calendar-before" else "calendar-after"),
        contentAlignment = Alignment.Center,
    ) { Text(if (by < 0) "‹" else "›", fontSize = 20.sp, color = Palette.gold.copy(alpha = if (open) 0.85f else 0.22f)) }
}

@Composable
private fun Hairline(leading: Boolean, modifier: Modifier = Modifier) {
    val faint = Palette.gold.copy(alpha = 0f)
    val full = Palette.gold.copy(alpha = 0.35f)
    Box(modifier.height(1.dp).background(Brush.horizontalGradient(if (leading) listOf(faint, full) else listOf(full, faint))))
}

@Composable
private fun Count(value: Int, label: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
        Text("$value", style = Type.small.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Palette.ink))
        Text(label.uppercase(), style = Type.small.copy(fontSize = 10.sp, letterSpacing = 1.2.sp))
    }
}

/** One day: its number, and under it the mark for how its Move went. */
@Composable
private fun DayCell(day: CalendarMonth.Day, on: Boolean, onClick: () -> Unit) {
    Column(
        Modifier.size(width = 40.dp, height = 48.dp).clip(CircleShape)
            .background(if (on && day.hasMove) Palette.gold.copy(alpha = 0.14f) else Color.Transparent)
            .then(if (day.isToday) Modifier.border(1.dp, Palette.gold.copy(alpha = 0.7f), CircleShape) else Modifier)
            .clickable(enabled = day.hasMove, onClick = onClick)
            .semantics { contentDescription = "${DailyCalendar.dayName(day.date.toEpochDay())}, ${day.mark.spoken}" }
            .testTag("calendar-day-${day.number}"),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
    ) {
        Text(
            "${day.number}",
            style = Type.small.copy(fontSize = 14.sp, fontWeight = if (day.isToday) FontWeight.Bold else FontWeight.Normal, color = if (day.hasMove) Palette.ink else Palette.inkFaint),
        )
        Spacer(Modifier.height(3.dp))
        val dot = Modifier.size(7.dp).clip(CircleShape)
        when (day.mark) {
            DayMark.FOUND -> Box(dot.background(Brush.verticalGradient(listOf(Palette.goldTop, Palette.goldFoot))))
            DayMark.HELPED -> Box(dot.border(1.5.dp, Palette.gold, CircleShape))
            DayMark.MISSED -> Box(Modifier.size(5.dp).clip(CircleShape).background(ember))
            DayMark.UNPLAYED -> Box(dot.border(1.dp, Palette.ink.copy(alpha = 0.22f), CircleShape))
            DayMark.TODAY -> Box(dot.border(1.dp, Palette.gold.copy(alpha = 0.6f), CircleShape))
            DayMark.NONE -> Spacer(Modifier.size(7.dp))
        }
    }
}
