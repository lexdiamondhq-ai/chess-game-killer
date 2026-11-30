import ChessKit
import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// The living board (Alex's pick A1, 2026-11-30) and the Trophy Hall's stone busts (pick B1).
@MainActor
final class GoldenFinaleTests: XCTestCase {
    private static let keys = ["sculpted3D", RivalBoardsEarned.key]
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
    private func mateARival(sounds: SoundPlaying? = nil) -> MatchController {
        let match = MatchController(engine: nil, sounds: sounds)
        match.start(.init(opponent: .computer, playerColor: .white, level: .club))
        match.game.humanColors = [.white, .black]
        for move in ["e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6"] { tapMove(match, move) }
        match.game.humanColors = [.white]
        tapMove(match, "h5f7")
        return match
    }

    func testACheckmateGivenToARivalPlaysTheFinale() throws {
        let match = mateARival()
        XCTAssertTrue(match.game.isCheckmate)
        let finale = try XCTUnwrap(match.goldenFinale)
        XCTAssertEqual(finale.from, .h5)
        XCTAssertEqual(finale.to, .f7)
        XCTAssertEqual(finale.kind, .queen)
        XCTAssertEqual(finale.line, "Queen to f7. The final blow.")
        XCTAssertEqual(match.finaleLength, GoldenFinale.length)
    }

    func testTappingPastTheFinaleEndsItsWait() {
        let match = mateARival()
        match.skipFinale()
        XCTAssertTrue(match.finaleSkipped)
        XCTAssertEqual(match.finaleLength, 0)
        // A new game starts without it.
        match.start(.init(opponent: .computer, playerColor: .white, level: .club))
        XCTAssertFalse(match.finaleSkipped)
        XCTAssertNil(match.goldenFinale)
    }

    func testNoFinaleWhenTheRivalMatesOrBothSeatsArePeople() {
        // Both seats tapped by people: a game on one phone, not a rival beaten.
        let both = MatchController(engine: nil, sounds: nil)
        both.startTapping()
        for move in ["e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6", "h5f7"] { tapMove(both, move) }
        XCTAssertTrue(both.game.isCheckmate)
        XCTAssertNil(both.goldenFinale)

        // The rival mates the person (fool's mate against White).
        let lost = MatchController(engine: nil, sounds: nil)
        lost.start(.init(opponent: .computer, playerColor: .white, level: .club))
        lost.game.humanColors = [.white, .black]
        for move in ["f2f3", "e7e5", "g2g4", "d8h4"] { tapMove(lost, move) }
        lost.game.humanColors = [.white]
        XCTAssertTrue(lost.game.isCheckmate)
        XCTAssertNil(lost.goldenFinale)
    }

    func testTheBellRingsAsTheBoardCracksAndTheThemeAsTheSummaryOpens() {
        let sounds = TimedSounds()
        let match = MatchController(engine: nil, sounds: sounds)
        match.finaleDelay = { _ in 1.9 }
        match.start(.init(opponent: .computer, playerColor: .white, level: .club))
        match.game.humanColors = [.white, .black]
        for move in ["e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6"] { tapMove(match, move) }
        match.game.humanColors = [.white]
        tapMove(match, "h5f7")
        let last = sounds.played.suffix(2)
        XCTAssertEqual(last.map(\.sound), [.goldenBell, .victory])
        XCTAssertEqual(last.first?.delay ?? 0, 1.9 + GoldenFinale.bellAt, accuracy: 0.001)
        XCTAssertEqual(last.last?.delay ?? 0, 1.9 + GoldenFinale.length, accuracy: 0.001)
    }

    func testTheCracksStayOnTheBoardAndAreTheSameEveryTime() {
        for square in [Square.a1, .h8, .e4, .a8, .h1, .d5] {
            let finale = GoldenFinale(from: .e1, to: square, kind: .rook)
            let cracks = finale.cracks
            XCTAssertGreaterThanOrEqual(cracks.filter { $0.weight == 1 }.count, 3, "too few cracks from \(square)")
            for crack in cracks {
                for point in crack.points {
                    XCTAssertTrue((0...8).contains(point.x) && (0...8).contains(point.y), "a crack from \(square) runs off the board")
                }
            }
            XCTAssertEqual(cracks, GoldenFinale(from: .e1, to: square, kind: .rook).cracks)
        }
    }

    func testTheGoldenBellIsBundled() {
        XCTAssertNotNil(Bundle.main.url(forResource: GameSound.goldenBell.rawValue, withExtension: "mp3"))
        XCTAssertTrue(GameSound.goldenBell.isLong)
    }

    // MARK: The Trophy Hall's busts

    func testEveryRivalHasABust() {
        for level in MatchController.Level.allCases {
            XCTAssertNotNil(UIImage(named: level.rival.bustName), "no bust for \(level.rival.name)")
        }
    }

    func testTheStandIsCarvedWithTheFirstWin() {
        let day = Date(timeIntervalSince1970: 1_764_400_000)
        let entry = TrophyHallRecords.RivalTrophy(level: .club, beaten: true, firstWin: day, firstWinMoves: 34)
        XCTAssertTrue(BustHall.carving(entry).hasPrefix("Beaten "))
        XCTAssertTrue(BustHall.carving(entry).hasSuffix("· 34 moves"))
        XCTAssertEqual(BustHall.carving(.init(level: .club, beaten: false)), "Not beaten yet")
        XCTAssertEqual(BustHall.carving(.init(level: .club, beaten: true)), "Beaten")

        let game = SavedGame(id: UUID(), date: day, opponent: "The Berserker", level: MatchController.Level.club.rawValue,
                             playerIsWhite: true, result: .win, accuracy: 80, positions: [], moves: [], moments: [])
        let records = TrophyHallRecords(games: [game], ladder: RivalLadder(beatenNames: [MatchController.Level.club.rival.name.lowercased()]))
        XCTAssertEqual(records.rivals.first { $0.level == .club }?.firstWin, day)
    }

    /// Every name fits whole on its stand in the carved letters, without shrinking.
    func testEveryNameFitsItsStand() throws {
        let font = try XCTUnwrap(UIFont(name: CastleStyle.titleFont, size: BustHall.nameSize))
        for level in MatchController.Level.allCases {
            let name = level.rival.shortName.uppercased()
            let wide = (name as NSString).size(withAttributes: [.font: font, .kern: 2.2]).width
            XCTAssertLessThanOrEqual(wide, BustHall.standWidth - 24, "\(name) is \(wide) points wide")
        }
    }

    // MARK: Pictures

    /// The finale frozen mid-way on the flat board, then at rest with the words.
    func testPictureTheFinaleOnTheFlatBoard() throws {
        UserDefaults.standard.set(false, forKey: "sculpted3D")
        let match = mateARival()
        let finale = try XCTUnwrap(match.goldenFinale)
        for (seconds, name) in [(0.9, "zz-finale-1-trail"), (1.6, "zz-finale-2-crack"), (3.0, "zz-finale-3-checkmate")] {
            let side: CGFloat = 390
            let sq = side / 8
            let view = ZStack {
                Color(red: 0.06, green: 0.045, blue: 0.035).ignoresSafeArea()
                ZStack(alignment: .topLeading) {
                    BoardView(match: match, theme: .named(.gilded))
                        .frame(width: side, height: side)
                        .allowsHitTesting(false)
                    GoldenFinaleLayer(finale: finale, delay: 0, unit: sq, project: { point in
                        CGPoint(x: point.x * sq, y: (8 - point.y) * sq)
                    }, frozenAt: seconds)
                    .frame(width: side, height: side)
                }
                .frame(width: side, height: side)
            }
            let window = try show(view, wait: 2.5)
            try save(window, name)
            window.isHidden = true
        }
    }

    /// The same finale through the 3D board's camera: the cracks lie on the tilted board.
    func testPictureTheFinaleThroughThe3DCamera() throws {
        let finale = GoldenFinale(from: .e1, to: .e8, kind: .rook)
        let size = CGSize(width: 390, height: 330)
        let camera = SculptedCamera.fitted(aspect: Float(size.width / size.height), flipped: false, framing: .standing)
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
                GoldenFinaleLayer(finale: finale, delay: 0, unit: camera.frame(of: .e8, in: size).width, project: { point in
                    camera.screenPoint(SIMD3(Float(point.x) - 4, 0, 4 - Float(point.y)), in: size)
                }, frozenAt: 3.0)
            }
            .frame(width: size.width, height: size.height)
        }
        let window = try show(view, wait: 1.5)
        try save(window, "zz-finale-4-3d")
        window.isHidden = true
    }

    /// The Trophy Hall with three rivals beaten: the Berserker's bust in front.
    func testPictureTheBustHall() throws {
        UserDefaults.standard.set([MatchController.Level.beginner, .casual, .club].map { $0.rival.name.lowercased() },
                                  forKey: RivalBoardsEarned.key)
        let day = Date(timeIntervalSince1970: 1_764_400_000)
        let games = [MatchController.Level.beginner, .casual, .club].enumerated().map { index, level in
            SavedGame(id: UUID(), date: day.addingTimeInterval(Double(index) * 86_400), opponent: level.rival.name,
                      level: level.rawValue, playerIsWhite: true, result: .win, accuracy: 80 + index * 4,
                      positions: [], moves: [], moments: [])
        }
        let view = ZStack {
            CastleStyle.stone.ignoresSafeArea()
            TrophyHallView(theme: .named(.gilded))
        }
        .environment(GameVault(games: games))
        let window = try show(view, wait: 2.5)
        try save(window, "zz-busts-1-hall")
        window.isHidden = true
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
