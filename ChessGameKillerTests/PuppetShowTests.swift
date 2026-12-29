import ChessKit
import Metal
import os
import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// The living painting inside the app: its shader and kits on the graphics chip, and the real
/// game's moves reaching the scene, the rival's landing with his hand.
@MainActor
final class PuppetShowTests: XCTestCase {
    private let start = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

    private struct TookTooLong: Error {
        let what: String
    }

    /// Waits for something that happens in the game's own time.
    private func wait<Value>(for what: String, seconds: Double = 20, _ value: () -> Value?) async throws -> Value {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if let found = value() { return found }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Waited \(seconds) s for \(what)")
        throw TookTooLong(what: what)
    }

    /// A machine without a graphics chip can prove nothing about the drawing: its tests are skipped.
    private func needChip() throws {
        try XCTSkipIf(MTLCreateSystemDefaultDevice() == nil, "No graphics chip on this machine")
    }

    /// How many of a moment's items are there to be seen, without the `empty` pictures: those hold no paint.
    private func seen(_ items: [PuppetItem], without empty: Set<String> = []) -> Int {
        items.filter { item in
            switch item {
            case let .mesh(name, _, _, _, alpha): return alpha > 0 && !empty.contains(name)
            case let .sprite(_, _, _, scale, alpha, _): return alpha > 0 && scale > 0
            case let .film(_, _, _, _, alpha, _): return alpha > 0
            }
        }.count
    }

    // MARK: On the screen

    /// A glance at the Control Center must not set the scene up anew in the middle of a move. It closes
    /// when the app leaves the screen.
    func testAGlanceAwayLeavesTheSceneUp() {
        XCTAssertTrue(BroadcastStage.staysOpen(while: .active))
        XCTAssertTrue(BroadcastStage.staysOpen(while: .inactive))
        XCTAssertFalse(BroadcastStage.staysOpen(while: .background))
    }

    // MARK: What is in the app

    /// The shader is compiled on the phone, so a slip in it wouldn't stop the build.
    func testTheShaderCompiles() throws {
        try needChip()
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let library = try device.makeLibrary(source: PuppetShader.source, options: nil)
        for name in ["puppetCorner", "puppetPlate", "puppetPaint", "puppetFilm"] {
            XCTAssertNotNil(library.makeFunction(name: name), name)
        }
    }

    func testEveryKitInTheAppCanBeDrawn() throws {
        try needChip()
        for hall in BroadcastHall.allCases {
            XCTAssertNoThrow(try PuppetKit(hall, playerColor: "w"), hall.rawValue)
            XCTAssertNoThrow(try PuppetKit(hall, playerColor: "b"), hall.rawValue)
        }
    }

    /// Everybody has his films of what he feels when he has lost, and when he has won. One that is missing would not
    /// stop the scene: his puppet would do what it can (`PuppetProjector`).
    func testEverybodysFeelingsAreInTheApp() throws {
        try needChip()
        for hall in BroadcastHall.allCases {
            let kit = try PuppetKit(hall, playerColor: "w")
            XCTAssertEqual(kit.films.count, 4, hall.rawValue)
            for name in ["player-lost", "player-won", "rival-lost", "rival-won"] {
                let art = try XCTUnwrap(kit.art[name], "\(hall.rawValue): \(name)")
                XCTAssertNotNil(art.film)
                XCTAssertTrue(kit.films[art.texture].url.lastPathComponent.hasSuffix("\(name).mp4"), "\(hall.rawValue): \(name) has another one's film")
                XCTAssertEqual(kit.films[art.texture].width, Int(art.width))
                XCTAssertEqual(kit.films[art.texture].height, 2 * Int(art.height))
            }
        }
    }

    /// Whatever the scene names while a game is played, taken back and ended, the kit has its
    /// picture, and every mesh comes on the grid its picture was cut for: nothing is left out.
    func testEverythingTheSceneShowsHasItsPicture() throws {
        try needChip()
        let moves: [(PuppetSide, String)] = [(.player, "e2e4"), (.rival, "d7d5"), (.player, "e4d5"), (.rival, "d8d5"),
                                             (.player, "g1f3"), (.rival, "c8g4"), (.player, "f1e2"), (.rival, "b8c6"),
                                             (.player, "e1g1"), (.rival, "e8c8")]
        for hall in BroadcastHall.allCases {
            let kit = try PuppetKit(hall, playerColor: "w")
            let scene = kit.scene
            // The painting itself lies over an arm at rest, where the two meet. That patch may be empty (nothing
            // lies over the Hunter's), every other picture has paint.
            let empty = Set(kit.art.filter { $0.value.cols > 0 && $0.value.indexCount == 0 }.keys)
            XCTAssertEqual(empty.filter { !$0.hasSuffix("-patch") }, [], "\(hall.rawValue): pictures without any paint")
            var placement = PuppetNotation.placement(fen: start)
            scene.setPosition(placement)
            var moment = PuppetMoment()
            var t = 0.0

            func look(at time: Double, _ what: String) {
                let items = scene.frame(at: time)
                PuppetDrawList.build(items, art: kit.art, numbers: kit.numbers, plate: 0, into: &moment)
                XCTAssertEqual(moment.draws.count, seen(items, without: empty) + 1,
                               "\(hall.rawValue), \(what) at \(time): something has no picture, or a mesh has another grid")
                XCTAssertEqual(moment.vertices.count % PuppetDrawList.floatsPerVertex, 0)
            }

            look(at: 0, "the opening")
            for (side, uci) in moves {
                let move = try XCTUnwrap(PuppetNotation.move(uci: uci, on: placement), uci)
                let times = scene.play(at: t, mover: side, from: move.from, to: move.to, capture: move.capture,
                                       rook: move.rook, promote: move.promote)
                XCTAssertLessThan(times.lift, times.land, uci)
                XCTAssertLessThanOrEqual(times.land, times.done, uci)
                placement = PuppetNotation.apply(move, to: placement)
                for step in 0...12 { look(at: t + (times.done - t) * Double(step) / 12, uci) }
                t = times.done
            }
            for loser in PuppetSide.allCases {
                let seen = PuppetSceneStage(scene).end(at: t, loser: loser)
                XCTAssertEqual(scene.feels.count, 2, hall.rawValue)
                for step in 0...80 { look(at: t + Double(step) * 0.1, "the \(loser) has lost") }
                XCTAssertLessThan(seen, t + 6, "\(hall.rawValue): nobody likes to wait")
                t += 9
                scene.resetTo(at: t, placement: PuppetNotation.placement(fen: start))
                for step in 0...30 { look(at: t + Double(step) * 0.15, "the pieces set up again") }
                t += 6
            }
        }
    }

    // MARK: The scene's clock

    func testThePaintersClockStandsWhileTheGameIsAway() async throws {
        try needChip()
        let hall = BroadcastHall.ashenKing
        let painter = PuppetPainter(kit: try PuppetKit(hall, playerColor: "w"))
        defer { painter.stop() }
        let first = painter.now
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertGreaterThan(painter.now, first + 0.05)
        painter.isPaused = true
        let stopped = painter.now
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertEqual(painter.now, stopped, accuracy: 0.02)
        painter.isPaused = false
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertGreaterThan(painter.now, stopped + 0.05)
        painter.skip(30)
        XCTAssertGreaterThan(painter.now, stopped + 30)
    }

    func testAHandInMotionIsDrawnFasterThanTwoWhoOnlyBreathe() {
        XCTAssertEqual(PuppetPainter.pace(lively: true, held: false, calm: false).most, 60)
        XCTAssertEqual(PuppetPainter.pace(lively: false, held: false, calm: false).most, 30)
        XCTAssertEqual(PuppetPainter.pace(lively: true, held: true, calm: false).most, 30, "A hot phone holds back")
        XCTAssertEqual(PuppetPainter.pace(lively: true, held: true, calm: false).sharpness, 2)
        XCTAssertEqual(PuppetPainter.pace(lively: false, held: true, calm: false).most, 20, "and rests while nobody reaches")
        XCTAssertEqual(PuppetPainter.pace(lively: true, held: false, calm: true).most, 10, "Reduce Motion: a still picture now and then")
        for lively in [true, false] {
            for held in [true, false] {
                for calm in [true, false] {
                    let pace = PuppetPainter.pace(lively: lively, held: held, calm: calm)
                    XCTAssertLessThanOrEqual(pace.least, pace.most)
                }
            }
        }
    }

    // MARK: Its weather

    /// The weather stays behind both players, so it has to show them at the very same moment as the
    /// painting does. On a clock of its own it was a picture late every other time, and the sky flickered
    /// round every hand in motion.
    func testTheWeatherComesUpWithThePaintingsOwnPictures() async throws {
        try needChip()
        let hall = BroadcastHall.ashenKing
        let painter = PuppetPainter(kit: try PuppetKit(hall, playerColor: "w"))
        let weather = BroadcastWeatherPainter(kit: try BroadcastWeatherPainter.Kit(hall), flashes: true)
        defer {
            painter.stop()
            weather.stop()
        }
        await painter.prepare(weather)
        painter.bring(weather)
        XCTAssertEqual(weather.table, painter.playArea, "Nothing lands on the real game")
        XCTAssertFalse(weather.comesAlong, "Until the painting has a picture, the weather keeps its own time")

        // The scene's time of each picture, and the weather's in it.
        var pictures: [(scene: Double, weather: Double, drawn: Bool)] = []
        // How many of them were painted, and with how many the weather was: counted where they are painted.
        let painted = OSAllocatedUnfairLock(initialState: (pictures: 0, weathers: 0))
        let along = try XCTUnwrap(painter.along)
        painter.along = { time in
            let companion = along(time)
            pictures.append((time, weather.weather.time, companion != nil))
            return companion.map { companion in
                { commands in
                    let came = companion(commands)
                    painted.withLock { $0 = ($0.pictures + 1, $0.weathers + (came ? 1 : 0)) }
                    return came
                }
            }
        }
        let screen = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: screen)
        window.frame = CGRect(x: 0, y: 0, width: 874, height: 402)
        for surface: UIView in [painter.surface, weather.glow, weather.air] {
            surface.frame = window.bounds
            window.addSubview(surface)
        }
        window.isHidden = false
        defer { window.isHidden = true }
        // A test Mac may take its time.
        _ = try await wait(for: "ten painted pictures") { painted.withLock { $0.pictures } >= 10 ? true : nil }

        XCTAssertTrue(weather.comesAlong)
        XCTAssertNotNil(weather.figures?(), "It knows where both players are")
        XCTAssertTrue(pictures.allSatisfy { $0.drawn }, "Every picture of the painting has its weather")
        let count = painted.withLock { $0 }
        XCTAssertEqual(count.weathers, count.pictures, "and it was painted with it")
        for (before, after) in zip(pictures, pictures.dropFirst()) {
            // A picture that comes very late moves the weather on by a tenth of a second at the most.
            XCTAssertEqual(after.weather - before.weather, min(0.1, after.scene - before.scene), accuracy: 1e-6, "One clock for both")
        }

        painter.isPaused = true
        let stopped = weather.weather.time
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(weather.weather.time, stopped, "It has no clock of its own any more")
    }

    /// On a phone that was seen to fall short, the painting and its weather are drawn less finely; and the next
    /// painting asks for a step more again.
    func testAPhoneThatFellShortIsSparedInBothLayers() throws {
        try needChip()
        let known = PuppetPainter.effort
        defer { PuppetPainter.effort = known }
        for (before, now) in [(0, 0), (2, 1), (4, 3)] {
            PuppetPainter.effort = PuppetEffort(down: before)
            let painter = PuppetPainter(kit: try PuppetKit(.cub, playerColor: "w"))
            let weather = BroadcastWeatherPainter(kit: try BroadcastWeatherPainter.Kit(.cub), flashes: true)
            defer {
                painter.stop()
                weather.stop()
            }
            painter.bring(weather)
            let step = PuppetEffort.steps[now]
            XCTAssertEqual(PuppetPainter.effort.down, now)
            XCTAssertEqual(painter.surface.sharpness, step.painting)
            XCTAssertEqual(weather.air.sharpness, step.weather)
        }
    }

    // MARK: The game

    /// The promise itself, with the real game: the rival's move waits for his hand, and is played
    /// on the big board just early enough for its piece to come down with the one in his hand.
    /// Then a move taken back puts the little table where the game is.
    func testTheRivalsMoveLandsWithHisHand() async throws {
        try needChip()
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .white, level: .beginner))
        let show = PuppetShow(match: match, hall: .cub, handsMove: true)
        defer { show.end() }
        var ready: PuppetPainter?
        show.onReady = { ready = $0 }
        show.begin()
        XCTAssertNil(match.rivalStage, "Before the kit is there the rival's reply keeps the pause it has off the stage")
        let painter = try await wait(for: "the kit") { ready }
        XCTAssertNotNil(match.rivalStage)
        XCTAssertEqual(show.director?.expected, PuppetNotation.placement(fen: start))

        // What the view does: it tells the show whenever the game has moved on.
        var beat = BroadcastStage.Beat(match)
        func look() {
            let now = BroadcastStage.Beat(match)
            if now != beat { show.follow(from: beat, to: now) }
            beat = now
        }

        match.tap(.e2)
        match.tap(.e4)
        look()
        XCTAssertEqual(match.game.plyCount, 1)
        XCTAssertEqual(show.director?.expected["e4"], "wP", "Your challenger's hand makes your move")

        let staged = try await wait(for: "his hand to set out") { () -> PuppetDirector.Staged? in
            look()
            return show.director?.staged
        }
        XCTAssertEqual(match.game.plyCount, 1, "The move waits for his hand")
        XCTAssertGreaterThan(staged.land, painter.now)
        let flight = PuppetShow.boardFlight(of: staged.uci, in: match.game)

        _ = try await wait(for: "his move on the big board") { match.game.plyCount == 2 ? true : nil }
        let playedAt = painter.now
        look()
        XCTAssertEqual(match.game.lastPlayed?.uci, staged.uci)
        XCTAssertEqual(playedAt + flight, staged.land, accuracy: 0.35, "Both pieces come down together")
        XCTAssertNil(show.director?.staged, "The table already shows his move: no hand makes it twice")
        XCTAssertEqual(show.director?.expected, PuppetNotation.placement(fen: match.game.fen))

        match.undo()
        look()
        XCTAssertEqual(show.director?.expected, PuppetNotation.placement(fen: match.game.fen), "A move taken back")
    }

    /// Your pawn reaches the last rank. While you pick what it becomes, it has not left its square on the
    /// little table; then your challenger's hand makes the move. The same when the phone is turned on its
    /// side while you are picking.
    func testYourChallengerMakesAPawnsLastMoveOnceYouHavePicked() async throws {
        try needChip()
        for picksWhenItOpens in [false, true] {
            let match = MatchController(engine: nil, sounds: nil)
            let position = try XCTUnwrap(Position(fen: "7k/P7/8/8/8/8/8/K7 w - - 0 1"))
            match.start(.init(opponent: .computer, playerColor: .white, level: .beginner), from: position)
            func step() {
                match.tap(.a7)
                match.tap(.a8)
                XCTAssertNotNil(match.game.pendingPromotion)
            }
            if picksWhenItOpens { step() }
            let show = PuppetShow(match: match, hall: .cub, handsMove: true)
            defer { show.end() }
            var ready: PuppetPainter?
            show.onReady = { ready = $0 }
            show.begin()
            let painter = try await wait(for: "the kit") { ready }
            var beat = BroadcastStage.Beat(match)
            func look() {
                let now = BroadcastStage.Beat(match)
                if now != beat { show.follow(from: beat, to: now) }
                beat = now
            }
            func hands() -> [PuppetEvent] { painter.scene.events.filter { $0.kind == .landed && $0.from == "a7" && $0.to == "a8" } }

            if !picksWhenItOpens { step() }
            look()
            XCTAssertEqual(show.director?.expected["a7"], "wP")
            XCTAssertNil(show.director?.expected["a8"])
            XCTAssertEqual(hands().count, 0)
            match.promote(to: .queen)
            look()
            XCTAssertEqual(show.director?.expected["a8"], "wQ")
            XCTAssertNil(show.director?.expected["a7"])
            XCTAssertEqual(hands().map(\.mover), [.player], "Your challenger's hand carries it there")
        }
    }

    /// You give up: the words come once your king lies on the table and one sees how your knight takes it. And when
    /// Reduce Motion is switched on after that, he stays down.
    func testTheEndingLastsUntilOneSeesHowHeTakesIt() async throws {
        try needChip()
        let match = MatchController(engine: nil, sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .white, level: .beginner))
        let show = PuppetShow(match: match, hall: .cub, handsMove: true)
        defer { show.end() }
        var ready: PuppetPainter?
        show.onReady = { ready = $0 }
        show.begin()
        let painter = try await wait(for: "the kit") { ready }
        func down() -> Double? { painter.scene.events.last { $0.kind == .kingDown }?.time }
        XCTAssertNil(show.rivalFeels?.after, "Nobody has won yet")

        let beat = BroadcastStage.Beat(match)
        match.resign()
        let now = painter.now
        let seen = try XCTUnwrap(show.follow(from: beat, to: BroadcastStage.Beat(match)))
        let yours = try XCTUnwrap(painter.scene.feels[.player]), his = try XCTUnwrap(painter.scene.feels[.rival])
        XCTAssertGreaterThan(yours.from, try XCTUnwrap(down()))
        XCTAssertEqual(now + seen, yours.from + PuppetSceneStage.tells, accuracy: 0.1)
        let feels = try XCTUnwrap(show.rivalFeels)
        XCTAssertTrue(feels.glad, "His hall is glad with him")
        XCTAssertEqual(feels.after, his.from - painter.now, accuracy: 0.1)
        XCTAssertTrue(painter.isAsPainted(.rival) && painter.isAsPainted(.player), "Not yet")

        show.setHandsMove(false)
        XCTAssertGreaterThan(painter.now, try XCTUnwrap(down()), "He lies there at once")
        XCTAssertFalse(painter.isAsPainted(.rival) || painter.isAsPainted(.player), "and both show what they feel")
        XCTAssertLessThan(try XCTUnwrap(show.rivalFeels).after, 0, "He already does")
    }

    /// On the screen: when the game is over the two films that are needed are opened, and no others; the painting
    /// goes on all the while.
    func testTheyShowWhatTheyFeelOnTheScreen() async throws {
        try needChip()
        let kit = try PuppetKit(.berserker, playerColor: "w")
        let painter = PuppetPainter(kit: kit)
        defer { painter.stop() }
        painter.scene.setPosition(PuppetNotation.placement(fen: start))
        let screen = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: screen)
        window.frame = CGRect(x: 0, y: 0, width: 874, height: 402)
        painter.surface.frame = window.bounds
        window.addSubview(painter.surface)
        window.isHidden = false
        defer { window.isHidden = true }
        // The scene's time of each picture.
        var pictures: [Double] = []
        painter.along = { time in
            pictures.append(time)
            return nil
        }
        _ = try await wait(for: "the painting") { pictures.count > 3 ? true : nil }
        func film(_ name: String) throws -> PuppetFilm { kit.films[try XCTUnwrap(kit.art[name]).texture] }
        XCTAssertFalse(try film("rival-lost").has(0))
        // What the hall hears of him.
        var news: [PuppetProjector.Fate] = []
        painter.onRival = { fate in
            if let fate { news.append(fate) }
        }

        _ = PuppetSceneStage(painter.scene).end(at: painter.now, loser: .rival)
        painter.stir()
        let due = try XCTUnwrap(painter.scene.feels[.rival]).from
        let seen = try await wait(for: "his film", seconds: 60) { () -> PuppetFelt? in
            guard let felt = painter.scene.feels[.rival], let last = pictures.last, last > felt.from + PuppetFelt.comes else { return nil }
            return felt
        }
        XCTAssertGreaterThanOrEqual(seen.from, due, "A slow Mac may have needed longer to open it")
        XCTAssertEqual(news.first, .due)
        if case .shows? = news.last {} else { XCTFail("\(news)") }
        XCTAssertNotNil(painter.scene.feels[.player])
        // (whichever of their pictures: the places of the first ones have been used again by now)
        XCTAssertTrue(try film("rival-lost").has(1_000) && film("player-won").has(1_000), "Both are open")
        XCTAssertFalse(try film("rival-won").has(1_000) || film("player-lost").has(1_000), "Nobody asked for these")
        XCTAssertFalse(painter.isAsPainted(.rival), "He hangs his head")
        XCTAssertTrue(painter.isAsPainted(.player), "Your knight only grins: his film is of his face")
        // (as the painting goes over to its full rate, the phone may ask for the same moment twice)
        XCTAssertTrue(zip(pictures, pictures.dropFirst()).allSatisfy(<=), "Its time never runs back")
        XCTAssertNil(try film("rival-lost").failure)
    }

    func testWithoutMotionTheRivalsMoveDoesNotWait() async throws {
        try needChip()
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .white, level: .beginner))
        let show = PuppetShow(match: match, hall: .cub, handsMove: false)
        defer { show.end() }
        var ready: PuppetPainter?
        show.onReady = { ready = $0 }
        show.begin()
        let painter = try await wait(for: "the kit") { ready }
        XCTAssertTrue(painter.isCalm)
        var beat = BroadcastStage.Beat(match)
        match.tap(.e2)
        match.tap(.e4)
        _ = try await wait(for: "his move", seconds: 5) { match.game.plyCount == 2 ? true : nil }
        show.follow(from: beat, to: BroadcastStage.Beat(match))
        beat = BroadcastStage.Beat(match)
        XCTAssertNil(show.director?.staged)
        XCTAssertEqual(show.director?.expected, PuppetNotation.placement(fen: match.game.fen))
    }
}
