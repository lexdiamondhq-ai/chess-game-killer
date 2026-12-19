import ChessKit
import XCTest
@testable import ChessGameKiller

/// A rival game waits for its player (Alex, 2026-11-28: "Only count for loss if you leave the
/// game like resign, not leave then come back"). The game under way is written down as it
/// changes and put back on the board when the app opens again. Only Resign, or a new game
/// started over it, is a loss.
@MainActor
final class KeptGameTests: XCTestCase {

    private func waitUntil(_ what: String, timeout: Duration = .seconds(20), _ condition: () -> Bool) async {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while !condition() {
            if clock.now > deadline {
                XCTFail("Timed out waiting until \(what)")
                return
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    private func tapMove(_ match: MatchController, _ move: String) {
        match.tap(Square(String(move.prefix(2))))
        match.tap(Square(String(move.suffix(2))))
    }

    /// 1. e4 e5 2. Nf3 Nc6 3. Bc4: five plies, Black to move.
    private static let opening = ["e2e4", "e7e5", "g1f3", "b8c6", "f1c4"]

    /// A game against a rival with the opening on the board. No engine: the rival never answers.
    private func gameUnderWay(_ setup: MatchController.Setup = .init(opponent: .computer, playerColor: .white)) -> MatchController {
        let match = MatchController(engine: nil, sounds: nil)
        match.start(setup)
        for move in Self.opening { XCTAssertTrue(match.game.playEngineMove(move)) }
        return match
    }

    // MARK: What is written down

    func testAGameUnderWayIsKeptAsItStands() throws {
        let match = MatchController(engine: nil, sounds: nil)
        XCTAssertNil(match.kept, "No game: nothing to come back to")
        match.start(.init(opponent: .computer, playerColor: .black, level: .expert, timeControl: .rapid10, stake: .queen))
        XCTAssertNil(match.kept, "No move yet: a game not begun is not kept")
        for move in Self.opening { XCTAssertTrue(match.game.playEngineMove(move)) }

        let kept = try XCTUnwrap(match.kept)
        XCTAssertEqual(kept.id, match.gameID)
        XCTAssertEqual(kept.startedAt, match.startedAt)
        XCTAssertEqual(kept.level, MatchController.Level.expert.rawValue)
        XCTAssertFalse(kept.playerIsWhite)
        XCTAssertEqual(kept.clock, "10+0")
        XCTAssertEqual(kept.stake, .queen)
        XCTAssertEqual(kept.start, Position.standard.fen)
        XCTAssertEqual(kept.moves, Self.opening)
        XCTAssertFalse(kept.assisted)
        XCTAssertEqual(kept.whiteSeconds, 600)
        XCTAssertEqual(kept.blackSeconds, 600)
        XCTAssertTrue(kept.moments.isEmpty)

        // A take-back takes the moves off the record too (the rival's and the player's), and is help.
        match.undo()
        let after = try XCTUnwrap(match.kept)
        XCTAssertEqual(after.moves, Array(Self.opening.prefix(3)))
        XCTAssertTrue(after.assisted)

        // A game that is over is nothing to come back to.
        match.resign()
        XCTAssertNil(match.kept)
    }

    func testAPromotionIsKeptWithItsPiece() throws {
        let position = try XCTUnwrap(Position(fen: "8/P6k/8/8/8/8/8/K7 w - - 0 1"))
        let match = MatchController(engine: nil, sounds: nil)
        match.startTapping(.init(opponent: .computer, playerColor: .white), from: position)
        tapMove(match, "a7a8")
        XCTAssertNotNil(match.game.pendingPromotion)
        XCTAssertNil(match.kept, "A pawn still waiting for its piece hasn't finished its move")
        match.promote(to: .rook)
        let kept = try XCTUnwrap(match.kept)
        XCTAssertEqual(kept.moves, ["a7a8r"])
        XCTAssertEqual(kept.start, position.fen)

        let again = MatchController(engine: nil, sounds: nil)
        XCTAssertTrue(again.pickUp(kept))
        XCTAssertEqual(again.game.piece(at: Square("a8"))?.kind, .rook, "The rook it became, not a queen")
        XCTAssertEqual(again.game.fen, match.game.fen)
    }

    // MARK: Coming back

    func testAKeptGameComesBackAsItWas() async throws {
        let first = gameUnderWay(.init(opponent: .computer, playerColor: .white, level: .casual,
                                       timeControl: .blitz3Plus2, stake: .kingsKnight))
        first.markAssisted()
        let kept = try XCTUnwrap(first.kept)

        let sounds = SilentSounds()
        let match = MatchController(engine: FakeEngine(), sounds: sounds)
        XCTAssertTrue(match.pickUp(kept))
        XCTAssertEqual(match.game.fen, first.game.fen)
        XCTAssertEqual(match.game.plyCount, 5)
        XCTAssertEqual(match.game.moves, first.game.moves)
        XCTAssertEqual(match.game.lastPlayed?.uci, "f1c4", "The last move is still marked")
        XCTAssertEqual(match.setup, first.setup)
        XCTAssertEqual(match.gameID, first.gameID, "The same game: Your games holds it once")
        XCTAssertEqual(match.startedAt, first.startedAt)
        XCTAssertTrue(match.wasAssisted)
        XCTAssertTrue(match.isUnderway)
        XCTAssertFalse(match.isOver)
        XCTAssertNil(match.rivalLine, "The rival doesn't greet a game it never left")
        XCTAssertTrue(match.game.captureEvents.isEmpty)
        XCTAssertEqual(match.kept, kept, "Kept again, it is the same game")
        XCTAssertTrue(sounds.played.isEmpty, "Putting the game back makes no sound")

        // It waits out of sight: the rival, to move, plays only once the board is seen.
        XCTAssertTrue(match.isSuspended)
        try? await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(match.game.plyCount, 5, "The rival doesn't move behind the home")
        match.resume()
        await waitUntil("the rival replies") { match.game.plyCount == 6 }
        XCTAssertTrue(match.game.isHumanTurn)
        await waitUntil("the player's hints come") { !match.hints.isEmpty }

        // It is the game it was: a move can still be taken back.
        match.undo()
        XCTAssertEqual(match.game.plyCount, 4)
        XCTAssertEqual(match.kept?.moves, Array(Self.opening.prefix(4)))
    }

    func testTheClocksComeBackAsTheyWereLeft() throws {
        let first = MatchController(engine: nil, sounds: nil)
        first.startTapping(.init(opponent: .computer, playerColor: .white, timeControl: .blitz3Plus2))
        for move in ["e2e4", "e7e5", "g1f3"] { tapMove(first, move) }
        XCTAssertEqual(first.clock?.running, .black)
        var kept = try XCTUnwrap(first.kept)
        XCTAssertNotNil(kept.whiteSeconds)
        kept.whiteSeconds = 95.5
        kept.blackSeconds = 121

        let match = MatchController(engine: nil, sounds: nil)
        XCTAssertTrue(match.pickUp(kept))
        XCTAssertEqual(match.clock?.remaining(for: .white), .seconds(95.5))
        XCTAssertEqual(match.clock?.remaining(for: .black), .seconds(121))
        XCTAssertNil(match.clock?.running, "Nobody's time runs while the game waits")
        match.resume()
        XCTAssertEqual(match.clock?.running, .black, "Back in sight, the side to move is on the clock")

        // A game with no clock comes back with none.
        let untimed = try XCTUnwrap(gameUnderWay().kept)
        XCTAssertNil(untimed.whiteSeconds)
        let quiet = MatchController(engine: nil, sounds: nil)
        XCTAssertTrue(quiet.pickUp(untimed))
        XCTAssertNil(quiet.clock)
    }

    func testTheGradesSoFarComeBack() throws {
        let first = gameUnderWay()
        let fens = first.game.positionFENs
        var kept = try XCTUnwrap(first.kept)
        kept.moments = [
            SavedMoment(ply: 1, grade: MoveReview.Grade.best.rawValue, san: "e4", uci: "e2e4", byWhite: true,
                        fenBefore: fens[0], fenAfter: fens[1], before: 0.1, after: 0.1),
            SavedMoment(ply: 3, grade: MoveReview.Grade.mistake.rawValue, san: "Nf3", uci: "g1f3", byWhite: true,
                        fenBefore: fens[2], fenAfter: fens[3], best: "Nc3", bestUCI: "b1c3", bestLine: ["b1c3", "g8f6"],
                        reply: "g8f6", before: 0.1, after: -0.2),
            // A grade for a move that isn't on the board is left behind.
            SavedMoment(ply: 9, grade: MoveReview.Grade.blunder.rawValue, san: "Qh5", uci: "d1h5", byWhite: true,
                        fenBefore: fens[4], fenAfter: fens[5], before: 0, after: -0.9),
        ]

        let match = MatchController(engine: nil, sounds: nil)
        XCTAssertTrue(match.pickUp(kept))
        XCTAssertEqual(match.gradeCounts, [.best: 1, .mistake: 1])
        XCTAssertEqual(match.reelLog[3]?.best, "Nc3")
        XCTAssertEqual(match.reelLog[3]?.color, .white)
        XCTAssertEqual(match.reelLog[3]?.origin, Square("g1"), "The reel can still name the knight")
        XCTAssertEqual(match.reelLog[1]?.origin, Square("e2"))
        XCTAssertEqual(match.savedGame()?.moments.map(\.ply), [1, 3], "The review at the end has them")
        XCTAssertEqual(match.kept?.moments, Array(kept.moments.prefix(2)), "Kept again, they are unchanged")
    }

    func testAGameThatCannotBePlayedAgainIsLeftAlone() throws {
        let kept = try XCTUnwrap(gameUnderWay().kept)
        let match = MatchController(engine: nil, sounds: nil)

        var broken = kept
        broken.moves[2] = "g1g5"
        XCTAssertFalse(match.pickUp(broken), "No knight goes there")
        var unknown = kept
        unknown.level = 99
        XCTAssertFalse(match.pickUp(unknown), "A rival this build doesn't know")
        var clockless = kept
        clockless.clock = "1+0"
        XCTAssertFalse(match.pickUp(clockless), "A clock this build doesn't know")
        var empty = kept
        empty.moves = []
        XCTAssertFalse(match.pickUp(empty))
        // Fool's mate: a finished game is nothing to come back to.
        var over = kept
        over.moves = ["f2f3", "e7e5", "g2g4", "d8h4"]
        XCTAssertFalse(match.pickUp(over))

        XCTAssertFalse(match.hasStarted, "Nothing was changed")
        XCTAssertFalse(match.isSuspended)
        XCTAssertEqual(match.game.plyCount, 0)

        // And a game already on the board is never replaced by one.
        XCTAssertTrue(match.pickUp(kept))
        XCTAssertFalse(match.pickUp(kept))
        XCTAssertEqual(match.game.plyCount, 5)
    }

    // MARK: Leaving like a resignation

    /// Starting a new game over one under way is the leave that counts: the old game is saved
    /// as a loss, and it is the new game that is kept from its first move on.
    func testANewGameOverOneUnderWayIsTheLeaveThatCounts() throws {
        let match = gameUnderWay(.init(opponent: .computer, playerColor: .white, level: .expert))
        var saved: [SavedGame] = []
        var losses = 0
        match.onArchive = { saved.append($0) }
        match.onAbandon = { _, _, _ in losses += 1 }
        let old = try XCTUnwrap(match.kept)
        XCTAssertTrue(match.newGameForfeits)

        match.start(.init(opponent: .computer, playerColor: .white, level: .club))
        XCTAssertEqual(losses, 1)
        XCTAssertEqual(saved.first?.result, .loss)
        XCTAssertNil(match.kept, "The new game has no move yet")
        XCTAssertTrue(match.game.playEngineMove("d2d4"))
        let new = try XCTUnwrap(match.kept)
        XCTAssertNotEqual(new.id, old.id)
        XCTAssertEqual(new.moves, ["d2d4"])
        XCTAssertEqual(new.level, MatchController.Level.club.rawValue)
    }

    // MARK: On disk

    func testTheGameIsOnDiskAndComesBackWhenTheAppOpensAgain() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kept-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let games = KeptGames(url: url)
        XCTAssertNil(games.game)
        XCTAssertNil(games.matchAtLaunch { MatchController(engine: nil, sounds: nil) })

        let match = MatchController(engine: nil, sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .black, level: .club, timeControl: .rapid10))
        games.keep(match)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path), "Nothing to keep before the first move")
        for move in Self.opening { XCTAssertTrue(match.game.playEngineMove(move)) }
        games.keep(match)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))

        // The app is closed and opened again: a fresh store reads the file, and the game is on a fresh board.
        let later = KeptGames(url: url)
        XCTAssertEqual(later.game?.id, match.gameID)
        XCTAssertEqual(later.game?.moves, Self.opening)
        let again = try XCTUnwrap(later.matchAtLaunch { MatchController(engine: nil, sounds: nil) })
        XCTAssertEqual(again.game.fen, match.game.fen)
        XCTAssertEqual(again.gameID, match.gameID)
        XCTAssertEqual(again.setup, match.setup)
        XCTAssertEqual(again.startedAt.timeIntervalSinceReferenceDate, match.startedAt.timeIntervalSinceReferenceDate,
                       accuracy: 0.001)
        XCTAssertEqual(again.clock?.remaining(for: .black), .seconds(600))
        XCTAssertTrue(again.isSuspended, "It waits for its board to be seen")

        // Resigning is leaving for good: the file goes with the game.
        again.resume()
        again.resign()
        later.keep(again)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertNil(KeptGames(url: url).game)
    }

    func testAFileThatCannotBeUsedIsDropped() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kept-\(UUID().uuidString).json")
        defer {
            try? FileManager.default.removeItem(at: url)
            for aside in ProgressFile.asides(for: url) { try? FileManager.default.removeItem(at: aside) }
        }
        // A game whose moves no longer play: it is set aside, and the app opens as on any day.
        var broken = try XCTUnwrap(gameUnderWay().kept)
        broken.moves[0] = "e2e5"
        try JSONEncoder().encode(broken).write(to: url)
        let games = KeptGames(url: url)
        XCTAssertNotNil(games.game)
        XCTAssertNil(games.matchAtLaunch { MatchController(engine: nil, sounds: nil) })
        XCTAssertNil(games.game)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(ProgressFile.asides(for: url).count, 1, "Kept for a build that can play it, not deleted")

        // A file that isn't a game at all is set aside, never read as one.
        try Data("not a game".utf8).write(to: url)
        XCTAssertNil(KeptGames(url: url).game)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(ProgressFile.asides(for: url).count, 2, "and the one set aside before it stays")
    }

    /// The game under way as an older build wrote it, and as a newer one might: fields this
    /// build added are missing, one it doesn't know is there. The game still comes back.
    func testAGameKeptByAnotherBuildComesBack() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kept-\(UUID().uuidString).json")
        defer {
            try? FileManager.default.removeItem(at: url)
            for aside in ProgressFile.asides(for: url) { try? FileManager.default.removeItem(at: aside) }
        }
        let kept = try XCTUnwrap(gameUnderWay().kept)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(kept)) as? [String: Any])
        for key in ["hinted", "playedHint", "stake", "assisted", "whiteSeconds", "blackSeconds", "moments", "startedAt", "start"] {
            json.removeValue(forKey: key)
        }
        json["addedInALaterBuild"] = ["anything": 1]
        try JSONSerialization.data(withJSONObject: json).write(to: url)

        let games = KeptGames(url: url)
        let read = try XCTUnwrap(games.game)
        XCTAssertEqual(read.id, kept.id)
        XCTAssertEqual(read.level, kept.level)
        XCTAssertEqual(read.playerIsWhite, kept.playerIsWhite)
        XCTAssertEqual(read.clock, kept.clock)
        XCTAssertEqual(read.moves, kept.moves)
        XCTAssertEqual(read.start, kept.start, "A game with no start written began from the first position")
        XCTAssertFalse(read.assisted)
        XCTAssertEqual(read.moments, [])
        XCTAssertNil(read.hinted)
        XCTAssertNotNil(games.matchAtLaunch { MatchController(engine: nil, sounds: nil) })
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertTrue(ProgressFile.asides(for: url).isEmpty)
    }

    /// With no file to write to (CI's pictures, the unit tests' host), keeping does nothing and
    /// nothing comes back.
    func testWithNoFileNothingIsKept() {
        let games = KeptGames(url: nil)
        games.keep(gameUnderWay())
        XCTAssertNil(games.game)
        XCTAssertNil(games.matchAtLaunch { MatchController(engine: nil, sounds: nil) })
    }
}
