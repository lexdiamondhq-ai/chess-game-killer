import ChessKit
import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// The Daily Move: the list of daily puzzles, the app-wide streak, the reminders, the widget's
/// faces and the army's streak marks. Pictures go to SNAPSHOT_DIR as zz-daily-*.png.
@MainActor
final class DailyTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        return calendar
    }()

    private func date(_ day: String, hour: Int = 12, minute: Int = 0) -> Date {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: hour, minute: minute))!
    }

    // MARK: Today's Move

    func testTheListShipsWithTheAppAndStartsOnOctoberFirst() throws {
        let list = DailyMoves.all
        XCTAssertGreaterThanOrEqual(list.count, 1000)
        XCTAssertEqual(list.first?.number, 1)
        XCTAssertEqual(list.map(\.number), Array(1...list.count), "days are in order with none missing")
        XCTAssertEqual(Set(list.map(\.id)).count, list.count, "no puzzle comes twice")
        XCTAssertEqual(DailyMoves.dayNumber(for: date("2026-10-01"), calendar: calendar), 1)
        XCTAssertEqual(DailyMoves.dayNumber(for: date("2026-10-29", hour: 23), calendar: calendar), 29)
        XCTAssertEqual(DailyMoves.dayNumber(for: date("2025-01-01"), calendar: calendar), 1, "a clock set back still gets day 1")
        XCTAssertEqual(DailyMoves.puzzle(for: date("2026-10-29", hour: 1), calendar: calendar),
                       DailyMoves.puzzle(for: date("2026-10-29", hour: 22), calendar: calendar), "the same all day")
        XCTAssertNotEqual(DailyMoves.puzzle(for: date("2026-10-29"), calendar: calendar),
                          DailyMoves.puzzle(for: date("2026-10-30"), calendar: calendar))
        // Past the end it starts over.
        let wrapped = try XCTUnwrap(calendar.date(byAdding: .day, value: list.count, to: date("2026-10-01")))
        XCTAssertEqual(DailyMoves.puzzle(for: wrapped, calendar: calendar)?.number, 1)
    }

    /// Every puzzle in the list is legal from its position, and the position shown is the one after
    /// the opponent's move, with the solver to move.
    func testEveryDailyPuzzlePlaysOut() throws {
        for puzzle in DailyMoves.all {
            let shown = try XCTUnwrap(TrainingChess.fen(after: [puzzle.moves[0]], from: puzzle.fen), "No. \(puzzle.number)")
            XCTAssertEqual(shown.split(separator: " ").prefix(2), puzzle.shownFEN.split(separator: " ").prefix(2), "No. \(puzzle.number)")
            XCTAssertNotNil(TrainingChess.fen(after: puzzle.moves, from: puzzle.fen), "No. \(puzzle.number) plays out")
            XCTAssertEqual(TrainingChess.sideToMove(shown) == .white, puzzle.solverIsWhite)
        }
    }

    /// Like a newspaper puzzle: Monday the easiest, Sunday the hardest.
    func testTheWeekClimbs() {
        var byWeekday: [Int: [Int]] = [:]
        for puzzle in DailyMoves.all.prefix(140) {
            let day = calendar.date(byAdding: .day, value: puzzle.number - 1, to: date("2026-10-01"))!
            byWeekday[calendar.component(.weekday, from: day), default: []].append(puzzle.rating)
        }
        func average(_ weekday: Int) -> Double { Double(byWeekday[weekday]!.reduce(0, +)) / Double(byWeekday[weekday]!.count) }
        // weekday: 1 Sunday, 2 Monday ... 7 Saturday.
        XCTAssertLessThan(average(2), average(4))
        XCTAssertLessThan(average(4), average(6))
        XCTAssertLessThan(average(6), average(1))
    }

    func testDayNumberAndDayKeyIgnoreNonGregorianCalendarIdentifiers() {
        let target = date("2026-10-29", hour: 15)
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = calendar.timeZone
        var japanese = Calendar(identifier: .japanese)
        japanese.timeZone = calendar.timeZone

        XCTAssertEqual(DailyMoves.dayNumber(for: target, calendar: buddhist), 29)
        XCTAssertEqual(DailyMoves.dayNumber(for: target, calendar: japanese), 29)
        XCTAssertEqual(DailyMoves.dayKey(target, calendar: buddhist), "2026-10-29")
        XCTAssertEqual(DailyMoves.dayKey(target, calendar: japanese), "2026-10-29")
    }

    func testHeadlinesReadLikeAChessColumn() {
        let mate = DailyPuzzle(number: 3, id: "x", fen: "", moves: ["a", "b"], rating: 1500,
                               themes: ["mateIn2"], shownFEN: "8/8/8/8/8/8/8/8 b - - 0 1")
        XCTAssertEqual(mate.headline, "Black to play and mate in two.")
        XCTAssertEqual(mate.difficulty, "Medium")
        let win = DailyPuzzle(number: 3, id: "x", fen: "", moves: ["a", "b"], rating: 2050,
                              themes: ["fork"], shownFEN: "8/8/8/8/8/8/8/8 w - - 0 1")
        XCTAssertEqual(win.headline, "White to play and win.")
        XCTAssertEqual(win.difficulty, "Hardest")
        XCTAssertEqual(DailyMoves.parse("day,id\nbad line\n1,a,f,e2e4,x,t,s\n").count, 0, "unreadable lines are skipped")
    }

    // MARK: The streak

    func testAnyOneThingMakesTheDay() {
        let day = date("2026-10-29", hour: 20)
        for activity in [DailyActivity.game, .training, .todaysMove(found: false)] {
            let result = DailyRules.record(activity, in: DailyRecord(), at: day, calendar: calendar)
            XCTAssertTrue(result.outcome.completedDay, "\(activity)")
            XCTAssertEqual(result.record.streak.current, 1)
            XCTAssertTrue(DailyRules.isDone(result.record, on: day, calendar: calendar))
        }
    }

    func testThreeSolvedPuzzlesMakeTheDay() {
        var record = DailyRecord()
        let day = date("2026-10-29")
        for (index, solved) in [true, false, true].enumerated() {
            let result = DailyRules.record(.ratedPuzzle(solved: solved), in: record, at: day.addingTimeInterval(Double(index)), calendar: calendar)
            record = result.record
            XCTAssertFalse(result.outcome.completedDay)
        }
        XCTAssertEqual(record.puzzlesSolved, 2)
        let third = DailyRules.record(.ratedPuzzle(solved: true), in: record, at: day, calendar: calendar)
        XCTAssertTrue(third.outcome.completedDay)
        // A new day starts the count again.
        let tomorrow = DailyRules.record(.ratedPuzzle(solved: true), in: third.record, at: date("2026-10-30"), calendar: calendar)
        XCTAssertEqual(tomorrow.record.puzzlesSolved, 1)
        XCTAssertFalse(tomorrow.outcome.completedDay)
    }

    func testTodaysMoveCountsOnceAndKeepsTheFirstTry() {
        let day = date("2026-10-29")
        var record = DailyRules.record(.todaysMove(found: true), in: DailyRecord(), at: day, calendar: calendar).record
        record = DailyRules.record(.todaysMove(found: false), in: record, at: day, calendar: calendar).record
        XCTAssertTrue(record.moveFound)
        XCTAssertEqual(record.moveNumber, 29)
        XCTAssertEqual(record.moveDay, "2026-10-29")
    }

    func testTodaysMoveOpensOnItsResultOncePlayed() {
        let store = DailyStore(calendar: calendar)
        let day = date("2026-11-09", hour: 9)
        XCTAssertNil(store.moveResult(on: day))
        store.recordTodaysMove(.afterMistake, at: day)
        // A second go the same day changes nothing: the first try stands.
        store.recordTodaysMove(.firstTry, at: date("2026-11-09", hour: 21))
        XCTAssertEqual(store.moveResult(on: day), .afterMistake)
        XCTAssertFalse(store.state.moveFound)
        XCTAssertEqual(store.state.moveResults, ["2026-11-09": .afterMistake])
        // The next day there's a new one to play.
        XCTAssertNil(store.moveResult(on: date("2026-11-10")))
        store.recordTodaysMove(.firstTry, at: date("2026-11-10"))
        XCTAssertEqual(store.state.moveResults.count, 2)
    }

    func testADayPlayedBeforeResultsWereKeptReadsAsFoundOrMissed() {
        var record = DailyRecord()
        record.moveDay = "2026-11-09"
        record.moveFound = true
        XCTAssertEqual(DailyStore(state: record, calendar: calendar).moveResult(on: date("2026-11-09")), .firstTry)
        record.moveFound = false
        XCTAssertEqual(DailyStore(state: record, calendar: calendar).moveResult(on: date("2026-11-09")), .missed)
    }

    func testTheCalendarMarksEachDayOfTheMonth() {
        let today = date("2026-11-10", hour: 9)
        let results: [String: Outcome] = ["2026-11-01": .firstTry, "2026-11-03": .withHint, "2026-11-04": .afterMistake,
                                          "2026-11-05": .missed, "2026-10-31": .firstTry]
        let november = DailyCalendarMonth(holding: today, today: today, results: results, calendar: calendar)
        XCTAssertEqual(november.days.count, 30)
        XCTAssertEqual(november.leading, 0, "November 1, 2026 is a Sunday")
        XCTAssertEqual(november.days[0].mark, .found)
        XCTAssertEqual(november.days[1].mark, .unplayed)
        XCTAssertEqual(november.days[2].mark, .helped)
        XCTAssertEqual(november.days[3].mark, .helped)
        XCTAssertEqual(november.days[4].mark, .missed)
        XCTAssertEqual(november.days[9].mark, .today)
        XCTAssertTrue(november.days[9].isToday)
        XCTAssertEqual(november.days[10].mark, .none, "tomorrow has nothing to show yet")
        XCTAssertFalse(november.days[10].hasMove)
        XCTAssertEqual([november.found, november.helped, november.missed], [1, 2, 1])
        XCTAssertTrue(november.canStep(-1, today: today, calendar: calendar))
        XCTAssertFalse(november.canStep(1, today: today, calendar: calendar))

        // October holds the first Move; nothing comes before it.
        let october = DailyCalendarMonth(holding: date("2026-10-15"), today: today, results: results, calendar: calendar)
        XCTAssertEqual(october.leading, 4, "October 1, 2026 is a Thursday")
        XCTAssertEqual(october.days.count, 31)
        XCTAssertEqual(october.days[0].mark, .unplayed)
        XCTAssertEqual(october.days[30].mark, .found)
        XCTAssertFalse(october.canStep(-1, today: today, calendar: calendar))
        XCTAssertTrue(october.canStep(1, today: today, calendar: calendar))
        let september = DailyCalendarMonth(holding: date("2026-09-15"), today: today, results: results, calendar: calendar)
        XCTAssertTrue(september.days.allSatisfy { !$0.hasMove })
    }

    func testTheCalendarKeepsADayPlayedBeforeResultsWereKept() {
        var record = DailyRecord()
        record.moveDay = "2026-11-08"
        record.moveFound = true
        record.moveResults = ["2026-11-09": .missed]
        let store = DailyStore(state: record, calendar: calendar)
        XCTAssertEqual(store.moveResults, ["2026-11-08": .firstTry, "2026-11-09": .missed])
    }

    func testDaysInARowWithARestDayAWeekAndMilestones() {
        var record = DailyRecord()
        var milestones: [Int] = []
        // Seven days running, then one missed, then the next day: the rest day keeps it.
        for offset in 0..<7 {
            let day = calendar.date(byAdding: .day, value: offset, to: date("2026-10-01"))!
            let result = DailyRules.record(.game, in: record, at: day, calendar: calendar)
            record = result.record
            if let milestone = result.outcome.milestone { milestones.append(milestone) }
        }
        XCTAssertEqual(record.streak.current, 7)
        XCTAssertEqual(milestones, [7])
        XCTAssertEqual(DailyRules.aliveThrough(record, calendar: calendar), "2026-10-09", "tomorrow, or the day after on the rest day")
        XCTAssertFalse(DailyRules.restDayUsed(record, on: date("2026-10-08"), calendar: calendar), "still free")
        let afterRest = DailyRules.record(.game, in: record, at: date("2026-10-09"), calendar: calendar)
        XCTAssertTrue(afterRest.outcome.usedRestDay)
        XCTAssertEqual(afterRest.record.streak.current, 8)
        XCTAssertNil(afterRest.outcome.milestone, "a mark is earned once")
        // The rest day is used up for the week: Home says so, and the next gap ends the streak.
        XCTAssertTrue(DailyRules.restDayUsed(afterRest.record, on: date("2026-10-09"), calendar: calendar))
        XCTAssertEqual(DailyRules.aliveThrough(afterRest.record, calendar: calendar), "2026-10-10")
        XCTAssertEqual(DailyRules.streak(afterRest.record, on: date("2026-10-11"), calendar: calendar), 0)
        XCTAssertFalse(DailyRules.restDayUsed(afterRest.record, on: date("2026-10-11"), calendar: calendar), "no streak, nothing to spend")
        // Kept up every day, the rest day is free again a week after it was spent.
        var kept = afterRest.record
        for offset in 1...5 {
            let day = calendar.date(byAdding: .day, value: offset, to: date("2026-10-09"))!
            kept = DailyRules.record(.game, in: kept, at: day, calendar: calendar).record
        }
        XCTAssertTrue(DailyRules.restDayUsed(kept, on: date("2026-10-14"), calendar: calendar))
        XCTAssertFalse(DailyRules.restDayUsed(kept, on: date("2026-10-15"), calendar: calendar))
        XCTAssertEqual(DailyRules.aliveThrough(kept, calendar: calendar), "2026-10-16", "the day after is covered again")
    }

    /// The session summary's "used its rest day" sentence is about the app-wide streak: true on
    /// the day a missed yesterday was forgiven, and only then.
    func testTheRestDaySentenceFollowsTheDailyStreak() {
        var record = DailyRecord()
        for offset in 0..<3 {
            let day = calendar.date(byAdding: .day, value: offset, to: date("2026-10-01"))!
            record = DailyRules.record(.game, in: record, at: day, calendar: calendar).record
            XCTAssertFalse(DailyRules.restedYesterday(record, on: day, calendar: calendar), "no day was missed")
        }
        // The 4th is missed. On the 5th nothing is forgiven until the day is kept.
        XCTAssertFalse(DailyRules.restedYesterday(record, on: date("2026-10-05"), calendar: calendar))
        record = DailyRules.record(.training, in: record, at: date("2026-10-05"), calendar: calendar).record
        XCTAssertEqual(record.streak.current, 4)
        XCTAssertTrue(DailyRules.restedYesterday(record, on: date("2026-10-05"), calendar: calendar))
        // The day after, it is old news.
        record = DailyRules.record(.game, in: record, at: date("2026-10-06"), calendar: calendar).record
        XCTAssertFalse(DailyRules.restedYesterday(record, on: date("2026-10-06"), calendar: calendar))
    }

    /// Today's Move left open overnight is yesterday's by morning: the screen loads the new day's
    /// (or, solved across midnight, counts it as practice), so today's puzzle is never locked unseen.
    func testAMoveLeftOpenOvernightIsNoLongerTodays() {
        XCTAssertTrue(DailyMoveView.isStillToday(date("2026-10-28", hour: 9), now: date("2026-10-28", hour: 23, minute: 59),
                                                 calendar: calendar))
        XCTAssertFalse(DailyMoveView.isStillToday(date("2026-10-28", hour: 23, minute: 55),
                                                  now: date("2026-10-29", hour: 0, minute: 5), calendar: calendar))
        XCTAssertFalse(DailyMoveView.isStillToday(date("2026-10-28", hour: 20), now: date("2026-10-29", hour: 8),
                                                  calendar: calendar))
    }

    /// Learn's Today card calls the streak safe only once the day is really kept: one puzzle is
    /// training, but it takes three (or a game, Today's Move, a lesson or a session) to keep the day.
    func testLearnOnlyCallsTheStreakSafeOnceTheDayIsKept() {
        let store = DailyStore(calendar: calendar)
        let day = date("2026-10-01")
        _ = store.record(.ratedPuzzle(solved: true), at: day)
        XCTAssertFalse(store.isDone(on: day), "one puzzle is not the day")
        XCTAssertFalse(TodayCard.trainedWords(dayKept: store.isDone(on: day)).contains("safe"))
        _ = store.record(.game, at: day)
        XCTAssertTrue(store.isDone(on: day))
        XCTAssertTrue(TodayCard.trainedWords(dayKept: store.isDone(on: day)).contains("your streak is safe"))
    }

    /// Home's streak line says when the week's rest day is spent, on every home.
    func testHomeSaysWhenTheRestDayIsSpent() {
        var state = HomeDailyState()
        state.streak = 8
        XCTAssertFalse(state.detail.hasPrefix("Rest day used"))
        state.restDayUsed = true
        XCTAssertTrue(state.detail.hasPrefix("Rest day used this week."), state.detail)
        state.doneToday = true
        XCTAssertFalse(state.detail.hasPrefix("Rest day used"), "once today is done, the day is safe")
    }

    func testTheTrainingStreakCarriesOverOnce() {
        let training = Streak(current: 9, best: 12, lastDay: "2026-10-28")
        let seeded = DailyRules.seeded(DailyRecord(), training: training)
        XCTAssertEqual(seeded.streak.current, 9)
        XCTAssertEqual(seeded.streak.best, 12)
        XCTAssertEqual(seeded.marks, [7], "a mark already behind the streak isn't handed out later")
        XCTAssertTrue(seeded.seeded)
        var later = seeded
        later.streak = Streak(current: 1, best: 12, lastDay: "2026-11-02")
        XCTAssertEqual(DailyRules.seeded(later, training: training), later, "only the first time")
    }

    func testTheReminderComesAtTheUsualHour() {
        var record = DailyRecord()
        XCTAssertEqual(DailyRules.usualHour(record), 19)
        record.hours = [8, 20, 21, 22, 7]
        XCTAssertEqual(DailyRules.usualHour(record), 20)
        record.hours = [23, 23, 23]
        XCTAssertEqual(DailyRules.usualHour(record), 21, "never later than 9 at night")
    }

    /// A mark is earned once: after a streak starts over, the 7-day mark a piece already
    /// carries is not promised again. The next one ahead is the 30-day mark.
    func testAMarkAlreadyCarriedIsNotPromisedAgain() {
        var record = DailyRecord()
        record.streak = Streak(current: 2, best: 9, lastDay: Trainer.dayString(.now))
        record.marks = [7]
        let store = DailyStore(state: record)
        XCTAssertEqual(store.streak, 2)
        XCTAssertEqual(store.nextMilestone?.days, 30)
        XCTAssertEqual(store.nextMilestone?.toGo, 28)
    }

    func testTheStoreSavesAndMarksAMilestone() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("daily-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        var record = DailyRecord()
        record.streak = Streak(current: 6, best: 6, lastDay: Trainer.dayString(.now.addingTimeInterval(-86_400)))
        let store = DailyStore(state: record, fileURL: url)
        var asked: [Int] = []
        var changes = 0
        store.onMilestone = { days in asked.append(days); return "Ghost" }
        store.onChange = { changes += 1 }
        store.record(.game)
        XCTAssertEqual(asked, [7])
        XCTAssertEqual(store.streak, 7)
        XCTAssertEqual(store.markToday?.piece, "Ghost")
        XCTAssertTrue(store.doneToday)
        XCTAssertEqual(changes, 1)
        XCTAssertEqual(store.nextMilestone?.days, 30)
        let saved = try XCTUnwrap(ProgressFile.read(DailyRecord.self, at: url))
        XCTAssertEqual(saved.streak.current, 7)
        XCTAssertEqual(saved.lastMark?.days, 7)
        let snapshot = store.snapshot(hero: "Ghost", heroRank: "Elite")
        XCTAssertEqual(snapshot.streakShown(on: Trainer.dayString(.now)), 7)
        XCTAssertTrue(snapshot.isDone(on: Trainer.dayString(.now)))
    }

    /// A daily file as the app writes it, by hand. The FIXTURE line is the app's own encoding.
    func testADailyFileReadsBack() throws {
        let json = """
        {"streak":{"current":4,"best":9,"lastDay":"2026-10-28","restDay":"2026-10-20"},"day":"2026-10-28",
         "puzzlesSolved":2,"moveDay":"2026-10-28","moveNumber":28,"moveFound":true,"hours":[19,20],
         "marks":[7],"lastMark":{"days":7,"day":"2026-10-21","piece":"Ghost"},"seeded":true,"reminderAsked":true}
        """
        let record = try JSONDecoder().decode(DailyRecord.self, from: Data(json.utf8))
        XCTAssertEqual(record.streak.current, 4)
        XCTAssertEqual(record.lastMark?.piece, "Ghost")
        XCTAssertTrue(record.reminderAsked)
        // An older or partial file still reads.
        let partial = try JSONDecoder().decode(DailyRecord.self, from: Data(#"{"streak":{"current":2}}"#.utf8))
        XCTAssertEqual(partial.streak.current, 2)
        XCTAssertFalse(partial.seeded)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if let data = try? encoder.encode(record), let text = String(data: data, encoding: .utf8) {
            NSLog("FIXTURE %@ %@", "daily.json", text)
        }
    }

    // MARK: Reminders

    func testRemindersPlanOneADayForThreeDays() {
        var facts = ReminderFacts()
        facts.streak = 5
        facts.puzzleHeadline = "White to play and win."
        let morning = date("2026-10-29", hour: 9)
        let plans = DailyReminders.plan(now: morning, hour: 19, facts: facts, calendar: calendar)
        XCTAssertEqual(plans.count, 3)
        XCTAssertEqual(plans.map { calendar.component(.day, from: $0.date) }, [29, 30, 31])
        XCTAssertEqual(plans.map { calendar.component(.hour, from: $0.date) }, [19, 19, 19])
        XCTAssertEqual(plans[0].title, "Day 6 is one move away")
        XCTAssertEqual(Set(plans.map(\.title)).count, 3, "each day says something different")

        // Done today: nothing more today; from tomorrow.
        facts.doneToday = true
        let done = DailyReminders.plan(now: morning, hour: 19, facts: facts, calendar: calendar)
        XCTAssertEqual(done.map { calendar.component(.day, from: $0.date) }, [30, 31, 1])
        XCTAssertEqual(done[0].title, "Day 6 is one move away", "tomorrow, today's streak still stands")

        // The hour has passed already: not today.
        facts.doneToday = false
        let late = DailyReminders.plan(now: date("2026-10-29", hour: 19, minute: 50), hour: 19, facts: facts, calendar: calendar)
        XCTAssertEqual(late.first.map { calendar.component(.day, from: $0.date) }, 30)
    }

    func testRemindersTalkAboutYourArmy() {
        var facts = ReminderFacts()
        facts.captive = ("Ghost", "Pulse")
        facts.hero = "Seraphine"
        facts.heroKind = "queen"
        facts.daysSinceGame = 2
        facts.nearRank = ("Seraphine", 6, "Legend")
        let first = DailyReminders.message(daysAway: 1, facts: facts, index: 0)
        XCTAssertEqual(first.title, "Pulse still holds Ghost")
        XCTAssertEqual(first.body, "Win one game against Pulse to bring Ghost home.")
        XCTAssertEqual(DailyReminders.message(daysAway: 1, facts: facts, index: 1).title, "Seraphine is 6 XP from Legend")
        XCTAssertEqual(DailyReminders.message(daysAway: 1, facts: facts, index: 2).title, "Seraphine hasn't fought in 3 days")
        // A streak is never promised two days out.
        facts.streak = 4
        XCTAssertFalse(DailyReminders.message(daysAway: 2, facts: facts, index: 1).title.hasPrefix("Day"))
    }

    func testFactsComeFromTheArmy() {
        var army = ArmyStore.Army()
        var queen = PieceRecord()
        queen.name = "Seraphine"
        queen.xp = 290
        army.records[.queen] = queen
        var knight = PieceRecord()
        knight.name = "Ghost"
        knight.xp = 40
        army.records[.kingsKnight] = knight
        army.captives[.kingsKnight] = MatchController.Level.club.rawValue
        let store = ArmyStore(army: army)
        let daily = DailyStore()
        let now = Date.now
        // Three calendar days back, not 72 hours: across a clock change, late in the evening,
        // 72 hours can land just after midnight two days back.
        let lastGame = Calendar.current.date(byAdding: .day, value: -3, to: now)!
        let facts = DailyUpkeep.facts(daily: daily, army: store, lastGame: lastGame, now: now)
        XCTAssertEqual(facts.hero, "Seraphine")
        XCTAssertEqual(facts.heroKind, "queen")
        XCTAssertEqual(facts.nearRank?.xp, 10)
        XCTAssertEqual(facts.nearRank?.rank, "Legend")
        XCTAssertEqual(facts.captive?.name, "Ghost")
        XCTAssertEqual(facts.captive?.rival, MatchController.Level.club.rival.name)
        XCTAssertEqual(facts.daysSinceGame, 3)
        XCTAssertNotNil(facts.puzzleHeadline)
    }

    // MARK: The army's marks

    func testAStreakMarkGoesToTheMostExperiencedPieceWithoutIt() {
        var army = ArmyStore.Army()
        var queen = PieceRecord()
        queen.name = "Seraphine"
        queen.xp = 300
        army.records[.queen] = queen
        var knight = PieceRecord()
        knight.xp = 120
        army.records[.kingsKnight] = knight
        let store = ArmyStore(army: army)
        let first = store.markStreak(days: 7)
        XCTAssertEqual(first?.slot, .queen)
        XCTAssertEqual(first?.headline, "Seraphine carries your 7-day streak mark.")
        XCTAssertEqual(first?.label, "7-DAY MARK")
        XCTAssertEqual(store.record(for: .queen).streakMarks, [7])
        XCTAssertEqual(store.markStreak(days: 7)?.slot, .kingsKnight, "the next piece in line")
        XCTAssertEqual(store.markStreak(days: 30)?.slot, .queen)
        XCTAssertEqual(store.hero?.name, "Seraphine")
    }

    // MARK: The widget

    func testTheDiagramReadsAFEN() {
        let cells = DailyDiagram.cells("rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1")
        XCTAssertEqual(cells.count, 64)
        XCTAssertEqual(cells[0], "bR")
        XCTAssertEqual(cells[4], "bK")
        XCTAssertEqual(cells[36], "wP", "e4")
        XCTAssertNil(cells[52], "e2 is empty")
        XCTAssertEqual(cells[60], "wK")
    }

    func testTheWidgetLetsALapsedStreakGo() {
        var snapshot = DailySnapshot()
        snapshot.streak = 12
        snapshot.lastDay = "2026-10-28"
        snapshot.aliveThrough = "2026-10-29"
        XCTAssertEqual(snapshot.streakShown(on: "2026-10-29"), 12)
        XCTAssertEqual(snapshot.streakShown(on: "2026-10-30"), 0)
        XCTAssertFalse(snapshot.isDone(on: "2026-10-29"))
    }

    func testTheWorldTally() {
        XCTAssertEqual(DailyTally(players: 1284, found: 796).percentFound, 62)
        XCTAssertTrue(DailyTally(players: 1284, found: 796).line.hasPrefix("62% of 1"))
        XCTAssertEqual(DailyTally(players: 8, found: 3).line, "You're one of the first 8 players to try it today.")
        XCTAssertEqual(DailyTally(players: 1, found: 0).line, "You're the first to try it today.")
        XCTAssertEqual(DailyTally(players: 0, found: 0).line, "You're the first to try it today.")
    }

    func testDailyLinks() throws {
        XCTAssertTrue(DailyLink.matches(try XCTUnwrap(URL(string: "chessgamekiller://daily"))))
        XCTAssertFalse(DailyLink.matches(try XCTUnwrap(URL(string: "chessgamekiller://c/7KQ2XM"))))
        XCTAssertNil(ChallengeLink.code(from: DailyLink.url), "never taken for a challenge")
    }

    // MARK: Pictures

    func testWidgetFaces() throws {
        var snapshot = DailySnapshot()
        snapshot.streak = 12
        snapshot.lastDay = Trainer.dayString(.now)
        snapshot.aliveThrough = Trainer.dayString(.now.addingTimeInterval(86_400))
        let done = DailyWidgetEntry(date: .now, puzzle: DailyMoves.puzzle(for: .now), snapshot: snapshot)
        let fresh = DailyWidgetEntry(date: .now, puzzle: DailyMoves.puzzle(for: .now), snapshot: DailySnapshot())
        let faces: [(String, DailyWidgetEntry, DailyWidgetStyle, CGSize)] = [
            ("small", done, .small, CGSize(width: 170, height: 170)),
            ("medium", done, .medium, CGSize(width: 364, height: 170)),
            ("medium-fresh", fresh, .medium, CGSize(width: 364, height: 170)),
        ]
        for (name, entry, style, size) in faces {
            let face = DailyWidgetView(entry: entry, style: style)
                .padding(16)
                .frame(width: size.width, height: size.height)
                .background(DailyPalette.canvas, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .environment(\.colorScheme, .dark)
            try render(face, "zz-daily-widget-\(name)")
        }
        // The Lock Screen faces, in the one tint the Lock Screen draws them in.
        let lock = HStack(spacing: 18) {
            DailyWidgetView(entry: done, style: .circular)
                .frame(width: 72, height: 72)
                .background(Circle().fill(.white.opacity(0.18)))
            DailyWidgetView(entry: done, style: .rectangular)
                .frame(width: 170, height: 72)
        }
        .foregroundStyle(.white)
        .padding(20)
        .background(Color(red: 0.12, green: 0.16, blue: 0.24))
        .environment(\.colorScheme, .dark)
        try render(lock, "zz-daily-widget-lock")
    }

    func testTodaysMoveAfterSolving() throws {
        var record = DailyRecord()
        record.streak = Streak(current: 7, best: 7, lastDay: Trainer.dayString(.now))
        record.lastMark = StreakMark(days: 7, day: Trainer.dayString(.now), piece: "Ghost")
        record.moveDay = Trainer.dayString(.now)
        record.moveFound = true
        record.seeded = true
        let view = DailyMoveView(theme: .named(.gilded), morePuzzles: {}, stats: nil,
                                 outcome: .firstTry, tally: DailyTally(players: 1284, found: 796))
            .environment(DailyStore(state: record))
            .environment(PuzzleStore())
            .environment(TrainingStore(library: TrainingLibrary.shared))
        try show(view, "zz-daily-move-solved")
    }

    func testTheCalendarOfPastMoves() throws {
        var record = DailyRecord()
        record.seeded = true
        let today = Date.now
        let outcomes: [Outcome] = [.firstTry, .firstTry, .withHint, .firstTry, .missed, .firstTry]
        for (back, outcome) in outcomes.enumerated() {
            let day = Calendar.current.date(byAdding: .day, value: -back, to: today) ?? today
            record.moveResults[Trainer.dayString(day)] = outcome
        }
        record.moveDay = Trainer.dayString(today)
        record.moveFound = true
        let theme = BoardTheme.named(.gilded)
        let view = ZStack {
            TrainingBackdrop(theme: theme)
            DailyCalendarView(theme: theme, daily: DailyStore(state: record)) { _ in }
        }
        try show(view, "zz-daily-calendar")
    }

    // MARK: Drawing

    private func render(_ view: some View, _ name: String) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        let image = try XCTUnwrap(renderer.uiImage, "\(name) did not draw")
        try save(image, name)
    }

    private func show(_ view: some View, _ name: String, wait: TimeInterval = 2.5) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        window.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        try save(image, name)
    }

    private func save(_ image: UIImage, _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let data = image.pngData() else { return }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }
}
