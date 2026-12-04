import Foundation

/// Where the daily habit stands: the streak, what's done, and Today's Move.
struct HomeDailyState: Equatable {
    var streak = 0
    var doneToday = false
    /// The week's rest day is spent: a missed day in the last seven was forgiven, so the next
    /// miss ends the streak.
    var restDayUsed = false
    /// Today's Move: its number, how hard, whether it was played and found.
    var number = 0
    var difficulty = ""
    var played = false
    var found = false
    /// Rated puzzles solved today, toward the three that make a day.
    var puzzlesToday = 0
    /// "Ghost now carries your 7-day mark.", the day it's earned.
    var mark: String?
    /// "2 more days to your 7-day mark."
    var nextMark: String?
    /// Ask, once, after the first day done, whether to send a reminder.
    var asksReminder = false

    /// The line under the streak: what keeps it, or what it earned.
    var detail: String {
        if doneToday { return mark ?? nextMark ?? "Done for today. See you tomorrow." }
        if puzzlesToday > 0 {
            let left = DailyRules.puzzlesForTheDay - puzzlesToday
            return "\(left) more \(left == 1 ? "puzzle" : "puzzles"), one game or Today's Move keeps it."
        }
        if restDayUsed { return "Rest day used this week. One game, Today's Move or 3 puzzles keeps it going." }
        return streak > 0 ? "One game, Today's Move or 3 puzzles keeps it going."
            : "One game, Today's Move or 3 puzzles starts a streak."
    }

    /// Today's Move in a few words: "No. 29 · Tricky", or what became of it.
    var moveLine: String {
        if played { return found ? "Found it. New one tomorrow." : "Played. New one tomorrow." }
        guard number > 0 else { return "A new puzzle every day" }
        return difficulty.isEmpty ? "No. \(number)" : "No. \(number) · \(difficulty)"
    }
}
