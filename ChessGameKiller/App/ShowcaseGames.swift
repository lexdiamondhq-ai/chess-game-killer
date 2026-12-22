import ChessKit
import Foundation

/// A player with eleven finished games, for the tap tests and CI's pictures of Chess DNA
/// (`-showcaseDNA YES`): attacking wins as White, the older ones with a slip or two, and three
/// quiet games as Black. Enough for a style, a strength with games to show and something to
/// work on. Kept in memory and never saved; a normal launch never passes it.
/// `-showcaseMistakes YES` saves the slips as positions to fix as well.
/// `-showcaseFull YES` is the same player with more to show: the knight fork on f7 was the best
/// move every time, and the older games went wrong from the opening on. That gives a strength
/// with moves to show and puzzles behind it (Forks), and a second thing to work on, in the
/// middlegame, so every kind of row on Chess DNA is there to tap.
extension Showcase {
    @MainActor
    static func vault(_ defaults: UserDefaults = .standard) -> GameVault? {
        guard asked("showcaseDNA", defaults) else { return nil }
        let full = asked("showcaseFull", defaults)
        let clean: [Int: MoveReview.Grade] = full ? [11: .best] : [:]
        // The fuller player's slips are heavy enough to sit behind real players in the opening
        // and level with them in the middlegame (`RealPlayers`), so both are listed to work on.
        let slip: [Int: MoveReview.Grade] = full
            ? [11: .best, 17: .blunder, 19: .blunder, 21: .mistake, 23: .mistake,
               25: .blunder, 27: .blunder, 29: .blunder, 31: .blunder]
            : [21: .mistake, 25: .blunder]
        var games: [SavedGame] = []
        for day in 0..<8 {
            games.append(game(friedLiver, white: true, result: day == 1 || day == 6 ? .loss : .win,
                              accuracy: day < 4 ? 86 : 71, daysAgo: Double(day * 2), grades: day < 4 ? clean : slip))
        }
        for day in 0..<3 {
            games.append(game(quietLondon, white: false, result: day == 0 ? .draw : .loss, accuracy: 78,
                              daysAgo: Double(day * 2 + 1), grades: [:]))
        }
        // TEMPORARY for the screen tour: a game with three moments to rewrite.
        if asked("tourRewind", defaults) { games.append(tourRewind()) }
        return GameVault(games: games.sorted { $0.date > $1.date })
    }

    /// The same player's training with the slips from those games saved to fix
    /// (`-showcaseMistakes YES`, with `-showcaseDNA YES`), so "Fix your mistakes" and practice
    /// from the player's own positions have something to open. Kept in memory and never saved.
    @MainActor
    static func training(_ defaults: UserDefaults = .standard) -> TrainingStore? {
        guard asked("showcaseMistakes", defaults), let sample = vault(defaults) else { return nil }
        var progress = TrainingProgress()
        var saved = Set<String>()
        for game in sample.games {
            for moment in game.moments {
                guard let grade = MoveReview.Grade(rawValue: moment.grade), CoachReport.weight(of: grade) != nil,
                      saved.insert(moment.fenBefore).inserted else { continue }
                // Castling was there to play in both slips, and either one is a calmer move.
                progress.mistakes.append(GameMistake(id: "showcase-\(saved.count)", fen: moment.fenBefore, best: "e1g1",
                                                     played: moment.uci, skill: "", title: "",
                                                     created: game.date, due: game.date))
            }
        }
        return TrainingStore(library: TrainingLibrary.shared, progress: progress)
    }

    /// An army that has fought no game, kept in memory and never saved (`-showcaseArmy fresh`).
    /// What a game earns it is then the same every time: for the tap test and CI's picture of
    /// the prizes a game ends with, where a queen that mates earns her name.
    @MainActor
    static func army(_ defaults: UserDefaults = .standard) -> ArmyStore? {
        defaults.string(forKey: "showcaseArmy")?.lowercased() == "fresh" ? ArmyStore() : nil
    }

    /// The moves the showcase game opens on, when `-showcaseMoves` names its own: engine
    /// notation with a dash, a comma or a space between moves ("e2e4-e7e5-d1h5").
    static func line(_ defaults: UserDefaults = .standard) -> [String]? {
        guard let text = defaults.string(forKey: "showcaseMoves") else { return nil }
        let line = text.split(whereSeparator: { "-, ".contains($0) }).map(String.init)
        return line.isEmpty ? nil : line
    }

    /// A YES launch argument. Arguments arrive as text, which a Bool setting won't read.
    private static func asked(_ key: String, _ defaults: UserDefaults) -> Bool {
        guard let text = defaults.string(forKey: key)?.lowercased() else { return false }
        return ["yes", "true", "1"].contains(text)
    }

    /// TEMPORARY for the screen tour: a Two Knights where White castles instead of playing the
    /// fork on f7, then throws a knight away on h7 (the unit tests' `RewindSample`).
    private static func tourRewind() -> SavedGame {
        let line = "e2e4 e7e5 g1f3 b8c6 f1c4 g8f6 f3g5 d7d5 e4d5 f6d5 e1g1 f8e7 f1e1 e8g8 g5h7 g8h7 d1h5 h7g8 c4d5 d8d5 b1c3 d5d4"
        let ucis = line.split(separator: " ").map(String.init)
        var positions = [Position.standard.fen]
        var sans: [String] = []
        for uci in ucis {
            let fen = positions[positions.count - 1]
            sans.append(Notation.san(of: uci, fen: fen) ?? uci)
            positions.append(TrainingChess.fen(after: [uci], from: fen) ?? fen)
        }
        func moment(_ ply: Int, _ grade: MoveReview.Grade, _ before: Double, _ after: Double,
                    best: String? = nil, line: [String] = []) -> SavedMoment {
            let fen = positions[ply - 1]
            return SavedMoment(ply: ply, grade: grade.rawValue, san: sans[ply - 1], uci: ucis[ply - 1], byWhite: true,
                               fenBefore: fen, fenAfter: positions[ply], best: best.flatMap { Notation.san(of: $0, fen: fen) },
                               bestUCI: best, bestLine: line, reply: nil, before: before, after: after)
        }
        let moments: [SavedMoment] = [
            moment(1, .best, 0.05, 0.05), moment(3, .best, 0.05, 0.06), moment(5, .good, 0.06, 0.05),
            moment(7, .best, 0.05, 0.22), moment(9, .best, 0.2, 0.2),
            moment(11, .mistake, 0.55, 0.12, best: "g5f7", line: ["g5f7", "e8f7", "d1f3", "f7e6"]),
            moment(13, .good, 0.12, 0.1),
            moment(15, .blunder, 0.1, -0.55, best: "d2d3", line: ["d2d3", "c8g4"]),
            moment(17, .good, -0.5, -0.5),
            moment(19, .inaccuracy, -0.45, -0.6, best: "h5h3", line: ["h5h3"]),
            moment(21, .good, -0.6, -0.62),
        ]
        return SavedGame(id: UUID(), date: Date().addingTimeInterval(-20), opponent: "The Hunter",
                         level: MatchController.Level.casual.rawValue, playerIsWhite: true, result: .loss, accuracy: 71,
                         positions: positions, moves: sans, moments: moments)
    }

    /// The Fried Liver: a knight given up on f7 for an attack on the king, checks all the way.
    private static let friedLiver = "e2e4 e7e5 g1f3 b8c6 f1c4 g8f6 f3g5 d7d5 e4d5 f6d5 g5f7 e8f7 d1f3 f7e6 b1c3 c6b4 f3e4 c7c6 a2a3 b4a6 d2d4 a6c7 c1f4 e6f7 f4e5 c8e6 c3d5 c6d5 c4d5 e6d5 e4f5 f7e8"
    /// A London System, castled early, then rooks shuffling: no checks, no captures.
    private static let quietLondon = "d2d4 d7d5 g1f3 g8f6 c1f4 e7e6 e2e3 f8e7 f1d3 e8g8 e1g1 c7c5 c2c3 b8c6 b1d2 b7b6 d1e2 c8b7 h2h3 a8c8 f1e1 f8e8 e1f1 e8f8 f1e1 f8e8 e1f1 e8f8 f1e1 f8e8 e1f1 e8f8 f1e1 f8e8 e1f1 e8f8 f1e1 f8e8 e1f1 e8f8 f1e1 f8e8 e1f1 e8f8 f1e1 f8e8 e1f1 e8f8"

    /// A game played out from the start in engine notation. The player's moves are graded good
    /// unless `grades` says otherwise, by ply.
    private static func game(_ line: String, white: Bool, result: SavedGame.Result, accuracy: Int,
                             daysAgo: Double, grades: [Int: MoveReview.Grade]) -> SavedGame {
        var fen = Position.standard.fen
        var positions = [fen]
        var moves: [String] = []
        var moments: [SavedMoment] = []
        for (offset, uci) in line.split(separator: " ").map(String.init).enumerated() {
            guard let san = Notation.san(of: uci, fen: fen),
                  let next = TrainingChess.fen(after: [uci], from: fen) else { break }
            let byWhite = offset % 2 == 0
            if byWhite == white {
                let grade = grades[offset + 1] ?? .good
                let bad = CoachReport.weight(of: grade) != nil
                moments.append(SavedMoment(ply: offset + 1, grade: grade.rawValue, san: san, uci: uci, byWhite: byWhite,
                                           fenBefore: fen, fenAfter: next, before: 0.1, after: bad ? -0.3 : 0.1))
            }
            moves.append(san)
            positions.append(next)
            fen = next
        }
        return SavedGame(id: UUID(), date: Date().addingTimeInterval(-daysAgo * 86_400 - 60), opponent: "Drift",
                         level: 2, playerIsWhite: white, result: result, accuracy: accuracy,
                         positions: positions, moves: moves, moments: moments)
    }
}
