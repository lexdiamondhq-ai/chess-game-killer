import ChessKit
import Foundation
import SwiftUI

/// A rival game as it stood: small enough to write down after every move, and complete enough
/// to put the same game back on the board after the app has been closed.
///
/// Stepping away from a game is not a loss (Alex, 2026-11-28). The phone may end the app while
/// it is away, or the player may swipe it shut, and the game is there when they come back.
/// Only leaving like a resignation counts: Resign, or starting another game over this one.
struct KeptGame: Codable, Equatable {
    var id: UUID
    var startedAt: Date
    /// The rival's level (`MatchController.Level`).
    var level: Int
    var playerIsWhite: Bool
    /// The time control by name, like "10+0" (`TimeControl`).
    var clock: String
    /// The army piece on the line, if any.
    var stake: ArmySlot?
    /// Where the game began, as FEN.
    var start: String
    /// Every move so far, in engine notation.
    var moves: [String]
    /// The player took a move back or had help, so the army earns half.
    var assisted: Bool
    /// Seconds left on each clock, in a timed game.
    var whiteSeconds: Double?
    var blackSeconds: Double?
    /// The coach's grades of the player's moves so far.
    var moments: [SavedMoment]
    /// Hints were on the board at some point (`MatchController.sawHints`). Nil in games kept
    /// before it was written down.
    var hinted: Bool? = nil
    /// A move the coach was showing was played (`MatchController.playedHint`). Nil in games
    /// kept before it was written down.
    var playedHint: Bool? = nil
}

extension KeptGame {
    /// Reads a game kept by any build. What it takes to put the game back has to be there: the
    /// rival, the player's colour, the clock and the moves. Everything else keeps its default
    /// when the file doesn't have it, so a field added later never costs the game the player
    /// stepped away from.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.lenient(UUID.self, forKey: .id) ?? UUID()
        startedAt = c.lenient(Date.self, forKey: .startedAt) ?? .now
        level = try c.decode(Int.self, forKey: .level)
        playerIsWhite = try c.decode(Bool.self, forKey: .playerIsWhite)
        clock = try c.decode(String.self, forKey: .clock)
        stake = c.lenient(ArmySlot.self, forKey: .stake)
        start = try c.decodeIfPresent(String.self, forKey: .start) ?? Position.standard.fen
        moves = try c.decode([String].self, forKey: .moves)
        assisted = c.lenient(Bool.self, forKey: .assisted) ?? false
        whiteSeconds = c.lenient(Double.self, forKey: .whiteSeconds)
        blackSeconds = c.lenient(Double.self, forKey: .blackSeconds)
        moments = c.lenient([Lossy<SavedMoment>].self, forKey: .moments)?.compactMap(\.value) ?? []
        hinted = c.lenient(Bool.self, forKey: .hinted)
        playedHint = c.lenient(Bool.self, forKey: .playedHint)
    }
}

extension SavedMoment {
    /// A graded move as the game screen keeps it while the game is on.
    init(_ moment: ReelMoment) {
        self.init(
            ply: moment.ply, grade: moment.grade.rawValue, san: moment.san, uci: moment.uci,
            byWhite: moment.color == .white, fenBefore: moment.fenBefore, fenAfter: moment.fenAfter,
            best: moment.best, bestUCI: moment.bestUCI, bestLine: moment.bestLine, reply: moment.reply,
            before: moment.before, after: moment.after,
            beforeEval: moment.beforeEval, afterEval: moment.afterEval
        )
    }

    /// The same move back in the game screen's own form, for a game picked up again.
    var reel: ReelMoment {
        ReelMoment(
            ply: ply, grade: moveGrade, san: san, uci: uci, color: byWhite ? .white : .black,
            fenBefore: fenBefore, fenAfter: fenAfter, best: best, before: before, after: after,
            bestUCI: bestUCI, bestLine: bestLine, reply: reply, beforeEval: beforeEval, afterEval: afterEval
        )
    }
}

/// Where the game under way is written. One file: every change to the game replaces it, and a
/// game that ends, or gives way to a new one, takes it away.
@MainActor
final class KeptGames {
    /// The app's own. It reads and writes nothing for CI's pictures and the tap tests when they
    /// bring a game of their own (`-showcase game`, `-showcaseKept YES`), and in the unit tests' host.
    static let shared = KeptGames(url: isOn ? ProgressFile.url("game-under-way.json") : nil)

    private static var isOn: Bool {
        let defaults = UserDefaults.standard
        return defaults.string(forKey: "showcase") == nil && defaults.string(forKey: "showcaseKept") == nil
            && !Welcome.isUnderTest
    }

    private let url: URL?
    /// What the file holds now, so a change that isn't one is never written.
    private var written: KeptGame?

    init(url: URL?) {
        self.url = url
        written = ProgressFile.read(KeptGame.self, at: url)
    }

    /// The game that was under way when the app last closed, if there was one.
    var game: KeptGame? { written }

    /// The game the player stepped away from, back on its board and waiting there
    /// (`MatchController.pickUp`), or nil when there is none. A game that can't be played
    /// again is set aside.
    func matchAtLaunch(_ make: @MainActor () -> MatchController = { MatchController.live() }) -> MatchController? {
        guard let game = written else { return nil }
        let match = make()
        guard match.pickUp(game) else {
            // Set aside, not deleted: a build that can play this game can still find it.
            if let url { ProgressFile.setAside(url) }
            written = nil
            return nil
        }
        return match
    }

    /// Writes the match's game as it stands, or takes the file away when there is nothing to
    /// come back to: no move on the board yet, or the game is over.
    func keep(_ match: MatchController) {
        guard url != nil else { return }
        let game = match.kept
        guard game != written else { return }
        write(game)
    }

    private func write(_ game: KeptGame?) {
        guard let url else { return }
        written = game
        guard let game else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        do {
            try JSONEncoder().encode(game).write(to: url, options: .atomic)
        } catch {
            NSLog("Couldn't keep the game under way: %@", "\(error)")
        }
    }
}

/// Keeps the game under way on disk as it changes: every move and take-back, a grade coming in,
/// a new game, the end, and the app going away (so the clocks are kept as the player left them).
struct KeepsGame: ViewModifier {
    let match: MatchController
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onChange(of: match.game.plyCount) { _, _ in KeptGames.shared.keep(match) }
            .onChange(of: match.game.moveCount) { _, _ in KeptGames.shared.keep(match) }
            .onChange(of: match.reelLog.count) { _, _ in KeptGames.shared.keep(match) }
            .onChange(of: match.gameNumber) { _, _ in KeptGames.shared.keep(match) }
            .onChange(of: match.isOver) { _, _ in KeptGames.shared.keep(match) }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { KeptGames.shared.keep(match) }
            }
    }
}
