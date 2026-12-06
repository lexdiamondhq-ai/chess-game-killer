import ChessKit
import SceneKit
import SwiftUI
import XCTest
@testable import ChessGameKiller

/// Pictures of the 3D board at phone size, saved to SNAPSHOT_DIR for checking by eye:
/// a game in progress with every kind of mark, the board from Black's side, the light at
/// three levels, a close crop at full resolution, a move mark seen through a piece, and a
/// capture caught mid-move.
@MainActor
final class SculptedSnapshotTests: XCTestCase {

    /// The Italian Game, Black's knight just out to f6, White's knight on f3 picked up.
    private static let fen = "r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/2N2N2/PPPP1PPP/R1BQK2R w KQkq - 6 5"

    private static var pieces: [PlacedPiece] {
        (Position(fen: fen)?.pieces ?? []).map { PlacedPiece(id: $0.square.rawValue, piece: $0) }
    }

    private static var midgame: SculptedBoardState {
        SculptedBoardState(
            pieces: pieces,
            selected: .f3,
            targets: [.e5, .g5, .h4, .d4, .g1],
            // One light square and one dark, so the last move is seen on both.
            lastMove: LastMove(from: .g8, to: .f6),
            hints: [SculptedHint(from: .e1, to: .g1, isBest: true), SculptedHint(from: .d2, to: .d3, isBest: false)]
        )
    }

    func testGameInProgress() throws {
        let (scene, window) = try stage(Self.midgame)
        let image = scene.snapshot()
        try save(image, "sculpted-board")
        try save(crop(image, x: 0, y: 0.35, side: 0.5), "sculpted-board-crop")
        window.isHidden = true
    }

    func testFromBlacksSide() throws {
        var state = Self.midgame
        state.flipped = true
        state.selected = nil
        state.targets = []
        state.checkedKing = nil
        let (scene, window) = try stage(state)
        try save(scene.snapshot(), "sculpted-board-black")
        window.isHidden = true
    }

    func testCheckAndCaptureMarks() throws {
        var state = SculptedBoardState(pieces: Self.pieces)
        state.checkedKing = .e8
        state.selected = .c4
        state.targets = [.f7, .d5, .e6, .b5, .a6, .b3, .d3, .e2, .f1]
        let (scene, window) = try stage(state)
        try save(scene.snapshot(), "sculpted-board-marks")
        window.isHidden = true
    }

    /// Every piece set from Settings > Pieces on the gilded board, whole and close up, and two on
    /// other stone, to judge each finish by eye.
    func testPieceSets() throws {
        let plain = SculptedBoardState(pieces: Self.pieces)
        for set in PieceSet.allCases {
            let (scene, window) = try stage(plain, look: set.dress(.gilded), side: 402)
            let image = scene.snapshot()
            try save(image, "pieceset-\(set.rawValue)")
            try save(crop(image, x: 0.25, y: 0.3, side: 0.5), "pieceset-\(set.rawValue)-crop")
            window.isHidden = true
        }
        for (set, look) in [(PieceSet.porcelain, SculptedLook.midnight), (.blackPearl, .noir), (.sovereign, .bordeaux)] {
            let (scene, window) = try stage(plain, look: set.dress(look), side: 402)
            try save(scene.snapshot(), "pieceset-\(set.rawValue)-on-\(look.name.lowercased())")
            window.isHidden = true
        }
    }

    /// Settings > Pieces' tile for every set: one knight on a round of the gilded stone, as the live
    /// tile shows it before it starts turning, and as the still drawn off screen for the fan.
    func testPieceSetShowcase() throws {
        let windowScene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        for set in PieceSet.allCases {
            let showcase = PieceSetShowcaseScene(look: set.dress(.gilded), assets: SculptedAssets())
            let window = UIWindow(windowScene: windowScene)
            window.frame = CGRect(x: 0, y: 0, width: 228, height: 228)
            let host = UIViewController()
            host.view.backgroundColor = UIColor(red: 0.11, green: 0.115, blue: 0.125, alpha: 1)
            showcase.view.frame = host.view.bounds
            showcase.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            host.view.addSubview(showcase.view)
            window.rootViewController = host
            window.makeKeyAndVisible()
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            try save(showcase.snapshot(), "showcase-\(set.rawValue)")
            try save(XCTUnwrap(showcase.still(side: 76, scale: 3)), "showcase-still-\(set.rawValue)")
            window.isHidden = true
        }
    }

    /// Hints on and the king picked up: brackets on the pieces the coach would move (the
    /// runner-up fainter), dots where the king can go, and a halo on its best square.
    func testHintMarks() throws {
        var state = SculptedBoardState(pieces: Self.pieces)
        state.selected = .e1
        state.targets = [.e2, .f1, .g1]
        state.hints = [SculptedHint(from: .e1, to: .g1, isBest: true), SculptedHint(from: .d2, to: .d3, isBest: false)]
        let (scene, window) = try stage(state)
        let image = scene.snapshot()
        try save(image, "hints-3d")
        try save(crop(image, x: 0.25, y: 0.5, side: 0.5), "hints-3d-crop")
        // The piece the hint would move wears the gold halo, and only that one.
        XCTAssertEqual(scene.haloSquares, [.e1])
        window.isHidden = true
    }

    /// A knight taken on the flat board, held at six moments: it tips over away from the
    /// bishop that took it, hits the board in a ring of dust, slides a touch and fades.
    func testFlatCaptureFallInMotion() throws {
        let theme = BoardTheme.named(.midnight)
        let size: CGFloat = 110
        let moments: [TimeInterval] = [0, 0.1, 0.18, 0.26, 0.4, 0.6]
        for (index, time) in moments.enumerated() {
            let board = ZStack {
                Color(red: 0.11, green: 0.115, blue: 0.125)
                HStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { column in
                        Rectangle().fill(theme.squareFill(isLight: column % 2 == 0)).frame(width: size, height: size)
                    }
                }
                PieceImage(piece: Piece(.bishop, color: .white, square: .b2), theme: theme, size: size, onBoard: true)
                    .offset(x: -size / 2)
                CaptureFall(piece: Piece(.knight, color: .black, square: .b2), theme: theme, size: size, seed: 1,
                            away: 1, frozenAt: time)
                    .offset(x: -size / 2)
            }
            .frame(width: size * 4, height: size * 3)
            let renderer = ImageRenderer(content: board)
            renderer.scale = 3
            let image = try XCTUnwrap(renderer.uiImage, "moment \(index + 1) did not draw")
            try save(image, "capture-fall-\(index + 1)")
        }
    }

    /// The queen picked up beside her king: the mark on e2 shows faintly through the king,
    /// and in full where the king leaves it clear. Then the same from Black's side.
    func testMoveMarksShowThroughPieces() throws {
        var white = SculptedBoardState(pieces: Self.pieces)
        white.selected = .d1
        white.targets = [.e2]
        let (scene, window) = try stage(white)
        let image = scene.snapshot()
        try save(image, "hints-3d-xray")
        try save(crop(image, x: 0.4, y: 0.58, side: 0.3), "hints-3d-xray-crop")
        window.isHidden = true

        var black = SculptedBoardState(pieces: Self.pieces)
        black.flipped = true
        black.selected = .d8
        black.targets = [.e7]
        let (blackScene, blackWindow) = try stage(black)
        try save(crop(blackScene.snapshot(), x: 0.3, y: 0.58, side: 0.3), "hints-3d-xray-black")
        blackWindow.isHidden = true
    }

    /// Each 3D look at the size it has on an iPhone 17 Pro, a game in progress.
    func testEveryLook() throws {
        for look in SculptedLook.all {
            let (scene, window) = try stage(Self.midgame, look: look, side: 402)
            try save(scene.snapshot(), "study-\(look.name.lowercased())")
            window.isHidden = true
        }
    }

    /// The gilded set up close at full resolution: White's knight and bishop, then Black's knights.
    func testGildedCloseUps() throws {
        let (scene, window) = try stage(Self.midgame, look: .gilded, side: 402)
        let image = scene.snapshot()
        try save(crop(image, x: 0.1, y: 0.45, side: 0.5), "study-gilded-close-white")
        try save(crop(image, x: 0.15, y: 0.0, side: 0.5), "study-gilded-close-black")
        window.isHidden = true
    }

    /// The start from Black's side, where the ivory is farthest away and smallest, on every 3D look.
    func testTheIvoryFromBlacksSide() throws {
        var start = SculptedBoardState(pieces: SculptedBoardTests.startPieces)
        start.flipped = true
        for look in SculptedLook.all {
            let (scene, window) = try stage(start, look: look, side: 402)
            try save(scene.snapshot(), "study-\(look.name.lowercased())-black")
            window.isHidden = true
        }
    }

    /// The flat board after 1.Nf3 from Black's side, as the game shows it with 3D pieces off,
    /// for every theme, at phone size. The knight left a dark square for a light one.
    func testFlatBoardsFromBlacksSide() throws {
        let draft = try XCTUnwrap(PositionDraft(fen: "rnbqkbnr/pppppppp/8/8/8/5N2/PPPPPPPP/RNBQKB1R b KQkq - 1 1"))
        for theme in BoardTheme.all {
            let board = PositionBoard(draft: draft, theme: theme, flipped: true, tints: [.g1: theme.lastMove, .f3: theme.lastMove])
                .frame(width: 370, height: 370)
                .padding(16)
                .background(Color(red: 0.11, green: 0.115, blue: 0.125))
            let renderer = ImageRenderer(content: board)
            renderer.scale = 3
            let image = try XCTUnwrap(renderer.uiImage, "\(theme.name) did not draw")
            try save(image, "study-flat-\(theme.id.rawValue)-black")
        }
    }

    /// Every look has its own stone, studio and cache key.
    func testLooksAreDistinct() {
        let looks = SculptedLook.all
        XCTAssertEqual(Set(looks.map(\.name)).count, looks.count, "two looks share a cache key")
        XCTAssertEqual(Set(looks.map(\.squares)).count, looks.count, "two looks share their stone")
        for look in looks {
            XCTAssertNotNil(UIImage(named: look.squares), "\(look.name) is missing \(look.squares)")
            XCTAssertNotNil(UIImage(named: look.studio), "\(look.name) is missing \(look.studio)")
        }
    }

    func testLightLevels() throws {
        for (name, environment, key) in [("low", 1.5, 900.0), ("high", 2.5, 1350.0)] as [(String, CGFloat, CGFloat)] {
            var look = SculptedLook.classic
            look.environment = environment
            look.key = key
            let (scene, window) = try stage(SculptedBoardState(pieces: Self.pieces), look: look)
            try save(scene.snapshot(), "sculpted-light-\(name)")
            window.isHidden = true
        }
    }

    /// Nf3xe5: the knight lifts and hops, the pawn tips away and is gone before it lands.
    func testCaptureInMotion() throws {
        let (scene, window) = try stage(SculptedBoardState(pieces: Self.pieces, lastMove: LastMove(from: .f8, to: .c5)))
        var after = SculptedBoardState(lastMove: LastMove(from: .f3, to: .e5))
        let pawn = Piece(.pawn, color: .black, square: .e5)
        after.pieces = Self.pieces.compactMap { placed in
            if placed.square == .e5 { return nil }
            if placed.square == .f3 { return PlacedPiece(id: placed.id, piece: Piece(.knight, color: .white, square: .e5)) }
            return placed
        }
        after.lastCapture = CaptureEvent(id: 1, piece: pawn)
        // Ten times slower than in play: taking a picture takes a moment of its own.
        SculptedBoardScene.motionScale = 10
        defer { SculptedBoardScene.motionScale = 1 }
        let start = Date()
        scene.apply(after, animated: true)
        for (index, time) in [0.6, 2.0, 3.2, 4.4, 9.5].enumerated() {
            RunLoop.main.run(until: start.addingTimeInterval(time))
            try save(scene.snapshot(), "sculpted-motion-\(index + 1)")
        }
        window.isHidden = true
    }

    /// Checkmate: the losing king tips over, the light drops and the camera leans in.
    func testCheckmateFinale() throws {
        // Fool's mate: Black's queen on h4, White's king mated on e1.
        let fen = "rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR w KQkq - 1 3"
        let pieces = (Position(fen: fen)?.pieces ?? []).map { PlacedPiece(id: $0.square.rawValue, piece: $0) }
        let before = SculptedBoardState(pieces: pieces, lastMove: LastMove(from: .d8, to: .h4), checkedKing: .e1)
        let (scene, window) = try stage(before)
        var after = before
        after.finale = SculptedFinale(kingID: Square.e1.rawValue, square: .e1)
        SculptedBoardScene.motionScale = 4
        defer { SculptedBoardScene.motionScale = 1 }
        let start = Date()
        scene.apply(after, animated: true)
        for (index, time) in [3.4, 4.6, 9.0].enumerated() {
            RunLoop.main.run(until: start.addingTimeInterval(time))
            try save(scene.snapshot(), "sculpted-finale-\(index + 1)")
        }
        window.isHidden = true
    }

    /// A game decided away from the board (a resignation, the clock) ends on the board all the
    /// same: the losing king goes over and the lights drop, tilted and from above, where the
    /// cut-out king turns onto its side. The next game stands it back up in the full studio.
    /// The camera leans in from the player's chair only: from straight above it stays where it
    /// is, as over a flat board (a lean from there turned the board upside down).
    func testAKingLaidDownOnEveryBoard() throws {
        for framing in [SculptedCamera.Framing.standing, .seated] {
            let view = framing == .standing ? "tilted" : "above"
            var before = SculptedBoardState(pieces: Self.pieces, lastMove: LastMove(from: .g8, to: .f6))
            before.framing = framing
            let (scene, window) = try stage(before)
            var after = before
            after.finale = SculptedFinale(kingID: Square.e1.rawValue, square: .e1)
            scene.apply(after, animated: true)
            // The king is down, the lights have dropped and the tilted camera has leaned in.
            RunLoop.main.run(until: Date().addingTimeInterval(SculptedBoardScene.finaleDelay(afterLanding: 0) + 1.2))
            if !UIAccessibility.isReduceMotionEnabled {
                XCTAssertEqual(scene.leanPoint != nil, framing == .standing, "\(view): only the tilted camera leans in")
            }
            try save(scene.snapshot(), "ending-3d-king-down-\(view)")
            scene.apply(before, animated: true)
            RunLoop.main.run(until: Date().addingTimeInterval(1.2))
            XCTAssertNil(scene.leanPoint, "\(view): the next game has the camera back")
            try save(scene.snapshot(), "ending-3d-next-game-\(view)")
            window.isHidden = true
        }
    }

    /// A drawn game: nobody's king falls. A soft light gathers under each king and the studio
    /// dims halfway, tilted and from above.
    func testADrawOnEveryBoard() throws {
        for framing in [SculptedCamera.Framing.standing, .seated] {
            var before = SculptedBoardState(pieces: Self.pieces, lastMove: LastMove(from: .g8, to: .f6))
            before.framing = framing
            let (scene, window) = try stage(before)
            var after = before
            after.truce = SculptedTruce(squares: [.e1, .e8])
            scene.apply(after, animated: true)
            RunLoop.main.run(until: Date().addingTimeInterval(1.8))
            try save(scene.snapshot(), "ending-3d-draw-\(framing == .standing ? "tilted" : "above")")
            window.isHidden = true
        }
    }

    /// The lights say how a game ended: all the way down around a fallen king, halfway for a
    /// draw, and back up for the next game. Each ending here is one that was over before its
    /// board was drawn (a finished game opened again), so it is simply there, with no fall to
    /// watch and the camera where it always is. The stone is read where nothing stands.
    func testTheLightsFollowTheEnding() throws {
        for framing in [SculptedCamera.Framing.standing, .seated] {
            let view = framing == .standing ? "tilted" : "above"
            var plain = SculptedBoardState(pieces: Self.pieces)
            plain.framing = framing
            let (scene, window) = try stage(plain)
            let bright = try XCTUnwrap(Self.stone(in: scene.snapshot(), of: scene))

            var lost = plain
            lost.finale = SculptedFinale(kingID: Square.e8.rawValue, square: .e8, settled: true)
            scene.apply(lost, animated: true)
            RunLoop.main.run(until: Date().addingTimeInterval(1.0))
            let kingDown = scene.snapshot()
            try save(kingDown, "ending-3d-opened-king-down-\(view)")
            let low = try XCTUnwrap(Self.stone(in: kingDown, of: scene))

            scene.apply(plain, animated: true)
            RunLoop.main.run(until: Date().addingTimeInterval(1.2))
            let again = try XCTUnwrap(Self.stone(in: scene.snapshot(), of: scene))

            var drawn = plain
            drawn.truce = SculptedTruce(squares: [.e1, .e8], settled: true)
            scene.apply(drawn, animated: true)
            RunLoop.main.run(until: Date().addingTimeInterval(1.0))
            let draw = scene.snapshot()
            try save(draw, "ending-3d-opened-draw-\(view)")
            let half = try XCTUnwrap(Self.stone(in: draw, of: scene))

            XCTAssertGreaterThan(bright, 0.03, "\(view): the board drew")
            XCTAssertLessThan(half, bright * 0.97, "\(view): a draw dims the studio")
            XCTAssertLessThan(low, half * 0.97, "\(view): a fallen king dims it further")
            XCTAssertEqual(again, bright, accuracy: bright * 0.04, "\(view): the next game has the full studio back")
            window.isHidden = true
        }
    }

    /// Bxd8: a queen taken slows the move, lands with a puff of dust and shakes the board.
    func testBigCaptureInMotion() throws {
        let fen = "r2qk2r/ppp2ppp/2n2n2/3pp1B1/1b2P3/2NP1N2/PPP2PPP/R2QKB1R w KQkq - 0 7"
        let pieces = (Position(fen: fen)?.pieces ?? []).map { PlacedPiece(id: $0.square.rawValue, piece: $0) }
        let (scene, window) = try stage(SculptedBoardState(pieces: pieces))
        var after = SculptedBoardState(lastMove: LastMove(from: .g5, to: .d8))
        after.pieces = pieces.compactMap { placed in
            if placed.square == .d8 { return nil }
            if placed.square == .g5 { return PlacedPiece(id: placed.id, piece: Piece(.bishop, color: .white, square: .d8)) }
            return placed
        }
        after.lastCapture = CaptureEvent(id: 1, piece: Piece(.queen, color: .black, square: .d8))
        SculptedBoardScene.motionScale = 10
        defer { SculptedBoardScene.motionScale = 1 }
        let start = Date()
        scene.apply(after, animated: true)
        for (index, time) in [2.5, 5.2, 6.4].enumerated() {
            RunLoop.main.run(until: start.addingTimeInterval(time))
            try save(scene.snapshot(), "sculpted-big-capture-\(index + 1)")
        }
        window.isHidden = true
    }

    /// The Heirloom Set on the 3D board: white pieces wearing gold seams, a patina, a promoted
    /// pawn's collar and base notches, so the marks can be judged on the carved pieces.
    func testHeirloomSet() throws {
        let heirlooms: [Int: Heirloom] = [
            Square.c4.rawValue: Heirloom(seams: 3, notches: 4, patina: 1, seed: 3),   // bishop, a legend's seams
            Square.f3.rawValue: Heirloom(seams: 1, notches: 2, patina: 0.6, seed: 6), // knight
            Square.e1.rawValue: Heirloom(seams: 2, notches: 5, patina: 0.8, seed: 4), // king
            Square.d1.rawValue: Heirloom(seams: 1, notches: 3, patina: 0.5, seed: 3), // queen
            Square.d2.rawValue: Heirloom(seams: 1, collar: true, patina: 0.7, seed: 8), // a promoted pawn
            Square.a1.rawValue: Heirloom(notches: 2, patina: 1, seed: 0),             // rook
        ]
        var state = SculptedBoardState(pieces: Self.pieces)
        state.heirlooms = heirlooms
        let (scene, window) = try stage(state)
        let image = scene.snapshot()
        try save(image, "study-heirloom")
        try save(crop(image, x: 0.0, y: 0.5, side: 0.5), "study-heirloom-pawn")
        try save(crop(image, x: 0.45, y: 0.5, side: 0.4), "study-heirloom-king")
        window.isHidden = true
    }

    // MARK: Helpers

    private func stage(
        _ state: SculptedBoardState, look: SculptedLook = .gilded, side: CGFloat = 390
    ) throws -> (SculptedBoardScene, UIWindow) {
        let scene = SculptedBoardScene(look: look, assets: SculptedAssets())
        let windowScene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: windowScene)
        window.frame = CGRect(x: 0, y: 0, width: side, height: (side / SculptedBoardView.aspect).rounded())
        let host = UIViewController()
        host.view.backgroundColor = UIColor(red: 0.11, green: 0.115, blue: 0.125, alpha: 1)
        scene.view.frame = host.view.bounds
        scene.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.addSubview(scene.view)
        window.rootViewController = host
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        scene.apply(state, animated: false)
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        return (scene, window)
    }

    /// A puzzle's marks on the 3D board, tilted and flat from above: the coach's green arrow up
    /// the empty a-file reads green in its middle, with a dashed blue one, a yellow square and a
    /// red one beside it.
    func testCoachArrowsAndSquares() throws {
        let position = try XCTUnwrap(Position(fen: "6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1"))
        for framing in [SculptedCamera.Framing.standing, .seated] {
            var state = SculptedBoardState(pieces: position.pieces.map { PlacedPiece(id: $0.square.rawValue, piece: $0) })
            state.framing = framing
            state.coachArrows = [SculptedCoachArrow(from: .a1, to: .a8, color: 0x2E9E48),
                                 SculptedCoachArrow(from: .g1, to: .e3, color: 0x2F74E0, dashed: true)]
            state.coachMarks = [SculptedCoachMark(square: .a8, color: 0xE9A800), SculptedCoachMark(square: .f7, color: 0xD93636)]
            let (scene, window) = try stage(state)
            let image = scene.snapshot()
            try save(image, "coach-3d-\(framing == .standing ? "tilted" : "flat")")
            // Halfway up the a-file, between a4 and a5, where nothing stands.
            let point = scene.camera.screenPoint(SIMD3(-3.5, 0, 0), in: scene.view.bounds.size)
            let pixel = try XCTUnwrap(Self.color(of: image, at: point, in: scene.view.bounds.size))
            XCTAssertGreaterThan(pixel.green, pixel.red + 0.15, "\(framing): \(pixel)")
            XCTAssertGreaterThan(pixel.green, pixel.blue + 0.1, "\(framing): \(pixel)")
            window.isHidden = true
        }
    }

    /// The color of the picture at a point of a view of `size`, each part from 0 to 1.
    private static func color(of image: UIImage, at point: CGPoint, in size: CGSize) -> (red: CGFloat, green: CGFloat, blue: CGFloat)? {
        guard let cg = image.cgImage, size.width > 0, size.height > 0 else { return nil }
        let x = Int(point.x / size.width * CGFloat(cg.width))
        let y = Int(point.y / size.height * CGFloat(cg.height))
        guard x >= 0, y >= 0, x < cg.width, y < cg.height, let one = cg.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else {
            return nil
        }
        var bytes = [UInt8](repeating: 0, count: 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(one, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard drawn else { return nil }
        let alpha = max(CGFloat(bytes[3]) / 255, 0.001)
        return (CGFloat(bytes[0]) / 255 / alpha, CGFloat(bytes[1]) / 255 / alpha, CGFloat(bytes[2]) / 255 / alpha)
    }

    /// How bright the stone is where nothing stands and neither king's light reaches, from 0 to 1:
    /// four empty squares at the edges of the Italian Game (two light, two dark), averaged.
    private static func stone(in image: UIImage, of scene: SculptedBoardScene) -> CGFloat? {
        let size = scene.view.bounds.size
        var total: CGFloat = 0
        for square in [Square.a4, .a5, .h4, .h5] {
            let point = scene.camera.screenPoint(SculptedCamera.position(of: square), in: size)
            guard let pixel = color(of: image, at: point, in: size) else { return nil }
            total += (pixel.red + pixel.green + pixel.blue) / 3
        }
        return total / 4
    }

    /// A square piece of the picture, by fractions of its size, at full resolution.
    private func crop(_ image: UIImage, x: CGFloat, y: CGFloat, side: CGFloat) -> UIImage {
        guard let cg = image.cgImage else { return image }
        let w = CGFloat(cg.width)
        let rect = CGRect(x: x * w, y: y * CGFloat(cg.height), width: side * w, height: side * w)
        guard let part = cg.cropping(to: rect) else { return image }
        return UIImage(cgImage: part)
    }

    private func save(_ image: UIImage, _ name: String) throws {
        // The board's background is clear; put it on the app's dark backdrop to judge it.
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        let flattened = UIGraphicsImageRenderer(size: image.size, format: format).image { context in
            UIColor(red: 0.11, green: 0.115, blue: 0.125, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: image.size))
            image.draw(at: .zero)
        }
        XCTAssertGreaterThan(image.size.width, 10)
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let data = flattened.pngData() else { return }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }
}
