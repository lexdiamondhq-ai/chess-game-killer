package com.chessgamekiller.app

import com.chessgamekiller.app.learn.CalendarMonth
import com.chessgamekiller.app.learn.DailyCalendar
import com.chessgamekiller.app.learn.DayMark
import com.chessgamekiller.app.learn.Outcome
import com.chessgamekiller.app.remind.DailyReminders
import com.chessgamekiller.app.remind.ReminderFacts
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.YearMonth

class DailyTest {
    private val today = LocalDate.of(2026, 12, 15)
    private fun day(number: Int) = LocalDate.of(2026, 12, number).toEpochDay()

    @Test fun aMonthMarksEachDayByHowItsMoveWent() {
        val results = mapOf(day(1) to Outcome.FIRST_TRY, day(2) to Outcome.WITH_HINT, day(3) to Outcome.AFTER_MISTAKE, day(4) to Outcome.MISSED)
        val month = CalendarMonth(YearMonth.of(2026, 12), today, results, DayOfWeek.SUNDAY)
        assertEquals(31, month.days.size)
        // December 1, 2026 is a Tuesday: two empty places before it in a week that starts on Sunday.
        assertEquals(2, month.leading)
        assertEquals(1, CalendarMonth(YearMonth.of(2026, 12), today, results, DayOfWeek.MONDAY).leading)
        fun mark(number: Int) = month.days[number - 1].mark
        assertEquals(DayMark.FOUND, mark(1))
        assertEquals(DayMark.HELPED, mark(2))
        assertEquals(DayMark.HELPED, mark(3))
        assertEquals(DayMark.MISSED, mark(4))
        assertEquals(DayMark.UNPLAYED, mark(5))
        assertEquals(DayMark.TODAY, mark(15))
        assertEquals(DayMark.NONE, mark(16))
        assertTrue(month.days[14].isToday)
        assertFalse(month.days[15].hasMove)
        assertEquals(1, month.found)
        assertEquals(2, month.helped)
        assertEquals(1, month.missed)
        // Back to November, never on to January.
        assertTrue(month.canStep(-1, today))
        assertFalse(month.canStep(1, today))
    }

    @Test fun todayPlayedShowsItsMarkNotTheTodayRing() {
        val month = CalendarMonth(YearMonth.of(2026, 12), today, mapOf(day(15) to Outcome.FIRST_TRY), DayOfWeek.SUNDAY)
        assertEquals(DayMark.FOUND, month.days[14].mark)
        assertTrue(month.days[14].isToday)
    }

    @Test fun nothingComesBeforeTheFirstMove() {
        val october = CalendarMonth(YearMonth.of(2026, 10), today, emptyMap(), DayOfWeek.MONDAY)
        // October 1, 2026 is a Thursday.
        assertEquals(3, october.leading)
        assertEquals(DayMark.UNPLAYED, october.days.first().mark)
        assertFalse(october.canStep(-1, today))
        assertTrue(october.canStep(1, today))
        val september = CalendarMonth(YearMonth.of(2026, 9), today, emptyMap(), DayOfWeek.MONDAY)
        assertTrue(september.days.all { it.mark == DayMark.NONE })
        assertEquals(LocalDate.of(2026, 10, 1), DailyCalendar.epoch)
    }

    @Test fun theWeekRunsFromItsFirstDay() {
        assertEquals(7, DailyCalendar.weekdays(DayOfWeek.MONDAY).size)
        assertEquals(7, DailyCalendar.weekdays(DayOfWeek.SUNDAY).toSet().size)
    }

    // MARK: Reminders

    private val morning = LocalDateTime.of(2026, 12, 15, 10, 0)

    @Test fun threeRemindersAreSetOneADayEachSayingSomethingElse() {
        val plans = DailyReminders.plan(morning, 19, ReminderFacts(puzzleHeadline = "White to play and win."))
        assertEquals(3, plans.size)
        assertEquals(listOf(15, 16, 17), plans.map { it.at.dayOfMonth })
        assertTrue(plans.all { it.at.hour == 19 && it.at.minute == 0 })
        assertEquals(3, plans.map { it.title }.toSet().size)
        assertEquals("Today's Move is ready", plans[0].title)
        assertEquals("Today's Move: White to play and win.", plans[0].body)
    }

    @Test fun aDayThatIsDoneGetsNoReminder() {
        val plans = DailyReminders.plan(morning, 19, ReminderFacts(doneToday = true))
        assertEquals(listOf(16, 17, 18), plans.map { it.at.dayOfMonth })
        // Tomorrow's is not "today's puzzle": its words are the everyday ones.
        assertEquals("A new puzzle every day. It takes a minute.", plans[0].body)
    }

    @Test fun noReminderInTheNextQuarterOfAnHourOrOnceTheHourHasPassed() {
        assertEquals(listOf(16, 17, 18), DailyReminders.plan(LocalDateTime.of(2026, 12, 15, 18, 50), 19, ReminderFacts()).map { it.at.dayOfMonth })
        assertEquals(listOf(16, 17, 18), DailyReminders.plan(LocalDateTime.of(2026, 12, 15, 21, 0), 19, ReminderFacts()).map { it.at.dayOfMonth })
        assertEquals(15, DailyReminders.plan(LocalDateTime.of(2026, 12, 15, 18, 40), 19, ReminderFacts()).first().at.dayOfMonth)
    }

    @Test fun anIdleArmyIsSpokenOfFirst() {
        val facts = ReminderFacts(hero = "Seraphine", heroKind = "queen", daysSinceGame = 2)
        val plans = DailyReminders.plan(morning, 19, facts)
        assertEquals("Seraphine hasn't fought in 2 days", plans[0].title)
        assertEquals("Your queen is ready when you are.", plans[0].body)
        // A game played yesterday is not "idle" today, but it is by the day after.
        val (title, _) = DailyReminders.message(daysAway = 0, facts = ReminderFacts(hero = "Seraphine", daysSinceGame = 1), index = 0)
        assertEquals("Today's Move is ready", title)
        val (later, _) = DailyReminders.message(daysAway = 1, facts = ReminderFacts(hero = "Seraphine", daysSinceGame = 1), index = 0)
        assertEquals("Seraphine hasn't fought in 2 days", later)
    }

    @Test fun theUsualHourIsTheMiddleOneBetweenNineAndNine() {
        assertEquals(DailyReminders.DEFAULT_HOUR, DailyReminders.usualHour(emptyList()))
        assertEquals(18, DailyReminders.usualHour(listOf(12, 20, 18)))
        assertEquals(9, DailyReminders.usualHour(listOf(7, 7, 8)))
        assertEquals(21, DailyReminders.usualHour(listOf(22, 23, 23)))
    }
}
