import ChessKit
import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// How a finished game is shown and felt on its board (`BoardEnding`): which kings it is about,
/// how far the lights go down, the tap in the hand, and how long each board takes to act the
/// ending out, so that its sound and the summary wait for what is seen.
@MainActor
final class BoardEndingTests: XCTestCase {

    private func tapMove(_ match: MatchController, _ move: String) {
        match.tap(Square(String(move.prefix(2))))
        match.tap(Square(String(move.suffix(2))))
    }

    /// The king that goes over, or both kings in a draw, found among the pieces on the board.
    func testAnEndingKnowsItsKings() throws {
        // The Italian Game: White's king on e1, Black's on e8.
        let fen = "r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/2N2N2/PPPP1PPP/R1BQK2R w KQkq - 6 5"
        let pieces = try XCTUnwrap(Position(fen: fen)).pieces.map { PlacedPiece(id: $0.square.rawValue, piece: $0) }

        let whiteLost = BoardEnding.fallen(loser: .white)
        XCTAssertEqual(whiteLost.loser, .white)
        XCTAssertEqual(whiteLost.kings(among: pieces).map(\.square), [.e1])
        let blackLost = BoardEnding.fallen(loser: .black)
        XCTAssertEqual(blackLost.loser, .black)
        XCTAssertEqual(blackLost.kings(among: pieces).map(\.square), [.e8])

        XCTAssertNil(BoardEnding.drawn.loser, "nobody's king falls in a draw")
        XCTAssertEqual(Set(BoardEnding.drawn.kings(among: pieces).map(\.square)), [.e1, .e8])
        XCTAssertTrue(BoardEnding.drawn.kings(among: []).isEmpty)

        // The lights go all the way down around a fallen king, and halfway for a draw.
        XCTAssertEqual(whiteLost.hush, 1)
        XCTAssertEqual(BoardEnding.drawn.hush, 0.5)
    }

    /// A win, a loss and a draw each have their own tap in the hand, from the player's side of
    /// the board.
    func testEveryEndingHasItsOwnFeel() {
        XCTAssertEqual(EndFeel(.fallen(loser: .black), player: .white), .won)
        XCTAssertEqual(EndFeel(.fallen(loser: .white), player: .white), .lost)
        XCTAssertEqual(EndFeel(.fallen(loser: .white), player: .black), .won)
        XCTAssertEqual(EndFeel(.fallen(loser: .black), player: .black), .lost)
        XCTAssertEqual(EndFeel(.drawn, player: .white), .drawn)
        XCTAssertEqual(EndFeel(.drawn, player: .black), .drawn)

        // The bright rise of a win, one low thud for a loss, two even taps for a draw.
        XCTAssertEqual(EndFeel.won.taps, [.success])
        XCTAssertEqual(EndFeel.lost.taps, [.heavy])
        XCTAssertEqual(EndFeel.drawn.taps, [.medium, .medium])
        XCTAssertNotEqual(EndFeel.lost.taps, EndFeel.won.taps)
        XCTAssertNotEqual(EndFeel.drawn.taps, EndFeel.lost.taps)
        XCTAssertNotEqual(EndFeel.drawn.taps, EndFeel.won.taps)
        // A draw's second tap follows closely enough to read as a pair.
        XCTAssertGreaterThan(EndFeel.echoGap, 0.05)
        XCTAssertLessThan(EndFeel.echoGap, 0.3)
    }

    /// Each board says how long its endings take, and the match keeps time by it: the 3D
    /// board's king takes a while to fall, a flat board's is quicker, and a king laid down by a
    /// resignation or the clock takes as long as a mated one with no move to wait for.
    func testEachBoardKeepsItsOwnTime() throws {
        let match = MatchController(engine: nil, sounds: nil)
        let fallOn3D = SculptedBoardScene.finaleDelay(afterLanding: 0)
        let fallOnFlat = BoardView.flatFinaleDelay(afterLanding: 0)
        XCTAssertGreaterThan(fallOnFlat, 0)
        XCTAssertLessThan(fallOnFlat, fallOn3D, "the flat king is down sooner")
        let still = UIAccessibility.isReduceMotionEnabled
        XCTAssertEqual(fallOnFlat, BoardView.flatFallBeat + (still ? 0 : BoardView.flatFallTime), accuracy: 0.001)
        XCTAssertEqual(BoardView.flatFinaleDelay(afterLanding: 0.3), 0.3 + fallOnFlat, accuracy: 0.001)

        match.keepTime(threeD: true)
        XCTAssertEqual(match.restDelay(true), fallOn3D)
        XCTAssertEqual(match.restDelay(false), MatchController.drawBeat)
        match.keepTime(threeD: false)
        XCTAssertEqual(match.restDelay(true), fallOnFlat)
        XCTAssertEqual(match.restDelay(false), MatchController.drawBeat)

        // A mate (fool's mate): the end waits for the last move to land, then for the king.
        match.startTapping()
        for move in ["f2f3", "e7e5", "g2g4", "d8h4"] { tapMove(match, move) }
        let last = try XCTUnwrap(match.game.lastPlayed)
        XCTAssertTrue(match.game.isCheckmate)
        XCTAssertEqual(match.endingDelay,
                       BoardView.flatFinaleDelay(afterLanding: BoardView.flatLandingDelay(for: last, in: match.game)))
        match.keepTime(threeD: true)
        XCTAssertEqual(match.endingDelay, SculptedBoardScene.finaleDelay(for: last, in: match.game))
        XCTAssertGreaterThanOrEqual(match.endingDelay, fallOn3D)

        // A resignation: no move to wait for, on either board.
        match.start(.init(opponent: .computer, playerColor: .white))
        match.resign()
        XCTAssertEqual(match.endingDelay, fallOn3D)
        match.keepTime(threeD: false)
        XCTAssertEqual(match.endingDelay, fallOnFlat)

        // A stalemate: one beat after the queen has landed.
        match.startTapping(from: try XCTUnwrap(Position(fen: "7k/8/6K1/8/8/8/8/5Q2 w - - 0 1")))
        tapMove(match, "f1f7")
        XCTAssertTrue(match.game.isGameOver)
        XCTAssertNil(match.winner)
        let queen = try XCTUnwrap(match.game.lastPlayed)
        XCTAssertEqual(match.endingDelay, BoardView.flatLandingDelay(for: queen, in: match.game) + MatchController.drawBeat)
        match.keepTime(threeD: true)
        XCTAssertEqual(match.endingDelay,
                       SculptedBoardScene.landingDelay(for: queen, in: match.game) + MatchController.drawBeat)
    }
}
