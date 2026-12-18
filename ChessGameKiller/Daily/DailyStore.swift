import Foundation
import Observation

/// The daily habit on this phone: the streak, today's counts and Today's Move. Saved to
/// daily.json after each change. The game screen hooks it to everything that counts
/// (games, rated puzzles, lessons and sessions) and to the army, the widget and the reminders.
@MainActor
@Observable
final class DailyStore {
    private(set) var state: DailyRecord

    /// Told about every change, so the widget and the reminders can follow.
    @ObservationIgnored var onChange: (() -> Void)?
    /// Told when the streak reaches a milestone; answers with the name of the piece that carries
    /// the mark (the army chooses it), or nil when there's no army to mark.
    @ObservationIgnored var onMilestone: ((Int) -> String?)?

    private let fileURL: URL?
    private let calendar: Calendar

    init(state: DailyRecord = DailyRecord(), fileURL: URL? = nil, calendar: Calendar = .current) {
        self.state = state
        self.fileURL = fileURL
        self.calendar = calendar
    }

    /// The app's store, carrying over the training streak the first time.
    static func live(trainingStreak: Streak) -> DailyStore {
        let url = ProgressFile.url("daily.json")
        let read = ProgressFile.read(DailyRecord.self, at: url) ?? DailyRecord()
        var saved = read
        saved.renameOldDays()
        let store = DailyStore(state: DailyRules.seeded(saved, training: trainingStreak), fileURL: url)
        if !saved.seeded || saved != read { store.save() }
        return store
    }

    // MARK: Reading

    /// Days in a row, or 0 once the streak has lapsed.
    func streakDays(on date: Date = .now) -> Int { DailyRules.streak(state, on: date, calendar: calendar) }

    var streak: Int { streakDays(on: .now) }

    var bestStreak: Int { max(state.streak.best, streak) }

    /// The week's rest day is spent, so a miss now ends the streak.
    func restDayUsed(on date: Date = .now) -> Bool { DailyRules.restDayUsed(state, on: date, calendar: calendar) }

    var restDayUsed: Bool { restDayUsed() }

    /// Today was kept over a missed yesterday: the rest day was spent on it.
    var restedYesterday: Bool { DailyRules.restedYesterday(state, on: .now, calendar: calendar) }

    /// The day's goal is met.
    func isDone(on date: Date = .now) -> Bool { DailyRules.isDone(state, on: date, calendar: calendar) }

    var doneToday: Bool { isDone() }

    /// Today's Move for `date`.
    func puzzle(on date: Date = .now) -> DailyPuzzle? { DailyMoves.puzzle(for: date, calendar: calendar) }

    /// Today's Move has been played today.
    func playedMove(on date: Date = .now) -> Bool {
        state.moveDay == Trainer.dayString(date, calendar: calendar)
    }

    var playedTodaysMove: Bool { playedMove() }

    /// How Today's Move went on `date`, once played. A day played before results were kept
    /// reads as found or missed.
    func moveResult(on date: Date = .now) -> Outcome? {
        moveResults[Trainer.dayString(date, calendar: calendar)]
    }

    /// How every day's Move went, by day ("2026-11-09"), for the calendar.
    var moveResults: [String: Outcome] {
        var results = state.moveResults
        if let day = state.moveDay, results[day] == nil { results[day] = state.moveFound ? .firstTry : .missed }
        return results
    }

    /// Rated puzzles solved today, toward the three that make a day.
    var puzzlesToday: Int {
        state.day == Trainer.dayString(.now, calendar: calendar) ? state.puzzlesSolved : 0
    }

    /// The milestone mark earned today, to say so on the home.
    var markToday: StreakMark? {
        guard let mark = state.lastMark, mark.day == Trainer.dayString(.now, calendar: calendar) else { return nil }
        return mark
    }

    /// The next milestone ahead and how many days to it. A mark is earned once, for good
    /// (`DailyRules.record`), so one a piece already carries is not promised a second time
    /// after a streak has started over.
    var nextMilestone: (days: Int, toGo: Int)? {
        let current = streak
        guard let next = DailyRules.milestones.first(where: { $0 > current && !state.marks.contains($0) }) else { return nil }
        return (next, next - current)
    }

    /// The hour the reminder comes at.
    var usualHour: Int { DailyRules.usualHour(state) }

    /// What the widget shows, with the army's best piece.
    func snapshot(hero: String?, heroRank: String?) -> DailySnapshot {
        var snapshot = DailySnapshot()
        snapshot.streak = state.streak.current
        snapshot.lastDay = state.streak.lastDay
        snapshot.aliveThrough = DailyRules.aliveThrough(state, calendar: calendar)
        snapshot.moveDay = state.moveDay
        snapshot.moveFound = state.moveFound
        snapshot.hero = hero
        snapshot.heroRank = heroRank
        return snapshot
    }

    // MARK: Recording

    @discardableResult
    func record(_ activity: DailyActivity, at date: Date = .now) -> DailyOutcome {
        let result = DailyRules.record(activity, in: state, at: date, calendar: calendar)
        state = result.record
        if let milestone = result.outcome.milestone, let piece = onMilestone?(milestone) {
            state.lastMark = StreakMark(days: milestone, day: Trainer.dayString(date, calendar: calendar), piece: piece)
        }
        save()
        onChange?()
        return result.outcome
    }

    /// Today's Move, played to the end: makes the day and keeps how it went. Only the day's
    /// first try counts; the result stays as it was.
    @discardableResult
    func recordTodaysMove(_ outcome: Outcome, at date: Date = .now) -> DailyOutcome {
        let day = Trainer.dayString(date, calendar: calendar)
        if state.moveResults[day] == nil, !playedMove(on: date) { state.moveResults[day] = outcome }
        return record(.todaysMove(found: outcome == .firstTry), at: date)
    }

    /// The reminder question was answered (either way): it isn't asked again.
    func markReminderAsked() {
        guard !state.reminderAsked else { return }
        state.reminderAsked = true
        save()
    }

    /// Starts over from nothing (Settings, Reset progress).
    func reset() {
        var fresh = DailyRecord()
        fresh.seeded = true
        state = fresh
        save()
        onChange?()
    }

    /// Reads the file again after iCloud brought something back (`CloudProgress`).
    func reloadFromDisk() {
        guard let fileURL, var saved = ProgressFile.read(DailyRecord.self, at: fileURL) else { return }
        saved.renameOldDays()
        // The first launch's hand-over from the training streak is behind it.
        saved.seeded = true
        guard saved != state else { return }
        state = saved
        onChange?()
    }

    private func save() {
        guard let fileURL else { return }
        do {
            try JSONEncoder().encode(state).write(to: fileURL, options: .atomic)
        } catch {
            NSLog("Couldn't save the daily record: %@", "\(error)")
        }
    }
}
