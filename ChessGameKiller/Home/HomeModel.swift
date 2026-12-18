import ChessKit
import Foundation

// What the home screen shows, worked out from the stores, so the views only draw it.
// Kept apart from the views so it can be tested without drawing anything.

/// The chess clock card at the foot of the board: the game you left, or the next one, set up and ready.
struct HomeUpNext: Equatable {
    enum Kind: Equatable {
        /// A game under way.
        case resume
        /// The next game, set up as last time.
        case ready
        /// Nothing played yet: a first game against the gentlest rival.
        case firstGame
    }

    let kind: Kind
    let level: MatchController.Level
    /// Your side. For a side picked at random, the side shown is White.
    let playerColor: Piece.Color
    let randomSide: Bool
    let timeControl: TimeControl
    /// Time left on each clock, for a timed game under way.
    let yourTime: Duration?
    let theirTime: Duration?
    /// Whose turn it is in the game under way (White's in a game not started yet).
    let yourMove: Bool
    /// The move number now, from the position (1 before any move).
    let moveNumber: Int
    /// Plies played so far.
    let plies: Int
    var rival: Rival { level.rival }
    var inProgress: Bool { kind == .resume }

    /// The side to move, so its face of the clock is the lit one.
    var sideToMove: Piece.Color {
        inProgress ? (yourMove ? playerColor : playerColor.opposite) : .white
    }

    /// The game under way, or the next one from the choices saved last time.
    @MainActor
    static func make(match: MatchController, side: SideChoice, level: MatchController.Level?,
                     timeControl: TimeControl, hasPlayed: Bool) -> HomeUpNext {
        if match.hasStarted, !match.isOver {
            let you = match.setup.playerColor
            let clock = match.clock
            return HomeUpNext(
                kind: .resume, level: match.setup.level, playerColor: you, randomSide: false,
                timeControl: match.setup.timeControl,
                yourTime: clock?.remaining(for: you), theirTime: clock?.remaining(for: you.opposite),
                yourMove: match.game.isHumanTurn,
                moveNumber: TrainingChess.moveNumber(match.game.fen),
                plies: match.game.plyCount
            )
        }
        // A first game is against the Apprentice, who is learning too, unless a rival was picked already.
        let first = level == nil && !hasPlayed
        let color: Piece.Color = side == .black ? .black : .white
        return HomeUpNext(
            kind: first ? .firstGame : .ready, level: first ? .novice : (level ?? .club),
            playerColor: color, randomSide: side == .random, timeControl: timeControl,
            yourTime: nil, theirTime: nil, yourMove: color == .white, moveNumber: 1, plies: 0
        )
    }

    /// The game the Play button starts: this rival, the side and clock picked last time.
    func setup(side: SideChoice) -> MatchController.Setup {
        MatchController.Setup(playerColor: side.color, level: level, timeControl: timeControl)
    }
}

// MARK: - The ladder

extension MatchController.Level {
    /// The rival's rough rating as a number, for the ladder.
    var rating: Int {
        switch self {
        case .novice: return 600
        case .beginner: return 800
        case .casual: return 1200
        case .club: return 1600
        case .expert: return 2000
        case .grandmaster: return 2500
        }
    }

    /// Where the rival stands on the climb, counted from 0 at the Apprentice. Not `rawValue`: the
    /// Apprentice's is -1, so the Cub's saved games keep their 0.
    var place: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    /// The rating as it is said aloud, without the "~".
    var spokenRating: String {
        self == .grandmaster ? "over 2500" : "about \(rating)"
    }

    /// Two or three words about how the crowd plays.
    var tagline: String {
        switch self {
        case .novice: return "First steps"
        case .beginner: return "Finding their feet"
        case .casual: return "Weekend players"
        case .club: return "Club players"
        case .expert: return "Strong players"
        case .grandmaster: return "Grandmasters"
        }
    }
}

/// The five rivals as rungs of a ladder, with your score against each.
struct HomeLadder: Equatable {
    struct Rung: Equatable, Identifiable {
        let level: MatchController.Level
        var wins = 0
        var losses = 0
        var draws = 0

        var id: Int { level.rawValue }
        var played: Int { wins + losses + draws }
        /// Points as in a match: a win is 1, a draw a half.
        var yourPoints: Double { Double(wins) + Double(draws) / 2 }
        var theirPoints: Double { Double(losses) + Double(draws) / 2 }

        enum Standing: Equatable { case notPlayed, ahead, behind, level }

        var standing: Standing {
            if played == 0 { return .notPlayed }
            if yourPoints > theirPoints { return .ahead }
            if yourPoints < theirPoints { return .behind }
            return .level
        }

        /// "3½–1½", or nil before the first game.
        var score: String? {
            played == 0 ? nil : "\(HomeLadder.points(yourPoints))–\(HomeLadder.points(theirPoints))"
        }

        var standingText: String {
            switch standing {
            case .notPlayed: return "Not played"
            case .ahead: return "You lead"
            case .behind: return "You trail"
            case .level: return "Level"
            }
        }
    }

    /// The Apprentice first, the Ashen King last.
    let rungs: [Rung]
    /// The gentlest rival you don't lead yet. Nil once you lead them all.
    let nextToBeat: MatchController.Level?
    /// Your rough rating from your results, once there are a few games to go on.
    let yourRating: Int?
    /// The finished games it rests on.
    let gamesCounted: Int

    static let minimumGamesForRating = 3

    /// `start` is the rating the first game is counted from: the welcome's answer, unless given.
    init(games: [SavedGame], start: Double = HomeLadder.savedStart()) {
        var rungs = MatchController.Level.allCases.map { Rung(level: $0) }
        var counted: [(rating: Int, score: Double)] = []
        // Wins with the coach's moves in them, by their place in `counted`: half the gain.
        var halved: Set<Int> = []
        // Oldest first, since each game moves the rating from where the one before left it.
        for game in games.sorted(by: { $0.date < $1.date }) {
            guard let raw = game.level, let level = MatchController.Level(rawValue: raw),
                  // Games against the retired Your Grudge (removed 2026-11-11) don't count.
                  game.opponent != "Your Grudge",
                  // A game from a set-up position ("Play from here") is practice.
                  !game.isPractice else { continue }
            switch game.result {
            case .win:
                rungs[level.place].wins += 1
                if game.isHelpedWin { halved.insert(counted.count) }
                counted.append((level.rating, 1))
            case .loss:
                rungs[level.place].losses += 1
                counted.append((level.rating, 0))
            case .draw:
                rungs[level.place].draws += 1
                counted.append((level.rating, 0.5))
            case .unfinished:
                continue
            }
        }
        self.rungs = rungs
        // Someone who has won a game above the Apprentice is past him: he is never the next to beat.
        let climbed = rungs.contains { $0.level != .novice && $0.wins > 0 }
        nextToBeat = rungs.first { $0.standing != .ahead && !($0.level == .novice && climbed) }?.level
        gamesCounted = counted.count
        yourRating = Self.elo(counted, from: start, halved: halved)
    }

    /// Where the count starts with nothing else to go on: about a casual weekend player.
    static let startingRating = 1200.0

    /// Where the welcome's answer is kept (`Experience.startingRating`, saved by `WelcomeChoice.apply`).
    static let startKey = "rating.start"

    /// The rating the first game is counted from: the welcome's answer, or `startingRating` on
    /// an install that never answered it, so nothing changes for anyone already playing.
    static func savedStart(_ defaults: UserDefaults = .standard) -> Double {
        let saved = defaults.integer(forKey: startKey)
        return saved > 0 ? Double(saved) : startingRating
    }

    /// Your Elo, game by game from the first: a win raises it, a loss lowers it, and by more
    /// the more surprising the result (beating a stronger rival, losing to a weaker one).
    /// The first 20 games move it faster (K 40, then 20), as FIDE does while a rating settles.
    /// Losing to a far stronger rival costs little but can never raise it.
    /// `halved` are the places in `results` of wins that had the coach's moves in them: each
    /// raises the rating half as far.
    static func elo(_ results: [(rating: Int, score: Double)], from start: Double = startingRating,
                    halved: Set<Int> = []) -> Int? {
        guard results.count >= minimumGamesForRating else { return nil }
        var rating = start
        for (index, result) in results.enumerated() {
            let expected = 1 / (1 + pow(10, (Double(result.rating) - rating) / 400))
            let k: Double = index < 20 ? 40 : 20
            let change = k * (result.score - expected)
            rating += halved.contains(index) ? change / 2 : change
        }
        return min(max(Int(rating.rounded()), 400), 3000)
    }

    /// "3", "½" or "2½".
    static func points(_ value: Double) -> String {
        let whole = Int(value.rounded(.down))
        let half = value - Double(whole) >= 0.5
        if !half { return "\(whole)" }
        return whole == 0 ? "½" : "\(whole)½"
    }
}

// MARK: - Your games

/// One line of the scoresheet.
struct HomeGameRow: Identifiable, Equatable {
    let game: SavedGame
    /// "Today", "Wed" or "Oct 18", the way a scoresheet dates a game.
    let day: String
    /// Moves left to go back and fix in Rewind.
    let toFix: Int

    var id: UUID { game.id }
    var level: MatchController.Level? { game.level.flatMap(MatchController.Level.init(rawValue:)) }

    static func rows(_ games: [SavedGame], limit: Int = 5, now: Date = .now, calendar: Calendar = .current) -> [HomeGameRow] {
        games.sorted { $0.date > $1.date }.prefix(limit).map { game in
            HomeGameRow(game: game, day: day(game.date, now: now, calendar: calendar), toFix: game.leftToRewrite)
        }
    }

    static func day(_ date: Date, now: Date, calendar: Calendar) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 99
        if days > 0, days < 7 {
            return date.formatted(.dateTime.weekday(.abbreviated))
        }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// The result as a scoresheet writes it: 1 for a win, ½ for a draw, 0 for a loss.
    static func score(_ result: SavedGame.Result) -> String {
        switch result {
        case .win: return "1"
        case .draw: return "½"
        case .loss: return "0"
        case .unfinished: return "–"
        }
    }

    /// Games played in the last seven days, today included.
    static func thisWeek(_ games: [SavedGame], now: Date = .now, calendar: Calendar = .current) -> Int {
        guard let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) else { return 0 }
        return games.filter { $0.date >= start && $0.date <= now }.count
    }
}

// MARK: - The puzzle

/// The puzzle the home shows: the position after the opponent's move, ready for you to solve.
struct HomePuzzle: Equatable {
    let puzzle: LichessPuzzle
    /// The position to solve, drawn as a diagram.
    let fen: String
    let solver: Piece.Color

    init?(_ puzzle: LichessPuzzle) {
        guard let setup = puzzle.moves.first,
              let fen = TrainingChess.fen(after: [setup], from: puzzle.fen),
              let solver = TrainingChess.sideToMove(fen) else { return nil }
        self.puzzle = puzzle
        self.fen = fen
        self.solver = solver
    }

    /// The way a chess column puts it: "White to play and mate in two.", "Black to play and win."
    var title: String {
        let side = solver == .white ? "White" : "Black"
        if let mate = puzzle.mateIn {
            return mate == 1 ? "\(side) to play and mate." : "\(side) to play and mate in \(Self.word(mate))."
        }
        if puzzle.themes.contains("equality") {
            return "\(side) to play. Find the best move."
        }
        return "\(side) to play and win."
    }

    static func word(_ n: Int) -> String {
        ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"][safe: n] ?? "\(n)"
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
