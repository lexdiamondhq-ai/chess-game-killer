import ChessKit
import SwiftUI

/// A different famous game each day, its finish playing itself out on Home: the Opera Game's
/// queen sacrifice, the Immortal Game's mate, Fischer's Game of the Century. A tap opens the
/// Famous Games player, which plays it from move 1 while Leo tells its story; from there it
/// can go to Analyze.
struct HomeMasterpiece: Equatable {
    let game: ClassicGame
    /// The position the finish starts from, then the one after each move of it.
    let frames: [String]
    /// The finish's moves, in engine notation: `frames[i + 1]` is `frames[i]` with `moves[i]`.
    let moves: [String]

    /// How many moves (both sides) of each game's end it plays.
    static let finish = 7

    /// The name it is known by ("The Opera Game"), or the players.
    var title: String {
        name ?? "\(Self.surname(game.white)) – \(Self.surname(game.black))"
    }

    /// What happens in it: the blurb after the name.
    var story: String {
        guard name != nil, let colon = game.blurb.firstIndex(of: ":") else { return game.blurb }
        let rest: String = game.blurb[game.blurb.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return rest.prefix(1).uppercased() + rest.dropFirst()
    }

    /// The name before the blurb's colon, when it has a short one.
    private var name: String? {
        guard let colon = game.blurb.firstIndex(of: ":") else { return nil }
        let name = String(game.blurb[..<colon])
        return name.count <= 34 ? name : nil
    }

    /// "Morphy v Duke Karl & Count Isouard · 1858".
    var players: String {
        let year: String = game.year > 0 ? " · \(game.year)" : ""
        return "\(Self.surname(game.white)) v \(Self.surname(game.black))\(year)"
    }

    /// The winner plays toward the camera.
    var flipped: Bool { game.result == "0-1" }

    /// Today's game, the same all day, a new one at midnight.
    static func of(_ date: Date = .now, games: [ClassicGame] = GrandmasterContent.shared.games,
                   calendar: Calendar = .current) -> HomeMasterpiece? {
        let playable: [ClassicGame] = games.filter { $0.moves.count > finish }
        guard !playable.isEmpty else { return nil }
        let day: Int = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        return HomeMasterpiece(playable[day % playable.count])
    }

    /// Today's game, worked out once a day. Home asks for it on every redraw, and playing a
    /// whole game through each time (a move at a time, a position per move) cost it frames.
    static func today(calendar: Calendar = .current) -> HomeMasterpiece? {
        let day: Int = calendar.ordinality(of: .day, in: .era, for: .now) ?? 0
        if let kept, kept.day == day { return kept.piece }
        let piece = of()
        kept = (day, piece)
        return piece
    }

    private static var kept: (day: Int, piece: HomeMasterpiece?)?

    init?(_ game: ClassicGame) {
        guard var board = TrainingChess.board(after: [], from: Position.standard.fen) else { return nil }
        var day: [String] = [board.position.fen]
        for uci in game.moves {
            guard TrainingChess.play(uci, on: &board) != nil else { return nil }
            day.append(board.position.fen)
        }
        let count: Int = min(Self.finish, game.moves.count)
        self.game = game
        self.dayFrames = day
        self.frames = Array(day.suffix(count + 1))
        self.moves = Array(game.moves.suffix(count))
    }

    // MARK: The game across the day

    /// The whole game from the opening position, one frame after each move: the Home board plays
    /// it across the day, a full set in the morning and the famous finish by night (Alex,
    /// 2026-11-11: "throughout each day pieces fall").
    let dayFrames: [String]

    /// The day's game starts at 7 am and reaches its last move at 11 pm.
    static let dayStarts: TimeInterval = 7 * 3600
    static let dayEnds: TimeInterval = 23 * 3600

    /// How far into the game the board is at `date`: 0 (the opening position) before 7 am, the
    /// last move from 11 pm, evenly between.
    func dayFrame(at date: Date = .now, calendar: Calendar = .current) -> Int {
        let last: Int = dayFrames.count - 1
        let seconds: TimeInterval = date.timeIntervalSince(calendar.startOfDay(for: date))
        let progress: Double = (seconds - Self.dayStarts) / (Self.dayEnds - Self.dayStarts)
        return min(max(Int((progress * Double(last)).rounded(.down)), 0), last)
    }

    /// "Morphy" from "Paul Morphy"; names that are more than a person's stay whole.
    private static func surname(_ name: String) -> String {
        if name.contains("&") || name.contains("Deep Blue") { return name }
        return name.split(separator: " ").last.map(String.init) ?? name
    }
}
