import XCTest
@testable import ChessGameKiller

/// The little films in which the two show what they feel when a game is over: which of a film's pictures
/// are kept ready (`PuppetReel`), and that a film which is late, or can't be read, never leaves an empty
/// seat (`PuppetProjector`). The real films are read in `PuppetFilmTests`.
final class PuppetReelTests: XCTestCase {
    // MARK: The pictures kept ready

    /// Does what the film's desk does, until there is nothing left to do. Returns the pictures it read and let go.
    @discardableResult
    private func readOn(_ reel: inout PuppetReel, file: StaticString = #filePath, line: UInt = #line) -> (read: [Int], passed: [Int], rewound: Int) {
        var done = (read: [Int](), passed: [Int](), rewound: 0)
        for _ in 0..<1_000 {
            switch reel.step() {
            case .rest: return done
            case .rewind:
                reel.rewind()
                done.rewound += 1
            case .pass:
                done.passed.append(reel.next)
                reel.passed()
            case let .read(place):
                done.read.append(reel.next)
                reel.filled(place)
            }
        }
        XCTFail("It never comes to rest", file: file, line: line)
        return done
    }

    /// Read in time, every picture is there at its own moment, and three after it.
    func testEveryPictureIsThereInTime() {
        var reel = PuppetReel(pictures: 30)
        XCTAssertNil(reel.place(for: 29), "nothing is read before it is asked for")
        for picture in 0..<30 {
            reel.want(picture)
            let done = readOn(&reel)
            XCTAssertEqual(done.read, picture == 0 ? [0, 1, 2, 3] : picture + 3 < 30 ? [picture + 3] : [], "\(picture)")
            XCTAssertTrue(done.passed.isEmpty && done.rewound == 0, "\(picture)")
            for ahead in 0...3 where picture + ahead < 30 {
                XCTAssertNotNil(reel.place(for: picture + ahead))
                XCTAssertNotEqual(reel.place(for: picture + ahead), reel.place(for: picture + ahead - 1), "\(picture + ahead) has a place of its own")
            }
            XCTAssertEqual(reel.isRead, picture + 3 >= 29)
        }
        // The last one stays, and the others' places are not needed any more.
        let last = reel.place(for: 29)
        XCTAssertEqual(last, reel.place(for: 1_000))
        XCTAssertEqual(Set(reel.spare + [last!]), Set(0..<PuppetReel.places))
        reel.want(1_000)
        XCTAssertEqual(reel.step(), .rest)
    }

    /// Two pictures of the painting may still be on their way when the third is worked out. What they show is
    /// not written over, however the phone's work happens to fall.
    func testAPictureInUseIsNeverWrittenOver() {
        var numbers = SystemRandomNumberGenerator.seeded(7)
        for round in 0..<60 {
            var reel = PuppetReel(pictures: 40)
            var held = [Int: Int](), wanted = 0
            var inUse: [Int] = []       // the places of the painting's pictures that are under way
            for _ in 0..<400 {
                switch Int.random(in: 0..<4, using: &numbers) {
                case 0:
                    wanted = min(39, wanted + Int.random(in: 0...(round % 3 == 0 ? 12 : 1), using: &numbers))
                    reel.want(wanted)
                case 1:
                    if inUse.count < 2, let place = reel.place(for: wanted) ?? reel.placeAfter(wanted) {
                        reel.took(place)
                        inUse.append(place)
                    }
                case 2:
                    if !inUse.isEmpty { reel.gaveBack(inUse.removeFirst()) }
                default:
                    let shown = reel.place(for: wanted)
                    switch reel.step() {
                    case .rest: break
                    case .rewind: XCTFail("The painting never goes back")
                    case .pass: reel.passed()
                    case let .read(place):
                        XCTAssertFalse(inUse.contains(place), "a picture that is being painted")
                        XCTAssertNotEqual(place, shown, "the picture that is up")
                        held[place] = reel.next
                        reel.filled(place)
                    }
                }
            }
            // And once the phone has a moment, the picture asked for is there.
            for place in inUse { reel.gaveBack(place) }
            while case let step = reel.step(), step != .rest {
                guard case let .read(place) = step else { reel.passed(); continue }
                held[place] = reel.next
                reel.filled(place)
            }
            XCTAssertEqual(reel.place(for: wanted).flatMap { held[$0] }, wanted, "round \(round)")
        }
    }

    /// A phone that reads too slowly leaves out what comes too late, but one in eight is always shown.
    func testASlowPhoneLeavesPicturesOut() {
        var reel = PuppetReel(pictures: 200)
        reel.want(0)
        readOn(&reel)
        reel.want(40)
        let done = readOn(&reel)
        // (3 was the newest one)
        XCTAssertEqual(done.read, [11, 19, 27, 35, 40, 41, 42, 43])
        XCTAssertEqual(done.read.count + done.passed.count, 40)
        XCTAssertEqual(reel.next, 44)
    }

    /// The scene opens on a game that is long over: the film's last picture is asked for at once. It is there only
    /// once it has been read; none of those before it is shown on the way.
    func testAFilmThatIsOverBeginsWithItsLastPicture() {
        var reel = PuppetReel(pictures: 90)
        reel.want(500)
        let done = readOn(&reel)
        XCTAssertEqual(done.read, [89])
        XCTAssertEqual(done.passed, Array(0..<89))
        XCTAssertTrue(reel.isRead)
    }

    /// The phone takes the reader away when the app leaves the screen. The latest picture stays up while the film
    /// is read from its beginning again.
    func testAReaderThatWasTakenAwayStartsAgain() throws {
        var reel = PuppetReel(pictures: 60)
        for picture in 0...20 {
            reel.want(picture)
            readOn(&reel)
        }
        reel.rewind()
        let shown = try XCTUnwrap(reel.place(for: 20))
        for _ in 0..<20 {
            XCTAssertEqual(reel.step(), .pass)
            reel.passed()
            XCTAssertEqual(reel.place(for: 20), shown)
        }
        reel.want(21)
        XCTAssertEqual(reel.step(), .pass)      // (picture 20: it is up already)
        reel.passed()
        let done = readOn(&reel)
        XCTAssertEqual(done.read, [21, 22, 23, 24])
        XCTAssertNotNil(reel.place(for: 21))
    }

    /// A new game, and it ends as well: the same film from its beginning.
    func testAFilmThatIsSeenAgainStartsFromItsBeginning() {
        var reel = PuppetReel(pictures: 60)
        for picture in 0..<60 {
            reel.want(picture)
            readOn(&reel)
        }
        // Nobody had put it away.
        reel.want(0)
        var done = readOn(&reel)
        XCTAssertEqual(done.rewound, 1)
        XCTAssertEqual(done.read, [0, 1, 2, 3])
        // Put away in between.
        reel.clear()
        XCTAssertNil(reel.place(for: 59))
        reel.want(0)
        done = readOn(&reel)
        XCTAssertEqual(done.rewound, 0)
        XCTAssertEqual(done.read, [0, 1, 2, 3])
    }

    /// A film may end a picture or two before its kit says. Then that is its last, and nobody waits for more.
    func testAFilmThatIsShorterThanItsKitSays() {
        var reel = PuppetReel(pictures: 60)
        XCTAssertFalse(reel.ended(), "there is not one picture in it")
        reel.want(57)
        while reel.next < 58 {
            if case let .read(place) = reel.step() { reel.filled(place) } else { reel.passed() }
        }
        XCTAssertTrue(reel.ended())
        XCTAssertEqual(reel.pictures, 58)
        XCTAssertTrue(reel.isRead)
        reel.want(59)
        XCTAssertEqual(reel.step(), .rest)
        XCTAssertNotNil(reel.place(for: 59))
        XCTAssertEqual(reel.spare.count, PuppetReel.places - 1)
    }

    // MARK: Whoever runs the films

    /// Stands in for a film: writes down what it is asked, and has what it is told to have.
    private final class Strip: PuppetFilming {
        var asked: [Int] = []
        var closed = 0
        /// The pictures from 0 up to this one are there.
        var read = -1
        var failure: String?
        func want(_ picture: Int) { asked.append(picture) }
        func has(_ picture: Int) -> Bool { read >= 0 }
        func close() { closed += 1 }
    }

    /// The Cub's scene as it is in the app, his table laid, the game lost by one of the two at 10 s.
    private func scene(loser: PuppetSide) throws -> (scene: PuppetScene, from: [PuppetSide: Double]) {
        func read<Kit: Decodable>(_ type: Kit.Type, _ name: String) throws -> Kit {
            let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "json"), "\(name).json is missing")
            return try JSONDecoder().decode(type, from: Data(contentsOf: url))
        }
        let scene = PuppetScene(rig: try read(PuppetRig.self, "puppet-cub-rig"), pieces: try read(PuppetPieces.self, "puppet-cub-pieces"), playerColor: "w")
        scene.setPosition(PuppetNotation.placement(fen: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"))
        _ = PuppetSceneStage(scene).end(at: 10, loser: loser)
        return (scene, try PuppetSide.allCases.reduce(into: [:]) { $0[$1] = try XCTUnwrap(scene.feels[$1]).from })
    }

    private func films() -> [String: Strip] {
        Dictionary(uniqueKeysWithValues: ["player-lost", "player-won", "rival-lost", "rival-won"].map { ($0, Strip()) })
    }

    /// Who loses, and whether each of the two is seen in a film of all of him at a time.
    private func seen(_ scene: PuppetScene, _ side: PuppetSide, at t: Double) -> (film: Double, body: Double) {
        var alpha = (film: 0.0, body: 0.0)
        for item in scene.frame(at: t) {
            switch item {
            case let .film(name, _, _, _, a, _) where name.hasPrefix(side.rawValue): alpha.film = a
            case let .mesh(name, _, _, _, a) where name == "\(side.rawValue)-body": alpha.body = a
            default: break
            }
        }
        return alpha
    }

    /// The films are asked for as soon as the game is over, a good while before they are seen. In time, everything
    /// goes as the scene wants it.
    func testAFilmIsOpenedBeforeItIsSeen() throws {
        let (scene, from) = try scene(loser: .rival)
        let films = films()
        var projector = PuppetProjector(films)
        XCTAssertTrue(projector.isReady(scene, at: 10, host: 500, opens: false, isCalm: false))
        XCTAssertEqual(films["rival-lost"]!.asked, [0])
        XCTAssertEqual(films["player-won"]!.asked, [0])
        XCTAssertTrue(films["rival-won"]!.asked.isEmpty && films["player-lost"]!.asked.isEmpty)
        XCTAssertGreaterThan(from[.rival]!, 11, "there is time to open it")
        XCTAssertEqual(projector.fates, [.rival: .due, .player: .due])
        for film in films.values { film.read = 3 }
        for step in 1...600 {
            let t = 10 + Double(step) / 60
            XCTAssertTrue(projector.isReady(scene, at: t, host: 490 + t, opens: false, isCalm: false))
        }
        XCTAssertEqual(scene.feels[.rival]?.from, from[.rival])
        XCTAssertEqual(scene.feels[.player]?.from, from[.player])
        XCTAssertEqual(projector.fates, [.rival: .shows(late: 0), .player: .shows(late: 0)])
        for name in ["rival-lost", "player-won"] {
            let asked = films[name]!.asked
            XCTAssertTrue(zip(asked, asked.dropFirst()).allSatisfy { $1 == $0 || $1 == $0 + 1 }, "\(name): each picture is asked for in its turn")
            XCTAssertGreaterThan(asked.last ?? 0, 60)
            XCTAssertEqual(films[name]!.closed, 0, "the last one stays up")
        }
    }

    /// One that is not there yet begins later. Until then he sits at the table: nobody vanishes.
    func testHeWaitsForAFilmThatIsLate() throws {
        let (scene, from) = try scene(loser: .rival)
        let films = films()
        var projector = PuppetProjector(films)
        let due = from[.rival]!
        films["player-won"]!.read = 3
        var t = 10.0
        while t < due + 1 {
            XCTAssertTrue(projector.isReady(scene, at: t, host: t, opens: false, isCalm: false))
            let rival = seen(scene, .rival, at: t)
            XCTAssertEqual(rival.film, 0, accuracy: 0.003)
            XCTAssertEqual(rival.body, 1, "\(t)")
            XCTAssertEqual(projector.fates[.rival], t < due ? .due : .late)
            t += 1.0 / 60
        }
        films["rival-lost"]!.read = 3
        let began = t
        while t < began + 1 {
            XCTAssertTrue(projector.isReady(scene, at: t, host: t, opens: false, isCalm: false))
            t += 1.0 / 60
        }
        XCTAssertEqual(try XCTUnwrap(scene.feels[.rival]).from, began, accuracy: 1.5 / 60, "it begins at its first picture")
        XCTAssertEqual(seen(scene, .rival, at: began + 0.5).film, 1, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(scene.feels[.player]).from, from[.player], "the other one never waits")
        guard case let .shows(late)? = projector.fates[.rival] else { return XCTFail("\(projector.fates)") }
        XCTAssertEqual(late, 1, accuracy: 2.5 / 60)
        XCTAssertEqual(projector.fates[.player], .shows(late: 0))
    }

    /// Where the scene opens on a game that is over, the painting comes a moment later, and he is in his film. It
    /// does not wait for ever: then he sits at the table, and shows it as soon as his film is there.
    func testThePaintingWaitsWhereHeIsToBeInItAtOnce() throws {
        var (scene, from) = try scene(loser: .player)
        var films = films()
        var projector = PuppetProjector(films)
        XCTAssertFalse(projector.isReady(scene, at: 70, host: 100, opens: true, isCalm: false))
        for film in films.values { film.read = 0 }
        XCTAssertTrue(projector.isReady(scene, at: 70, host: 100.1, opens: true, isCalm: false))
        XCTAssertEqual(scene.feels[.player]?.from, from[.player])
        XCTAssertEqual(seen(scene, .player, at: 70).film, 1, accuracy: 1e-9)
        XCTAssertEqual(films["rival-won"]!.asked, [scene.feels[.rival]!.film.pictures - 1, scene.feels[.rival]!.film.pictures - 1])

        (scene, from) = try self.scene(loser: .player)
        films = self.films()
        projector = PuppetProjector(films)
        for tenth in 0..<25 { XCTAssertFalse(projector.isReady(scene, at: 70, host: 100 + Double(tenth) / 10, opens: true, isCalm: false), "\(tenth)") }
        XCTAssertTrue(projector.isReady(scene, at: 70, host: 102.51, opens: true, isCalm: false), "it can't wait any longer")
        XCTAssertEqual(seen(scene, .player, at: 70).body, 1)
        for tenth in 1...50 { XCTAssertTrue(projector.isReady(scene, at: 70 + Double(tenth) / 10, host: 102.51 + Double(tenth) / 10, opens: false, isCalm: false)) }
        XCTAssertEqual(seen(scene, .player, at: 75).body, 1, "he still sits there")
        for film in films.values { film.read = 0 }
        XCTAssertTrue(projector.isReady(scene, at: 75.1, host: 107.61, opens: false, isCalm: false))
        XCTAssertEqual(try XCTUnwrap(scene.feels[.player]).from, 75, accuracy: 1e-9, "it begins at its first picture")
        XCTAssertEqual(films["player-lost"]!.asked.last, 6)
        XCTAssertEqual(seen(scene, .player, at: 75.5).film, 1, accuracy: 1e-9)
    }

    /// With Reduce Motion nobody moves. The painting comes a moment later, and he is as his film's last picture shows
    /// him; one whose film takes longer sits at the table, and is like that all at once when it is there.
    func testWithoutMotionHeIsSimplyThere() throws {
        for seconds in [1.0, 6] {
            let (scene, _) = try scene(loser: .rival)
            let films = films(), last = scene.feels[.rival]!.film.pictures - 1
            var projector = PuppetProjector(films)
            for step in 0..<Int(seconds * 10) {
                let t = 40 + Double(step) / 10
                let isReady = projector.isReady(scene, at: t, host: t, opens: false, isCalm: true)
                XCTAssertEqual(isReady, t >= 40 + PuppetProjector.holdUp - 1e-9, "\(t)")
                if isReady { XCTAssertEqual(seen(scene, .rival, at: t).body, 1, "\(t)") }
            }
            for film in films.values { film.read = last }
            for t in [40 + seconds, 41 + seconds] {
                XCTAssertTrue(projector.isReady(scene, at: t, host: t, opens: false, isCalm: true))
                XCTAssertEqual(seen(scene, .rival, at: t).film, 1, accuracy: 1e-9)
                XCTAssertGreaterThan(t - scene.feels[.rival]!.from, scene.feels[.rival]!.seconds, "nobody sees it begin")
            }
            XCTAssertEqual(Set(films["rival-lost"]!.asked), [last], "no other picture is asked for")
            guard case let .shows(late)? = projector.fates[.rival] else { return XCTFail("\(projector.fates)") }
            XCTAssertEqual(late, seconds, accuracy: 1e-9)
        }
    }

    /// A film that can't be read, or is not in the app: his puppet shows what he feels, as well as it can.
    func testAFilmThatCantBeReadIsDoneWithout() throws {
        let (scene, from) = try scene(loser: .rival)
        let films = films()
        films["player-won"]!.read = 3
        films["rival-lost"]!.failure = "it is broken"
        var projector = PuppetProjector(films)
        XCTAssertTrue(projector.isReady(scene, at: 10, host: 10, opens: false, isCalm: false))
        XCTAssertNil(scene.feels[.rival])
        XCTAssertNotNil(scene.feels[.player])
        XCTAssertEqual(seen(scene, .rival, at: from[.rival]! + 2).body, 1)
        XCTAssertTrue(projector.isReady(scene, at: 10.1, host: 10.1, opens: false, isCalm: false))
        XCTAssertEqual(projector.fates, [.rival: .without("it is broken"), .player: .due])

        let (other, _) = try self.scene(loser: .rival)
        projector = PuppetProjector([:])
        XCTAssertTrue(projector.isReady(other, at: 10, host: 10, opens: true, isCalm: false))
        XCTAssertTrue(other.feels.isEmpty)

        // One that breaks off in the middle stands still there: he doesn't jump back to the table.
        let (third, start) = try self.scene(loser: .rival)
        let strips = self.films()
        for film in strips.values { film.read = 3 }
        projector = PuppetProjector(strips)
        XCTAssertTrue(projector.isReady(third, at: start[.rival]! + 0.6, host: 10, opens: false, isCalm: false))
        strips["rival-lost"]!.failure = "it broke off"
        XCTAssertTrue(projector.isReady(third, at: start[.rival]! + 0.7, host: 10.1, opens: false, isCalm: false))
        XCTAssertEqual(third.feels[.rival]?.from, start[.rival])
    }

    /// He waits for a good while, and nobody likes to look at him any longer. While the game is out of sight he does not
    /// wait at all.
    func testAfterAWhileHeShowsItWithoutHisFilm() throws {
        let (scene, from) = try scene(loser: .rival)
        let films = films()
        films["player-won"]!.read = 3
        var projector = PuppetProjector(films)
        var t = 10.0, away = 0.0, gave: Double?
        while t < 60, gave == nil {
            // The app leaves the screen for a minute: the scene's clock stands still, the phone's goes on.
            if t > from[.rival]! + 1, away == 0 { away = 60 }
            XCTAssertTrue(projector.isReady(scene, at: t, host: t + 1_000 + away, opens: false, isCalm: false))
            if scene.feels[.rival] == nil { gave = t }
            t += 1.0 / 60
        }
        XCTAssertEqual(try XCTUnwrap(gave), from[.rival]! + PuppetProjector.patience, accuracy: 2.5 / 60)
        XCTAssertGreaterThan(PuppetProjector.patience, 20, "a busy phone takes its time, and all of this is for these few seconds")
        XCTAssertNotNil(scene.feels[.player])
        guard case .without? = projector.fates[.rival] else { return XCTFail("\(projector.fates)") }
    }

    /// The last move is taken back, or a new game begins: his film fades away, and only then is it put away.
    func testAFilmNobodySeesIsPutAway() throws {
        let (scene, from) = try scene(loser: .rival)
        let films = films()
        for film in films.values { film.read = 3 }
        var projector = PuppetProjector(films)
        var t = 10.0, closed: Double?
        let back = from[.rival]! + 2
        var called = false
        while t < back + 4 {
            if t >= back, !called {
                scene.resetTo(at: t, placement: PuppetNotation.placement(fen: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"))
                called = true
            }
            XCTAssertTrue(projector.isReady(scene, at: t, host: t, opens: false, isCalm: false))
            if closed == nil, films["rival-lost"]!.closed > 0 { closed = t }
            t += 1.0 / 60
        }
        XCTAssertEqual(try XCTUnwrap(closed), back + PuppetFelt.goes + PuppetProjector.lingers, accuracy: 3.0 / 60)
        XCTAssertEqual(projector.fates, [:], "the game goes on")
        XCTAssertEqual(films["rival-lost"]!.closed, 1)
        XCTAssertEqual(films["player-won"]!.closed, 1)
        XCTAssertEqual(films["player-lost"]!.closed + films["rival-won"]!.closed, 0, "it was never opened")
    }
}

/// The same row of numbers each time.
private struct SeededNumbers: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

private extension SystemRandomNumberGenerator {
    static func seeded(_ seed: UInt64) -> SeededNumbers { SeededNumbers(state: seed) }
}
