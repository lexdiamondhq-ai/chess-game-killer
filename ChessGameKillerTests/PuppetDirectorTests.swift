import XCTest
@testable import ChessGameKiller

/// The living painting's link to the game: reading the game's notation for the table, the scene's
/// own clock, and the director that keeps the little table in step with the big board.
final class PuppetDirectorTests: XCTestCase {
    private let start = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
    private let afterE4 = "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1"
    private let afterE4E5 = "rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq e6 0 2"

    /// Stands in for the scene: writes down what it was asked, and a hand always takes the same time.
    private final class Stage: PuppetStaging {
        enum Call: Equatable {
            case set(count: Int)
            case play(side: PuppetSide, from: String, to: String, capture: String?, rookFrom: String?, rookTo: String?, promote: Character?, at: Double)
            case reset(at: Double, count: Int)
            case end(at: Double, loser: PuppetSide?)
        }
        var calls: [Call] = []
        var last: [String: String] = [:]
        /// Until then no hand can set out.
        var busyUntil = 0.0
        /// When all that the last hand was given stands: a rook 1.2 s after its king.
        var allStands = 0.0

        func setPosition(_ placement: [String: String]) {
            last = placement
            calls.append(.set(count: placement.count))
        }

        func readyTime(of side: PuppetSide, from t: Double) -> Double { max(t, busyUntil) }

        func play(at t: Double, mover: PuppetSide, from: String, to: String, capture: String?,
                  rook: (from: String, to: String)?, promote: Character?, tempo: Double) -> (lift: Double, land: Double, done: Double) {
            calls.append(.play(side: mover, from: from, to: to, capture: capture, rookFrom: rook?.from, rookTo: rook?.to, promote: promote, at: t))
            allStands = t + (rook == nil ? 1.3 : 2.5)
            return (t + 0.8, t + 1.3, t + 2.0)
        }

        func resetTo(at t: Double, placement: [String: String]) {
            last = placement
            calls.append(.reset(at: t, count: placement.count))
        }

        func standsTime(of side: PuppetSide) -> Double { allStands }

        func end(at t: Double, loser: PuppetSide?) -> Double {
            calls.append(.end(at: t, loser: loser))
            return loser == nil ? t : t + 3.2
        }

        var plays: Int { calls.filter { if case .play = $0 { return true } else { return false } }.count }
        var resets: Int { calls.filter { if case .reset = $0 { return true } else { return false } }.count }
    }

    // MARK: - The game's notation

    func testAPositionIsReadSquareBySquare() {
        let placement = PuppetNotation.placement(fen: start)
        XCTAssertEqual(placement.count, 32)
        XCTAssertEqual(placement["e1"], "wK")
        XCTAssertEqual(placement["d8"], "bQ")
        XCTAssertEqual(placement["a2"], "wP")
        XCTAssertEqual(placement["h7"], "bP")
        XCTAssertEqual(placement["g1"], "wN")
        XCTAssertNil(placement["e4"])
        XCTAssertEqual(PuppetNotation.placement(fen: afterE4)["e4"], "wP")
        XCTAssertTrue(PuppetNotation.placement(fen: "").isEmpty)
    }

    func testSquaresHaveNamesAndNumbers() {
        XCTAssertEqual(PuppetNotation.square(0, 1), "a1")
        XCTAssertEqual(PuppetNotation.square(7, 8), "h8")
        XCTAssertEqual(PuppetNotation.coords("e4")?.file, 4)
        XCTAssertEqual(PuppetNotation.coords("e4")?.rank, 4)
        XCTAssertNil(PuppetNotation.coords("i4"))
        XCTAssertNil(PuppetNotation.coords("e9"))
        XCTAssertNil(PuppetNotation.coords("e"))
    }

    func testAPlainMoveAndACapture() {
        let board = PuppetNotation.placement(fen: start)
        XCTAssertEqual(PuppetNotation.move(uci: "e2e4", on: board), PuppetMove(from: "e2", to: "e4"))
        XCTAssertNil(PuppetNotation.move(uci: "e4e5", on: board), "no piece stands on e4")
        XCTAssertNil(PuppetNotation.move(uci: "e2", on: board))

        let taking = PuppetNotation.placement(fen: "rnbqkbnr/ppp1pppp/8/3p4/4P3/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 2")
        let move = PuppetNotation.move(uci: "e4d5", on: taking)
        XCTAssertEqual(move, PuppetMove(from: "e4", to: "d5", capture: "d5"))
        let after = PuppetNotation.apply(move!, to: taking)
        XCTAssertEqual(after, PuppetNotation.placement(fen: "rnbqkbnr/ppp1pppp/8/3P4/8/8/PPPP1PPP/RNBQKBNR b KQkq - 0 2"))
    }

    func testEnPassantTakesThePawnBesideIt() {
        let before = PuppetNotation.placement(fen: "rnbqkbnr/ppp1p1pp/8/3pPp2/8/8/PPPP1PPP/RNBQKBNR w KQkq f6 0 3")
        let move = PuppetNotation.move(uci: "e5f6", on: before)
        XCTAssertEqual(move, PuppetMove(from: "e5", to: "f6", capture: "f5"))
        XCTAssertEqual(PuppetNotation.apply(move!, to: before),
                       PuppetNotation.placement(fen: "rnbqkbnr/ppp1p1pp/5P2/3p4/8/8/PPPP1PPP/RNBQKBNR b KQkq - 0 3"))
    }

    func testCastlingBringsTheRookAlong() {
        let before = PuppetNotation.placement(fen: "r3k2r/pppqppbp/2np1np1/8/8/2NP1NP1/PPPQPPBP/R3K2R w KQkq - 0 1")
        let short = PuppetNotation.move(uci: "e1g1", on: before)
        XCTAssertEqual(short, PuppetMove(from: "e1", to: "g1", rookFrom: "h1", rookTo: "f1"))
        XCTAssertEqual(short?.rook?.from, "h1")
        let afterShort = PuppetNotation.apply(short!, to: before)
        XCTAssertEqual(afterShort["g1"], "wK")
        XCTAssertEqual(afterShort["f1"], "wR")
        XCTAssertNil(afterShort["e1"])
        XCTAssertNil(afterShort["h1"])

        let long = PuppetNotation.move(uci: "e8c8", on: before)
        XCTAssertEqual(long, PuppetMove(from: "e8", to: "c8", rookFrom: "a8", rookTo: "d8"))
        let afterLong = PuppetNotation.apply(long!, to: before)
        XCTAssertEqual(afterLong["c8"], "bK")
        XCTAssertEqual(afterLong["d8"], "bR")
        XCTAssertNil(afterLong["a8"])

        // Some engines write castling as the king taking his own rook.
        XCTAssertEqual(PuppetNotation.move(uci: "e1h1", on: before), short)
        XCTAssertEqual(PuppetNotation.move(uci: "e8a8", on: before), long)
        XCTAssertNil(PuppetNotation.move(uci: "e2e4", on: before)?.rook)
    }

    func testAKingsPlainStepIsNotCastling() {
        let before = PuppetNotation.placement(fen: "4k3/8/8/8/8/8/8/4K2R w K - 0 1")
        XCTAssertEqual(PuppetNotation.move(uci: "e1f1", on: before), PuppetMove(from: "e1", to: "f1"))
        XCTAssertEqual(PuppetNotation.move(uci: "e1e2", on: before), PuppetMove(from: "e1", to: "e2"))
    }

    func testAPawnBecomesWhatItIsPromotedTo() {
        let before = PuppetNotation.placement(fen: "1r2k3/P7/8/8/8/8/8/4K3 w - - 0 1")
        let quiet = PuppetNotation.move(uci: "a7a8q", on: before)
        XCTAssertEqual(quiet, PuppetMove(from: "a7", to: "a8", promote: "Q"))
        XCTAssertEqual(PuppetNotation.apply(quiet!, to: before)["a8"], "wQ")

        let taking = PuppetNotation.move(uci: "a7b8n", on: before)
        XCTAssertEqual(taking, PuppetMove(from: "a7", to: "b8", capture: "b8", promote: "N"))
        let after = PuppetNotation.apply(taking!, to: before)
        XCTAssertEqual(after["b8"], "wN")
        XCTAssertNil(after["a7"])
        XCTAssertEqual(after.count, 3)
    }

    // MARK: - The scene's clock

    func testTheClockStandsStillWhileTheGameIsAway() {
        var clock = PuppetClock(at: 100)
        XCTAssertEqual(clock.now(at: 100), 0, accuracy: 1e-9)
        XCTAssertEqual(clock.now(at: 103.5), 3.5, accuracy: 1e-9)
        clock.setPaused(true, at: 104)
        XCTAssertTrue(clock.isPaused)
        XCTAssertEqual(clock.now(at: 250), 4, accuracy: 1e-9)
        clock.setPaused(true, at: 300)
        XCTAssertEqual(clock.now(at: 400), 4, accuracy: 1e-9)
        clock.setPaused(false, at: 500)
        XCTAssertEqual(clock.now(at: 500), 4, accuracy: 1e-9)
        XCTAssertEqual(clock.now(at: 502), 6, accuracy: 1e-9)
        clock.skip(30)
        XCTAssertEqual(clock.now(at: 502), 36, accuracy: 1e-9)
        XCTAssertEqual(clock.now(at: 400), 34, accuracy: 1e-9, "the phone's clock never runs back; if it seems to, time stands")
    }

    func testAClockCanStartStopped() {
        var clock = PuppetClock(at: 10, paused: true)
        XCTAssertEqual(clock.now(at: 50), 0, accuracy: 1e-9)
        clock.setPaused(false, at: 60)
        XCTAssertEqual(clock.now(at: 61), 1, accuracy: 1e-9)
    }

    func testAClockForAFilmRunsSlowly() {
        var clock = PuppetClock(at: 100, pace: 0.125)
        XCTAssertEqual(clock.now(at: 108), 1, accuracy: 1e-9)
        clock.setPaused(true, at: 116)
        XCTAssertEqual(clock.now(at: 200), 2, accuracy: 1e-9)
        clock.setPaused(false, at: 300)
        XCTAssertEqual(clock.now(at: 324), 5, accuracy: 1e-9)
    }

    /// The phone is busy for a moment, and a picture comes a fifth of a second late: the hand goes on
    /// from where it was, and has caught up two seconds later.
    func testAHandDoesNotJumpWhenAPictureComesLate() {
        var clock = PuppetClock(at: 100)
        clock.step = 2.2 / 60
        var host = 100.0, last = clock.picture(at: host)
        for _ in 0..<60 {
            host += 1.0 / 60
            let time = clock.picture(at: host)
            XCTAssertEqual(time - last, 1.0 / 60, accuracy: 1e-9)
            last = time
        }
        host += 0.2
        XCTAssertEqual(clock.now(at: host), last + clock.step, accuracy: 1e-9, "whoever asks for the time meanwhile is told no more either")
        let late = clock.picture(at: host)
        XCTAssertEqual(late, last + clock.step, accuracy: 1e-9)
        last = late
        for _ in 0..<120 {
            host += 1.0 / 60
            let time = clock.picture(at: host)
            XCTAssertGreaterThan(time, last)
            XCTAssertLessThan(time - last, 1.11 / 60, "a tenth faster than life at the most")
            last = time
        }
        XCTAssertEqual(last, host - 100, accuracy: 1e-9)
    }

    /// On a phone that is slow all the time, and on a test Mac, the game keeps up with the clock.
    func testAPhoneThatIsAlwaysSlowKeepsTheGameGoing() {
        var clock = PuppetClock(at: 0)
        clock.step = 2.2 / 60
        for picture in 0...20 {
            let host = Double(picture) * 0.4, time = clock.picture(at: host)
            XCTAssertLessThanOrEqual(time, host)
            XCTAssertGreaterThanOrEqual(time, host - PuppetClock.patience - 1e-9)
        }
    }

    /// A test Mac that films the game stands still for seconds now and then. The scene waits, however
    /// long that takes, and runs no faster afterwards: the film is cut where it waited.
    func testAFilmWaitsForEveryLatePicture() {
        var clock = PuppetClock(at: 0, pace: 0.0625)
        clock.step = 0.01375
        var host = 0.0, last = clock.picture(at: 0), cut = 0.0
        for picture in 1...200 {
            // Ten pictures a second, and every tenth one a second or three late.
            let gap = picture % 10 == 0 ? Double(picture % 3 + 1) : 0.1
            host += gap
            cut += min(gap, 0.22)
            let time = clock.picture(at: host)
            XCTAssertEqual(time - last, min(gap, 0.22) * 0.0625, accuracy: 1e-9)
            last = time
        }
        XCTAssertEqual(last, cut * 0.0625, accuracy: 1e-9, "the scene has gone as far as the film shows")
    }

    func testAClockThatStoodStillIsNotLate() {
        var clock = PuppetClock(at: 0)
        clock.step = 2.2 / 60
        _ = clock.picture(at: 1)
        _ = clock.picture(at: 1.1)
        clock.setPaused(true, at: 1.1)
        let stood = clock.now(at: 50)
        XCTAssertEqual(clock.picture(at: 60), stood, accuracy: 1e-9)
        clock.setPaused(false, at: 70)
        XCTAssertEqual(clock.picture(at: 70.5), stood + 0.5, accuracy: 1e-9, "the first picture is as far on as it is")
        clock.skip(30)
        XCTAssertEqual(clock.picture(at: 70.6), stood + 30.6, accuracy: 1e-9)
    }

    /// A picture skipped now and then is nothing. A phone that falls short for two seconds running is asked for a
    /// step less, and so on until it keeps up, each step simpler than the last; the next painting asks for a step
    /// more again.
    func testAPhoneThatFallsShortIsAskedForLess() {
        var effort = PuppetEffort()
        XCTAssertEqual(effort.step, PuppetEffort.Step(painting: 3, weather: 2, pictures: 60), "All of it, to begin with")
        /// A second of a hand in motion, in which the phone skips some of the pictures.
        func second(skipping skips: Int) -> Bool {
            let less = (0..<60).map { effort.note(painted: $0 >= skips) }
            XCTAssertFalse(less.dropLast().contains(true), "They are counted sixty at a time")
            return less.last ?? false
        }
        for skips in [0, 6, 3, 40, 0, 40, 6] {
            XCTAssertFalse(second(skipping: skips), "One bad second is nothing")
        }
        XCTAssertEqual(effort.down, 0)
        for step in 1..<PuppetEffort.steps.count {
            let before = effort.step
            XCTAssertFalse(second(skipping: 15))
            XCTAssertTrue(second(skipping: 15))
            XCTAssertEqual(effort.down, step)
            XCTAssertNotEqual(effort.step, before)
            XCTAssertLessThanOrEqual(effort.step.painting, before.painting)
            XCTAssertLessThanOrEqual(effort.step.weather, before.weather)
            XCTAssertLessThanOrEqual(effort.step.pictures, before.pictures)
        }
        for _ in 0..<4 { XCTAssertFalse(second(skipping: 15), "There is nothing less to ask for") }
        effort.tryAgain()
        XCTAssertEqual(effort.down, PuppetEffort.steps.count - 2)
        for _ in PuppetEffort.steps { effort.tryAgain() }
        XCTAssertEqual(effort, PuppetEffort())
    }

    func testThePaintingPlaysAtItsOwnPaceUnlessAFilmAsksForLess() {
        XCTAssertEqual(PuppetPace.current, 1, "nothing asked for another pace")
        XCTAssertEqual(PuppetPace.asked(nil), 1)
        XCTAssertEqual(PuppetPace.asked("0.0625"), 0.0625)
        XCTAssertEqual(PuppetPace.pictures(60), 60)
        XCTAssertEqual(PuppetPace.step(60), 2.2 / 60, accuracy: 1e-9)
        for nonsense in ["", "slow", "0", "-1", "8", "0.001"] { XCTAssertEqual(PuppetPace.asked(nonsense), 1, nonsense) }
    }

    // MARK: - The director

    func testTheSceneOpensOnTheGamesPosition() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: afterE4)
        XCTAssertEqual(stage.calls, [.set(count: 32)])
        XCTAssertEqual(stage.last["e4"], "wP")
        XCTAssertEqual(director.follow(fen: afterE4, ply: 1, last: nil, at: 0), .same)
        XCTAssertEqual(stage.calls.count, 1)
    }

    func testYourMoveIsMadeByTheKnightsHand() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: start)
        let followed = director.follow(fen: afterE4, ply: 1, last: (uci: "e2e4", fenBefore: start, byPlayer: true), at: 5)
        XCTAssertEqual(followed, .played(byPlayer: true, capture: false, lift: 5.8, land: 6.3))
        XCTAssertEqual(stage.calls.last, .play(side: .player, from: "e2", to: "e4", capture: nil, rookFrom: nil, rookTo: nil, promote: nil, at: 5))
        XCTAssertEqual(director.expected, PuppetNotation.placement(fen: afterE4))
        // Told again (the view may look twice), nothing more happens.
        XCTAssertEqual(director.follow(fen: afterE4, ply: 1, last: (uci: "e2e4", fenBefore: start, byPlayer: true), at: 5.1), .same)
        XCTAssertEqual(stage.plays, 1)
    }

    func testTheRivalsMoveLandsOnBothBoardsTogether() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: afterE4)
        // His hand needs 1.3 s to set the piece down; the big board's piece flies for 0.45 s.
        let playAt = director.rivalChose("e7e5", fen: afterE4, ply: 1, flight: 0.45, at: 10)
        XCTAssertEqual(playAt, 10 + 1.3 - 0.45, accuracy: 1e-9)
        XCTAssertEqual(stage.calls.last, .play(side: .rival, from: "e7", to: "e5", capture: nil, rookFrom: nil, rookTo: nil, promote: nil, at: 10))
        XCTAssertEqual(director.staged, PuppetDirector.Staged(ply: 1, uci: "e7e5", land: 11.3))
        // The game then plays it: the table already shows it, no hand moves twice.
        XCTAssertEqual(director.follow(fen: afterE4E5, ply: 2, last: (uci: "e7e5", fenBefore: afterE4, byPlayer: false), at: playAt), .same)
        XCTAssertNil(director.staged)
        XCTAssertEqual(stage.plays, 1)
        XCTAssertEqual(stage.resets, 0)
    }

    /// His move is chosen while your piece is still on its way. He waits until it stands, and then takes
    /// all the time he always takes: the wait was yours, so there is nothing for him to make good.
    func testHeSetsOutOnceYourPieceStandsAndDoesNotHurry() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: afterE4)
        stage.busyUntil = 11.5
        XCTAssertEqual(director.rivalChose("e7e5", fen: afterE4, ply: 1, flight: 0.45, at: 10), 11.5 + 1.3 - 0.45, accuracy: 1e-9)
        XCTAssertEqual(stage.calls.last, .play(side: .rival, from: "e7", to: "e5", capture: nil, rookFrom: nil, rookTo: nil, promote: nil, at: 11.5))
        XCTAssertEqual(director.staged?.land ?? 0, 12.8, accuracy: 1e-9)
    }

    /// The Cub's scene, as it is in the app, or without the little films of what the two feel.
    private func cub(withFilms: Bool = true) throws -> PuppetScene {
        func read(_ name: String) throws -> Data {
            try Data(contentsOf: XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "json"), "\(name).json is missing"))
        }
        var rig = try read("puppet-cub-rig")
        if !withFilms {
            var all = try XCTUnwrap(JSONSerialization.jsonObject(with: rig) as? [String: Any])
            var figures = try XCTUnwrap(all["figures"] as? [String: [String: Any]])
            for side in figures.keys { XCTAssertNotNil(figures[side]?.removeValue(forKey: "feelings"), side) }
            all["figures"] = figures
            rig = try JSONSerialization.data(withJSONObject: all)
        }
        return PuppetScene(rig: try JSONDecoder().decode(PuppetRig.self, from: rig),
                           pieces: try JSONDecoder().decode(PuppetPieces.self, from: read("puppet-cub-pieces")), playerColor: "w")
    }

    /// The same with the real scene: however early his reply is chosen, his hand takes as long for it as for
    /// any move. Left to the scene he would be up to twice as quick after you took a piece (`PuppetScene.hurry`).
    func testHisReplyIsAsCalmAsAnyMove() throws {
        let before = "rnbqkbnr/ppp1pppp/8/3p4/4P3/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 2"
        let after = "rnbqkbnr/ppp1pppp/8/3P4/8/8/PPPP1PPP/RNBQKBNR b KQkq - 0 2"
        let scene = try cub()
        let director = PuppetDirector(scene: scene)
        director.open(fen: before)
        guard case let .played(_, true, _, yours) = director.follow(fen: after, ply: 3, last: (uci: "e4d5", fenBefore: before, byPlayer: true), at: 1)
        else { return XCTFail("Your challenger's hand takes the pawn") }
        let playAt = director.rivalChose("d8d5", fen: after, ply: 3, flight: 0.5, at: 1.3)
        let setsOut = try XCTUnwrap(scene.standsAt[.player]) + 0.12
        let land = try XCTUnwrap(director.staged).land
        XCTAssertGreaterThan(setsOut, yours, "He waits until the pawn you took is off the board, too")
        XCTAssertEqual(playAt, land - 0.5, accuracy: 1e-9)

        let calm = try cub()
        calm.setPosition(PuppetNotation.placement(fen: after))
        let times = calm.play(at: 20, mover: .rival, from: "d8", to: "d5", capture: "d5")
        XCTAssertEqual(land - setsOut, times.land - 20, accuracy: 1e-9)
    }

    /// The game ends with your move. It has been seen once the king lies there and one sees how he takes it; and
    /// after a draw nobody nods while your piece is still in your challenger's hand.
    func testAnEndingWaitsForTheLastPiece() throws {
        for loser in [PuppetSide.rival, nil] {
            let scene = try cub()
            let director = PuppetDirector(scene: scene)
            director.open(fen: start)
            guard case let .played(_, _, _, land) = director.follow(fen: afterE4, ply: 1, last: (uci: "e2e4", fenBefore: start, byPlayer: true), at: 2)
            else { return XCTFail("Your challenger's hand makes your move") }
            let seen = try XCTUnwrap(director.gameEnded(loser: loser, at: 2))
            if loser == nil {
                XCTAssertEqual(seen, land, accuracy: 1e-9)
                XCTAssertTrue(scene.feels.isEmpty, "Nobody has won")
            } else {
                let down = try XCTUnwrap(scene.events.last { $0.kind == .kingDown }).time
                let his = try XCTUnwrap(scene.feels[.rival]), yours = try XCTUnwrap(scene.feels[.player])
                XCTAssertGreaterThan(down, land + 1)
                XCTAssertGreaterThan(his.from, down, "His own hand is home first")
                XCTAssertEqual(seen, his.from + PuppetSceneStage.tells, accuracy: 1e-9)
                XCTAssertEqual(his.film.film, "rival-lost")
                // Your knight grins as the king goes over, and not while his own hand is still out.
                XCTAssertEqual(yours.film.film, "player-won")
                XCTAssertGreaterThan(yours.from, land)
                XCTAssertLessThan(yours.from, down)
            }
        }
    }

    /// A hall whose players have no films of what they feel: it has been seen once the king lies there.
    func testAnEndingWithoutFilmsIsSeenOnceTheKingLies() throws {
        for loser in PuppetSide.allCases {
            let scene = try cub(withFilms: false)
            let director = PuppetDirector(scene: scene)
            director.open(fen: afterE4E5)
            let seen = try XCTUnwrap(director.gameEnded(loser: loser, at: 5))
            XCTAssertTrue(scene.feels.isEmpty)
            XCTAssertEqual(seen, try XCTUnwrap(scene.events.last { $0.kind == .kingDown }).time, accuracy: 1e-9)
        }
    }

    /// The next game begins: both sit at the table again, and nobody feels anything until that one is over too.
    func testWhatTheyFeelIsOverWithTheNextGame() throws {
        let scene = try cub()
        let director = PuppetDirector(scene: scene)
        director.open(fen: afterE4E5)
        let seen = try XCTUnwrap(director.gameEnded(loser: .player, at: 5))
        XCTAssertEqual(scene.feels[.player]?.film.film, "player-lost")
        XCTAssertEqual(scene.feels[.rival]?.film.film, "rival-won")
        director.newGame(fen: start, at: seen + 3)
        let gone = seen + 3 + PuppetFelt.goes + 0.01
        for side in PuppetSide.allCases {
            let felt = try XCTUnwrap(scene.feels[side])
            XCTAssertEqual(try XCTUnwrap(felt.until), seen + 3, accuracy: 1e-9)
            XCTAssertTrue(felt.holdsHim(at: seen + 3))
            XCTAssertFalse(felt.holdsHim(at: gone))
        }
        XCTAssertFalse(scene.frame(at: gone).contains { if case .film = $0 { return true } else { return false } })
        XCTAssertNotNil(director.gameEnded(loser: .rival, at: seen + 9))
        XCTAssertEqual(scene.feels[.rival]?.film.film, "rival-lost")
        XCTAssertNil(scene.feels[.rival]?.until)
    }

    func testNewsOfYourMoveComingAfterHisHandSetOutChangesNothing() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: start)
        // A busy phone: his reply is chosen before the scene has heard of your move. The table is
        // put where the game is, and his hand sets out.
        let playAt = director.rivalChose("e7e5", fen: afterE4, ply: 1, flight: 0.3, at: 2)
        XCTAssertEqual(Array(stage.calls.suffix(2)), [
            .reset(at: 2, count: 32),
            .play(side: .rival, from: "e7", to: "e5", capture: nil, rookFrom: nil, rookTo: nil, promote: nil, at: 2),
        ])
        // Then the news of your move arrives: nothing to do, and his piece must not jump back.
        XCTAssertEqual(director.follow(fen: afterE4, ply: 1, last: (uci: "e2e4", fenBefore: start, byPlayer: true), at: 2.1), .same)
        XCTAssertNotNil(director.staged)
        XCTAssertEqual(stage.plays, 1)
        XCTAssertEqual(stage.resets, 1)
        XCTAssertEqual(director.follow(fen: afterE4E5, ply: 2, last: (uci: "e7e5", fenBefore: afterE4, byPlayer: false), at: playAt), .same)
        XCTAssertNil(director.staged)
        XCTAssertEqual(stage.plays, 1)
        XCTAssertEqual(stage.resets, 1)
    }

    func testAFlightLongerThanTheHandNeverPlaysInThePast() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: afterE4)
        XCTAssertEqual(director.rivalChose("e7e5", fen: afterE4, ply: 1, flight: 4, at: 10), 10, accuracy: 1e-9)
    }

    func testTheSameMoveAskedTwiceIsActedOnce() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: afterE4)
        let first = director.rivalChose("e7e5", fen: afterE4, ply: 1, flight: 0.3, at: 10)
        // The app went away mid-move and came back: the engine hands over the same move again.
        let second = director.rivalChose("e7e5", fen: afterE4, ply: 1, flight: 0.3, at: 10.4)
        XCTAssertEqual(first, 11.0, accuracy: 1e-9)
        XCTAssertEqual(second, 11.0, accuracy: 1e-9)
        XCTAssertEqual(stage.plays, 1)
        // Long after his hand is done, the move is simply played.
        XCTAssertEqual(director.rivalChose("e7e5", fen: afterE4, ply: 1, flight: 0.3, at: 60), 60, accuracy: 1e-9)
        XCTAssertEqual(stage.plays, 1)
    }

    func testAnotherMoveAfterAllPutsTheFirstBack() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: afterE4)
        _ = director.rivalChose("e7e5", fen: afterE4, ply: 1, flight: 0.3, at: 10)
        let playAt = director.rivalChose("c7c5", fen: afterE4, ply: 1, flight: 0.3, at: 10.5)
        XCTAssertEqual(playAt, 11.5, accuracy: 1e-9)
        XCTAssertEqual(Array(stage.calls.suffix(2)), [
            .reset(at: 10.5, count: 32),
            .play(side: .rival, from: "c7", to: "c5", capture: nil, rookFrom: nil, rookTo: nil, promote: nil, at: 10.5),
        ])
        XCTAssertEqual(director.expected["c5"], "bP")
        XCTAssertEqual(director.expected["e7"], "bP")
        XCTAssertNil(director.expected["e5"])
    }

    func testAMoveTakenBackPutsThePiecesBack() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: start)
        _ = director.follow(fen: afterE4, ply: 1, last: (uci: "e2e4", fenBefore: start, byPlayer: true), at: 1)
        _ = director.rivalChose("e7e5", fen: afterE4, ply: 1, flight: 0.3, at: 2)
        _ = director.follow(fen: afterE4E5, ply: 2, last: (uci: "e7e5", fenBefore: afterE4, byPlayer: false), at: 3)
        // Undo takes back his move and yours.
        let followed = director.follow(fen: start, ply: 0, last: nil, at: 8)
        XCTAssertEqual(followed, .reset)
        XCTAssertEqual(stage.calls.last, .reset(at: 8, count: 32))
        XCTAssertEqual(stage.last, PuppetNotation.placement(fen: start))
        XCTAssertEqual(director.expected, PuppetNotation.placement(fen: start))
        XCTAssertEqual(stage.plays, 2)
    }

    func testUndoWhileHisHandIsOutPutsHisPieceBackToo() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: start)
        _ = director.follow(fen: afterE4, ply: 1, last: (uci: "e2e4", fenBefore: start, byPlayer: true), at: 1)
        _ = director.rivalChose("e7e5", fen: afterE4, ply: 1, flight: 0.3, at: 2)
        // You take your move back before his reply lands: the game is at the start again.
        XCTAssertEqual(director.follow(fen: start, ply: 0, last: nil, at: 2.4), .reset)
        XCTAssertNil(director.staged)
        XCTAssertEqual(stage.last, PuppetNotation.placement(fen: start))
        // And the game goes on from there.
        let again = director.follow(fen: afterE4, ply: 1, last: (uci: "e2e4", fenBefore: start, byPlayer: true), at: 6)
        XCTAssertEqual(again, .played(byPlayer: true, capture: false, lift: 6.8, land: 7.3))
    }

    func testTheGameEndingBeforeHisMoveLandsPutsHisPieceBack() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: afterE4)
        _ = director.rivalChose("e7e5", fen: afterE4, ply: 1, flight: 0.3, at: 10)
        // The game ends while his hand is out, still standing before his move (you resigned): his
        // move will never be played, so the table goes back to where the game is.
        XCTAssertEqual(director.follow(fen: afterE4, ply: 1, last: nil, at: 10.2), .reset)
        XCTAssertNil(director.staged)
        XCTAssertEqual(stage.calls.last, .reset(at: 10.2, count: 32))
        XCTAssertEqual(director.expected, PuppetNotation.placement(fen: afterE4))
    }

    func testARivalsMoveThatWasNeverActedIsPlayedWhenItLands() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: afterE4)
        let followed = director.follow(fen: afterE4E5, ply: 2, last: (uci: "e7e5", fenBefore: afterE4, byPlayer: false), at: 4)
        XCTAssertEqual(followed, .played(byPlayer: false, capture: false, lift: 4.8, land: 5.3))
        XCTAssertEqual(stage.calls.last, .play(side: .rival, from: "e7", to: "e5", capture: nil, rookFrom: nil, rookTo: nil, promote: nil, at: 4))
    }

    func testACaptureIsToldSoTheHallCanAnswer() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        let before = "rnbqkbnr/ppp1pppp/8/3p4/4P3/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 2"
        let after = "rnbqkbnr/ppp1pppp/8/3P4/8/8/PPPP1PPP/RNBQKBNR b KQkq - 0 2"
        director.open(fen: before)
        let followed = director.follow(fen: after, ply: 3, last: (uci: "e4d5", fenBefore: before, byPlayer: true), at: 0)
        XCTAssertEqual(followed, .played(byPlayer: true, capture: true, lift: 0.8, land: 1.3))
        XCTAssertEqual(stage.calls.last, .play(side: .player, from: "e4", to: "d5", capture: "d5", rookFrom: nil, rookTo: nil, promote: nil, at: 0))
    }

    func testCastlingAndPromotionReachTheHand() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        let before = "r3k2r/8/8/8/8/8/6p1/R3K3 b kq - 0 1"
        director.open(fen: before)
        _ = director.rivalChose("e8c8", fen: before, ply: 40, flight: 0.3, at: 0)
        XCTAssertEqual(stage.calls.last, .play(side: .rival, from: "e8", to: "c8", capture: nil, rookFrom: "a8", rookTo: "d8", promote: nil, at: 0))
        let castled = "2kr3r/8/8/8/8/8/6p1/R3K3 w - - 1 2"
        XCTAssertEqual(director.follow(fen: castled, ply: 41, last: (uci: "e8c8", fenBefore: before, byPlayer: false), at: 1), .same)

        let stage2 = Stage()
        let director2 = PuppetDirector(scene: stage2)
        let pawn = "4k3/8/8/8/8/8/6p1/R3K3 b - - 0 1"
        director2.open(fen: pawn)
        _ = director2.rivalChose("g2g1q", fen: pawn, ply: 60, flight: 0.3, at: 0)
        XCTAssertEqual(stage2.calls.last, .play(side: .rival, from: "g2", to: "g1", capture: nil, rookFrom: nil, rookTo: nil, promote: "Q", at: 0))
        XCTAssertEqual(director2.expected["g1"], "bQ")
    }

    /// He castles with one hand: his king first, then the rook. The big board's rook waits for that, so that
    /// each of the two comes down there as his hand sets the little one down.
    func testHisRookWaitsForHisHand() throws {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        let before = "r3k2r/pppppppp/8/8/8/8/PPPPPPPP/R3K2R b KQkq - 0 1"
        director.open(fen: before)
        XCTAssertEqual(director.rivalChose("e8g8", fen: before, ply: 9, flight: 0.45, at: 10), 10 + 1.3 - 0.45, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(director.staged).rookWait, 1.2, accuracy: 1e-9)
        let plain = PuppetDirector(scene: Stage())
        plain.open(fen: before)
        _ = plain.rivalChose("h7h5", fen: before, ply: 9, flight: 0.45, at: 10)
        XCTAssertEqual(try XCTUnwrap(plain.staged).rookWait, 0, "Any other move has one piece to set down")

        for (castles, corner, squares) in [("e8g8", "h8", 2.0), ("e8c8", "a8", 3.0)] {
            let scene = try cub(), home = scene.ij(corner)
            let real = PuppetDirector(scene: scene)
            real.open(fen: before)
            let rook = try XCTUnwrap(scene.pieces.first { $0.i == Double(home.i) && $0.j == Double(home.j) })
            _ = real.rivalChose(castles, fen: before, ply: 9, flight: 0.45, at: 1)
            let staged = try XCTUnwrap(real.staged)
            // On the table, too: as his king comes down the rook has not moved; it is in his hand until the
            // big board's comes down, and then it stands.
            let stands = staged.land + staged.rookWait
            _ = scene.frame(at: staged.land)
            XCTAssertEqual(rook.j, Double(home.j), castles)
            _ = scene.frame(at: stands - 0.1)
            XCTAssertGreaterThan(rook.lift, 0.03, castles)
            _ = scene.frame(at: stands + 0.01)
            XCTAssertEqual(rook.lift, 0, castles)
            XCTAssertEqual(abs(rook.j - Double(home.j)), squares, castles)
        }
    }

    func testAMoveThatDoesNotExplainTheGameIsNotActed() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: start)
        // The game jumped two moves at once (a saved game loaded): the pieces are put there.
        let followed = director.follow(fen: afterE4E5, ply: 2, last: (uci: "e7e5", fenBefore: afterE4, byPlayer: false), at: 3)
        XCTAssertEqual(followed, .reset)
        XCTAssertEqual(stage.plays, 0)
        XCTAssertEqual(director.expected, PuppetNotation.placement(fen: afterE4E5))
    }

    func testANewGameSetsTheTableAgain() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: afterE4E5)
        director.gameEnded(loser: .rival, at: 20)
        XCTAssertTrue(director.isOver)
        director.newGame(fen: start, at: 30)
        XCTAssertFalse(director.isOver)
        XCTAssertEqual(stage.calls.last, .reset(at: 30, count: 32))
        XCTAssertEqual(director.expected, PuppetNotation.placement(fen: start))
    }

    func testTheLoserLaysHisKingDownOnce() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: start)
        XCTAssertEqual(director.gameEnded(loser: .player, at: 12) ?? 0, 15.2, accuracy: 1e-9, "when the king is down")
        XCTAssertNil(director.gameEnded(loser: .player, at: 13))
        XCTAssertEqual(stage.calls, [.set(count: 32), .end(at: 12, loser: .player)])
        // Nothing is acted once the game is over.
        XCTAssertEqual(director.rivalChose("e7e5", fen: afterE4, ply: 1, flight: 0.3, at: 14), 14, accuracy: 1e-9)
        XCTAssertEqual(stage.plays, 0)
    }

    func testWithoutMotionThePiecesSimplyStandInTheirPlaces() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage, handsMove: false)
        director.open(fen: start)
        let followed = director.follow(fen: afterE4, ply: 1, last: (uci: "e2e4", fenBefore: start, byPlayer: true), at: 1)
        XCTAssertEqual(followed, .reset)
        XCTAssertEqual(director.rivalChose("e7e5", fen: afterE4, ply: 1, flight: 0.3, at: 2), 2, accuracy: 1e-9)
        XCTAssertEqual(director.follow(fen: afterE4E5, ply: 2, last: (uci: "e7e5", fenBefore: afterE4, byPlayer: false), at: 2), .reset)
        XCTAssertEqual(stage.calls, [.set(count: 32), .set(count: 32), .set(count: 32)])
        XCTAssertEqual(stage.last, PuppetNotation.placement(fen: afterE4E5))
        // The loser's king still goes down: whoever keeps the clock jumps ahead, so it simply lies there.
        director.gameEnded(loser: .rival, at: 3)
        XCTAssertEqual(stage.calls.last, .end(at: 3, loser: .rival))
    }

    func testSwitchingMotionOffPutsThePiecesWhereTheGameIs() {
        let stage = Stage()
        let director = PuppetDirector(scene: stage)
        director.open(fen: afterE4)
        _ = director.rivalChose("e7e5", fen: afterE4, ply: 1, flight: 0.3, at: 10)
        director.setHandsMove(false, fen: afterE4, at: 10.05)
        XCTAssertFalse(director.handsMove)
        XCTAssertNil(director.staged)
        XCTAssertEqual(stage.calls.last, .set(count: 32))
        XCTAssertEqual(stage.last, PuppetNotation.placement(fen: afterE4))
        // The move then lands on the big board alone, and the table follows it at once.
        XCTAssertEqual(director.follow(fen: afterE4E5, ply: 2, last: (uci: "e7e5", fenBefore: afterE4, byPlayer: false), at: 10.1), .reset)
        XCTAssertEqual(stage.last, PuppetNotation.placement(fen: afterE4E5))
        director.setHandsMove(true, fen: afterE4E5, at: 10.2)
        XCTAssertTrue(director.handsMove)
    }

    /// Reduce Motion is switched on when the game is long over: the king that was laid down doesn't stand up.
    func testSwitchingMotionOffLeavesTheKingLying() {
        for loser in [PuppetSide.rival, .player, nil] {
            let stage = Stage()
            let director = PuppetDirector(scene: stage)
            director.open(fen: afterE4)
            director.gameEnded(loser: loser, at: 5)
            director.setHandsMove(false, fen: afterE4, at: 60)
            XCTAssertEqual(Array(stage.calls.suffix(2)), [.set(count: 32), .end(at: 60, loser: loser)])
            // And in the next game there is nobody to lay down.
            director.newGame(fen: start, at: 70)
            director.setHandsMove(true, fen: start, at: 71)
            director.setHandsMove(false, fen: start, at: 72)
            XCTAssertEqual(stage.calls.last, .set(count: 32))
        }
    }
}
