import ChessKit
import XCTest
@testable import ChessGameKiller

/// ☆ Save and Analyze › Your games (Alex, 2026-11-29): a saved game stays at the top for good,
/// and opens on the analysis board with its moves to step through and come back to.
@MainActor
final class SaveForAnalysisTests: XCTestCase {

    func testASavedGameIsListedFirstAndKeptOnDisk() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("vault-\(UUID().uuidString).json")
        defer {
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: url.deletingPathExtension().appendingPathExtension("saved.json"))
        }
        let vault = GameVault(fileURL: url)
        let older = RewindSample.game(date: .now.addingTimeInterval(-3600))
        let newer = RewindSample.game()
        vault.record(older)
        vault.record(newer)
        vault.toggleStar(older.id)
        XCTAssertEqual(vault.starredGames.map(\.id), [older.id])
        XCTAssertEqual(vault.unstarredGames.map(\.id), [newer.id])
        vault.waitUntilSaved()

        let again = GameVault(games: GameVault.load(from: url), fileURL: url)
        XCTAssertTrue(again.isStarred(older.id))
        XCTAssertFalse(again.isStarred(newer.id))

        again.toggleStar(older.id)
        XCTAssertTrue(again.starredGames.isEmpty)
    }

    func testAGameSavedWhilePlayingIsSavedOnceItEnds() {
        let vault = GameVault()
        let id = UUID()
        vault.setStarred(true, id)
        XCTAssertTrue(vault.starredGames.isEmpty)
        vault.record(RewindSample.game(id: id))
        XCTAssertEqual(vault.starredGames.map(\.id), [id])
    }

    func testTheOldestSavedGameIsNeverPushedOut() {
        let vault = GameVault()
        let first = RewindSample.game(date: .now.addingTimeInterval(-100_000))
        vault.record(first)
        vault.setStarred(true, first.id)
        for index in 0..<GameVault.limit {
            vault.record(RewindSample.game(date: .now.addingTimeInterval(Double(index))))
        }
        XCTAssertEqual(vault.games.count, GameVault.limit)
        XCTAssertNotNil(vault.game(first.id))
        // Taken off the list, it goes the way of the oldest with the next game.
        vault.setStarred(false, first.id)
        vault.record(RewindSample.game())
        XCTAssertNil(vault.game(first.id))
    }

    func testAGameOpensAtItsStartWithItsMovesToStepThrough() throws {
        let game = RewindSample.game()
        XCTAssertEqual(game.uciMoves, RewindSample.moves)

        let start = try XCTUnwrap(PositionDraft(fen: game.positions[0]))
        let model = AnalysisModel(draft: start, engine: nil)
        model.loadGame(game.uciMoves)
        XCTAssertEqual(model.cursor, 0)
        XCTAssertEqual(model.steps.count, RewindSample.moves.count)
        XCTAssertNil(model.leavesGameAt)

        model.forward()
        model.forward()
        XCTAssertEqual(model.draft.fen, PositionDraft(fen: game.positions[2])?.fen)

        // An idea of the person's own: off the game, then one tap back onto it.
        XCTAssertTrue(model.play("d2d4", fromLine: false))
        XCTAssertEqual(model.leavesGameAt, 2)
        model.backToGame()
        XCTAssertNil(model.leavesGameAt)
        XCTAssertEqual(model.cursor, 2)
        XCTAssertEqual(model.steps.map(\.uci), RewindSample.moves)
    }
}
