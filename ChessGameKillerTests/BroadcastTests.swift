import ChessKit
import SceneKit
import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// The King's hall and the other rivals' scenes: the phone on its side. What of them is in the app,
/// where things sit on a sideways phone, and the rival's move waiting for his hand. Their pictures
/// are saved to SNAPSHOT_DIR as broadcast-*.png.
@MainActor
final class BroadcastTests: XCTestCase {
    // MARK: What is in the app

    func testEveryRivalHasHisOwnScene() {
        XCTAssertEqual(BroadcastHall(.grandmaster), .ashenKing)
        XCTAssertEqual(BroadcastHall(.beginner), .cub)
        XCTAssertEqual(BroadcastHall(.novice), .apprentice)
        XCTAssertEqual(BroadcastHall(.casual), .hunter)
        XCTAssertEqual(BroadcastHall(.club), .berserker)
        XCTAssertEqual(BroadcastHall(.expert), .lionheart)
        XCTAssertEqual(Set(MatchController.Level.allCases.compactMap { BroadcastHall($0) }).count, BroadcastHall.allCases.count)
    }

    /// Every scene is a living painting with its still, and none of the films they were before 2026-12-27
    /// is left: Alex's pick, "Only the new scenes".
    func testEverySceneIsALivingPaintingWithItsStill() throws {
        for hall in BroadcastHall.allCases {
            XCTAssertTrue(PuppetKit.isInBundle(hall), "\(hall)'s living painting is missing")
            let still = try XCTUnwrap(BroadcastStage.still(for: hall)?.cgImage, "\(hall)'s still is missing")
            XCTAssertEqual(CGFloat(still.width) / CGFloat(still.height), 16.0 / 9.0, accuracy: 0.001, hall.rawValue)
        }
        let films = (Bundle.main.urls(forResourcesWithExtension: "mp4", subdirectory: nil) ?? []).map(\.lastPathComponent)
        XCTAssertFalse(films.isEmpty, "The app has other films")
        XCTAssertEqual(films.filter { $0.hasPrefix("broadcast-") }, [])
    }

    // MARK: The rules of the scene

    func testARivalCaptureIsSeenBeforeItIsPlayed() {
        let game = GameModel()
        for move in ["e2e4", "d7d5"] { XCTAssertTrue(game.playEngineMove(move)) }
        XCTAssertTrue(PuppetShow.captures("e4d5", in: game))
        XCTAssertFalse(PuppetShow.captures("e4e5", in: game))
        // En passant: the pawn lands on an empty square.
        for move in ["e4e5", "f7f5"] { XCTAssertTrue(game.playEngineMove(move)) }
        XCTAssertTrue(PuppetShow.captures("e5f6", in: game))
        XCTAssertFalse(PuppetShow.captures("g1f3", in: game))
    }

    // MARK: The layout

    /// An iPhone 17 Pro, a Pro Max and an iPhone SE on their sides.
    private static let phones = [CGSize(width: 874, height: 402), CGSize(width: 956, height: 440), CGSize(width: 667, height: 375)]

    /// The two faces in each scene's still, in the scene's pixels.
    private static let faces: [BroadcastHall: (knight: CGRect, rival: CGRect)] = [
        .ashenKing: (CGRect(x: 400, y: 395, width: 116, height: 160), CGRect(x: 1345, y: 300, width: 135, height: 150)),
        .cub: (CGRect(x: 390, y: 300, width: 137, height: 205), CGRect(x: 1238, y: 480, width: 102, height: 95)),
        .apprentice: (CGRect(x: 390, y: 300, width: 137, height: 215), CGRect(x: 1262, y: 465, width: 83, height: 95)),
        .hunter: (CGRect(x: 390, y: 300, width: 137, height: 210), CGRect(x: 1250, y: 490, width: 80, height: 85)),
        .berserker: (CGRect(x: 390, y: 300, width: 137, height: 210), CGRect(x: 1238, y: 505, width: 92, height: 85)),
        .lionheart: (CGRect(x: 390, y: 300, width: 137, height: 210), CGRect(x: 1232, y: 280, width: 108, height: 160))
    ]

    /// The board is a third bigger than it was (Alex, 2026-12-22), and in every scene, standing
    /// or flat, its squares still reach neither face.
    func testTheBiggerBoardLeavesBothFacesInSight() throws {
        for hall in BroadcastHall.allCases {
            let faces = try XCTUnwrap(Self.faces[hall])
            for size in Self.phones {
                let layout = BroadcastLayout(size: size)
                for framing in [SculptedCamera.Framing.standing, .seated] {
                    let board = layout.boardFrame(aspect: framing.aspect)
                    let camera = SculptedCamera.fitted(aspect: Float(framing.aspect), flipped: false, framing: framing)
                    for (face, side) in [(faces.knight, Float(-4)), (faces.rival, Float(4))] {
                        // The board's edge on that side, leaning in toward the far rank.
                        let near: CGPoint = camera.screenPoint(SIMD3<Float>(side, 0, 4), in: board.size)
                        let far: CGPoint = camera.screenPoint(SIMD3<Float>(side, 0, -4), in: board.size)
                        for sceneY in stride(from: face.minY, through: face.maxY, by: 5) {
                            let y: CGFloat = layout.y(sceneY) - board.minY
                            guard y >= far.y, y <= near.y else { continue }
                            let along: CGFloat = (y - far.y) / max(near.y - far.y, 1)
                            let edge: CGFloat = board.minX + far.x + (near.x - far.x) * along
                            let sceneX: CGFloat = (edge - layout.sceneFrame.minX) / layout.scale
                            if side < 0 {
                                XCTAssertGreaterThan(sceneX, face.maxX, "\(hall), \(framing): the knight's face")
                            } else {
                                XCTAssertLessThan(sceneX, face.minX, "\(hall), \(framing): the rival's face")
                            }
                        }
                    }
                }
            }
        }
    }

    func testThePictureFillsASidewaysPhoneAndKeepsItsSides() {
        for size in Self.phones {
            let layout = BroadcastLayout(size: size)
            let scene = layout.sceneFrame
            XCTAssertEqual(scene.width / scene.height, 16.0 / 9.0, accuracy: 0.001)
            XCTAssertEqual(scene.minX, 0, accuracy: 0.5, "The dragons at the sides stay in the picture")
            XCTAssertEqual(scene.width, size.width, accuracy: 0.5)
            XCTAssertLessThanOrEqual(scene.minY, 0.5)
            XCTAssertGreaterThanOrEqual(scene.maxY, size.height - 0.5)
        }
    }

    /// The board hangs a little left of the middle, in the gap between the two heads, and high enough
    /// for the arms to be seen under it.
    func testTheBoardHangsBetweenTheTwoHeadsAboveTheArms() {
        for size in Self.phones {
            let layout = BroadcastLayout(size: size)
            for aspect in [CGFloat(1.01), 1.3] {
                let board = layout.boardFrame(aspect: aspect)
                XCTAssertEqual(board.midX, layout.sceneFrame.minX + 905 * layout.scale, accuracy: 0.5)
                XCTAssertGreaterThanOrEqual(board.minY, aspect < 1.1 ? 8 : 4)
                XCTAssertEqual(board.width / board.height, aspect, accuracy: 0.01)
                XCTAssertLessThanOrEqual(board.width, 637 * layout.scale + 0.5)
                XCTAssertLessThanOrEqual(board.maxY, layout.y(aspect < 1.1 ? 660 : 550) + 0.5)
                XCTAssertGreaterThan(board.width / 9, 23, "Squares a finger can find, even on the smallest phone")
            }
        }
    }

    // MARK: The result's words

    func testAWonGameNamesTheBeatenRival() {
        for hall in BroadcastHall.allCases {
            XCTAssertTrue(hall.result(playerWon: true).hasSuffix(hall == .ashenKing ? "has fallen" : "is beaten"), hall.rawValue)
            XCTAssertEqual(hall.result(playerWon: nil), "Drawn", hall.rawValue)
        }
    }

    /// A win with help, or from a set-up position, beats nobody: the scene says who won, and no more.
    func testAWinThatBeatsNobodyNamesNobody() {
        for hall in BroadcastHall.allCases {
            XCTAssertEqual(hall.result(playerWon: true, beatsRival: false), "You win", hall.rawValue)
            XCTAssertEqual(hall.result(playerWon: false, beatsRival: false), hall.result(playerWon: false), hall.rawValue)
            XCTAssertEqual(hall.result(playerWon: nil, beatsRival: false), "Drawn", hall.rawValue)
        }
    }

    // MARK: The rival's move waits for his hand

    func testTheRivalsMoveLandsWhenTheStageSaysSo() async throws {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        var asked: [String] = []
        var release = false
        match.rivalStage = { uci in
            asked.append(uci)
            while !release, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(10)) }
            return 0
        }
        match.start(.init(opponent: .computer, playerColor: .white, level: .grandmaster))
        match.tap(.e2)
        match.tap(.e4)
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertEqual(asked.count, 1, "The stage is handed the move the rival chose")
        XCTAssertEqual(match.game.plyCount, 1, "The move waits for the King's hand")
        release = true
        let deadline = ContinuousClock.now + .seconds(5)
        while match.game.plyCount < 2, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(match.game.plyCount, 2)
        XCTAssertEqual(match.game.lastPlayed?.uci, asked.first)
    }

    /// He castles with one hand, king first: the big board's rook sets off, and is heard, when the stage says
    /// his hand has gone back for it. Off the stage the two go together, heard as one sound with two tocks.
    func testHisCastledRookComesDownWithHisHand() async throws {
        let before = "4k2r/pppppppp/8/8/8/8/PPPPPPPP/4K3 w k - 0 1"
        let castles = [EngineLine(moves: ["e8g8"], evaluation: .centipawns(0))]
        for staged in [true, false] {
            let sounds = TimedSounds()
            let after = "4k2r/pppppppp/8/8/8/P7/1PPPPPPP/4K3 b k - 0 1"
            let match = MatchController(engine: FakeEngine(scripted: [after: castles]), sounds: sounds)
            match.landingDelay = { _ in 0.25 }
            if staged { match.rivalStage = { _ in 1.2 } }
            match.start(.init(opponent: .computer, playerColor: .white, level: .grandmaster), from: try XCTUnwrap(Position(fen: before)))
            match.tap(.a2)
            match.tap(.a3)
            XCTAssertEqual(match.game.fen, after)
            let deadline = ContinuousClock.now + .seconds(10)
            while match.game.plyCount < 2, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(20)) }
            let played = try XCTUnwrap(match.game.lastPlayed)
            XCTAssertEqual(played.uci, "e8g8")
            XCTAssertEqual(played.rookWait, staged ? 1.2 : 0)
            let heard = sounds.played.filter { $0.sound != .move }
            XCTAssertEqual(heard.map { $0.sound }, staged ? [.rivalMove, .rivalMove] : [.castle])
            XCTAssertEqual(heard.map { $0.delay }, staged ? [0.25, 1.45] : [0.25])
        }
    }

    /// A rook that gives check as it arrives doesn't wait: the check is called as the king lands. And a wait
    /// means nothing for any other move.
    func testOnlyAQuietCastledRookWaits() throws {
        let game = GameModel(position: try XCTUnwrap(Position(fen: "4k2r/8/8/8/8/8/8/4K3 b k - 0 1")))
        XCTAssertTrue(game.playEngineMove("e8g8", rookWait: 1.2))
        XCTAssertEqual(game.lastPlayed?.rookWait, 1.2)
        let checking = GameModel(position: try XCTUnwrap(Position(fen: "4k2r/8/8/8/8/8/8/5K2 b k - 0 1")))
        XCTAssertTrue(checking.playEngineMove("e8g8", rookWait: 1.2))
        let castled = try XCTUnwrap(checking.lastPlayed)
        XCTAssertTrue(castled.isCastle)
        XCTAssertEqual(castled.rookWait, castled.givesCheck ? 0 : 1.2)
        XCTAssertTrue(checking.playEngineMove("f1e2", rookWait: 1.2))
        XCTAssertEqual(checking.lastPlayed?.rookWait, 0)
    }

    /// You look at the Control Center while his hand is on a piece. Back in the game he moves that very piece:
    /// the engine, asked again, might well choose another.
    func testAfterAGlanceAwayHeGoesOnWithTheMoveHeWasMaking() async throws {
        let engine = FakeEngine()
        let match = MatchController(engine: engine, sounds: nil)
        var asked: [String] = []
        var release = false
        match.rivalStage = { uci in
            asked.append(uci)
            while !release, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(10)) }
            return 0
        }
        func wait(_ what: String, until done: () -> Bool) async {
            let deadline = ContinuousClock.now + .seconds(10)
            while !done(), ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(20)) }
            XCTAssertTrue(done(), what)
        }
        match.start(.init(opponent: .computer, playerColor: .white, level: .grandmaster))
        match.tap(.e2)
        match.tap(.e4)
        await wait("his hand sets out") { asked.count == 1 }
        let thought = await engine.moveRequests
        match.suspend()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(match.game.plyCount, 1, "Nothing lands while nobody looks")
        match.resume()
        await wait("his hand goes on") { asked.count == 2 }
        release = true
        await wait("the move lands") { match.game.plyCount == 2 }
        XCTAssertEqual(match.game.lastPlayed?.uci, asked.first)
        XCTAssertEqual(Set(asked).count, 1)
        let thoughtInAll = await engine.moveRequests
        XCTAssertEqual(thoughtInAll, thought, "He doesn't think again")
    }

    /// A pawn on the last rank has moved once you have picked what it becomes: no hand sets out for it
    /// before, and one that steps back never moved.
    func testAPawnHasMovedOnceYouHavePickedWhatItBecomes() throws {
        let match = MatchController(engine: nil, sounds: nil)
        let position = try XCTUnwrap(Position(fen: "7k/P7/8/8/8/8/8/K7 w - - 0 1"))
        match.start(.init(opponent: .computer, playerColor: .white, level: .beginner), from: position)
        let before = BroadcastStage.Beat(match)
        for picks in [false, true] {
            match.tap(.a7)
            match.tap(.a8)
            XCTAssertNotNil(match.game.pendingPromotion)
            XCTAssertEqual(BroadcastStage.Beat(match), before, "You are still picking")
            if picks { match.promote(to: .queen) } else { match.cancelPromotion() }
            XCTAssertNil(match.game.pendingPromotion)
            XCTAssertEqual(BroadcastStage.Beat(match).ply, before.ply + (picks ? 1 : 0))
        }
        XCTAssertEqual(match.game.lastPlayed?.uci, "a7a8q")
    }

    func testANewGameDropsAMoveStillBeingActedOut() async throws {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        var release = false
        match.rivalStage = { _ in
            while !release, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(10)) }
            return 0
        }
        match.start(.init(opponent: .computer, playerColor: .white, level: .grandmaster))
        match.tap(.e2)
        match.tap(.e4)
        try await Task.sleep(for: .milliseconds(600))
        match.rivalStage = nil
        match.start(.init(opponent: .computer, playerColor: .white, level: .grandmaster))
        release = true
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(match.game.plyCount, 0, "The old game's move never lands in the new one")
    }

    // MARK: Turning the phone

    func testAScreenOverTheGameKeepsThePhoneUpright() {
        // Review game, opened on a finished game against the Ashen King: turning the phone
        // swapped the game for the hall beneath and closed the review with it.
        AppOrientation.allowLandscape(true)
        XCTAssertTrue(AppOrientation.allowsLandscape)
        AppOrientation.cover("review", up: true)
        XCTAssertFalse(AppOrientation.allowsLandscape, "The phone stays upright while Review game is up")
        AppOrientation.cover("review", up: true)
        AppOrientation.cover("review", up: false)
        XCTAssertTrue(AppOrientation.allowsLandscape, "Closed, the hall is a turn away again")
        AppOrientation.cover("think", up: true)
        AppOrientation.allowLandscape(false)
        AppOrientation.cover("think", up: false)
        XCTAssertFalse(AppOrientation.allowsLandscape, "Away from the Ashen King nothing turns")
    }

    // MARK: The picture

    /// The hall on a sideways iPhone, Tilted and Flat, over the still (under test no painting
    /// comes to life), with clocks running. Every rival but the King lets you ask for a hint: it
    /// glows on the board, and its words hang under it.
    func testPictureOfTheHall() throws {
        let defaults = UserDefaults.standard
        let keys = ["boardTheme", "sculpted3D", "matchRival", BoardTilt.storageKey, "showBestMoves", "hintsHidden"]
        let saved = keys.map { defaults.object(forKey: $0) }
        defer {
            for (key, value) in zip(keys, saved) {
                if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
            }
        }
        defaults.set(BoardTheme.ID.gilded.rawValue, forKey: "boardTheme")
        defaults.set(true, forKey: "sculpted3D")
        defaults.set(false, forKey: "matchRival")
        defaults.set(true, forKey: "showBestMoves")
        defaults.set(false, forKey: "hintsHidden")
        for tilt in [BoardTilt.tilted, .flat] {
            defaults.set(tilt.rawValue, forKey: BoardTilt.storageKey)
            for level in MatchController.Level.allCases {
                let hall = try XCTUnwrap(BroadcastHall(level))
                let match = try halfwayIn(level)
                let name = hall == .ashenKing ? "broadcast-\(tilt.rawValue)" : "broadcast-\(hall.rawValue)-\(tilt.rawValue)"
                try picture(BroadcastView(match: match, theme: .named(.gilded)), name)
                XCTAssertEqual(match.canUndo, level.allowsHelp)
                XCTAssertEqual(match.bestHint.map { HintWords.phrase(for: $0, in: match.game) },
                               level.allowsHelp ? "Knight takes the pawn" : nil)
            }
        }
        // The smallest phone, where the words come closest to the table.
        try picture(BroadcastView(match: halfwayIn(.club), theme: .named(.gilded)), "broadcast-berserker-small", on: Self.phones[2])
    }

    /// Five moves in, with yours to make. The coach would take the pawn.
    private func halfwayIn(_ level: MatchController.Level) throws -> MatchController {
        let moves = Showcase.moves.prefix(10)
        let ahead = GameModel()
        for move in moves { XCTAssertTrue(ahead.playEngineMove(move)) }
        let engine = FakeEngine(scripted: [ahead.fen: [EngineLine(moves: ["g5f7"], evaluation: .centipawns(80)),
                                                       EngineLine(moves: ["d2d4"], evaluation: .centipawns(30))]])
        let match = MatchController(engine: engine, sounds: nil)
        match.start(MatchController.Setup(level: level, timeControl: .blitz5))
        for move in moves { _ = match.game.playEngineMove(move) }
        return match
    }

    private func picture(_ view: some View, _ name: String, on phone: CGSize = BroadcastTests.phones[0]) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: phone)
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(3))
        window.layoutIfNeeded()
        // SceneKit draws with Metal, which drawHierarchy leaves out: the 3D board is covered
        // with a picture of itself first.
        let covers = Self.sceneViews(in: window).map { view in
            let cover = UIImageView(image: view.snapshot())
            cover.frame = view.bounds
            view.addSubview(cover)
            return cover
        }
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        covers.forEach { $0.removeFromSuperview() }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let data = image.pngData() {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        window.isHidden = true
    }

    private static func sceneViews(in view: UIView) -> [SCNView] {
        ((view as? SCNView).map { [$0] } ?? []) + view.subviews.flatMap { sceneViews(in: $0) }
    }
}
