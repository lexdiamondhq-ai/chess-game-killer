import ChessKit
import SwiftUI
import UIKit
import XCTest
import simd
@testable import ChessGameKiller

/// The fallen king by torchlight (Alex's pick, 2026-12-06): every checkmate, won or lost.
@MainActor
final class TorchFinaleTests: XCTestCase {
    private static let keys = ["sculpted3D"]
    private var saved: [Any?] = []

    override func setUp() async throws {
        try await super.setUp()
        saved = Self.keys.map { UserDefaults.standard.object(forKey: $0) }
    }

    override func tearDown() async throws {
        for (key, value) in zip(Self.keys, saved) {
            if let value { UserDefaults.standard.set(value, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
        }
        try await super.tearDown()
    }

    /// Scholar's mate, White against a rival: both sides are tapped out, and the rival's seat
    /// goes back to the computer just before the mate.
    private func mateARival(sounds: SoundPlaying? = nil, fall: TimeInterval? = nil) -> MatchController {
        let match = MatchController(engine: nil, sounds: sounds)
        if let fall { match.finaleDelay = { _ in fall } }
        match.start(.init(opponent: .computer, playerColor: .white, level: .club))
        match.game.humanColors = [.white, .black]
        for move in ["e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6"] { tapMove(match, move) }
        match.game.humanColors = [.white]
        tapMove(match, "h5f7")
        return match
    }

    /// Fool's mate against the person, who plays White.
    private func mateThePerson() -> MatchController {
        let match = MatchController(engine: nil, sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .white, level: .club))
        match.game.humanColors = [.white, .black]
        for move in ["f2f3", "e7e5", "g2g4", "d8h4"] { tapMove(match, move) }
        match.game.humanColors = [.white]
        return match
    }

    func testACheckmateGivenToARivalLightsTheirKing() throws {
        let match = mateARival(fall: 1.9)
        XCTAssertTrue(match.game.isCheckmate)
        let finale = try XCTUnwrap(match.torchFinale)
        XCTAssertEqual(finale.king, .e8)
        XCTAssertEqual(finale.line, "The king has fallen.")
        XCTAssertEqual(match.finaleStart, 1.9 - TorchFinale.lead, accuracy: 0.001)
        // Three seconds in all, from the king starting to go over.
        XCTAssertEqual(match.finaleLength, TorchFinale.length - TorchFinale.lead, accuracy: 0.001)
    }

    func testEveryCheckmateHasIt() throws {
        // Mated by the rival: the person's own king.
        let lost = mateThePerson()
        XCTAssertTrue(lost.game.isCheckmate)
        let finale = try XCTUnwrap(lost.torchFinale)
        XCTAssertEqual(finale.king, .e1)
        XCTAssertEqual(finale.line, "Your king has fallen.")

        // Both seats tapped by people on one phone.
        let both = MatchController(engine: nil, sounds: nil)
        both.startTapping()
        for move in ["e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6", "h5f7"] { tapMove(both, move) }
        XCTAssertTrue(both.game.isCheckmate)
        XCTAssertEqual(both.torchFinale?.line, "The king has fallen.")
    }

    func testNoFinaleForAnEndingThatIsNotMate() {
        let match = MatchController(engine: nil, sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .white))
        match.resign()
        XCTAssertTrue(match.isOver)
        XCTAssertNil(match.torchFinale)
        XCTAssertEqual(match.finaleLength, 0)
    }

    func testTappingPastTheFinaleEndsItsWait() {
        let match = mateARival()
        match.skipFinale()
        XCTAssertTrue(match.finaleSkipped)
        XCTAssertEqual(match.finaleLength, 0)
        // A new game starts without it.
        match.start(.init(opponent: .computer, playerColor: .white, level: .club))
        XCTAssertFalse(match.finaleSkipped)
        XCTAssertNil(match.torchFinale)
    }

    func testTheHornSoundsAsTheKingLandsAndTheThemeAsTheSummaryOpens() {
        let sounds = TimedSounds()
        _ = mateARival(sounds: sounds, fall: 1.9)
        let won = sounds.played.suffix(2)
        XCTAssertEqual(won.map(\.sound), [.checkmateHorn, .victory])
        XCTAssertEqual(won.first?.delay ?? 0, 1.9, accuracy: 0.001)
        XCTAssertEqual(won.last?.delay ?? 0, 1.9 + TorchFinale.length - TorchFinale.lead, accuracy: 0.001)

        // A mate against the person ends on the toll; ChallengeTests hears it in a friend game.
    }

    func testTheHornIsBundled() {
        XCTAssertNotNil(Bundle.main.url(forResource: GameSound.checkmateHorn.rawValue, withExtension: "mp3"))
        XCTAssertTrue(GameSound.checkmateHorn.isLong)
    }

    func testTheLeanedCameraLooksMostlyAtTheKing() {
        let camera = SculptedCamera.fitted(aspect: 1.2, flipped: false, framing: .standing)
        let king = SculptedCamera.position(of: .e8)
        let leaned = camera.leaned(toward: king)
        let eye = camera.eye + (king - camera.eye) * 0.22
        let target = camera.target + (king - camera.target) * 0.6
        XCTAssertLessThan(simd_distance(leaned.eye, eye), 0.001)
        XCTAssertLessThan(simd_distance(leaned.target, target), 0.001)
    }

    // MARK: Pictures

    /// The finale acted out on the flat board, as in a game: the mate is played with the board
    /// on screen, then pictured as the king falls into the dark, in the torchlight, and at the end.
    func testPictureTheFinaleOnTheFlatBoard() throws {
        UserDefaults.standard.set(false, forKey: "sculpted3D")
        for (seconds, name) in [(0.9, "zz-finale-1-dark"), (2.0, "zz-finale-2-torch"), (3.4, "zz-finale-3-checkmate")] {
            let match = MatchController(engine: nil, sounds: nil)
            match.start(.init(opponent: .computer, playerColor: .white, level: .club))
            match.keepTime(threeD: false)
            match.game.humanColors = [.white, .black]
            for move in ["e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6"] { tapMove(match, move) }
            match.game.humanColors = [.white]
            let side: CGFloat = 390
            let view = ZStack {
                Color(red: 0.06, green: 0.045, blue: 0.035).ignoresSafeArea()
                BoardView(match: match, theme: .named(.gilded))
                    .frame(width: side, height: side)
                    .allowsHitTesting(false)
                    // A test window's clock doesn't run the board's own torch, so the same
                    // layer is laid over it here, held at the moment pictured.
                    .overlay { FrozenTorch(match: match, side: side, at: seconds) }
            }
            let window = try show(view, wait: 1.5)
            tapMove(match, "h5f7")
            XCTAssertNotNil(match.torchFinale)
            RunLoop.main.run(until: Date().addingTimeInterval(seconds))
            try save(window, name)
            window.isHidden = true
        }
    }

    /// The person's own king, through the 3D board's leaned-in camera.
    func testPictureTheFinaleThroughThe3DCamera() throws {
        let finale = TorchFinale(king: .e1, yours: true)
        let size = CGSize(width: 390, height: 330)
        let resting = SculptedCamera.fitted(aspect: Float(size.width / size.height), flipped: false, framing: .standing)
        let camera = resting.leaned(toward: SculptedCamera.position(of: finale.king))
        let view = ZStack {
            Color(red: 0.06, green: 0.045, blue: 0.035).ignoresSafeArea()
            ZStack {
                Canvas { context, _ in
                    for file in 0..<8 {
                        for rank in 0..<8 {
                            var square = Path()
                            square.addLines([(0, 0), (1, 0), (1, 1), (0, 1)].map { dx, dy in
                                camera.screenPoint(SIMD3(Float(file + dx) - 4, 0, 4 - Float(rank + dy)), in: size)
                            })
                            square.closeSubpath()
                            context.fill(square, with: .color((file + rank) % 2 == 0 ? Color(white: 0.35) : Color(white: 0.85)))
                        }
                    }
                }
                TorchFinaleLayer(finale: finale, delay: 0, unit: camera.frame(of: finale.king, in: size).width, project: { point in
                    camera.screenPoint(SIMD3(Float(point.x) - 4, 0, 4 - Float(point.y)), in: size)
                }, frozenAt: 2.8)
            }
            .frame(width: size.width, height: size.height)
        }
        let window = try show(view, wait: 1.5)
        try save(window, "zz-finale-4-3d")
        window.isHidden = true
    }

    /// The torch held `at` seconds after the mate was played, over a flat board `side` wide.
    private struct FrozenTorch: View {
        let match: MatchController
        let side: CGFloat
        let at: TimeInterval

        var body: some View {
            if let finale = match.torchFinale {
                let inset = BoardTheme.named(.gilded).frameInset(side: side)
                let sq = (side - inset * 2) / 8
                TorchFinaleLayer(finale: finale, delay: 0, unit: sq * TorchFinale.zoom, project: { point in
                    CGPoint(x: inset + point.x * sq, y: inset + (8 - point.y) * sq)
                }, frozenAt: at - match.finaleStart)
                .frame(width: side, height: side)
            }
        }
    }

    private func tapMove(_ match: MatchController, _ move: String) {
        match.tap(Square(String(move.prefix(2))))
        match.tap(Square(String(move.suffix(2))))
    }

    private func show(_ view: some View, wait: TimeInterval) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        return window
    }

    private func save(_ window: UIWindow, _ name: String) throws {
        window.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let data = image.pngData() {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
