import Foundation

// The rules for joining what this phone has with what the player's iCloud has (`CloudProgress`).
// Pure functions, no storage: the phone and iCloud each hand over a copy and get the joined one
// back. The rules are the owner's (2026-12-18):
// - what only grows takes the larger (bests, XP, lessons, counts) or both (rivals beaten, marks,
//   the army's pieces);
// - what can change either way (a piece's name, the settings, the name friends see) takes the
//   one changed last;
// - a phone that has nothing yet never replaces what iCloud holds.
// Joining a copy with itself, or with one it already contains, changes nothing, so two phones
// settle on the same thing and stop writing.

/// One part of the progress as iCloud keeps it.
struct CloudSection<Value: Codable & Equatable>: Codable, Equatable {
    /// Goes up when the player starts this part over (Erase training progress, Delete my
    /// account). A higher one replaces a lower one whole, so what was erased stays erased.
    var epoch: Int
    /// When this part last changed on the phone that wrote it.
    var stamp: Date
    var value: Value

    init(epoch: Int = 0, stamp: Date = .distantPast, value: Value) {
        self.epoch = epoch
        self.stamp = stamp
        self.value = value
    }

    private enum CodingKeys: String, CodingKey { case epoch, stamp, value }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        epoch = try c.decodeIfPresent(Int.self, forKey: .epoch) ?? 0
        stamp = try c.decodeIfPresent(Date.self, forKey: .stamp) ?? .distantPast
        value = try c.decode(Value.self, forKey: .value)
    }
}

/// The player's place online: the private key their username and online rating hang on.
struct CloudIdentity: Codable, Equatable {
    var playerKey: String?
    /// A username has been picked under this key.
    var hasUsername = false
    /// The name friends see.
    var name = ""

    init(playerKey: String? = nil, hasUsername: Bool = false, name: String = "") {
        self.playerKey = playerKey
        self.hasUsername = hasUsername
        self.name = name
    }

    private enum CodingKeys: String, CodingKey { case playerKey, hasUsername, name }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        playerKey = try c.decodeIfPresent(String.self, forKey: .playerKey)
        hasUsername = try c.decodeIfPresent(Bool.self, forKey: .hasUsername) ?? false
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
    }
}

/// The part of training that travels: lessons, XP, rank, the streak, each skill's level and the
/// vine's diary. The drill boxes and the mistakes saved from games stay on the phone.
struct TrainingCloud: Codable, Equatable {
    var lessonsDone: [String: Date] = [:]
    var xp = 0
    var streak = Streak()
    var sessionsDone = 0
    var placement: Int?
    var skills: [String: SkillRecord] = [:]
    var days: [String: DayNote] = [:]

    init() {}

    init(_ progress: TrainingProgress) {
        lessonsDone = progress.lessonsDone
        xp = progress.xp
        streak = progress.streak
        sessionsDone = progress.sessionsDone
        placement = progress.placement
        skills = progress.skills
        days = progress.days
    }

    /// The phone's training with this part put in its place.
    func applied(to progress: TrainingProgress) -> TrainingProgress {
        var result = progress
        result.lessonsDone = lessonsDone
        result.xp = xp
        result.streak = streak
        result.sessionsDone = sessionsDone
        result.placement = placement
        result.skills = skills
        result.days = days
        return result
    }

    private enum CodingKeys: String, CodingKey { case lessonsDone, xp, streak, sessionsDone, placement, skills, days }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lessonsDone = try c.decodeIfPresent([String: Date].self, forKey: .lessonsDone) ?? [:]
        xp = try c.decodeIfPresent(Int.self, forKey: .xp) ?? 0
        streak = try c.decodeIfPresent(Streak.self, forKey: .streak) ?? Streak()
        sessionsDone = try c.decodeIfPresent(Int.self, forKey: .sessionsDone) ?? 0
        placement = try c.decodeIfPresent(Int.self, forKey: .placement)
        skills = try c.decodeIfPresent([String: SkillRecord].self, forKey: .skills) ?? [:]
        days = try c.decodeIfPresent([String: DayNote].self, forKey: .days) ?? [:]
    }
}

/// The part of the puzzle record that travels: the rating, the counts, the bests and how each
/// theme goes. The puzzles seen lately and the review queue stay on the phone.
struct PuzzleCloud: Codable, Equatable {
    var rating = 1000
    var played = 0
    var solved = 0
    var bestStreak = 0
    var highestRating = 1000
    var rushBest = 0
    var shieldBest = 0
    var themeStats: [String: ThemeRecord] = [:]

    init() {}

    init(_ progress: PuzzleProgress) {
        rating = progress.rating
        played = progress.played
        solved = progress.solved
        bestStreak = progress.bestStreak
        highestRating = progress.highestRating
        rushBest = progress.rushBest
        shieldBest = progress.shieldBest
        themeStats = progress.themeStats
    }

    func applied(to progress: PuzzleProgress) -> PuzzleProgress {
        var result = progress
        result.rating = rating
        result.played = played
        result.solved = solved
        result.bestStreak = bestStreak
        result.highestRating = highestRating
        result.rushBest = rushBest
        result.shieldBest = shieldBest
        result.themeStats = themeStats
        return result
    }

    private enum CodingKeys: String, CodingKey {
        case rating, played, solved, bestStreak, highestRating, rushBest, shieldBest, themeStats
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rating = try c.decodeIfPresent(Int.self, forKey: .rating) ?? 1000
        played = try c.decodeIfPresent(Int.self, forKey: .played) ?? 0
        solved = try c.decodeIfPresent(Int.self, forKey: .solved) ?? 0
        bestStreak = try c.decodeIfPresent(Int.self, forKey: .bestStreak) ?? 0
        highestRating = try c.decodeIfPresent(Int.self, forKey: .highestRating) ?? 1000
        rushBest = try c.decodeIfPresent(Int.self, forKey: .rushBest) ?? 0
        shieldBest = try c.decodeIfPresent(Int.self, forKey: .shieldBest) ?? 0
        themeStats = try c.decodeIfPresent([String: ThemeRecord].self, forKey: .themeStats) ?? [:]
    }
}

/// The rivals: who has been beaten, the marks earned against each, the best Home rating reached,
/// the welcome's answers, and the Home rating as it stands.
struct RivalsCloud: Codable, Equatable {
    /// Rivals beaten, by name in lowercase, in order (`RivalBoardsEarned`).
    var beaten: [String] = []
    /// Each rival's marks, by his slug (`RivalMarks`).
    var marks: [String: [String]] = [:]
    /// The best Home rating reached (`RivalRatingReached`).
    var bestRating = 0
    /// The rival the welcome picked (`RivalLadder.startKey`).
    var startLevel: Int?
    /// The rating the welcome's answer starts the count from (`HomeLadder.startKey`); 0 when unanswered.
    var ratingStart = 0
    /// The Home rating and the games behind it (`RatingStanding`).
    var rating: RatingStanding?

    init() {}

    private enum CodingKeys: String, CodingKey { case beaten, marks, bestRating, startLevel, ratingStart, rating }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        beaten = try c.decodeIfPresent([String].self, forKey: .beaten) ?? []
        marks = try c.decodeIfPresent([String: [String]].self, forKey: .marks) ?? [:]
        bestRating = try c.decodeIfPresent(Int.self, forKey: .bestRating) ?? 0
        startLevel = try c.decodeIfPresent(Int.self, forKey: .startLevel)
        ratingStart = try c.decodeIfPresent(Int.self, forKey: .ratingStart) ?? 0
        rating = c.lenient(RatingStanding.self, forKey: .rating)
    }
}

/// The rooms' best scores kept outside the stores.
struct BestsCloud: Codable, Equatable {
    /// See ahead: the longest run (`CalculationView.bestStreakKey`).
    var calculation = 0
    /// Guess the move: the best score at each game, in percent.
    var guess: [String: Int] = [:]

    init() {}

    private enum CodingKeys: String, CodingKey { case calculation, guess }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        calculation = try c.decodeIfPresent(Int.self, forKey: .calculation) ?? 0
        guess = try c.decodeIfPresent([String: Int].self, forKey: .guess) ?? [:]
    }
}

/// One setting's value, whatever its kind.
enum CloudSetting: Codable, Equatable {
    case flag(Bool)
    case number(Int)
    case decimal(Double)
    case text(String)
}

enum CloudMerge {

    // MARK: A whole part

    /// What both the phone and iCloud should hold. With no copy in iCloud it is the phone's. A
    /// part started over more recently (a higher `epoch`) replaces the other whole. Otherwise
    /// the two are joined by `merge`, which is told which was changed last; when neither is
    /// newer, iCloud's counts as the newer, so a phone that has changed nothing gives way.
    static func settle<Value: Codable & Equatable>(device: CloudSection<Value>, cloud: CloudSection<Value>?,
                              merge: (_ newer: Value, _ older: Value) -> Value) -> CloudSection<Value> {
        guard let cloud else { return device }
        if cloud.epoch != device.epoch { return cloud.epoch > device.epoch ? cloud : device }
        let value = device.stamp > cloud.stamp ? merge(device.value, cloud.value) : merge(cloud.value, device.value)
        return CloudSection(epoch: device.epoch, stamp: max(device.stamp, cloud.stamp), value: value)
    }

    // MARK: The streak

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    /// A day name ("2026-12-18") as a count of days, so two can be subtracted.
    private static func dayIndex(_ day: String?) -> Int? {
        guard let day, let date = Trainer.date(from: day, calendar: utc) else { return nil }
        return Int((date.timeIntervalSinceReferenceDate / 86_400).rounded())
    }

    private static func dayName(_ index: Int) -> String {
        Trainer.dayString(Date(timeIntervalSinceReferenceDate: Double(index) * 86_400), calendar: utc)
    }

    /// Two streaks as one. The best is the larger. The run is the one that reaches the later
    /// day; when it began on or right after the other's last day, the two are one run and their
    /// days add up (a new phone's first day carries on the old phone's 200). One missed day
    /// between them is forgiven as the week's rest day, as it would have been on one phone.
    static func streak(_ a: Streak, _ b: Streak) -> Streak {
        var merged: Streak
        let aDay = a.lastDay ?? "", bDay = b.lastDay ?? ""
        if aDay == bDay {
            merged = a
            merged.current = max(a.current, b.current)
            merged.restDay = [a.restDay, b.restDay].compactMap { $0 }.max()
        } else {
            let late = aDay > bDay ? a : b
            let early = aDay > bDay ? b : a
            merged = late
            if let lateIndex = dayIndex(late.lastDay), let earlyIndex = dayIndex(early.lastDay), early.current > 0 {
                let rests = Set([early.restDay, late.restDay].compactMap { dayIndex($0) })
                // A forgiven day is not a day of the run (`Trainer.streak` adds one after it, not
                // two), so a run with one in it began a day earlier than its count says.
                let restInLate = dayIndex(late.restDay).map { $0 < lateIndex && $0 >= lateIndex - late.current } ?? false
                let lateStart = lateIndex - max(late.current - 1, 0) - (restInLate ? 1 : 0)
                if lateStart <= earlyIndex + 1 {
                    // The later run began no later than the day after the earlier one ended.
                    let forgiven = rests.filter { $0 > earlyIndex && $0 < lateIndex }.count
                    let sum = early.current + (lateIndex - earlyIndex) - forgiven
                    // Only the last rest day is kept, and rest days are six days apart or more. A
                    // later count that is short of the sum by no more than the others that fit in
                    // between is the same run, further on.
                    let unseen = rests.filter { $0 > earlyIndex && $0 < lateIndex }.max().map { ($0 - earlyIndex - 1) / 6 } ?? 0
                    merged.current = late.current >= sum - unseen ? late.current : sum
                    merged.restDay = [early.restDay, late.restDay].compactMap { $0 }.max()
                } else if lateStart == earlyIndex + 2, rests.allSatisfy({ lateStart - $0 >= 7 }) {
                    // One day missed between them, and the week's rest day was free.
                    merged.current = early.current + late.current
                    merged.restDay = dayName(earlyIndex + 1)
                }
            }
        }
        merged.best = max(a.best, b.best, merged.current)
        return merged
    }

    // MARK: The daily habit

    static func daily(newer: DailyRecord, older: DailyRecord) -> DailyRecord {
        var merged = newer
        merged.streak = streak(newer.streak, older.streak)
        // Today's counts: the later day's, or the larger on the same day.
        let newerDay = newer.day ?? "", olderDay = older.day ?? ""
        if newerDay == olderDay {
            merged.puzzlesSolved = max(newer.puzzlesSolved, older.puzzlesSolved)
        } else if olderDay > newerDay {
            merged.day = older.day
            merged.puzzlesSolved = older.puzzlesSolved
        }
        // Today's Move: the later day's; found on either phone is found.
        let newerMove = newer.moveDay ?? "", olderMove = older.moveDay ?? ""
        if newerMove == olderMove {
            merged.moveFound = newer.moveFound || older.moveFound
            merged.moveNumber = newer.moveNumber ?? older.moveNumber
        } else if olderMove > newerMove {
            merged.moveDay = older.moveDay
            merged.moveNumber = older.moveNumber
            merged.moveFound = older.moveFound
        }
        merged.moveResults = older.moveResults.merging(newer.moveResults) { _, fromNewer in fromNewer }
        if newer.hours.isEmpty { merged.hours = older.hours }
        merged.marks = Array(Set(newer.marks + older.marks)).sorted()
        if let theirs = older.lastMark {
            if let ours = newer.lastMark {
                if (theirs.day, theirs.days) > (ours.day, ours.days) { merged.lastMark = theirs }
            } else {
                merged.lastMark = theirs
            }
        }
        merged.seeded = newer.seeded || older.seeded
        merged.reminderAsked = newer.reminderAsked || older.reminderAsked
        return merged
    }

    // MARK: The army

    /// One piece's two records as one: every count is the larger, every set holds both. The
    /// name is the one given last, unless that copy has fought less (a new phone's first game
    /// never renames a veteran).
    static func piece(newer: PieceRecord, older: PieceRecord) -> PieceRecord {
        var merged = newer
        merged.name = newer.xp >= older.xp ? newer.name ?? older.name : older.name ?? newer.name
        merged.games = max(newer.games, older.games)
        merged.wins = max(newer.wins, older.wins)
        merged.survivedWins = max(newer.survivedWins, older.survivedWins)
        merged.captures = max(newer.captures, older.captures)
        merged.captureValue = max(newer.captureValue, older.captureValue)
        merged.mates = max(newer.mates, older.mates)
        merged.promotions = max(newer.promotions, older.promotions)
        merged.falls = max(newer.falls, older.falls)
        merged.xp = max(newer.xp, older.xp)
        merged.honors = max(newer.honors, older.honors)
        merged.takenBy = newer.takenBy.merging(older.takenBy) { max($0, $1) }
        merged.revenge = newer.revenge.union(older.revenge)
        merged.trophies = newer.trophies.union(older.trophies)
        merged.escapes = max(newer.escapes, older.escapes)
        merged.streakMarks = newer.streakMarks.union(older.streakMarks)
        return merged
    }

    /// Two armies as one: every piece either has, each joined (`piece`). Who is held prisoner,
    /// and the last game counted, come from the copy changed last, unless it has fought less.
    static func army(newer: ArmyStore.Army, older: ArmyStore.Army) -> ArmyStore.Army {
        var merged = newer
        for (slot, theirs) in older.records {
            if let ours = newer.records[slot] {
                merged.records[slot] = piece(newer: ours, older: theirs)
            } else {
                merged.records[slot] = theirs
            }
        }
        let newerXP = newer.records.values.reduce(0) { $0 + $1.xp }
        let olderXP = older.records.values.reduce(0) { $0 + $1.xp }
        if olderXP > newerXP {
            merged.captives = older.captives
            merged.lastGameID = older.lastGameID
        }
        return merged
    }

    // MARK: Training and puzzles

    static func training(newer: TrainingCloud, older: TrainingCloud) -> TrainingCloud {
        var merged = newer
        // A lesson done on either phone is done, from the first time.
        merged.lessonsDone = newer.lessonsDone.merging(older.lessonsDone) { min($0, $1) }
        merged.xp = max(newer.xp, older.xp)
        merged.streak = streak(newer.streak, older.streak)
        merged.sessionsDone = max(newer.sessionsDone, older.sessionsDone)
        merged.placement = newer.placement ?? older.placement
        // Each skill from the phone that has practiced it more.
        merged.skills = newer.skills.merging(older.skills) { ours, theirs in theirs.attempts > ours.attempts ? theirs : ours }
        // Each day of the diary from the phone that did more that day.
        merged.days = newer.days.merging(older.days) { ours, theirs in theirs.xp > ours.xp ? theirs : ours }
        return merged
    }

    static func puzzles(newer: PuzzleCloud, older: PuzzleCloud) -> PuzzleCloud {
        var merged = newer
        // The rating goes with the phone that has played more puzzles.
        if older.played > newer.played { merged.rating = older.rating }
        merged.played = max(newer.played, older.played)
        merged.solved = max(newer.solved, older.solved)
        merged.bestStreak = max(newer.bestStreak, older.bestStreak)
        merged.highestRating = max(newer.highestRating, older.highestRating)
        merged.rushBest = max(newer.rushBest, older.rushBest)
        merged.shieldBest = max(newer.shieldBest, older.shieldBest)
        merged.themeStats = newer.themeStats.merging(older.themeStats) { ours, theirs in
            theirs.attempts > ours.attempts ? theirs : ours
        }
        return merged
    }

    static func endgames(newer: [String: EndgameRecord], older: [String: EndgameRecord]) -> [String: EndgameRecord] {
        newer.merging(older) { ours, theirs in
            var merged = ours
            merged.firstDone = min(ours.firstDone, theirs.firstDone)
            merged.lastDone = max(ours.lastDone, theirs.lastDone)
            merged.completions = max(ours.completions, theirs.completions)
            merged.clean = ours.clean || theirs.clean
            merged.bestMoves = [ours.bestMoves, theirs.bestMoves].compactMap { $0 }.min()
            return merged
        }
    }

    // MARK: Rivals, the rating and the rooms' bests

    /// A rival's marks in the order they are kept (`RivalMark.allCases`), each once.
    static func marks(_ raw: [String]) -> [String] {
        RivalMark.allCases.map(\.rawValue).filter { raw.contains($0) }
    }

    /// The rating that stands: the one from the game played last.
    static func rating(_ a: RatingStanding?, _ b: RatingStanding?) -> RatingStanding? {
        guard let a else { return b }
        guard let b else { return a }
        return (b.asOf, b.games, b.rating) > (a.asOf, a.games, a.rating) ? b : a
    }

    static func rivals(newer: RivalsCloud, older: RivalsCloud) -> RivalsCloud {
        var merged = newer
        merged.beaten = Set(newer.beaten).union(older.beaten).sorted()
        merged.marks = newer.marks.merging(older.marks) { ours, theirs in marks(ours + theirs) }
        merged.bestRating = max(newer.bestRating, older.bestRating)
        merged.startLevel = [newer.startLevel, older.startLevel].compactMap { $0 }.max()
        merged.ratingStart = max(newer.ratingStart, older.ratingStart)
        merged.rating = rating(newer.rating, older.rating)
        return merged
    }

    static func bests(newer: BestsCloud, older: BestsCloud) -> BestsCloud {
        var merged = newer
        merged.calculation = max(newer.calculation, older.calculation)
        merged.guess = newer.guess.merging(older.guess) { max($0, $1) }
        return merged
    }

    // MARK: Settings

    /// The settings changed last, each one; a setting only the other copy has is kept.
    static func settings(newer: [String: CloudSetting], older: [String: CloudSetting]) -> [String: CloudSetting] {
        older.merging(newer) { _, fromNewer in fromNewer }
    }

    // MARK: Who the player is online

    /// What the phone and iCloud should each hold. They end up the same, except when each
    /// already has a username under a different key: then neither is touched (two phones that
    /// each made an account before this was kept in iCloud stay as they are).
    static func identity(device: CloudIdentity, cloud: CloudIdentity,
                         deviceIsNewer: Bool) -> (device: CloudIdentity, cloud: CloudIdentity) {
        let name = deviceIsNewer
            ? (device.name.isEmpty ? cloud.name : device.name)
            : (cloud.name.isEmpty ? device.name : cloud.name)
        var settled: CloudIdentity
        if device.playerKey == nil || device.playerKey == cloud.playerKey {
            // A phone with no key yet takes iCloud's.
            settled = cloud
            settled.hasUsername = cloud.hasUsername || (device.playerKey != nil && device.hasUsername)
        } else if cloud.playerKey == nil {
            settled = device
        } else if !device.hasUsername {
            // A key nobody picked a username under gives way to iCloud's.
            settled = cloud
        } else if !cloud.hasUsername {
            settled = device
        } else {
            return (device, cloud)
        }
        settled.name = name
        return (settled, settled)
    }
}
