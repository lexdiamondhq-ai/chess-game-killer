import Foundation

/// Everything the app remembers about a learner's training. Saved as JSON.
///
/// Every struct here reads any saved version: a key a file doesn't have yet keeps its default,
/// and a mistake that can't be read is dropped rather than losing the rest. A new field must
/// follow the same rule, so an update never wipes a learner's progress.
struct TrainingProgress: Codable, Equatable {
    var skills: [String: SkillRecord] = [:]
    var items: [String: ItemRecord] = [:]
    var lessonsDone: [String: Date] = [:]
    /// Positions where the learner went wrong in a game, to practice later.
    var mistakes: [GameMistake] = []
    var xp = 0
    var streak = Streak()
    var sessionsDone = 0
    /// How the last session went, from 0 to 1, so the next one can be gentler.
    var lastAccuracy: Double?
    /// The rating from the level check, when the learner took it.
    var placement: Int?
    /// A short diary of each day of training, keyed "yyyy-MM-dd": the leaves on Learn's vine.
    var days: [String: DayNote] = [:]

    init() {}

    private enum CodingKeys: String, CodingKey {
        case skills, items, lessonsDone, mistakes, xp, streak, sessionsDone, lastAccuracy, placement, days
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        skills = try c.decodeIfPresent([String: SkillRecord].self, forKey: .skills) ?? [:]
        items = try c.decodeIfPresent([String: ItemRecord].self, forKey: .items) ?? [:]
        lessonsDone = try c.decodeIfPresent([String: Date].self, forKey: .lessonsDone) ?? [:]
        mistakes = try c.decodeIfPresent([Lossy<GameMistake>].self, forKey: .mistakes)?.compactMap(\.value) ?? []
        xp = try c.decodeIfPresent(Int.self, forKey: .xp) ?? 0
        streak = try c.decodeIfPresent(Streak.self, forKey: .streak) ?? Streak()
        sessionsDone = try c.decodeIfPresent(Int.self, forKey: .sessionsDone) ?? 0
        lastAccuracy = try c.decodeIfPresent(Double.self, forKey: .lastAccuracy)
        placement = try c.decodeIfPresent(Int.self, forKey: .placement)
        days = try c.decodeIfPresent([String: DayNote].self, forKey: .days) ?? [:]
    }
}

extension TrainingProgress {
    /// Days saved in the phone's own calendar by an older build, renamed (`Trainer.gregorianDay`).
    mutating func renameOldDays(calendar: Calendar = .current, now: Date = .now) {
        let fix: (String) -> String = { Trainer.gregorianDay($0, writtenIn: calendar, now: now) }
        streak.lastDay = streak.lastDay.map(fix)
        streak.restDay = streak.restDay.map(fix)
        days = Dictionary(days.map { (fix($0.key), $0.value) }, uniquingKeysWith: { kept, _ in kept })
    }
}

/// One day of training, as the vine on Learn remembers it: the XP earned and what was done.
struct DayNote: Codable, Equatable {
    var xp = 0
    /// What the day held, in the order it happened, like "Forks" or "Fixed a mistake from your games".
    var highlights: [String] = []

    init(xp: Int = 0, highlights: [String] = []) {
        self.xp = xp
        self.highlights = highlights
    }

    private enum CodingKeys: String, CodingKey { case xp, highlights }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        xp = try c.decodeIfPresent(Int.self, forKey: .xp) ?? 0
        highlights = try c.decodeIfPresent([String].self, forKey: .highlights) ?? []
    }
}

/// A learner's level at one skill, on the same scale as drill ratings.
struct SkillRecord: Codable, Equatable {
    var rating: Double = Trainer.startingRating
    var attempts = 0
    var solved = 0
    /// Patterns found or missed in real games.
    var gameHits = 0
    var gameMisses = 0
    var lastPracticed: Date?

    init(rating: Double = Trainer.startingRating, attempts: Int = 0, solved: Int = 0,
         gameHits: Int = 0, gameMisses: Int = 0, lastPracticed: Date? = nil) {
        self.rating = rating
        self.attempts = attempts
        self.solved = solved
        self.gameHits = gameHits
        self.gameMisses = gameMisses
        self.lastPracticed = lastPracticed
    }

    private enum CodingKeys: String, CodingKey { case rating, attempts, solved, gameHits, gameMisses, lastPracticed }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rating = try c.decodeIfPresent(Double.self, forKey: .rating) ?? Trainer.startingRating
        attempts = try c.decodeIfPresent(Int.self, forKey: .attempts) ?? 0
        solved = try c.decodeIfPresent(Int.self, forKey: .solved) ?? 0
        gameHits = try c.decodeIfPresent(Int.self, forKey: .gameHits) ?? 0
        gameMisses = try c.decodeIfPresent(Int.self, forKey: .gameMisses) ?? 0
        lastPracticed = try c.decodeIfPresent(Date.self, forKey: .lastPracticed)
    }
}

/// Spaced-repetition state for one drill the learner has seen.
struct ItemRecord: Codable, Equatable {
    /// Leitner box: 0 is new or just missed, 5 is well known.
    var box = 0
    var due: Date
    var attempts = 0
    var lastSeen: Date
    var lastSolved = false

    init(box: Int = 0, due: Date, attempts: Int = 0, lastSeen: Date, lastSolved: Bool = false) {
        self.box = box
        self.due = due
        self.attempts = attempts
        self.lastSeen = lastSeen
        self.lastSolved = lastSolved
    }

    private enum CodingKeys: String, CodingKey { case box, due, attempts, lastSeen, lastSolved }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        box = try c.decodeIfPresent(Int.self, forKey: .box) ?? 0
        lastSeen = try c.decodeIfPresent(Date.self, forKey: .lastSeen) ?? .now
        due = try c.decodeIfPresent(Date.self, forKey: .due) ?? lastSeen
        attempts = try c.decodeIfPresent(Int.self, forKey: .attempts) ?? 0
        lastSolved = try c.decodeIfPresent(Bool.self, forKey: .lastSolved) ?? false
    }
}

/// A position from one of the learner's games where a better move was missed.
struct GameMistake: Codable, Hashable, Identifiable {
    let id: String
    /// The position before the learner's move.
    let fen: String
    /// The engine's move there, in engine notation.
    let best: String
    let played: String
    let skill: String
    let title: String
    let created: Date
    var box = 0
    var due: Date
    var attempts = 0
    var fixed = false

    init(id: String, fen: String, best: String, played: String, skill: String, title: String,
         created: Date, box: Int = 0, due: Date, attempts: Int = 0, fixed: Bool = false) {
        self.id = id
        self.fen = fen
        self.best = best
        self.played = played
        self.skill = skill
        self.title = title
        self.created = created
        self.box = box
        self.due = due
        self.attempts = attempts
        self.fixed = fixed
    }

    private enum CodingKeys: String, CodingKey {
        case id, fen, best, played, skill, title, created, box, due, attempts, fixed
    }

    /// The position and the moves are the mistake; everything else keeps a default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        fen = try c.decode(String.self, forKey: .fen)
        best = try c.decode(String.self, forKey: .best)
        played = try c.decodeIfPresent(String.self, forKey: .played) ?? ""
        skill = try c.decodeIfPresent(String.self, forKey: .skill) ?? ""
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? .now
        box = try c.decodeIfPresent(Int.self, forKey: .box) ?? 0
        due = try c.decodeIfPresent(Date.self, forKey: .due) ?? created
        attempts = try c.decodeIfPresent(Int.self, forKey: .attempts) ?? 0
        fixed = try c.decodeIfPresent(Bool.self, forKey: .fixed) ?? false
    }
}

struct Streak: Codable, Equatable {
    var current = 0
    var best = 0
    /// Last day with training, as "yyyy-MM-dd" in the learner's time zone.
    var lastDay: String?
    /// The most recent day that was forgiven as a rest day.
    var restDay: String?

    init(current: Int = 0, best: Int = 0, lastDay: String? = nil, restDay: String? = nil) {
        self.current = current
        self.best = best
        self.lastDay = lastDay
        self.restDay = restDay
    }

    private enum CodingKeys: String, CodingKey { case current, best, lastDay, restDay }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        current = try c.decodeIfPresent(Int.self, forKey: .current) ?? 0
        best = try c.decodeIfPresent(Int.self, forKey: .best) ?? 0
        lastDay = try c.decodeIfPresent(String.self, forKey: .lastDay)
        restDay = try c.decodeIfPresent(String.self, forKey: .restDay)
    }
}

/// How a drill went.
enum Outcome: String, Codable {
    case firstTry
    case withHint
    case afterMistake
    case missed

    /// Score for the rating update: solving cleanly counts most.
    var score: Double {
        switch self {
        case .firstTry: return 1
        case .withHint: return 0.6
        case .afterMistake: return 0.35
        case .missed: return 0
        }
    }

    var solved: Bool { self != .missed }

    /// Effort always earns something.
    var xp: Int {
        switch self {
        case .firstTry: return 10
        case .withHint: return 6
        case .afterMistake: return 5
        case .missed: return 2
        }
    }
}

/// The rules of the training: how levels move, when things come back for
/// review, and how streaks forgive a missed day. Pure functions, easy to test.
enum Trainer {
    static let startingRating = 600.0
    static let ratingRange = 200.0...2400.0
    /// Days until a drill comes back, by Leitner box.
    static let reviewDays = [0, 1, 3, 7, 16, 35]

    static let lessonXP = 40
    static let sessionXP = 30
    static let gamePatternXP = 15
    static let mistakeFixedXP = 15

    /// Chance of solving a drill of `difficulty` at `rating` (Elo formula).
    static func expected(rating: Double, difficulty: Double) -> Double {
        1 / (1 + pow(10, (difficulty - rating) / 400))
    }

    /// Moves fast at first, then settles, so a few drills find the right level.
    static func kFactor(attempts: Int) -> Double {
        switch attempts {
        case ..<8: return 56
        case ..<25: return 36
        default: return 22
        }
    }

    static func updated(_ record: SkillRecord, difficulty: Double, outcome: Outcome, weight: Double = 1, at date: Date) -> SkillRecord {
        var record = record
        let k = kFactor(attempts: record.attempts) * weight
        let change = k * (outcome.score - expected(rating: record.rating, difficulty: difficulty))
        record.rating = min(ratingRange.upperBound, max(ratingRange.lowerBound, record.rating + change))
        record.attempts += 1
        if outcome.solved { record.solved += 1 }
        record.lastPracticed = date
        return record
    }

    /// Leitner spacing: solved moves up a box, missed goes back to tomorrow.
    static func scheduled(box: Int, outcome: Outcome, at date: Date, calendar: Calendar = .current) -> (box: Int, due: Date) {
        let newBox: Int
        switch outcome {
        case .firstTry: newBox = min(box + 1, reviewDays.count - 1)
        case .withHint, .afterMistake: newBox = max(1, box)
        case .missed: newBox = 1
        }
        let due = calendar.date(byAdding: .day, value: reviewDays[newBox], to: date) ?? date
        return (newBox, due)
    }

    private static func gregorian(_ calendar: Calendar) -> Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = calendar.timeZone
        return result
    }

    static func dayString(_ date: Date, calendar: Calendar = .current) -> String {
        let g = gregorian(calendar)
        let parts = g.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Counts a day of training. One missed day a week is forgiven as a rest
    /// day, because breaking a streak is the fastest way to make people quit.
    static func streak(_ streak: Streak, trainingOn date: Date, calendar: Calendar = .current) -> (streak: Streak, usedRestDay: Bool) {
        let g = gregorian(calendar)
        var s = streak
        let today = dayString(date, calendar: g)
        guard s.lastDay != today else { return (s, false) }
        var usedRest = false
        if let last = s.lastDay, let lastDate = Self.date(from: last, calendar: g) {
            let gap = g.dateComponents([.day], from: g.startOfDay(for: lastDate),
                                       to: g.startOfDay(for: date)).day ?? 99
            // The clock went backwards (a time zone change, say): still the same day.
            guard gap > 0 else { return (s, false) }
            if gap == 1 {
                s.current += 1
            } else if gap == 2, canRest(s, on: date, calendar: g) {
                s.current += 1
                s.restDay = dayString(g.date(byAdding: .day, value: -1, to: date) ?? date, calendar: g)
                usedRest = true
            } else {
                s.current = 1
            }
        } else {
            s.current = 1
        }
        s.lastDay = today
        s.best = max(s.best, s.current)
        return (s, usedRest)
    }

    /// Whether the streak is still alive today (trained today or yesterday,
    /// or the day before with a rest day available).
    static func isAlive(_ streak: Streak, on date: Date, calendar: Calendar = .current) -> Bool {
        let g = gregorian(calendar)
        guard let last = streak.lastDay, let lastDate = Self.date(from: last, calendar: g) else { return false }
        let gap = g.dateComponents([.day], from: g.startOfDay(for: lastDate),
                                   to: g.startOfDay(for: date)).day ?? 99
        return gap <= 1 || (gap == 2 && canRest(streak, on: date, calendar: g))
    }

    private static func canRest(_ streak: Streak, on date: Date, calendar: Calendar) -> Bool {
        let g = gregorian(calendar)
        guard let rest = streak.restDay, let restDate = Self.date(from: rest, calendar: g) else { return true }
        let since = g.dateComponents([.day], from: g.startOfDay(for: restDate),
                                     to: g.startOfDay(for: date)).day ?? 99
        return since >= 7
    }

    static func date(from day: String, calendar: Calendar = .current) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return gregorian(calendar).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// A day name saved by an older build, which wrote days in the phone's own calendar
    /// ("2569-12-17" on a Buddhist-calendar phone, "0008-12-17" on a Japanese one), as the
    /// Gregorian name every build writes now. A name that is already Gregorian comes back
    /// unchanged, so this is safe to run on every launch.
    static func gregorianDay(_ day: String, writtenIn calendar: Calendar = .current, now: Date = .now) -> String {
        guard calendar.identifier != .gregorian else { return day }
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return day }
        // The app's first day is in 2026: a year from then up to next year is Gregorian already.
        let thisYear = gregorian(calendar).component(.year, from: now)
        guard !(2026...(thisYear + 1)).contains(parts[0]) else { return day }
        let era = calendar.component(.era, from: now)
        guard let date = calendar.date(from: DateComponents(era: era, year: parts[0], month: parts[1], day: parts[2]))
        else { return day }
        return dayString(date, calendar: calendar)
    }

    /// 0 = not started, 1 = learned, 2 = strong, 3 = mastered.
    static func level(of record: SkillRecord?, bands: SkillBands, lessonDone: Bool) -> Int {
        guard let record else { return lessonDone ? 1 : 0 }
        if record.attempts >= 20, record.rating >= bands.mastered { return 3 }
        if record.attempts >= 8, record.rating >= bands.strong { return 2 }
        if lessonDone || record.attempts >= 3 { return 1 }
        return 0
    }

    /// Progress toward mastery from 0 to 1, for the glowing rings.
    static func mastery(of record: SkillRecord?, bands: SkillBands) -> Double {
        guard let record, record.attempts > 0 else { return 0 }
        let low = bands.learned - 200
        let fraction = (record.rating - low) / max(1, bands.mastered - low)
        let confidence = min(1, Double(record.attempts) / 20)
        return min(1, max(0, fraction)) * (0.4 + 0.6 * confidence)
    }
}
