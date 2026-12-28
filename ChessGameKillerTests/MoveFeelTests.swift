import AVFoundation
import ChessKit
import SwiftUI
import XCTest
@testable import ChessGameKiller

/// How each move feels in the hand (`MoveFeel`): which feel a move has, the taps of each feel,
/// and when they come, so the hand, the ear and the eye get a big move together.
@MainActor
final class MoveFeelTests: XCTestCase {

    /// A game from `fen`, with `people` the colors a person plays.
    private func board(_ fen: String, people: Set<Piece.Color> = [.white, .black]) throws -> GameModel {
        let game = GameModel(position: try XCTUnwrap(Position(fen: fen)))
        game.humanColors = people
        return game
    }

    private func play(_ game: GameModel, _ moves: String...) {
        for move in moves {
            XCTAssertTrue(game.playEngineMove(move), "\(move) should be legal")
        }
    }

    // MARK: Which feel a move has

    func testAQuietMoveAndACaptureFeelAsTheyDid() throws {
        let opening = GameModel()
        play(opening, "e2e4")
        XCTAssertEqual(MoveFeel(of: opening), .quiet)
        play(opening, "d7d5", "e4d5")
        XCTAssertEqual(MoveFeel(of: opening), .capture)

        // The king takes a rook: a big capture.
        let rook = try board("4k3/p7/8/8/8/8/P3r3/4K3 w - - 0 1")
        play(rook, "e1e2")
        XCTAssertEqual(MoveFeel(of: rook), .bigCapture)

        // A check is felt by the person it is against, and by nobody when it is against the rival.
        let sides: [(people: Set<Piece.Color>, feel: MoveFeel)] = [([.white, .black], .check), ([.white], .quiet)]
        for (people, feel) in sides {
            let checked = GameModel()
            checked.humanColors = people
            play(checked, "e2e4", "f7f6", "d1h5")
            XCTAssertEqual(checked.lastPlayed?.givesCheck, true)
            XCTAssertEqual(MoveFeel(of: checked), feel)
        }
    }

    func testCastlingHasItsOwnFeel() throws {
        let game = try board("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1", people: [.white])
        XCTAssertEqual(MoveFeel.castle.taps(heavy: false).count, 2)
        // The person castles short by hand: the king's square, then two squares along.
        game.tap(.e1)
        game.tap(.g1)
        XCTAssertEqual(game.lastPlayed?.isCastle, true)
        XCTAssertEqual(game.piece(at: .f1)?.kind, .rook)
        XCTAssertEqual(MoveFeel(of: game), .castle)
        // The rival castles long: felt the same, as it is heard the same.
        play(game, "e8c8")
        XCTAssertEqual(game.lastPlayed?.isCastle, true)
        XCTAssertEqual(game.piece(at: .d8)?.kind, .rook)
        XCTAssertEqual(MoveFeel(of: game), .castle)
    }

    func testAPromotionHasItsOwnFeel() throws {
        // Played in one go, as the rival's is.
        let walked = try board("8/P7/8/8/8/8/1k6/4K3 w - - 0 1", people: [.black])
        play(walked, "a7a8q")
        XCTAssertEqual(walked.lastPlayed?.uci, "a7a8q")
        XCTAssertEqual(walked.lastPlayed?.isPromotion, true)
        XCTAssertFalse(walked.promotedInPlace)
        XCTAssertEqual(MoveFeel(of: walked), .promotion)

        // From the picker: nothing is felt until the piece is chosen.
        let picked = try board("8/P7/8/8/8/8/1k6/4K3 w - - 0 1", people: [.white])
        picked.tap(.a7)
        picked.tap(.a8)
        XCTAssertNotNil(picked.pendingPromotion)
        XCTAssertEqual(picked.moveCount, 0)
        picked.promote(to: .rook)
        XCTAssertEqual(picked.moveCount, 1)
        XCTAssertEqual(picked.lastPlayed?.uci, "a7a8r")
        XCTAssertEqual(picked.lastPlayed?.isPromotion, true)
        XCTAssertTrue(picked.promotedInPlace)
        XCTAssertEqual(MoveFeel(of: picked), .promotion)

        // A pawn that takes a rook as it promotes: the promotion is the bigger news.
        let taking = try board("1r6/P7/8/8/8/7k/8/4K3 w - - 0 1")
        play(taking, "a7b8q")
        XCTAssertEqual(taking.lastPlayed?.isCapture, true)
        XCTAssertEqual(MoveFeel(of: taking), .promotion)

        // One that checks a person is felt as the check it is, as it is heard; against the
        // rival it is the player's own promotion.
        let checking = try board("8/P7/8/8/8/8/k7/4K3 w - - 0 1")
        play(checking, "a7a8q")
        XCTAssertEqual(checking.lastPlayed?.givesCheck, true)
        XCTAssertEqual(MoveFeel(of: checking), .check)
        let unfelt = try board("8/P7/8/8/8/8/k7/4K3 w - - 0 1", people: [.white])
        play(unfelt, "a7a8q")
        XCTAssertEqual(MoveFeel(of: unfelt), .promotion)

        let quiet = GameModel()
        play(quiet, "e2e4")
        XCTAssertEqual(quiet.lastPlayed?.isPromotion, false)
    }

    func testCheckmateHasItsOwnFeelWhoeverGivesIt() {
        // Fool's mate: the person is mated, mates, or two people share the board.
        let tables: [Set<Piece.Color>] = [[.white], [.black], [.white, .black]]
        for people in tables {
            let game = GameModel()
            game.humanColors = people
            play(game, "f2f3", "e7e5", "g2g4", "d8h4")
            XCTAssertTrue(game.isCheckmate)
            XCTAssertEqual(MoveFeel(of: game), .mate)
        }
        // Scholar's mate takes a pawn as it mates: the mate is the news.
        let scholar = GameModel()
        scholar.humanColors = [.white]
        play(scholar, "e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6", "h5f7")
        XCTAssertTrue(scholar.isCheckmate)
        XCTAssertEqual(scholar.lastPlayed?.isCapture, true)
        XCTAssertEqual(MoveFeel(of: scholar), .mate)
    }

    // MARK: The taps of each feel

    func testEachFeelHasItsTaps() {
        func felt(_ feel: MoveFeel, heavy: Bool = false) -> [HandTap] {
            feel.taps(heavy: heavy).map(\.tap)
        }
        XCTAssertEqual(felt(.quiet), [.light])
        XCTAssertEqual(felt(.capture), [.medium])
        XCTAssertEqual(felt(.bigCapture), [.medium], "flat, a big capture is like any capture")
        XCTAssertEqual(felt(.bigCapture, heavy: true), [.heavy])
        XCTAssertEqual(felt(.check), [.knock(.rigid, strength: 0.8)])
        // The heaviest tap there is, on every board.
        XCTAssertEqual(felt(.mate), [.heavy])
        XCTAssertEqual(felt(.mate, heavy: true), [.heavy])
        // King, then rook; soft, then firm.
        XCTAssertEqual(felt(.castle), [.light, .knock(.light, strength: 0.8)])
        XCTAssertEqual(felt(.promotion), [.knock(.soft, strength: 0.7), .knock(.rigid)])
        for heavy in [false, true] {
            XCTAssertEqual(felt(.castle, heavy: heavy), felt(.castle))
            XCTAssertEqual(felt(.promotion, heavy: heavy), felt(.promotion))
            XCTAssertNotEqual(felt(.mate, heavy: heavy), felt(.check, heavy: heavy))
            // A quiet move, a capture and a mate are three different taps.
            XCTAssertNotEqual(felt(.quiet, heavy: heavy), felt(.capture, heavy: heavy))
            XCTAssertNotEqual(felt(.capture, heavy: heavy), felt(.mate, heavy: heavy))
            XCTAssertNotEqual(felt(.quiet, heavy: heavy), felt(.mate, heavy: heavy))
        }

        // One tap as the piece lands; a big move's second tap follows it.
        for feel in [MoveFeel.quiet, .capture, .bigCapture, .check, .mate] {
            XCTAssertEqual(feel.taps(heavy: true).map(\.at), [0])
            XCTAssertEqual(feel.taps(landing: 0.3, heavy: true).map(\.at), [0.3])
        }
        XCTAssertEqual(MoveFeel.castle.taps(heavy: false).map(\.at), [0, MoveFeel.castleGap])
        XCTAssertEqual(MoveFeel.castle.taps(landing: 0.3, heavy: true).map(\.at), [0.3, 0.3 + MoveFeel.castleGap])
        // A rook that waits for the hand that goes back for it is felt as it comes down.
        XCTAssertEqual(MoveFeel.castle.taps(landing: 0.3, heavy: true, rookWait: 1.2).map(\.at), [0.3, 1.5])
        XCTAssertEqual(MoveFeel.quiet.taps(landing: 0.3, heavy: true, rookWait: 1.2).map(\.at), [0.3])
        XCTAssertEqual(MoveFeel.promotion.taps(heavy: false).map(\.at), [0, MoveFeel.riseGap])
        XCTAssertEqual(MoveFeel.promotion.taps(landing: 0.3, heavy: true).map(\.at), [0.3, 0.3 + MoveFeel.riseGap])
        // Close enough to read as one move, far enough apart to be two taps.
        for gap in [MoveFeel.castleGap, MoveFeel.riseGap] {
            XCTAssertGreaterThan(gap, 0.08)
            XCTAssertLessThan(gap, 0.25)
        }
    }

    /// On the 3D board a piece promoted from the picker rises in place, and the move "lands"
    /// when it stands: the soft tap comes as it starts to rise, the firm one as it stands.
    func testAPieceRisingInPlaceIsFeltAsItRises() throws {
        XCTAssertEqual(MoveFeel.riseGap, SculptedBoardScene.riseTime)

        let picked = try board("8/P7/8/8/8/8/1k6/4K3 w - - 0 1", people: [.white])
        picked.tap(.a7)
        picked.tap(.a8)
        picked.promote(to: .queen)
        let move = try XCTUnwrap(picked.lastPlayed)
        let landing = SculptedBoardScene.landingDelay(for: move, in: picked)
        XCTAssertEqual(landing, SculptedBoardScene.riseDelay + SculptedBoardScene.riseTime, accuracy: 0.0001)
        let rising = MoveFeel(of: picked).taps(landing: landing, heavy: true, risen: picked.promotedInPlace)
        XCTAssertEqual(rising.count, 2)
        XCTAssertEqual(rising[0].at, SculptedBoardScene.riseDelay, accuracy: 0.0001)
        XCTAssertEqual(rising[1].at, landing, accuracy: 0.0001, "the firm tap lands with the piece and its sound")

        // One that walks to the last rank lands as a pawn, and turns into its piece after.
        let walked = try board("8/P7/8/8/8/8/1k6/4K3 w - - 0 1", people: [.black])
        play(walked, "a7a8q")
        let step = try XCTUnwrap(walked.lastPlayed)
        let touchdown = SculptedBoardScene.landingDelay(for: step, in: walked)
        XCTAssertGreaterThan(touchdown, 0)
        let walking = MoveFeel(of: walked).taps(landing: touchdown, heavy: true, risen: walked.promotedInPlace)
        XCTAssertEqual(walking.map(\.at), [touchdown, touchdown + MoveFeel.riseGap])

        // Never before the move itself.
        XCTAssertEqual(MoveFeel.promotion.taps(landing: 0.05, heavy: true, risen: true).map(\.at), [0, MoveFeel.riseGap])
        // Only a promotion rises.
        XCTAssertEqual(MoveFeel.castle.taps(landing: 0.3, heavy: true, risen: true).map(\.at), [0.3, 0.3 + MoveFeel.castleGap])
    }

    /// The taps are the game's own, played straight to the phone's engine (`HandTap`). The
    /// three weights are three different taps wherever the game runs: SwiftUI's own are not (on
    /// iOS 18 its medium and its heavy compare equal to its light), which is why they are not
    /// used. Playing one where there is no engine, as here, does nothing.
    func testEveryWeightIsItsOwnTap() {
        let weights: [HandTap] = [.light, .medium, .heavy]
        for (index, weight) in weights.enumerated() {
            for other in weights.dropFirst(index + 1) {
                XCTAssertNotEqual(weight, other)
            }
        }
        XCTAssertEqual(HandTap.light, .knock(.light, strength: 1))
        XCTAssertEqual(HandTap.medium, .knock(.medium))
        XCTAssertEqual(HandTap.heavy, .knock(.heavy))
        XCTAssertNotEqual(HandTap.knock(.light, strength: 0.8), .light, "a softer knock is another tap")
        XCTAssertNotEqual(HandTap.knock(.rigid), .knock(.soft))
        XCTAssertNotEqual(HandTap.success, .heavy)

        let others: [HandTap] = [.knock(.rigid, strength: 0.8), .knock(.soft, strength: 0.7), .success]
        HandTap.ready(weights + others)
        for tap in weights + others { tap.play() }
    }

    // MARK: In step with the sound

    /// Castling's two taps are as far apart as the two tocks of its sound, so the hand and the
    /// ear get the same two knocks. Read from the sound in the app: a new recording with another
    /// gap fails here.
    func testCastlingsTapsKeepStepWithItsTocks() throws {
        let tocks = try knocks(in: "castle")
        XCTAssertEqual(tocks.count, 2, "castling is heard as two tocks, king then rook: \(tocks)")
        guard tocks.count == 2 else { return }
        XCTAssertEqual(tocks[1] - tocks[0], MoveFeel.castleGap, accuracy: 0.02)
    }

    /// When each knock in a bundled sound starts, in seconds: where it turns loud after a
    /// quiet stretch.
    private func knocks(in sound: String) throws -> [TimeInterval] {
        let url = try XCTUnwrap(Bundle.main.url(forResource: sound, withExtension: "mp3"), "\(sound).mp3 is missing")
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let chunk = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192))
        var samples: [Float] = []
        // Read to the end of the file, whatever length it claims: these are short.
        for _ in 0..<64 {
            guard (try? file.read(into: chunk)) != nil, chunk.frameLength > 0, let data = chunk.floatChannelData else { break }
            samples.append(contentsOf: UnsafeBufferPointer(start: data[0], count: Int(chunk.frameLength)))
        }
        // The loudest sample of each 5 ms.
        let window = max(1, Int(format.sampleRate * 0.005))
        var levels: [Float] = []
        var start = 0
        while start + window <= samples.count {
            levels.append(samples[start..<start + window].reduce(0) { max($0, abs($1)) })
            start += window
        }
        let peak = try XCTUnwrap(levels.max(), "\(sound).mp3 is empty")
        XCTAssertGreaterThan(peak, 0)
        // A knock starts where the sound passes a quarter of its peak after 40 ms under a twelfth.
        var starts: [TimeInterval] = []
        var quiet = 8
        for (index, level) in levels.enumerated() {
            if level > 0.25 * peak, quiet >= 8 {
                starts.append(Double(index * window) / format.sampleRate)
            }
            quiet = level < 0.08 * peak ? quiet + 1 : 0
        }
        return starts
    }
}
