import ChessKit
import Foundation

/// One of the player's moves as the coach graded it, kept with the game for Rewind.
struct SavedMoment: Codable, Equatable, Identifiable {
    /// The game's ply count once the move was on the board (1 is White's first move).
    let ply: Int
    let grade: String
    /// The move played, in standard and engine notation.
    let san: String
    let uci: String
    let byWhite: Bool
    let fenBefore: String
    let fenAfter: String
    /// The engine's choice, when it differs from the move played.
    var best: String?
    var bestUCI: String?
    /// The engine's whole line from the position before the move, best move first.
    var bestLine: [String] = []
    /// The opponent's best answer to the move played, in engine notation.
    var reply: String?
    /// Winning chances for the mover, -1 to 1, before and after the move.
    let before: Double
    let after: Double
    /// The engine's scores for the mover, so a missed mate can be named.
    var beforeEval: Evaluation?
    var afterEval: Evaluation?

    var id: Int { ply }

    var moveGrade: MoveReview.Grade { MoveReview.Grade(rawValue: grade) ?? .good }

    /// How much the move gave away, in winning chances.
    var loss: Double { max(0, before - after) }

    /// The coach's review of the move, so the pattern finder can name what happened.
    var review: MoveReview {
        MoveReview(
            id: ply, grade: moveGrade, played: san, best: best, evaluation: afterEval,
            fenBefore: fenBefore, fenAfter: fenAfter, playedUCI: uci, bestUCI: bestUCI,
            before: beforeEval, reply: reply
        )
    }

    /// "6. O-O" or "6... Nxd5".
    var numbered: String {
        let number = TrainingChess.moveNumber(fenBefore)
        return byWhite ? "\(number). \(san)" : "\(number)... \(san)"
    }
}

extension SavedMoment {
    /// Reads a moment written by any build: only what places the move in the game has to be
    /// there (the ply, the move and the two positions). Everything else keeps its default when
    /// a file doesn't have it, so a field added later never costs the games saved before it.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ply = try c.decode(Int.self, forKey: .ply)
        grade = c.lenient(String.self, forKey: .grade) ?? MoveReview.Grade.good.rawValue
        san = try c.decode(String.self, forKey: .san)
        uci = try c.decode(String.self, forKey: .uci)
        fenBefore = try c.decode(String.self, forKey: .fenBefore)
        fenAfter = try c.decode(String.self, forKey: .fenAfter)
        // Without it, the side to move in the position before says whose move it was.
        byWhite = try c.decodeIfPresent(Bool.self, forKey: .byWhite)
            ?? (fenBefore.split(separator: " ").dropFirst().first.map { String($0) } != "b")
        best = c.lenient(String.self, forKey: .best)
        bestUCI = c.lenient(String.self, forKey: .bestUCI)
        bestLine = c.lenient([String].self, forKey: .bestLine) ?? []
        reply = c.lenient(String.self, forKey: .reply)
        before = c.lenient(Double.self, forKey: .before) ?? 0
        after = c.lenient(Double.self, forKey: .after) ?? 0
        beforeEval = c.lenient(Evaluation.self, forKey: .beforeEval)
        afterEval = c.lenient(Evaluation.self, forKey: .afterEval)
    }
}

/// A finished game, kept on this device so it can be rewound.
struct SavedGame: Codable, Equatable, Identifiable {
    enum Result: String, Codable {
        case win, loss, draw, unfinished

        var title: String {
            switch self {
            case .win: return "Win"
            case .loss: return "Loss"
            case .draw: return "Draw"
            case .unfinished: return "Unfinished"
            }
        }
    }

    let id: UUID
    var date: Date
    /// The rival's name, or "Friend".
    let opponent: String
    /// The rival's level, for the portrait. Nil against a friend.
    let level: Int?
    let playerIsWhite: Bool
    var result: Result
    var accuracy: Int?
    /// Every position, the start first and the final one last.
    var positions: [String]
    /// Every move in standard notation; one fewer than the positions.
    var moves: [String]
    var moments: [SavedMoment]
    /// Plies the player has gone back and fixed.
    var rewritten: Set<Int> = []
    /// The time control, like "3+2", so a rematch is the same game. Nil in games saved before it was kept.
    var clock: String? = nil
    /// Where a game brought in from a chess site was played ("lichess" or "chess.com"). Nil for games played here.
    var source: String? = nil
    /// The game's id on that site, so the same game is never brought in twice.
    var sourceID: String? = nil
    /// The opponent's rating on that site, when it gave one.
    var opponentRating: Int? = nil
    /// Set once Leo has graded the player's moves in a game played here against a person.
    /// Those games are kept the moment they end and graded quietly afterwards (`QuietGrader`).
    var graded: Bool? = nil
    /// The player played a move the coach was showing, or had the coach play one, in a game
    /// against a rival. A win like that moves the rating half as far and doesn't count as
    /// beating him (`countsAsBeatingRival`). Nil in games saved before it was kept, and
    /// when there was no such move.
    var helped: Bool? = nil
    /// The game began from a position set up in Analyze ("Play from here"), not from the
    /// start. It is practice: no rating, no place on the ladder, no rival beaten. Nil otherwise.
    var setUp: Bool? = nil

    /// A practice game: it began from a set-up position, so it counts for nothing.
    var isPractice: Bool { setUp == true }
    /// A win over a rival that counts as beating him: it opens the next rival, his board and
    /// his coin. Not a win with the coach's moves, and not one from a set-up position.
    var countsAsBeatingRival: Bool {
        result == .win && level != nil && helped != true && !isPractice
    }
    /// A win that moves the rating half as far: the coach's moves were played in it.
    var isHelpedWin: Bool { result == .win && helped == true }

    /// A game the player played on Lichess or Chess.com and brought in.
    var isImported: Bool { source != nil }
    /// A game played here against a person: a friend's link, online, or a daily game.
    var isAgainstPerson: Bool { level == nil && !isImported }
    /// A finished game against a person that Leo hasn't graded yet.
    var awaitsGrading: Bool {
        isAgainstPerson && graded != true && moments.isEmpty && result != .unfinished
    }
    /// A game whose moves Leo has graded for the player's side: against a rival here, brought
    /// in from a chess site, or against a person once it has been graded. Until then a game
    /// against a person is only replayed, and isn't read as the player's.
    var isPlayersOwn: Bool { level != nil || isImported || graded == true }

    var playerColor: Piece.Color { playerIsWhite ? .white : .black }
    var finalFEN: String { positions.last ?? "" }
    var moveCount: Int { (moves.count + 1) / 2 }
    /// "1 move" or "24 moves", for a row about this game.
    var movesLabel: String { Self.movesLabel(moveCount) }
    static func movesLabel(_ count: Int) -> String { count == 1 ? "1 move" : "\(count) moves" }

    /// The coach's review of one of this game's moves, with the position before the
    /// opponent's last move, so a recapture isn't praised as a free piece.
    func review(of moment: SavedMoment) -> MoveReview {
        var review = moment.review
        review.fenEarlier = MoveReview.earlier(in: positions, ply: moment.ply, fenBefore: moment.fenBefore)
        return review
    }

    /// The player's moves, in order.
    var playerMoments: [SavedMoment] {
        moments
            .filter { !isPlayersOwn || $0.byWhite == playerIsWhite }
            .sorted { $0.ply < $1.ply }
    }

    // MARK: The moments worth a stop

    /// Moves to go back and fix: the worst few that cost something and have a
    /// better move to find, in the order they were played.
    var toRewrite: [SavedMoment] {
        let costly = playerMoments.filter {
            [.inaccuracy, .mistake, .blunder].contains($0.moveGrade) && $0.bestUCI != nil
        }
        let worst = costly.sorted { $0.loss > $1.loss }.prefix(Self.maxToRewrite)
        return worst.sorted { $0.ply < $1.ply }
    }

    /// Moves to be proud of: a mate, and the best moves that gained the most.
    var highlights: [SavedMoment] {
        let moments = playerMoments
        var picked: [SavedMoment] = moments.filter { $0.moveGrade == .checkmate }
        var previous = 0.0
        var gains: [(SavedMoment, Double)] = []
        for moment in moments {
            gains.append((moment, moment.after - previous))
            previous = moment.after
        }
        let strong = gains
            .filter { [.best, .excellent].contains($0.0.moveGrade) && $0.1 > 0.12 }
            .sorted { $0.1 > $1.1 }
            .prefix(2)
            .map(\.0)
        picked.append(contentsOf: strong.filter { !picked.contains($0) })
        return picked
    }

    /// Every stop on the line, in the order played.
    var keyMoments: [SavedMoment] {
        let rewrite = toRewrite
        let proud = highlights.filter { moment in !rewrite.contains { $0.ply == moment.ply } }
        return (rewrite + proud).sorted { $0.ply < $1.ply }
    }

    var leftToRewrite: Int { toRewrite.filter { !rewritten.contains($0.ply) }.count }

    // MARK: The line

    /// Who was winning after each of the player's moves, from the player's side,
    /// -1 to 1, by ply. Starts level at ply 0.
    var lifeline: [(ply: Int, value: Double)] {
        var points: [(ply: Int, value: Double)] = [(0, 0)]
        for moment in moments.sorted(by: { $0.ply < $1.ply }) {
            let forWhite = moment.byWhite ? moment.after : -moment.after
            points.append((moment.ply, playerIsWhite ? forWhite : -forWhite))
        }
        if result != .unfinished, let last = points.last, last.ply < moves.count {
            // The final move was the opponent's: show how it ended.
            let end: Double = result == .win ? 1 : result == .loss ? -1 : 0
            points.append((moves.count, result == .draw ? last.value : end))
        }
        return points
    }

    /// The line's value at any ply, between the graded moves.
    func value(at ply: Int) -> Double {
        let points = lifeline
        guard let after = points.firstIndex(where: { $0.ply >= ply }) else { return points.last?.value ?? 0 }
        if after == 0 { return points[0].value }
        let a = points[after - 1], b = points[after]
        guard b.ply > a.ply else { return b.value }
        let t = Double(ply - a.ply) / Double(b.ply - a.ply)
        return a.value + (b.value - a.value) * t
    }

    // MARK: Ghost lines

    /// The better line from a moment, as positions after each move and the moves
    /// in standard notation. Stops at the first move that doesn't fit.
    static func ghostLine(for moment: SavedMoment, limit: Int = 4) -> (positions: [String], moves: [String], uci: [String]) {
        var line = moment.bestLine
        if line.isEmpty, let best = moment.bestUCI { line = [best] }
        var positions: [String] = []
        var played: [String] = []
        var fen = moment.fenBefore
        for uci in line.prefix(limit) {
            guard let san = Notation.san(of: uci, fen: fen), let next = TrainingChess.fen(after: [uci], from: fen) else { break }
            positions.append(next)
            played.append(san)
            fen = next
        }
        return (positions, played, Array(line.prefix(positions.count)))
    }

    static let maxToRewrite = 5

    /// A rough quality score for a set of graded moves, 0 to 100. Nil with nothing graded.
    static func accuracy(of counts: [MoveReview.Grade: Int]) -> Int? {
        let weights: [MoveReview.Grade: Int] = [
            .checkmate: 100, .best: 100, .excellent: 95, .good: 85, .inaccuracy: 60, .mistake: 35, .blunder: 10,
        ]
        let graded = counts.reduce(into: (sum: 0, count: 0)) { acc, entry in
            acc.sum += (weights[entry.key] ?? 0) * entry.value
            acc.count += entry.value
        }
        guard graded.count > 0 else { return nil }
        return graded.sum / graded.count
    }
}

extension SavedGame {
    /// Reads a game written by any build. The game itself has to be there: its id, who played
    /// it and as which colour, when, and its positions and moves. Everything else keeps its
    /// default when a file doesn't have it, so a field added later never empties Your games
    /// (and the rating, Trophy Hall and Chess DNA that are worked out from it). A graded move
    /// that can't be read is skipped and the rest of the game kept.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        date = try c.decode(Date.self, forKey: .date)
        opponent = try c.decode(String.self, forKey: .opponent)
        level = try c.decodeIfPresent(Int.self, forKey: .level)
        playerIsWhite = try c.decode(Bool.self, forKey: .playerIsWhite)
        // A result this build doesn't know counts for nothing, like a game left unfinished.
        result = c.lenient(String.self, forKey: .result).flatMap(Result.init(rawValue:)) ?? .unfinished
        accuracy = c.lenient(Int.self, forKey: .accuracy)
        positions = try c.decode([String].self, forKey: .positions)
        moves = try c.decode([String].self, forKey: .moves)
        moments = c.lenient([Lossy<SavedMoment>].self, forKey: .moments)?.compactMap(\.value) ?? []
        rewritten = c.lenient(Set<Int>.self, forKey: .rewritten) ?? []
        clock = c.lenient(String.self, forKey: .clock)
        source = c.lenient(String.self, forKey: .source)
        sourceID = c.lenient(String.self, forKey: .sourceID)
        opponentRating = c.lenient(Int.self, forKey: .opponentRating)
        graded = c.lenient(Bool.self, forKey: .graded)
        helped = c.lenient(Bool.self, forKey: .helped)
        setUp = c.lenient(Bool.self, forKey: .setUp)
    }
}

extension SavedGame {
    /// Builds a saved game from what the match kept.
    static func make(
        id: UUID, date: Date, opponent: String, level: Int?, playerColor: Piece.Color,
        winner: Piece.Color?, isOver: Bool, accuracy: Int?, positions: [String], moves: [String],
        moments: [SavedMoment], clock: TimeControl? = nil, helped: Bool = false, setUp: Bool = false
    ) -> SavedGame {
        let result: Result
        if !isOver {
            result = .unfinished
        } else if let winner {
            result = winner == playerColor ? .win : .loss
        } else {
            result = .draw
        }
        return SavedGame(
            id: id, date: date, opponent: opponent, level: level, playerIsWhite: playerColor == .white,
            result: result, accuracy: accuracy, positions: positions, moves: moves, moments: moments,
            clock: clock?.rawValue, helped: helped ? true : nil, setUp: setUp ? true : nil
        )
    }
}

extension SavedGame {
    /// The game's moves in engine notation, read from its positions and standard notation.
    /// A move that can't be read ends the list there.
    var uciMoves: [String] {
        var moves: [String] = []
        for (index, san) in self.moves.enumerated() {
            guard index < positions.count, let position = Position(fen: positions[index]),
                  let uci = GameImportBuilder.uci(forSAN: san, on: Board(position: position)) else { break }
            moves.append(uci)
        }
        return moves
    }
}
