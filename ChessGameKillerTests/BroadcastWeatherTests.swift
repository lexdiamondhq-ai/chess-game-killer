import Metal
import UIKit
import XCTest
@testable import ChessGameKiller

/// The weather behind a game played sideways: its shader and its pictures, the players' shapes it
/// stays behind, how often it may flash, and how it follows the game. Metal draws each scene with
/// its weather, and the pictures are saved to SNAPSHOT_DIR as broadcast-weather-*.png; with what
/// lies on the glass in front of it (`BroadcastGlass`), as broadcast-glass-*.png.
@MainActor
final class BroadcastWeatherTests: XCTestCase {
    private let tick = 1.0 / 30

    // MARK: What is in the app

    /// The shader is compiled on the phone, so a slip in it wouldn't stop the build.
    func testEveryScenesWeatherCanBeDrawn() {
        for hall in BroadcastHall.allCases {
            XCTAssertNoThrow(try BroadcastWeatherPainter.Kit(hall), hall.rawValue)
            XCTAssertNoThrow(try BroadcastWeatherPainter.Kit(hall, living: true), hall.rawValue)
        }
        // Three halls have a picture of their own for the living painting, where the players lean and move
        // more than in their films. Without it the scene would still be drawn, a little wrong. The Hunter's
        // horse tosses its head: behind it is the forest without it.
        XCTAssertNotNil(Bundle.main.url(forResource: "weather-hunter-sky-living", withExtension: "jpg"))
        for hall in [BroadcastHall.ashenKing, .berserker] {
            XCTAssertNotNil(Bundle.main.url(forResource: "weather-\(hall.rawValue)-ours-living", withExtension: "png"), hall.rawValue)
        }
    }

    func testThePlayersShapesAreThereForEveryFilm() throws {
        for hall in BroadcastHall.allCases {
            let shapes = try XCTUnwrap(BroadcastShapes(hall: hall), hall.rawValue)
            for clip in BroadcastScript.clips(in: hall) {
                // While the storm comes down on the King he sits still: his shape at rest will do.
                if clip.ownsSky, !clip.holds { continue }
                let film = try XCTUnwrap(shapes.films[clip.shapes], clip.resource)
                XCTAssertLessThanOrEqual(abs(film.frames - clip.frames), 1, clip.resource)
                XCTAssertEqual(film.keys.first, 0, clip.resource)
                XCTAssertEqual(film.keys.last, film.frames - 1, clip.resource)
            }
        }
    }

    // MARK: Behind the players

    func testThePlayersSitWhereTheStillHasThem() throws {
        for hall in BroadcastHall.allCases {
            let shapes = try XCTUnwrap(BroadcastShapes(hall: hall), hall.rawValue)
            var laid = shapes.rest
            // Before any film shows: exactly as in the still.
            shapes.lay(BroadcastWeather.Films(hall: hall, knight: [], there: 1, rival: []).players, into: &laid)
            XCTAssertEqual(laid, shapes.rest, hall.rawValue)
            // Every film starts from the still, so its first shape is the still's, but for a hair.
            let calm = BroadcastWeather.Films(hall: hall, knight: [film(.knight("think", in: hall), at: 0)], there: 1,
                                              rival: [film(BroadcastScript.opening(.king, in: hall), at: 0)])
            shapes.lay(calm.players, into: &laid)
            let off = zip(laid, shapes.rest).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
            XCTAssertLessThan(Double(off) / Double(laid.count), 5, hall.rawValue)
        }
    }

    /// The rival's ending holds both players, and your challenger's own film stands aside for it.
    func testYourChallengerIsNotDrawnTwiceInAnEnding() throws {
        let shapes = try XCTUnwrap(BroadcastShapes(hall: .berserker))
        var laid = shapes.rest
        let ending = [film(.king("lose", in: .berserker), at: 3)]
        shapes.lay(BroadcastWeather.Films(hall: .berserker, knight: [], there: 0, rival: ending).players, into: &laid)
        let alone = laid
        shapes.lay(BroadcastWeather.Films(hall: .berserker, knight: [film(.knight("think", in: .berserker), at: 1)], there: 0,
                                          rival: ending).players, into: &laid)
        XCTAssertEqual(laid, alone)
        XCTAssertGreaterThan(alone.enumerated().filter { $0.offset % BroadcastShapes.width < 140 && $0.element > 200 }.count, 500,
                             "The ending's film has him too")
    }

    /// What lands on the glass in front of the scene asks where the players are one place at a time
    /// (`standing`): it is told what the weather's own picture of them holds (`lay`).
    func testThePlayersAreTheSameAskedPlaceByPlace() throws {
        let screen = CGSize(width: 874, height: 402)
        let onScreen = BroadcastLayout(size: screen).sceneFrame
        for hall in BroadcastHall.allCases {
            let shapes = try XCTUnwrap(BroadcastShapes(hall: hall), hall.rawValue)
            // Both in the middle of a film, the rival's fading into his next; and before any film shows.
            let leaning = [BroadcastWeather.Film(clip: .king("lean", in: hall), seconds: 2.57, share: 0.7),
                           BroadcastWeather.Film(clip: .king("nod", in: hall), seconds: 0.1, share: 0.3)]
            let moving = BroadcastWeather.Films(hall: hall, knight: [film(.knight("lean", in: hall), at: 1.68)], there: 1, rival: leaning)
            let still = BroadcastWeather.Films(hall: hall, knight: [], there: 1, rival: [])
            for players in [moving.players, still.players] {
                var laid = shapes.rest
                shapes.lay(players, into: &laid)
                let standing = shapes.standing(players)
                var worst: Float = 0, his = 0
                for y in 0..<BroadcastShapes.height {
                    for x in 0..<BroadcastShapes.width {
                        let there = laid[y * BroadcastShapes.width + x]
                        worst = max(worst, abs(standing.cover(x: x, y: y) - Float(there)))
                        if there >= 128 { his += 1 }
                    }
                }
                XCTAssertLessThanOrEqual(worst, 0.51, hall.rawValue)
                XCTAssertGreaterThan(his, 2_000, "\(hall): the players are there")
            }
            // At rest your challenger's face is behind the glass where the still has it, and a corner
            // of the sky is nobody's.
            let resting = shapes.standing(still.players)
            let face = try XCTUnwrap(BroadcastGlass.Pane(size: screen, film: onScreen, hall: hall).faces.first, hall.rawValue)
            XCTAssertTrue(resting.isBehind(CGRect(x: face.at.x - 4, y: face.at.y - 4, width: 8, height: 8), film: onScreen), hall.rawValue)
            XCTAssertFalse(resting.isBehind(CGRect(x: 2, y: 2, width: 12, height: 12), film: onScreen), hall.rawValue)
            XCTAssertFalse(resting.isBehind(CGRect(x: -40, y: -40, width: 30, height: 30), film: onScreen), "\(hall): off the film")
        }
    }

    /// What lands on the glass keeps off wherever a player comes while the game goes on
    /// (`BroadcastShapes.reach`, packed by scripts/broadcast/weather/pack.py): where the two sit in
    /// the still, and where every film has them but an ending, in which one rises or falls.
    func testTheReachHoldsThePlayersInEveryFilmButAnEnding() throws {
        let edge = UInt8(BroadcastShapes.edge)
        for hall in BroadcastHall.allCases {
            let shapes = try XCTUnwrap(BroadcastShapes(hall: hall), hall.rawValue)
            XCTAssertEqual(shapes.reach.count, shapes.rest.count, hall.rawValue)
            XCTAssertTrue(zip(shapes.reach, shapes.rest).allSatisfy { $0 >= $1 }, "\(hall): where they sit in the still is in it")
            let theirs = shapes.reach.filter { $0 >= edge }.count
            XCTAssertGreaterThan(theirs, shapes.rest.filter { $0 >= edge }.count + 500, "\(hall): they move")
            XCTAssertLessThan(Double(theirs) / Double(shapes.reach.count), 0.65, "\(hall): and they leave room")
            var laid = shapes.rest
            /// How many of a film's pixels at one of its pictures have a player where the reach has none.
            func outside(_ clip: BroadcastClip, picture: Int) -> Int {
                let showing = [BroadcastWeather.Film(clip: clip, seconds: Double(picture) / 24, share: 1)]
                let films = clip.figure == .knight ? BroadcastWeather.Films(hall: hall, knight: showing, there: 1, rival: [])
                                                   : BroadcastWeather.Films(hall: hall, knight: [], there: 1, rival: showing)
                shapes.lay(films.players, into: &laid)
                return laid.withUnsafeBufferPointer { laid in
                    shapes.reach.withUnsafeBufferPointer { reach in
                        laid.indices.reduce(0) { $0 + (laid[$1] >= edge && reach[$1] < edge ? 1 : 0) }
                    }
                }
            }
            var looked = 0
            for clip in BroadcastScript.clips(in: hall) where !clip.holds {
                guard let film = shapes.films[clip.shapes], !film.keys.isEmpty else { continue }
                // Three of the pictures it was traced at: a third in, two thirds in, and its last.
                for picture in Set([film.keys.count / 3, 2 * film.keys.count / 3, film.keys.count - 1].map { film.keys[$0] }) {
                    XCTAssertEqual(outside(clip, picture: picture), 0, "\(clip.resource) at \(picture)")
                    looked += 1
                }
            }
            XCTAssertGreaterThan(looked, 40, "\(hall): its films were looked at")
        }
        // An ending is not in it: the Berserker throws up his arms when he has won.
        let shapes = try XCTUnwrap(BroadcastShapes(hall: .berserker))
        var laid = shapes.rest
        shapes.lay(BroadcastWeather.Films(hall: .berserker, knight: [], there: 0, rival: [film(.king("win", in: .berserker), at: 3)]).players,
                   into: &laid)
        XCTAssertGreaterThan(zip(laid, shapes.reach).filter { $0 >= edge && $1 < edge }.count, 300)
    }

    /// So while a game goes on, nothing that lies on the glass is wiped off again by a player: here
    /// both go through every film they have but the endings, and the glass is on a phone on its side.
    /// Where the most moves: the Hunter's horse tosses its head, the Berserker's bull stamps.
    func testNoPlayerWipesTheGlassWhileTheGameGoesOn() throws {
        let screen = CGSize(width: 874, height: 402)
        for hall in [BroadcastHall.hunter, .berserker] {
            let shapes = try XCTUnwrap(BroadcastShapes(hall: hall), hall.rawValue)
            let layout = BroadcastLayout(size: screen, hall: hall)
            let board = layout.boardFrame(aspect: 1.25)
            let clear = [board, BroadcastLayout.words(under: board), CGRect(x: 20, y: 333, width: 283, height: 61)]
            let clips = BroadcastScript.clips(in: hall).filter { !$0.holds }
            let rival = clips.filter { $0.figure == .king }, knight = clips.filter { $0.figure == .knight }
            var wet = BroadcastGlass(hall: hall, seed: 4)
            var landed = Set<Double>(), wiped: String?
            for (turn, his) in rival.enumerated() where wiped == nil {
                let yours = knight[turn % knight.count]
                for step in 0..<Int(Double(his.frames) / 24 / tick) where wiped == nil {
                    let seconds = Double(step) * tick
                    let films = BroadcastWeather.Films(hall: hall, knight: [film(yours, at: min(seconds, Double(yours.frames - 1) / 24))],
                                                       there: 1, rival: [film(his, at: seconds)])
                    wet.step(tick, on: BroadcastGlass.Pane(size: screen, film: layout.sceneFrame, hall: hall, clear: clear,
                                                           players: shapes.standing(films.players)))
                    landed.formUnion(wet.drops.map(\.born))
                    if let one = wet.drops.first(where: { $0.wiped != nil }) {
                        wiped = "\(one.kind) at \(one.at) during \(his.resource) at \(seconds) s and \(yours.resource)"
                    }
                }
            }
            XCTAssertNil(wiped, "\(hall): \(wiped ?? "")")
            XCTAssertGreaterThan(landed.count, 25, "\(hall): things do land round them")
        }
    }

    /// A scene's file from before there was a reach in it: the players at rest stand in for it.
    func testAFileWithoutAReachHasThePlayersAtRest() throws {
        let rest = [UInt8](repeating: 0, count: BroadcastShapes.width * BroadcastShapes.height)
        let packed = try (Data(rest) as NSData).compressed(using: .zlib) as Data
        let table = Data(#"{"rows":100,"films":[],"masks":[{"name":"rest","width":320,"height":180,"at":0,"bytes":[\#(packed.count)]}]}"#.utf8)
        let length = Data((0..<4).map { UInt8(table.count >> (8 * $0) & 0xFF) })
        let shapes = try XCTUnwrap(BroadcastShapes(length + table + packed))
        XCTAssertEqual(shapes.reach, shapes.rest)
        let film = CGRect(x: 0, y: 0, width: 320, height: 180)
        XCTAssertFalse(shapes.standing([]).comesBehind(CGRect(x: 10, y: 10, width: 40, height: 40), film: film))
    }

    // MARK: Flashes

    /// Never more than three flashes in a second, the most that is safe for everyone's eyes, however
    /// fast the pieces fall.
    func testTheSkyNeverFlashesMoreThanThreeTimesInASecond() {
        // Over the living painting the King has a big strike of ours, too; the other halls' are the same.
        for (hall, living) in BroadcastHall.allCases.map({ ($0, false) }) + [(.ashenKing, true)] {
            for apart in [nil, 6.1, 2.9, 0.7] as [Double?] {
                let rises = flashes(over: hall, seconds: 150, captures: apart, living: living)
                let worst = rises.map { first in rises.filter { $0 >= first && $0 < first + 1 }.count }.max() ?? 0
                XCTAssertLessThanOrEqual(worst, 3, "\(hall), a piece every \(apart ?? 0) s")
            }
        }
    }

    func testLightningStrikesEveryFewSecondsInAStorm() {
        // A strike flickers, so each is one or two flashes.
        for (hall, few, many) in [(BroadcastHall.berserker, 9, 42), (.ashenKing, 9, 42), (.lionheart, 5, 24)] {
            let count = flashes(over: hall, seconds: 60, captures: nil).count
            XCTAssertTrue((few...many).contains(count), "\(hall): \(count) flashes in a minute")
        }
        for hall in [BroadcastHall.hunter, .cub, .apprentice] {
            XCTAssertEqual(flashes(over: hall, seconds: 60, captures: 5).count, 0, "\(hall) has no lightning")
        }
    }

    /// iOS's Dim Flashing Lights: the storm stays, without its lightning.
    func testDimFlashingLightsTakesTheLightningAway() {
        for hall in BroadcastHall.allCases {
            XCTAssertEqual(flashes(over: hall, seconds: 60, captures: 6, dimmed: true), [], hall.rawValue)
            var weather = BroadcastWeather(hall: hall)
            weather.flashes = false
            weather.step(tick)
            XCTAssertFalse(weather.flying.isEmpty, hall.rawValue)
            XCTAssertEqual(weather.now(part: whole)[10].z, 0, "No far light in the clouds either: \(hall)")
        }
    }

    /// A fire that burns behind the table keeps its sparks behind the hands that reach over it.
    /// The torches on the walls, the stove and the brazier in front of the King's throne are not in their way.
    func testAFireBehindTheTableKeepsItsSparksBehindTheHands() {
        let before = BroadcastWeather.Kind.spark.rawValue, behind = BroadcastWeather.Kind.sparkBehind.rawValue
        for hall in BroadcastHall.allCases {
            for sparks in hall.flying(hard: 1, gust: 1) where [before, behind].contains(sparks.how.x) {
                let middle = sparks.from.x + sparks.from.z / 2
                let atTheTable = (560...1240).contains(middle) && sparks.from.y > 560
                XCTAssertEqual(sparks.how.x, atTheTable ? behind : before, "\(hall.rawValue): the fire at \(middle)")
            }
        }
    }

    // MARK: Following the game

    func testTheStormAnswersWhenYouTakeAPiece() {
        for (hall, living) in BroadcastHall.allCases.flatMap({ [($0, false), ($0, true)] }) {
            var weather = BroadcastWeather(hall: hall)
            weather.living = living
            run(&weather, 1)
            XCTAssertEqual(weather.gust, 0)
            weather.pieceFell(strikes: true)
            run(&weather, 0.2)
            let big = weather.now(part: whole)
            let bolts = [big[2].x, big[6].x].filter { $0 > 0.5 }.count
            XCTAssertEqual(bolts, hall.bigStrikes(living: living).count, "\(hall): his big strike")
            run(&weather, 0.8)
            XCTAssertEqual(weather.gust, 1, accuracy: 0.001, "\(hall): the wind has risen")
            XCTAssertGreaterThan(weather.flying.reduce(0) { $0 + $1.count }, BroadcastWeather(hall: hall).flying.reduce(0) { $0 + $1.count },
                                 "\(hall): more flies in the air")
            run(&weather, 7)
            XCTAssertEqual(weather.gust, 0, accuracy: 0.001, "\(hall): and it is calm again")
        }
        // Taking again soon doesn't still the wind first, or whatever waves in it would jump.
        for apart in [0.7, 2, 4, 5.5] {
            var weather = BroadcastWeather(hall: .cub), last = 0.0
            for i in 0..<Int(12 / tick) {
                if [1, 1 + apart, 1 + 2 * apart].contains(where: { Int($0 / tick) == i }) { weather.pieceFell(strikes: false) }
                weather.step(tick)
                XCTAssertGreaterThan(weather.gust, last - 0.02, "The wind drops at once, \(Double(i) * tick) s, taking every \(apart) s")
                last = weather.gust
            }
        }
        XCTAssertEqual(BroadcastHall.berserker.bigStrikes(living: false).count, 2)
        XCTAssertEqual(BroadcastHall.ashenKing.bigStrikes(living: false).count, 0, "The King's own films bring the storm down on him")
        XCTAssertEqual(BroadcastHall.ashenKing.bigStrikes(living: true).count, 2, "A living painting has no films that could")
    }

    /// A film whose own sky moves keeps it. Once an ending has played out, the weather is back.
    func testTheWeatherLeavesTheSkyToAFilmThatMovesIt() {
        func ours(_ rival: BroadcastClip, at seconds: Double) -> (left: Double, right: Double) {
            BroadcastWeather.Films(hall: rival.hall, knight: [film(.knight("think", in: rival.hall), at: 1)], there: 1,
                                   rival: [film(rival, at: seconds)]).ours
        }
        XCTAssertEqual(ours(.king("think", in: .berserker), at: 1).right, 1)
        XCTAssertEqual(ours(.king("bull", in: .berserker), at: 1).right, 1)
        XCTAssertEqual(ours(.king("lean", in: .berserker), at: 1).right, 0)
        XCTAssertEqual(ours(.king("lean", in: .berserker), at: 1).left, 1, "Your challenger's side goes on")
        XCTAssertEqual(ours(.king("loss-queen"), at: 1).left, 0, "The King's film is the whole picture")
        let won = BroadcastClip.king("lose", in: .berserker)
        XCTAssertEqual(ours(won, at: 2).right, 0)
        XCTAssertEqual(ours(won, at: Double(won.frames) / 24).right, 1)
        // And no lightning of ours over a film that has its own.
        var weather = BroadcastWeather(hall: .ashenKing)
        let storm = BroadcastWeather.Films(hall: .ashenKing, knight: [], there: 1, rival: [film(.king("loss-queen"), at: 1)])
        var brightest: Float = 0
        for i in 0..<600 {
            weather.step(tick, films: storm)
            if i > 60 { brightest = max(brightest, weather.now(part: whole)[2].x) }
        }
        XCTAssertEqual(brightest, 0)
    }

    /// Over a living painting the sky is the King's dragons' own: they never hang still there, and
    /// nothing about them jumps. Over his films, which have them as they are painted, they don't lean.
    func testTheDragonsRoamOverALivingPainting() {
        var weather = BroadcastWeather(hall: .ashenKing)
        weather.living = true
        weather.step(1.0 / 60)
        var last = weather.now(part: whole), still = [0, 0]
        for i in 1..<3600 {
            if i == 1500 { weather.pieceFell(strikes: false) }
            weather.step(1.0 / 60)
            let now = weather.now(part: whole)
            for (dragon, line) in [13, 14].enumerated() {
                let (was, here) = (last[line], now[line])
                // After 102 pictures its flight comes round.
                let on = (here.x - was.x + 102).truncatingRemainder(dividingBy: 102)
                still[dragon] = on == 0 ? still[dragon] + 1 : 0
                guard (0..<102).contains(here.x), on < 1.01, still[dragon] < 6 else {
                    return XCTFail("Dragon \(dragon + 1) at \(Double(i) / 60) s: picture \(was.x), then \(here.x)")
                }
                guard abs(here.y - was.y) < 1, abs(here.z - was.z) < 1, abs(here.y) < 70, abs(here.z) < 30 else {
                    return XCTFail("Dragon \(dragon + 1) at \(Double(i) / 60) s: from \(was) to \(here)")
                }
            }
            last = now
        }
        XCTAssertNotEqual(last[16].x, 0)
        XCTAssertEqual(BroadcastWeather(hall: .ashenKing).now(part: whole)[16], .zero)
    }

    /// Breath leaves a mouth only in the calm film, where the mouth is where it was drawn.
    func testBreathInTheCold() {
        func breaths(_ rival: BroadcastClip) -> Int {
            var weather = BroadcastWeather(hall: .hunter)
            var seen = Set<Int>()
            for i in 0..<300 {
                let at = Double(i) * tick
                weather.step(tick, films: BroadcastWeather.Films(hall: .hunter, knight: [], there: 1, rival: [film(rival, at: at)]))
                let now = weather.now(part: whole)[15]
                if now.y >= 0 { seen.insert(1) }
                if now.z >= 0 { seen.insert(2) }
            }
            return seen.count
        }
        XCTAssertEqual(breaths(.king("think", in: .hunter)), 2, "The Hunter's and his horse's")
        XCTAssertEqual(breaths(.king("strike", in: .hunter)), 0)
    }

    // MARK: On the screen

    func testThePainterDrawsAndWaits() throws {
        let painter = BroadcastWeatherPainter(kit: try BroadcastWeatherPainter.Kit(.berserker), flashes: true) { BroadcastWeather.Films() }
        defer { painter.stop() }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 874, height: 402)
        for surface in [painter.glow, painter.air] {
            surface.frame = window.bounds
            window.addSubview(surface)
        }
        window.isHidden = false
        defer { window.isHidden = true }
        let start = painter.weather.time
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        XCTAssertGreaterThan(painter.weather.time, start + 0.3)
        XCTAssertEqual(painter.glow.metal.drawableSize, CGSize(width: 437, height: 201), "The light is soft, so it is drawn small")
        painter.isPaused = true
        let stopped = painter.weather.time
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        XCTAssertEqual(painter.weather.time, stopped, "It waits while the app is away")
    }

    /// Each scene's still with its weather over it, as Metal draws it: in the calm, and just after you
    /// took a piece.
    func testPicturesOfTheWeather() throws {
        for hall in BroadcastHall.allCases {
            let kit = try BroadcastWeatherPainter.Kit(hall)
            let still = try XCTUnwrap(BroadcastStage.still(for: hall)?.cgImage)
            let plate = try pixels(of: still)
            var weather = BroadcastWeather(hall: hall)
            run(&weather, 2.3)
            let calm = try picture(of: weather, by: kit, over: plate)
            try save(calm, "broadcast-weather-\(hall.rawValue)-calm")
            run(&weather, 4)
            weather.pieceFell(strikes: true)
            run(&weather, 0.16)
            let struck = try picture(of: weather, by: kit, over: plate)
            try save(struck, "broadcast-weather-\(hall.rawValue)-struck")
            // It moves, and it isn't a blank or a white picture.
            XCTAssertGreaterThan(difference(calm, plate), 0.4, "\(hall): something is drawn")
            XCTAssertGreaterThan(difference(calm, struck), 0.4, "\(hall): and it moves")
            XCTAssertLessThan(difference(calm, plate), 40, "\(hall): the scene is still there")
        }
    }

    /// What lies on the glass in front of each scene (`BroadcastGlass`), as Metal draws it: a little,
    /// round the board and never on it.
    func testPicturesOfTheGlass() throws {
        // The whole film on a screen as wide as a phone's, with the standing board where a phone has it.
        let screen = CGSize(width: 874, height: 874 * 9 / 16)
        let board = CGRect(x: 267, y: 17, width: 290, height: 232)
        // A pixel of the picture for each point of that screen.
        let scale = CGFloat(Self.width) / screen.width
        for hall in BroadcastHall.allCases {
            let kit = try BroadcastWeatherPainter.Kit(hall)
            let still = try XCTUnwrap(BroadcastStage.still(for: hall)?.cgImage)
            let plate = try pixels(of: still)
            var weather = BroadcastWeather(hall: hall)
            run(&weather, 2.3)
            let pane = BroadcastGlass.Pane(size: screen, film: CGRect(origin: .zero, size: screen), hall: hall, clear: [board])
            var glass = BroadcastGlass(hall: hall, seed: 5)
            // Until a few lie there plainly.
            var plain = 0
            for _ in 0..<900 where plain < 4 {
                glass.step(tick, on: pane)
                plain = glass.drops.filter { $0.strength(at: glass.time) > 0.85 }.count
            }
            XCTAssertEqual(plain, 4, "\(hall): a few lie there")
            let dry = try picture(of: weather, by: kit, over: plate)
            let wet = try picture(of: weather, glass: glass.lines(part: whole), by: kit, over: plate)
            try save(wet, "broadcast-glass-\(hall.rawValue)")
            var changed = 0, onBoard = 0
            for y in 0..<Self.height {
                for x in 0..<Self.width {
                    let i = (y * Self.width + x) * 4
                    let apart = max(abs(Int(wet[i]) - Int(dry[i])), abs(Int(wet[i + 1]) - Int(dry[i + 1])), abs(Int(wet[i + 2]) - Int(dry[i + 2])))
                    guard apart > 6 else { continue }
                    changed += 1
                    if board.contains(CGPoint(x: CGFloat(x) / scale, y: CGFloat(y) / scale)) { onBoard += 1 }
                }
            }
            XCTAssertGreaterThan(changed, 20, "\(hall): something lies on the glass")
            XCTAssertLessThan(changed, Self.width * Self.height / 25, "\(hall): and only a little")
            XCTAssertEqual(onBoard, 0, "\(hall): nothing on the board")
        }
    }

    // MARK: Help

    private let whole: SIMD4<Float> = [0, 0, 1920, 1080]
    private static let width = 960
    private static let height = 540

    private func film(_ clip: BroadcastClip, at seconds: Double) -> BroadcastWeather.Film {
        BroadcastWeather.Film(clip: clip, seconds: seconds, share: 1)
    }

    private func run(_ weather: inout BroadcastWeather, _ seconds: Double) {
        for _ in 0..<Int((seconds / tick).rounded()) { weather.step(tick) }
    }

    /// When the light over a scene jumped up, as an eye would see it.
    private func flashes(over hall: BroadcastHall, seconds: Double, captures apart: Double?, dimmed: Bool = false,
                         living: Bool = false) -> [Double] {
        var weather = BroadcastWeather(hall: hall)
        weather.flashes = !dimmed
        weather.living = living
        var rises: [Double] = [], last: Float = 0, now = 0.0, next = 3.0
        while now < seconds {
            weather.step(tick)
            now += tick
            if let apart, now >= next {
                weather.pieceFell(strikes: true)
                next += apart
            }
            let lines = weather.now(part: whole)
            let light = max(lines[2].x, lines[6].x)
            if light - last > 0.1 { rises.append(now) }
            last = light
        }
        return rises
    }

    /// A picture's numbers, four bytes to a pixel, `width` by `height`.
    private func pixels(of image: CGImage) throws -> [UInt8] {
        var out = [UInt8](repeating: 0, count: Self.width * Self.height * 4)
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        try out.withUnsafeMutableBytes { raw in
            let context = try XCTUnwrap(CGContext(data: raw.baseAddress, width: Self.width, height: Self.height, bitsPerComponent: 8,
                                                  bytesPerRow: Self.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: Self.width, height: Self.height))
        }
        return out
    }

    /// Draws the weather as the painter does, with what lies on the glass in front of it, and lays
    /// it over the still as the screen does.
    private func picture(of weather: BroadcastWeather, glass: [SIMD4<Float>] = [], by kit: BroadcastWeatherPainter.Kit,
                         over plate: [UInt8]) throws -> [UInt8] {
        let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Self.width, height: Self.height, mipmapped: false)
        plan.usage = [.renderTarget, .shaderRead]
        plan.storageMode = .shared
        let air = try XCTUnwrap(kit.device.makeTexture(descriptor: plan)), glow = try XCTUnwrap(kit.device.makeTexture(descriptor: plan))
        let commands = try XCTUnwrap(kit.queue.makeCommandBuffer())
        kit.show(kit.shapes.rest, on: 0)
        kit.draw(weather, glass: glass, part: whole, shown: 1, who: 0, air: air, glow: glow, with: commands)
        commands.commit()
        commands.waitUntilCompleted()
        XCTAssertNil(commands.error)
        func bytes(_ texture: MTLTexture) -> [UInt8] {
            var out = [UInt8](repeating: 0, count: plate.count)
            texture.getBytes(&out, bytesPerRow: Self.width * 4, from: MTLRegionMake2D(0, 0, Self.width, Self.height), mipmapLevel: 0)
            return out
        }
        let light = bytes(glow), over = bytes(air)
        var out = plate
        for i in stride(from: 0, to: out.count, by: 4) {
            let lit = Float(light[i + 3]) / 255, left = 1 - Float(over[i + 3]) / 255
            for channel in 0..<3 {
                let film = Float(plate[i + channel])
                // A color dodge with half a gray.
                let glowing = film * (1 - lit) + min(255, film * 2) * lit
                // Metal keeps blue first.
                out[i + channel] = UInt8(min(255, glowing * left + Float(over[i + 2 - channel])))
            }
        }
        return out
    }

    /// How far two pictures are apart, on average, in 256 steps.
    private func difference(_ a: [UInt8], _ b: [UInt8]) -> Double {
        var sum = 0
        for i in stride(from: 1, to: a.count, by: 4) { sum += abs(Int(a[i]) - Int(b[i])) }
        return Double(sum) / Double(a.count / 4)
    }

    private func save(_ pixels: [UInt8], _ name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let data = try XCTUnwrap(CGDataProvider(data: Data(pixels) as CFData))
        let image = try XCTUnwrap(CGImage(width: Self.width, height: Self.height, bitsPerComponent: 8, bitsPerPixel: 32,
                                          bytesPerRow: Self.width * 4, space: space,
                                          bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                          provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try XCTUnwrap(UIImage(cgImage: image).pngData()).write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }
}
