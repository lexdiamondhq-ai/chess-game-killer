import Foundation

/// One thing a finished game gave the player. The end-of-game summary hands them over one at a
/// time, in this order (Alex picked "prizes one at a time", 2026-11-28): what the game did to
/// the rating, one card from the army, a rival's coin for the Trophy Hall, and the marks earned
/// against him (`RivalMark`). The army gives one card at most, and a quiet line for the rest
/// (Alex picked "keep it, tidy it", 2026-12-09: the extra cards were too much).
enum Prize: Equatable, Identifiable {
    case rating(RatingChange)
    case hero(MatchHero)
    case army(ArmyNews)
    /// The army's other news from this game, this many items: a quiet line that opens the army.
    case armyMore(Int)
    case coin(RivalCoinWon)
    case mark(RivalMarkWon)

    /// The same for a prize however its words change: a piece renamed on its row is the same prize.
    var id: String {
        switch self {
        case .rating: return "rating"
        case .hero(let hero): return "hero-\(hero.slot.rawValue)"
        case .army(let news): return "army-\(news.id)"
        case .armyMore: return "army-more"
        case .coin(let coin): return "coin-\(coin.level.rawValue)"
        case .mark(let won): return "mark-\(won.level.rawValue)-\(won.mark.rawValue)"
        }
    }

    /// A card or line from the army.
    var isArmy: Bool {
        switch self {
        case .hero, .army, .armyMore: return true
        case .rating, .coin, .mark: return false
        }
    }

    /// How a prize lands as it is handed over.
    enum Feel: Equatable {
        /// Good news: one soft tick, and a light tap in the hand.
        case gift
        /// A piece taken prisoner: a warning in the hand, and no tick.
        case blow
        /// Nothing won: a rating that fell or stood still arrives in silence.
        case quiet
    }

    var feel: Feel {
        switch self {
        case .rating(let change): return change.rose ? .gift : .quiet
        case .hero, .coin, .mark: return .gift
        case .army(let news): return news.isBadNews ? .blow : .gift
        case .armyMore: return .quiet
        }
    }

    /// One game's prizes, in the order they are handed over.
    static func all(rating: RatingChange?, hero: MatchHero?, news: [ArmyNews], coin: RivalCoinWon?,
                    marks: [RivalMarkWon] = []) -> [Prize] {
        var prizes: [Prize] = []
        if let rating { prizes.append(.rating(rating)) }
        prizes += army(hero: hero, news: news)
        if let coin { prizes.append(.coin(coin)) }
        for mark in marks { prizes.append(.mark(mark)) }
        return prizes
    }

    /// The army's part: one card, then one quiet line for everything else. The card is news the
    /// player has to see (a piece taken prisoner, or one that has just earned its name and can be
    /// renamed right there), else the Piece of the Match, else the biggest news. The Piece of the
    /// Match is not counted again when the card is news about the same piece.
    static func army(hero: MatchHero?, news: [ArmyNews]) -> [Prize] {
        let mustSee = news.first { $0.isBadNews || ($0.kind == .promoted && $0.rank == .veteran) }
        var prizes: [Prize] = []
        var rest = 0
        if let mustSee {
            prizes.append(.army(mustSee))
            rest = news.count - 1
            if let hero, hero.slot != mustSee.slot { rest += 1 }
        } else if let hero {
            prizes.append(.hero(hero))
            rest = news.count
        } else if let first = news.first {
            prizes.append(.army(first))
            rest = news.count - 1
        }
        if rest > 0 { prizes.append(.armyMore(rest)) }
        return prizes
    }
}

/// What one game did to the rating on Home (`HomeLadder.yourRating`).
struct RatingChange: Equatable {
    /// The rating before the game. Nil when this game is the one that gave the player a rating
    /// (the third one finished).
    let before: Int?
    let now: Int
    /// No game before this one left the rating as high.
    let isBest: Bool
    /// Why the game counted for less than a plain one, said gently under the numbers: it was
    /// won with the coach's moves, or it was practice from a set-up position. Nil otherwise.
    var caveat: String? = nil

    static let helpedCaveat = "Won with help: half rating"
    static let practiceCaveat = "Practice game: no rating"

    /// The rating went up, or there is one for the first time.
    var rose: Bool { before.map { now > $0 } ?? true }

    /// How far it moved: 16, or -12. Nil when there was none before, or it stood still.
    var moved: Int? {
        guard let before, before != now else { return nil }
        return now - before
    }

    /// "+16" or "−12", with a real minus sign.
    var movedText: String? {
        moved.map { $0 > 0 ? "+\($0)" : "−\(-$0)" }
    }

    /// The small line under the numbers. Nil when there is nothing more to say.
    var note: String? {
        if let caveat { return caveat }
        if before == nil { return "Your first rating" }
        return isBest ? "Your best yet" : nil
    }

    /// The whole row in one sentence, for VoiceOver.
    var spoken: String {
        var words = "Rating \(now)"
        if let before, let moved {
            words += ", \(moved > 0 ? "up" : "down") \(abs(moved)) from \(before)"
        }
        if let note { words += ". \(note)" }
        return words
    }
}

extension RatingChange {
    /// What `game` did to the rating the games before it gave. `games` are the saved games,
    /// with or without `game` itself; `start` is the rating the first game is counted from;
    /// `bestBefore` is the best rating this device remembered before the game was counted
    /// (it remembers further back than the saved games go).
    /// Nil until there is a rating to show (three finished games), and for a game left unfinished.
    init?(after game: SavedGame, among games: [SavedGame], start: Double, bestBefore: Int) {
        guard game.result != .unfinished else { return nil }
        let earlier = games.filter { $0.id != game.id }.sorted { $0.date < $1.date }
        guard let now = HomeLadder(games: earlier + [game], start: start).yourRating else { return nil }
        let before = HomeLadder(games: earlier, start: start).yourRating
        var best = false
        if let before, now > before {
            // The highest the saved games stood at any point before this one.
            var peak = before
            for count in 0..<earlier.count {
                if let rating = HomeLadder(games: Array(earlier.prefix(count + 1)), start: start).yourRating {
                    peak = max(peak, rating)
                }
            }
            best = now > max(peak, bestBefore)
        }
        var caveat: String?
        if game.isPractice {
            caveat = Self.practiceCaveat
        } else if game.isHelpedWin, game.level != nil {
            caveat = Self.helpedCaveat
        }
        self.init(before: before, now: now, isBest: best, caveat: caveat)
    }
}

/// A rival's coin won for the Trophy Hall: the player's first win over him.
struct RivalCoinWon: Equatable {
    let level: MatchController.Level
    /// How many of the rivals are beaten now, this one among them.
    let beaten: Int

    /// The line under the coin's headline, in the Trophy Hall's own words.
    var note: String {
        let all = MatchController.Level.allCases.count
        return beaten >= all ? "All six rivals beaten. The hall is full." : "\(beaten) of \(all) rivals beaten"
    }
}

extension RivalCoinWon {
    /// The coin `game` won, when it is the player's first win over its rival. `games` are the
    /// saved games, with or without `game` itself; `remembered` are the rivals this device
    /// remembered as beaten before the game was counted, by name in lowercase
    /// (`RivalBoardsEarned`, which remembers further back than the saved games go).
    init?(by game: SavedGame, among games: [SavedGame], remembered: Set<String>) {
        guard game.result == .win, !game.isImported,
              let level = game.level.flatMap(MatchController.Level.init(rawValue:)) else { return nil }
        let earlier = games.filter { $0.id != game.id }
        let before = remembered.union(RivalBoardsEarned.beaten(in: earlier))
        guard !RivalLadder(beatenNames: before).beaten(level.rival) else { return nil }
        let now = RivalLadder(beatenNames: before.union(RivalBoardsEarned.beaten(in: [game])))
        // A game kept under a name its rival never had wins no coin (no game played here is).
        guard now.beaten(level.rival) else { return nil }
        self.init(level: level, beaten: MatchController.Level.allCases.filter { now.beaten($0.rival) }.count)
    }
}

/// How the summary hands a game's prizes over: one at a time, a beat apart.
enum PrizeGiving {
    /// The first prize arrives this long after the summary, once its four numbers have counted
    /// up, and each one after it this much later.
    static let first: TimeInterval = 1.0
    static let gap: TimeInterval = 1.0
    /// The rating takes this long to count from the old number to the new one, as long as the
    /// numbers above it take.
    static let count: TimeInterval = 0.7
}

@MainActor
extension PrizeGiving {
    /// The prizes of the newest finished game that have been handed over already, by id. Kept
    /// in memory: a summary closed and opened again shows them at once, with no second moment.
    private static var handed: (game: UUID, prizes: Set<String>)?

    static func given(in game: UUID) -> Set<String> {
        guard let handed, handed.game == game else { return [] }
        return handed.prizes
    }

    static func give(_ prizes: Set<String>, in game: UUID) {
        handed = (game: game, prizes: prizes)
    }
}
