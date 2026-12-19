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
                       "Sam played queen takes the rook, check")
        XCTAssertEqual(OpponentMoveWords.move(by: "Sam", san: "Qh7#", mover: .queen, taken: nil),
                       "Sam played queen to h7, checkmate")
        XCTAssertEqual(OpponentMoveWords.move(by: "Sam", san: "e8=Q", mover: .pawn, taken: nil),
                       "Sam played pawn to e8, becomes a queen")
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
