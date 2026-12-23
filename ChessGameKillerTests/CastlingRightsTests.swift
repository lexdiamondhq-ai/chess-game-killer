import ChessKit
import XCTest
@testable import ChessGameKiller

/// A castling right whose rook was taken at home. ChessKit keeps such a right, and Stockfish goes
/// looking for the rook along the board, past its edge when there is none: the app went down with it.
final class CastlingRightsTests: XCTestCase {
    /// Four moves from the start: White's king never moved, one rook is on a3 and the other was
    /// taken on h1. ChessKit still writes "K".
    private static let game = ["a4", "b6", "Ra3", "Bb7", "h4", "Bxg2", "h5", "Bxh1"]
    private static let asChessKitWritesIt = "rn1qkbnr/p1pppppp/1p6/7P/P7/R7/1PPPPP2/1NBQKBNb w Kkq - 0 5"

    func testOnlyRightsWithTheirKingAndRookAtHomeAreKept() {
        XCTAssertEqual(CastlingRights.cleaned(Self.asChessKitWritesIt),
                       "rn1qkbnr/p1pppppp/1p6/7P/P7/R7/1PPPPP2/1NBQKBNb w kq - 0 5")
        let whole = "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1"
        XCTAssertEqual(CastlingRights.cleaned(whole), whole)
        XCTAssertEqual(CastlingRights.cleaned("r3k3/8/8/8/8/8/8/4K2R b KQkq - 0 1"), "r3k3/8/8/8/8/8/8/4K2R b Kq - 0 1")
        XCTAssertEqual(CastlingRights.cleaned("4k3/8/8/8/8/8/8/4K3 w KQkq - 0 1"), "4k3/8/8/8/8/8/8/4K3 w - - 0 1")
        XCTAssertEqual(CastlingRights.cleaned("4k2r/8/8/8/8/8/8/R2K4 w Qk - 0 1"), "4k2r/8/8/8/8/8/8/R2K4 w k - 0 1",
                       "the king has moved")
        XCTAssertEqual(CastlingRights.cleaned("not a position"), "not a position")
        XCTAssertEqual(CastlingRights.cleaned("4k3/8/8/8/8/8/8/4K3 w - - 0 1"), "4k3/8/8/8/8/8/8/4K3 w - - 0 1")
    }

    func testAnImportedGameDropsTheRightOfARookTakenAtHome() throws {
        let game = try XCTUnwrap(GameImportBuilder.replay(Self.game))
        let last = try XCTUnwrap(game.positions.last)
        XCTAssertEqual(last.split(separator: " ")[2], "kq", last)
    }

    /// The other rook walks to the empty corner: White still may never castle there.
    @MainActor
    func testARookThatComesToTheCornerLaterBringsNoRightBack() throws {
        let game = try XCTUnwrap(GameImportBuilder.replay(Self.game + ["Rh3", "Be4", "Rh1"]))
        let last = try XCTUnwrap(game.positions.last)
        XCTAssertEqual(last.split(separator: " ").first, "rn1qkbnr/p1pppppp/1p6/7P/P3b3/8/1PPPPP2/1NBQKBNR")
        XCTAssertEqual(last.split(separator: " ")[2], "kq", last)

        let moves = ["a2a4", "b7b6", "a1a3", "c8b7", "h2h4", "b7g2", "h4h5", "g2h1", "a3h3", "h1e4", "h3h1"]
        let steps = LineExplorer.steps(for: moves, from: Position.standard.fen, startingAt: 0, limit: moves.count)
        XCTAssertEqual(steps.count, moves.count)
        XCTAssertEqual(steps.last?.fenAfter.split(separator: " ")[2], "kq")
    }

    /// The real engine, handed the position as ChessKit writes it.
    func testTheEngineSurvivesARightWithoutItsRook() async throws {
        try XCTSkipUnless(StockfishEngine.hasNetworks)
        let lines = await StockfishEngine.shared.analyze(fen: Self.asChessKitWritesIt, depth: 8, lines: 1, maxTimeMs: 3000)
        XCTAssertFalse(lines.isEmpty)
    }
}
