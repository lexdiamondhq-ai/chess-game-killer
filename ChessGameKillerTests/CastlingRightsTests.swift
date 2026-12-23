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

    func testAnImportedGameDropsTheRightOfARookTakenAtHome() throws {
        let game = try XCTUnwrap(GameImportBuilder.replay(Self.game))
        let last = try XCTUnwrap(game.positions.last)
        XCTAssertEqual(last.split(separator: " ")[2], "kq", last)
    }

    /// The real engine, handed the position as ChessKit writes it.
    func testTheEngineSurvivesARightWithoutItsRook() async throws {
        try XCTSkipUnless(StockfishEngine.hasNetworks)
        let lines = await StockfishEngine.shared.analyze(fen: Self.asChessKitWritesIt, depth: 8, lines: 1, maxTimeMs: 3000)
        XCTAssertFalse(lines.isEmpty)
    }
}
