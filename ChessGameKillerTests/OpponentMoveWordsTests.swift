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
                       "Sam played knight from b to d7")
        XCTAssertEqual(OpponentMoveWords.move(by: "Sam", san: "exd5", mover: .pawn, taken: .pawn),
                       "Sam played pawn from e takes the pawn on d5")
        XCTAssertEqual(OpponentMoveWords.move(by: "Sam", san: "Qh4e1+", mover: .queen, taken: nil),
                       "Sam played queen from h4 to e1, check")
        XCTAssertEqual(HintWords.phrase(san: "Nbd7", mover: .knight, taken: nil), "Knight to d7",
                       "the hint on screen stays short: its squares are lit")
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
