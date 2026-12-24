import ChessKit
import XCTest
@testable import ChessGameKiller

/// The corners of the rules, played on the app's own board. Every number here was worked out with
/// python-chess, a chess library that shares no code with ours.
final class TrickyPositionTests: XCTestCase {
    private func game(_ fen: String, line: UInt = #line) throws -> GameModel {
        GameModel(position: try XCTUnwrap(Position(fen: fen), fen, line: line))
    }

    private func targets(_ fen: String, from square: Square, line: UInt = #line) throws -> Set<Square> {
        Set(try game(fen, line: line).legalMoves(forPieceAt: square))
    }

    private func play(_ game: GameModel, _ moves: String..., line: UInt = #line) {
        for move in moves { XCTAssertTrue(game.playEngineMove(move), "\(move) in \(game.fen)", line: line) }
    }

    /// The castling field of a position, like "KQkq" or "-".
    private func rights(_ game: GameModel) -> String {
        String(game.fen.split(separator: " ")[2])
    }

    // MARK: Every legal move, and no other

    /// All the ways to play `depth` moves from here. Each move is taken back again, so a move too
    /// many, one too few and an Undo that forgets something all show.
    private func count(_ game: GameModel, _ depth: Int) -> Int {
        let before = game.fen
        var total = 0
        for piece in game.board.position.pieces where piece.color == game.sideToMove {
            for target in game.legalMoves(forPieceAt: piece.square) {
                let promotes = piece.kind == .pawn && (target.rank.value == 1 || target.rank.value == 8)
                for letter in promotes ? ["q", "r", "b", "n"] : [""] {
                    guard depth > 1 else { total += 1; continue }
                    let move = piece.square.notation + target.notation + letter
                    guard game.playEngineMove(move) else { XCTFail("\(move) refused in \(before)"); continue }
                    if !game.isGameOver { total += count(game, depth - 1) }
                    game.undo()
                    XCTAssertEqual(game.fen, before, "taking back \(move)")
                }
            }
        }
        return total
    }

    func testEveryMoveIsFoundAndNoOther() throws {
        let known: [(fen: String, counts: [Int])] = [
            ("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", [20, 400, 8902]),
            // Castling both ways, pins, en passant and a promotion, all within two moves.
            ("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", [48, 2039]),
            // Pawns pinned along the 4th and 5th rank.
            ("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", [14, 191, 2812]),
            // Promotions with and without a capture.
            ("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", [6, 264, 9467]),
            ("rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", [44, 1486]),
        ]
        for (fen, counts) in known {
            for (index, expected) in counts.enumerated() {
                XCTAssertEqual(count(try game(fen), index + 1), expected, "\(index + 1) moves from \(fen)")
            }
        }
    }

    // MARK: En passant

    /// Taking clears two pawns off the rank at once, and the rook behind them sees the king.
    func testEnPassantThatOpensTheRankToTheKingIsRefused() throws {
        // The 5th rank: king a5, rook h5.
        let white = try game("8/3p4/8/K3P2r/8/8/8/4k3 b - - 0 1")
        play(white, "d7d5")
        XCTAssertEqual(Set(white.legalMoves(forPieceAt: .e5)), [.e6])
        let before = white.fen
        XCTAssertFalse(white.playEngineMove("e5d6"))
        XCTAssertEqual(white.fen, before, "a refused move changes nothing")

        // The 4th rank: rook a4, king h4.
        let black = try game("4K3/8/8/8/R3p2k/8/3P4/8 w - - 0 1")
        play(black, "d2d4")
        XCTAssertEqual(Set(black.legalMoves(forPieceAt: .e4)), [.e3])
        XCTAssertFalse(black.playEngineMove("e4d3"))
    }

    func testAPinnedPawnTakesEnPassantOnlyAlongItsPin() throws {
        XCTAssertEqual(try targets("1b2k3/8/8/3pP3/8/8/7K/8 w - d6 0 2", from: .e5), [.d6], "still between bishop and king")
        XCTAssertEqual(try targets("4r1k1/8/8/3pP3/8/8/8/4K3 w - d6 0 2", from: .e5), [.e6], "off the file the king is seen")
    }

    /// The pawn that gives the check lands beside the square it is taken on.
    func testEnPassantCanAnswerACheck() throws {
        let game = try game("8/8/8/2k5/4p3/8/3P4/4K3 w - - 0 1")
        play(game, "d2d4")
        XCTAssertEqual(game.state, .check(color: .black))
        XCTAssertEqual(Set(game.legalMoves(forPieceAt: .e4)), [.d3])
        play(game, "e4d3")
        XCTAssertEqual(game.fen, "8/8/8/2k5/8/3p4/8/4K3 w - - 0 2")
    }

    // MARK: Castling

    func testCastlingOutOfThroughAndIntoCheck() throws {
        let king = Square.e1
        XCTAssertTrue(try targets("r3k2r/8/8/8/4q3/8/8/R3K2R w KQkq - 0 1", from: king).isDisjoint(with: [.c1, .g1]), "out of check")
        XCTAssertEqual(try targets("r3k2r/8/8/8/2b5/8/8/R3K2R w KQkq - 0 1", from: king).intersection([.c1, .g1]), [.c1], "f1 is seen")
        XCTAssertEqual(try targets("r3k2r/8/8/2b5/8/8/8/R3K2R w KQkq - 0 1", from: king).intersection([.c1, .g1]), [.c1], "g1 is seen")
        // Only the king's own squares count: b1 and the rook on h1 may be attacked.
        XCTAssertEqual(try targets("1r2k3/8/8/8/4b3/8/8/R3K2R w KQ - 0 1", from: king).intersection([.c1, .g1]), [.c1, .g1])
    }

    func testAKingOrRookThatComesHomeAgainMayNotCastle() throws {
        let corners = "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1"
        let kings = try game(corners)
        play(kings, "e1e2", "e8e7", "e2e1", "e7e8")
        XCTAssertEqual(rights(kings), "-")
        XCTAssertTrue(Set(kings.legalMoves(forPieceAt: .e1)).isDisjoint(with: [.c1, .g1]))

        let rook = try game(corners)
        play(rook, "a1b1", "h8g8", "b1a1", "g8h8")
        XCTAssertEqual(rights(rook), "Kq")
        XCTAssertEqual(Set(rook.legalMoves(forPieceAt: .e1)).intersection([.c1, .g1]), [.g1])
    }

    /// The rook goes, and a queen stands in its corner: the right goes too, and Undo brings it back.
    func testARookTakenAtHomeByAPromotingPawnEndsItsRight() throws {
        let game = try game("r3k2r/1P6/8/8/8/8/8/4K3 w kq - 0 1")
        play(game, "b7a8q")
        XCTAssertEqual(game.fen, "Q3k2r/8/8/8/8/8/8/4K3 b k - 0 1")
        XCTAssertEqual(game.state, .check(color: .black))
        game.undo()
        XCTAssertEqual(rights(game), "kq")
    }

    // MARK: Checks

    /// The rook could take the knight and the bishop could step between, but not both at once.
    func testInDoubleCheckOnlyTheKingMoves() throws {
        let fen = "4r1k1/8/8/8/8/1R1n4/8/4K2B w - - 0 1"
        XCTAssertEqual(try targets(fen, from: .e1), [.d1, .d2, .f1])
        XCTAssertTrue(try targets(fen, from: .b3).isEmpty)
        XCTAssertTrue(try targets(fen, from: .h1).isEmpty)
    }

    // MARK: The same position three times

    /// Plays `cycle` over and over and says after how many moves the game was a draw by repetition.
    private func repetition(_ game: GameModel, _ cycle: [String], line: UInt = #line) -> Int? {
        for turn in 0..<24 {
            guard game.playEngineMove(cycle[turn % cycle.count]) else {
                XCTFail("\(cycle[turn % cycle.count]) in \(game.fen)", line: line)
                return nil
            }
            if case .draw(.repetition) = game.state { return game.plyCount }
            XCTAssertFalse(game.isGameOver, game.status, line: line)
        }
        return nil
    }

    func testTheStartingPositionCountsAsTheFirst() {
        XCTAssertEqual(repetition(GameModel(), ["g1f3", "g8f6", "f3g1", "f6g8"]), 8)
    }

    /// After four moves the pieces stand as they began, but nobody may castle any more. A key that
    /// forgets that calls the draw at move 8, two too early.
    func testOtherCastlingRightsMakeAnotherPosition() throws {
        let game = try game("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
        XCTAssertEqual(repetition(game, ["e1e2", "e8e7", "e2e1", "e7e8"]), 10)
    }

    /// Right after the double step Black could take, and never again: that position is its own.
    /// With no pawn to take it, or one that is pinned, it is the same as the later ones.
    func testEnPassantMakesAnotherPositionOnlyWhenItCanBePlayed() throws {
        let shuffle = ["e8d8", "e1d1", "d8e8", "d1e1"]
        let real = try game("4k3/8/8/8/3p4/8/4P3/4K3 w - - 0 1")
        play(real, "e2e4")
        XCTAssertEqual(repetition(real, shuffle), 10)

        let nobodyThere = try game("4k3/8/8/8/8/8/4P3/4K3 w - - 0 1")
        play(nobodyThere, "e2e4")
        XCTAssertEqual(repetition(nobodyThere, shuffle), 9)

        let pinned = try game("8/8/8/8/R2p3k/8/4P3/4K3 w - - 0 1")
        play(pinned, "e2e4")
        XCTAssertEqual(repetition(pinned, ["h4h5", "e1d1", "h5h4", "d1e1"]), 9)
    }

    // MARK: Fifty moves, and too little to mate with

    func testAMateOnTheHundredthHalfMoveStillWins() throws {
        let mate = try game("7k/8/6K1/8/8/8/R7/8 w - - 99 80")
        play(mate, "a2a8")
        XCTAssertEqual(mate.state, .checkmate(color: .black))

        let quiet = try game("7k/8/6K1/8/8/8/R7/8 w - - 99 80")
        play(quiet, "a2b2")
        XCTAssertEqual(quiet.state, .draw(reason: .fiftyMoves))

        let pawn = try game("7k/8/6K1/8/8/8/P7/8 w - - 99 80")
        play(pawn, "a2a3")
        XCTAssertEqual(pawn.state, .active, "a pawn's move starts the count again")
    }

    /// Nobody can be forced into the mates of the second list, but they are there to walk into, so
    /// the game goes on.
    func testOnlyPositionsWithoutAnyMateAreDrawnForMaterial() throws {
        // Bare kings, a lone bishop, a lone knight, a bishop each on squares of one color.
        let drawn = ["8/8/4k3/8/8/3K4/8/8", "8/8/4k3/8/8/3KB3/8/8", "8/8/4k3/8/8/3KN3/8/8", "8/8/4kb2/8/8/3K4/3B4/8"]
        for board in drawn {
            XCTAssertEqual(try game(board + " w - - 0 1").state, .draw(reason: .insufficientMaterial), board)
        }
        // A bishop each on squares of different colors, a knight each, two knights, knight against
        // bishop, a pawn.
        let playable = ["8/8/4kb2/8/8/3K4/4B3/8", "8/8/4kn2/8/8/3KN3/8/8", "8/8/4k3/8/8/3KNN2/8/8", "8/8/4kn2/8/8/3KB3/8/8", "8/8/4k3/8/8/3KP3/8/8"]
        for board in playable {
            XCTAssertEqual(try game(board + " w - - 0 1").state, .active, board)
        }
        let taking = try game("8/8/8/4k3/8/3b4/4K3/8 w - - 0 1")
        XCTAssertEqual(taking.state, .draw(reason: .insufficientMaterial))
    }

    // MARK: Promotion

    func testAKnightMatesWhereAQueenDoesNot() throws {
        let fen = "8/k1PK4/3Q4/8/8/7r/8/3B3B w - - 0 1"
        let knight = try game(fen)
        play(knight, "c7c8n")
        XCTAssertEqual(knight.state, .checkmate(color: .black))
        XCTAssertEqual(knight.moves, ["c8=N#"])
        XCTAssertEqual(knight.playedUCIs, ["c7c8n"])

        for letter in ["q", "r", "b"] {
            let other = try game(fen)
            play(other, "c7c8" + letter)
            XCTAssertFalse(other.isGameOver, letter)
        }
    }

    /// Saavedra, 1895: the queen runs into a stalemate, the rook wins.
    func testARookWinsWhereAQueenIsStalemate() throws {
        let queen = try game("8/2P5/8/8/3r4/8/2K5/k7 w - - 0 1")
        play(queen, "c7c8q", "d4c4", "c8c4")
        XCTAssertEqual(queen.state, .draw(reason: .stalemate))

        let rook = try game("8/2P5/8/8/3r4/8/2K5/k7 w - - 0 1")
        play(rook, "c7c8r", "d4a4", "c2b3")
        XCTAssertEqual(rook.state, .active)
    }

    /// The picker comes up over a capture that would also end a castling right, with an en passant
    /// waiting. Put away, nothing of it is left: the same position, and every other move still plays.
    func testAPickerPutAwayLeavesNothingBehind() throws {
        let fen = "r3k2r/1P6/8/3pP3/8/8/8/R3K2R w KQkq d6 0 5"
        let game = try game(fen)
        let pieces = Set(game.pieces.map(\.piece))
        for _ in 0..<3 {
            game.tap(.b7)
            game.tap(.a8)
            XCTAssertNotNil(game.pendingPromotion)
            XCTAssertFalse(game.playEngineMove("e5d6"), "the board waits for the choice")
            game.undo()
            XCTAssertNil(game.pendingPromotion)
            XCTAssertEqual(game.fen, fen)
            XCTAssertEqual(Set(game.pieces.map(\.piece)), pieces)
            XCTAssertEqual(game.moves, [])
            XCTAssertEqual(game.playedUCIs, [])
            XCTAssertFalse(game.canUndo)
        }
        play(game, "e5d6")
        game.undo()
        play(game, "e1g1")
        game.undo()

        game.tap(.b7)
        game.tap(.b8)
        game.promote(to: .rook)
        XCTAssertEqual(game.fen, "rR2k2r/8/8/3pP3/8/8/8/R3K2R b KQkq - 0 5")
        XCTAssertEqual(game.playedUCIs, ["b7b8r"])
    }

    // MARK: Positions as text

    func testAPositionComesBackFromItsText() throws {
        for fen in [
            "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
            "rnbqkbnr/ppp1pppp/8/8/3pP3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 3",
            "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 49 120",
            "4k2r/8/8/8/8/8/8/R3K3 b Qk - 12 34",
        ] {
            XCTAssertEqual(try game(fen).fen, fen)
        }
    }
}
