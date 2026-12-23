import ChessKit
import XCTest
@testable import ChessGameKiller

/// What VoiceOver hears when the other player moves in a friend, online or daily game.
final class OpponentMoveWordsTests: XCTestCase {
    func testAQuietMoveIsNamedAfterThePlayer() {
        XCTAssertEqual(OpponentMoveWords.move(by: "Maria", san: "Nf3", mover: .knight, taken: nil),
                       "Maria played knight to f3")
        XCTAssertEqual(OpponentMoveWords.move(by: "Maria", san: "e4", mover: .pawn, taken: nil),
                       "Maria played pawn to e4")
    }

    func testCapturesChecksAndPromotions() {
        XCTAssertEqual(OpponentMoveWords.move(by: "Sam", san: "Qxa8+", mover: .queen, taken: .rook),
                       "Sam played queen takes the rook on a8, check")
        XCTAssertEqual(OpponentMoveWords.move(by: "Sam", san: "Qh7#", mover: .queen, taken: nil),
                       "Sam played queen to h7, checkmate")
        XCTAssertEqual(OpponentMoveWords.move(by: "Sam", san: "e8=Q", mover: .pawn, taken: nil),
                       "Sam played pawn to e8, becomes a queen")
    }

    /// By ear, the square of a capture and which of two pieces moved are the only news of the move.
    func testTwoPiecesThatCouldGoThereAreToldApart() {
        XCTAssertEqual(OpponentMoveWords.move(by: "Sam", san: "Nbd7", mover: .knight, taken: nil),
                       "Sam played knight from the B file to d7")
        XCTAssertEqual(OpponentMoveWords.move(by: "Sam", san: "exd5", mover: .pawn, taken: .pawn),
                       "Sam played pawn from the E file takes the pawn on d5")
        XCTAssertEqual(OpponentMoveWords.move(by: "Sam", san: "Qh4e1+", mover: .queen, taken: nil),
                       "Sam played queen from h4 to e1, check")
        XCTAssertEqual(OpponentMoveWords.move(by: "Sam", san: "R1a3", mover: .rook, taken: nil),
                       "Sam played rook from rank 1 to a3")
        XCTAssertEqual(HintWords.phrase(san: "Nbd7", mover: .knight, taken: nil), "Knight to d7",
                       "the hint on screen stays short: its squares are lit")
    }

    /// The words are asked for again long after the capture's own event is gone, while a move waits
    /// for its yes: what was taken is read from the position before it.
    @MainActor
    func testAMoveJustPlayedKnowsWhatItTook() throws {
        func words(after moves: [String]) throws -> String {
            let game = GameModel()
            for uci in moves { XCTAssertTrue(game.playEngineMove(uci), uci) }
            return HintWords.phrase(for: try XCTUnwrap(game.lastPlayed))
        }
        XCTAssertEqual(try words(after: ["e2e4", "d7d5", "e4d5", "d8d5", "b1c3", "d5g2"]), "Queen takes the pawn on g2")
        XCTAssertEqual(try words(after: ["e2e4", "a7a6", "e4e5", "d7d5", "e5d6"]),
                       "Pawn from the E file takes the pawn in passing, to d6")
        XCTAssertEqual(try words(after: ["h2h4", "g7g5", "h4g5", "h7h6", "g5h6", "a7a6", "h6h7", "b7b6", "h7g8q"]),
                       "Pawn from the H file takes the knight on g8, becomes a queen")
    }

    func testCastlingReadsAsASentence() {
        XCTAssertEqual(OpponentMoveWords.move(by: "Maria", san: "O-O", mover: .king, taken: nil),
                       "Maria castled kingside")
        XCTAssertEqual(OpponentMoveWords.move(by: "Maria", san: "O-O-O+", mover: .king, taken: nil),
                       "Maria castled queenside, check")
    }

    func testAnUnknownPieceStillSpeaks() {
        XCTAssertEqual(OpponentMoveWords.move(by: "Your friend", san: "Rd1", mover: nil, taken: nil),
                       "Your friend played piece to d1")
    }

    func testMoveAndEndingAreOneAnnouncement() {
        XCTAssertEqual(OpponentMoveWords.announcement(move: "Maria played knight to f3", result: nil),
                       "Maria played knight to f3.")
        XCTAssertEqual(OpponentMoveWords.announcement(move: nil, result: "Maria resigned. You win"),
                       "Maria resigned. You win.")
        XCTAssertEqual(OpponentMoveWords.announcement(move: "Maria played queen to h7, checkmate",
                                                      result: "Checkmate. Maria wins"),
                       "Maria played queen to h7, checkmate. Checkmate. Maria wins.")
        XCTAssertNil(OpponentMoveWords.announcement(move: nil, result: nil))
        XCTAssertNil(OpponentMoveWords.announcement(move: "", result: nil))
    }
}
