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
        }
    }

    /// Without one of its pictures a scene would still be drawn, a little wrong: a clear sky, a wall
    /// without its banner, a fire that stands still.
    func testEveryScenesPicturesAreInTheApp() throws {
        let theirs: [BroadcastHall: [String]] = [
            .ashenKing: ["sky", "extra", "fires"], .berserker: ["sky", "extra"], .lionheart: ["extra", "fires"],
            .hunter: ["sky", "fires"], .cub: ["extra"], .apprentice: ["extra"],
        ]
        XCTAssertNotNil(Bundle.main.url(forResource: "weather-bolts", withExtension: "jpg"))
        for hall in BroadcastHall.allCases {
            for part in try XCTUnwrap(theirs[hall], hall.rawValue) {
                XCTAssertNotNil(Bundle.main.url(forResource: "weather-\(hall.rawValue)-\(part)", withExtension: "jpg"), "\(hall): \(part)")
            }
            // How much of the painting is the weather's to draw: the backdrop of the three with a sky of their own.
            let shapes = try XCTUnwrap(BroadcastShapes(hall: hall), hall.rawValue)
            let ours = try XCTUnwrap(shapes.mask("ours"), hall.rawValue)
            XCTAssertEqual(ours.width * 9, ours.height * 16, hall.rawValue)
            let share = Double(ours.pixels.filter { $0 > 200 }.count) / Double(ours.pixels.count)
            XCTAssertEqual(share > 0.2, theirs[hall]?.contains("sky"), "\(hall): \(share)")
        }
    }

    // MARK: Behind the players

    /// What lands on the glass keeps off wherever a player comes while the game goes on
    /// (`BroadcastShapes.reach`, packed by scripts/broadcast/weather/pack.py).
    func testTheReachHoldsThePlayersAndLeavesRoom() throws {
        let edge = BroadcastShapes.edge
        for hall in BroadcastHall.allCases {
            let shapes = try XCTUnwrap(BroadcastShapes(hall: hall), hall.rawValue)
            XCTAssertEqual(shapes.reach.count, shapes.rest.count, hall.rawValue)
            XCTAssertTrue(zip(shapes.reach, shapes.rest).allSatisfy { $0 >= $1 }, "\(hall): where they sit in the still is in it")
            let theirs = shapes.reach.filter { $0 >= edge }.count
            XCTAssertGreaterThan(theirs, shapes.rest.filter { $0 >= edge }.count + 500, "\(hall): they move")
            XCTAssertLessThan(Double(theirs) / Double(shapes.reach.count), 0.65, "\(hall): and they leave room")
        }
    }

    /// The two make the moves themselves, so at every move an arm goes out over the table and home again:
    /// nothing may land on the glass where it is about to pass, from the shoulder to the fingertips.
    func testNothingLandsWhereAnArmWillPass() throws {
        for hall in BroadcastHall.allCases {
            let shapes = try XCTUnwrap(BroadcastShapes(hall: hall), hall.rawValue)
            let rig = try XCTUnwrap(Bundle.main.url(forResource: "puppet-\(hall.rawValue)-rig", withExtension: "json"), hall.rawValue)
            let pieces = try XCTUnwrap(Bundle.main.url(forResource: "puppet-\(hall.rawValue)-pieces", withExtension: "json"), hall.rawValue)
            let scene = PuppetScene(rig: try JSONDecoder().decode(PuppetRig.self, from: Data(contentsOf: rig)),
                                    pieces: try JSONDecoder().decode(PuppetPieces.self, from: Data(contentsOf: pieces)), playerColor: "w")
            for (side, piece, from, to) in [(PuppetSide.player, "wQ", "h1", "h8"), (.player, "wQ", "b1", "a8"), (.player, "wP", "e2", "e4"),
                                            (.rival, "bQ", "h8", "h1"), (.rival, "bQ", "b8", "a1"), (.rival, "bP", "e7", "e5")] {
                scene.setPosition([from: piece])
                let home = scene.play(at: 0, mover: side, from: from, to: to).done
                var missed: [String] = []
                for t in stride(from: 0.0, through: home, by: 0.05) {
                    let arm = scene.joints(of: side, at: t)
                    for (a, b) in [(arm.s, arm.e), (arm.e, arm.w), (arm.w, arm.t)] {
                        for f in [0.0, 0.25, 0.5, 0.75, 1.0] {
                            // The painting is 1920 by 1080.
                            let x = a.x + (b.x - a.x) * f, y = a.y + (b.y - a.y) * f
                            let column = min(BroadcastShapes.width - 1, max(0, Int(x / 1920 * Double(BroadcastShapes.width))))
                            let row = min(BroadcastShapes.height - 1, max(0, Int(y / 1080 * Double(BroadcastShapes.height))))
                            if shapes.reach[row * BroadcastShapes.width + column] < BroadcastShapes.edge { missed.append("\(Int(x)), \(Int(y)) after \(t) s") }
                        }
                    }
                }
                XCTAssertTrue(missed.isEmpty, "\(hall), \(side.rawValue) \(from) to \(to): \(missed.count) places, \(missed.first ?? "")")
            }
        }
    }

    /// The glass asks for one place at a time, in the screen's own points.
    func testNobodysPlaceIsFoundOnTheScreen() throws {
        let screen = CGSize(width: 874, height: 402)
        let scene = BroadcastLayout(size: screen).sceneFrame
        for hall in BroadcastHall.allCases {
            let shapes = try XCTUnwrap(BroadcastShapes(hall: hall), hall.rawValue)
            let faces = BroadcastGlass.Pane(size: screen, scene: scene, hall: hall).faces
            // Your challenger's face, and a corner of the sky, which is nobody's.
            let face = try XCTUnwrap(faces.first, hall.rawValue)
            XCTAssertTrue(shapes.comesBehind(CGRect(x: face.at.x - 4, y: face.at.y - 4, width: 8, height: 8), scene: scene), hall.rawValue)
            XCTAssertFalse(shapes.comesBehind(CGRect(x: 2, y: 2, width: 12, height: 12), scene: scene), hall.rawValue)
            XCTAssertFalse(shapes.comesBehind(CGRect(x: -40, y: -40, width: 30, height: 30), scene: scene), "\(hall): off the scene")
            // One place after the other, all over the screen: just what the mask holds.
            for y in stride(from: 1.0, to: 402, by: 7) {
                for x in stride(from: 1.0, to: 874, by: 7) {
                    let column = Int((x - scene.minX) / scene.width * CGFloat(BroadcastShapes.width))
                    let row = Int((y - scene.minY) / scene.height * CGFloat(BroadcastShapes.height))
                    let there = shapes.reach[row * BroadcastShapes.width + column] >= BroadcastShapes.edge
                    guard shapes.comesBehind(CGRect(x: x, y: y, width: 0.001, height: 0.001), scene: scene) == there else {
                        return XCTFail("\(hall): at \(x), \(y) there is \(there ? "somebody" : "nobody")")
                    }
                }
            }
        }
    }

    /// A scene's file without a reach in it: the players at rest stand in for it.
    func testAFileWithoutAReachHasThePlayersAtRest() throws {
        let count = BroadcastShapes.width * BroadcastShapes.height
        func file(_ masks: [(name: String, pixels: [UInt8])]) throws -> Data {
            var body = Data(), table: [String] = []
            for mask in masks {
                let packed = try (Data(mask.pixels) as NSData).compressed(using: .zlib) as Data
                table.append(#"{"name":"\#(mask.name)","width":320,"height":180,"at":\#(body.count),"bytes":[\#(packed.count)]}"#)
                body += packed
            }
            let contents = Data(#"{"masks":[\#(table.joined(separator: ","))]}"#.utf8)
            return Data((0..<4).map { UInt8(contents.count >> (8 * $0) & 0xFF) }) + contents + body
        }
        // One sits in the left half of the scene, and comes all over the upper half.
        let rest = (0..<count).map { UInt8($0 % BroadcastShapes.width < 160 ? 255 : 0) }
        let reach = (0..<count).map { UInt8($0 % BroadcastShapes.width < 160 || $0 < count / 2 ? 255 : 0) }
        let scene = CGRect(x: 0, y: 0, width: 320, height: 180), swings = CGRect(x: 200, y: 10, width: 40, height: 40)
        let old = try XCTUnwrap(BroadcastShapes(file([("rest", rest)])))
        XCTAssertEqual(old.reach, old.rest)
        XCTAssertFalse(old.comesBehind(swings, scene: scene))
        XCTAssertTrue(old.comesBehind(swings.offsetBy(dx: -60, dy: 0), scene: scene))
        let new = try XCTUnwrap(BroadcastShapes(file([("rest", rest), ("reach", reach)])))
        XCTAssertEqual(new.reach, reach)
        XCTAssertTrue(new.comesBehind(swings, scene: scene))
        XCTAssertNil(try BroadcastShapes(file([("reach", reach)])), "Nobody knows where they sit")
    }

    // MARK: Flashes

    /// Never more than three flashes in a second, the most that is safe for everyone's eyes, however
    /// fast the pieces fall.
    func testTheSkyNeverFlashesMoreThanThreeTimesInASecond() {
        for hall in BroadcastHall.allCases {
            for apart in [nil, 6.1, 2.9, 0.7] as [Double?] {
                let rises = flashes(over: hall, seconds: 150, captures: apart)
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

    /// There are only five drawings of a bolt, but none comes down twice at the same place and as large.
    func testNoTwoStrikesAreAlike() {
        for hall in [BroadcastHall.berserker, .ashenKing] {
            var weather = BroadcastWeather(hall: hall)
            var seen: [SIMD4<Float>] = [], next = 20.0
            for i in 0..<Int(180 / tick) {
                if Double(i) * tick > next {
                    weather.pieceFell()
                    next += 20
                }
                weather.step(tick)
                let lines = weather.now(part: whole)
                for (light, hangs, cell, round) in [(2, 3, 4, 5), (6, 7, 8, 9)].map({ (lines[$0.0].x, lines[$0.1], lines[$0.2], lines[$0.3]) })
                where light > 0 && !seen.contains(hangs) {
                    seen.append(hangs)
                    let right = hangs.x + abs(hangs.z) * cell.z
                    XCTAssertTrue(hangs.x < round.x && round.x < right, "\(hall): it hangs under its light")
                    XCTAssertTrue(right > 60 && hangs.x < 1860 && hangs.y < 80, "\(hall): in the sky one sees: \(hangs)")
                }
            }
            XCTAssertGreaterThan(seen.count, 35, "\(hall): every strike its own")
            let places = seen.sorted { $0.x < $1.x }
            for (a, b) in zip(places, places.dropFirst()) { XCTAssertFalse(abs(a.x - b.x) < 0.5 && abs(a.z - b.z) < 0.01, "\(hall): \(a)") }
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

    /// The stove's smoke is drawn piece by piece (`curl` in the shader). A piece too few, and a strand would
    /// end in the middle of the air; behind the sparks and the dust it is the first thing to be drawn.
    func testTheStovesSmokeIsWhole() throws {
        for hall in BroadcastHall.allCases {
            let things = hall.flying(hard: 1, gust: 1), smoke = things.filter { $0.how.x == BroadcastWeather.Kind.smoke.rawValue }
            XCTAssertEqual(smoke.count, hall == .apprentice ? 1 : 0, hall.rawValue)
            guard let smoke = smoke.first else { continue }
            XCTAssertEqual(Float(smoke.count), smoke.go.x * smoke.go.y, "All pieces of every strand")
            XCTAssertEqual(smoke.how.y, 0, "The shader finds the strand by the number, so they start at 0")
            XCTAssertEqual(things.first?.how.x, smoke.how.x, "Sparks and dust fly in front of it")
        }
    }

    // MARK: Following the game

    func testTheStormAnswersWhenYouTakeAPiece() {
        for hall in BroadcastHall.allCases {
            var weather = BroadcastWeather(hall: hall)
            run(&weather, 1)
            XCTAssertEqual(weather.gust, 0)
            weather.pieceFell()
            run(&weather, 0.2)
            let big = weather.now(part: whole)
            let bolts = [big[2].x, big[6].x].filter { $0 > 0.5 }.count
            XCTAssertEqual(bolts, hall.bigStrikes.count, "\(hall): his big strike")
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
                if [1, 1 + apart, 1 + 2 * apart].contains(where: { Int($0 / tick) == i }) { weather.pieceFell() }
                weather.step(tick)
                XCTAssertGreaterThan(weather.gust, last - 0.02, "The wind drops at once, \(Double(i) * tick) s, taking every \(apart) s")
                last = weather.gust
            }
        }
        // The three with a storm outside, and nobody else.
        for hall in BroadcastHall.allCases {
            XCTAssertEqual(hall.bigStrikes.count, [.ashenKing, .berserker, .lionheart].contains(hall) ? 2 : 0, hall.rawValue)
        }
    }

    /// The sky over the King's hall is his dragons' own: they never hang still there, and nothing about
    /// them jumps.
    func testTheDragonsRoamTheSky() {
        var weather = BroadcastWeather(hall: .ashenKing)
        weather.step(1.0 / 60)
        var last = weather.now(part: whole), still = [0, 0]
        for i in 1..<3600 {
            if i == 1500 { weather.pieceFell() }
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
        XCTAssertNotEqual(last[16].x, 0, "They lean as they turn")
    }

    /// The King has won: his dragons breathe fire with him, the one after the other, and then now and again for
    /// as long as he has won. Nobody else's sky burns, and his own does not while the game goes on.
    func testTheDragonsBreatheFireWhenTheKingHasWon() {
        /// When each dragon began to breathe fire, in a minute and a half. The rival wins at 10 s and shows it two
        /// seconds later; the next game begins at 50 s.
        func fires(over hall: BroadcastHall, wins: Bool) -> [[Double]] {
            var weather = BroadcastWeather(hall: hall), last = weather.now(part: whole), began: [[Double]] = [[], []]
            for i in 0..<Int(90 / tick) {
                if i == Int(10 / tick), wins { weather.rivalWins(in: 2) }
                if i == Int(50 / tick) { weather.gameGoesOn() }
                weather.step(tick)
                let now = weather.now(part: whole), time = Double(i + 1) * tick
                for dragon in 0..<2 {
                    let (was, burns) = (last[16][2 + dragon], now[16][2 + dragon])
                    if burns >= 0, was < 0 { began[dragon].append(time - Double(burns)) }
                    XCTAssertTrue(burns == -1 || burns >= was, "\(hall): a fire burns on until it goes out")
                    XCTAssertLessThanOrEqual(burns, 2.5)
                }
                // The right one makes room, or the big board would hide its fire; none of them jumps.
                XCTAssertLessThan(abs(now[13].y - last[13].y), 60 * Float(tick), "\(hall), \(time) s")
                XCTAssertLessThan(abs(now[14].y - last[14].y), 120 * Float(tick), "\(hall), \(time) s")
                last = now
            }
            return began
        }
        let king = fires(over: .ashenKing, wins: true)
        for (dragon, first) in [13.3, 13.75].enumerated() {
            XCTAssertEqual(king[dragon].first ?? 0, first, accuracy: 0.002)
            XCTAssertGreaterThanOrEqual(king[dragon].count, 4, "again and again")
            XCTAssertLessThan(king[dragon].last ?? 99, 50, "until the next game")
            for (one, next) in zip(king[dragon], king[dragon].dropFirst()) { XCTAssertTrue((7...11.5).contains(next - one), "\(next - one) s apart") }
        }
        XCTAssertNotEqual(king[0].dropFirst().first.map { $0 - 13.3 }, king[1].dropFirst().first.map { $0 - 13.75 }, "each in his own time")
        XCTAssertEqual(fires(over: .ashenKing, wins: false), [[], []])
        for hall in BroadcastHall.allCases where hall != .ashenKing { XCTAssertEqual(fires(over: hall, wins: true), [[], []], hall.rawValue) }
    }

    /// In his film, lightning lights the Berserker as he hangs his head. Just then it comes down in his sky as well, and
    /// from the mate until then no other does. Afterwards the storm goes on as ever.
    func testLightningComesDownAsItLightsTheBeatenBerserker() {
        for after in [4.6, 3.2] {
            let seen = flashes(over: .berserker, seconds: 60, captures: nil, beaten: (10, after))
            let then = seen.filter { $0 > 10.2 && $0 < 10 + after + 4 }
            XCTAssertEqual(then.count, 2, "\(then)")
            for (one, due) in zip(then, [1.18, 1.90]) { XCTAssertEqual(one, 10 + after + due, accuracy: 1.5 * tick) }
            XCTAssertGreaterThan(seen.filter { $0 > 10 + after + 4 }.count, 6, "The storm goes on")
        }
        // Nobody else's film has any, and none comes down when he has been sitting there like that for long.
        for (hall, after) in BroadcastHall.allCases.filter({ $0 != .berserker }).map({ ($0, 4.6) }) + [(.berserker, -5)] {
            XCTAssertEqual(flashes(over: hall, seconds: 60, captures: nil, beaten: (10, after)), flashes(over: hall, seconds: 60, captures: nil), hall.rawValue)
        }
        XCTAssertEqual(flashes(over: .berserker, seconds: 30, captures: nil, dimmed: true, beaten: (10, 4.6)), [])
        // The next game begins before he has shown it: his sky waits for nothing.
        var weather = BroadcastWeather(hall: .berserker)
        weather.rivalLoses(in: 1)
        weather.gameGoesOn()
        run(&weather, 2.25)
        XCTAssertEqual(weather.now(part: whole)[2].x, 0, "No lightning for one who is not beaten")
    }

    /// The phone may not have the rival's film ready in time. Then he sits at the table a little longer, and the lightning
    /// and the fire that belong to his film come with him, not without him.
    func testTheSkyWaitsWithTheRival() {
        /// The game is over at 10 s, and he is to show it at 14. He can't before 21.
        func follow(_ hall: BroadcastHall, _ tell: (inout BroadcastWeather, Double) -> Void, _ look: (Double, [SIMD4<Float>]) -> Void) {
            var weather = BroadcastWeather(hall: hall)
            for i in 0..<Int(40 / tick) {
                if i == Int(10 / tick) { tell(&weather, 4) }
                if i == Int(14 / tick) { weather.rivalWaits() }
                if i == Int(21 / tick) { tell(&weather, 0) }
                weather.step(tick)
                look(Double(i + 1) * tick, weather.now(part: whole))
            }
        }
        var strikes: [Double] = [], last: Float = 0
        follow(.berserker) { $0.rivalLoses(in: $1) } _: { time, lines in
            let light = max(lines[2].x, lines[6].x)
            if light - last > 0.1 { strikes.append(time) }
            last = light
        }
        XCTAssertEqual(strikes.filter { $0 > 14 && $0 < 18 }, [], "He still looks at the board")
        for (one, due) in zip(strikes.filter { $0 > 21.5 }, [22.18, 22.90]) { XCTAssertEqual(one, due, accuracy: 1.5 * tick) }

        var fires: [[Double]] = [[], []], was: [SIMD4<Float>]?
        follow(.ashenKing) { $0.rivalWins(in: $1) } _: { time, lines in
            for dragon in 0..<2 where lines[16][2 + dragon] >= 0 && (was?[16][2 + dragon] ?? -1) < 0 {
                fires[dragon].append(time - Double(lines[16][2 + dragon]))
            }
            // The right one has begun to make room. It does not jump back when he shows it at last.
            if let was { XCTAssertLessThan(abs(lines[14].y - was[14].y), 120 * Float(tick), "\(time) s") }
            was = lines
        }
        for (dragon, first) in [22.3, 22.75].enumerated() { XCTAssertEqual(fires[dragon].first ?? 0, first, accuracy: 0.002) }
    }

    /// Breath leaves the mouth of one who sits still, where the mouth is where it was painted, again and
    /// again for as long as he does; not of one who is busy.
    func testBreathInTheCold() {
        /// How often breath left each mouth in half a minute: your challenger's, the rival's (or his bull's), his horse's.
        func breaths(in hall: BroadcastHall = .hunter, calm: (_ at: Double) -> BroadcastWeather.Calm) -> [Int] {
            var weather = BroadcastWeather(hall: hall), last = weather.now(part: whole)[15], count = [0, 0, 0]
            for i in 0..<900 {
                weather.step(tick, calm: calm(Double(i) * tick))
                let now = weather.now(part: whole)[15]
                for mouth in 0..<3 where now[mouth] >= 0 && (last[mouth] < 0 || now[mouth] < last[mouth]) { count[mouth] += 1 }
                last = now
            }
            return count
        }
        let all = breaths { ($0, $0, $0) }
        for (mouth, count) in all.enumerated() {
            XCTAssertEqual(count, 3 * BroadcastHall.hunter.breaths[mouth].count, "Mouth \(mouth + 1), three times ten seconds")
        }
        XCTAssertEqual(breaths { _ in (nil, nil, nil) }, [0, 0, 0])
        XCTAssertEqual(breaths { (nil, $0, $0) }, [0, all[1], all[2]], "His hand is out, and the Hunter waits")
        // The game is over, and they show what they feel: their heads are not where they were painted. An animal's is.
        XCTAssertEqual(breaths { (nil, nil, $0) }, [0, 0, all[2]], "The Hunter lowers his eyes, and his horse breathes on")
        let bull = breaths(in: .berserker) { ($0, $0, $0) }
        XCTAssertGreaterThan(bull[1], 0)
        XCTAssertEqual(breaths(in: .berserker) { ($0, nil, $0) }, bull, "The Berserker's own mouth never steamed: it is his bull's")
        XCTAssertEqual(breaths(in: .berserker) { ($0, $0, nil) }, [bull[0], 0, 0])
    }

    // MARK: On the screen

    func testThePainterDrawsAndWaits() throws {
        let painter = BroadcastWeatherPainter(kit: try BroadcastWeatherPainter.Kit(.berserker), flashes: true)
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
            weather.pieceFell()
            run(&weather, 0.16)
            let struck = try picture(of: weather, by: kit, over: plate)
            try save(struck, "broadcast-weather-\(hall.rawValue)-struck")
            // It moves, and it isn't a blank or a white picture.
            XCTAssertGreaterThan(difference(calm, plate), 0.4, "\(hall): something is drawn")
            XCTAssertGreaterThan(difference(calm, struck), 0.4, "\(hall): and it moves")
            XCTAssertLessThan(difference(calm, plate), 40, "\(hall): the scene is still there")
        }
    }

    /// The stove's smoke never comes back to where it was, and it climbs without a jump.
    func testTheStovesSmokeIsNeverTwiceTheSame() throws {
        let kit = try BroadcastWeatherPainter.Kit(.apprentice)
        let plate = try pixels(of: try XCTUnwrap(BroadcastStage.still(for: .apprentice)?.cgImage))
        var weather = BroadcastWeather(hall: .apprentice)
        run(&weather, 2)
        let first = try picture(of: weather, by: kit, over: plate)
        run(&weather, tick)
        let next = try picture(of: weather, by: kit, over: plate)
        // Where it climbs, from the stove to under the ceiling (in the test's pictures, half as large as the scene).
        let air = CGRect(x: 785, y: 110, width: 110, height: 200)
        XCTAssertLessThan(difference(first, next, in: air), 2.5, "It moves a little from one picture to the next")
        for seconds in [5.465, 11, 17, 30] {
            run(&weather, seconds)
            XCTAssertGreaterThan(difference(first, try picture(of: weather, by: kit, over: plate), in: air), 5, "\(seconds) s later it is another curl")
        }
    }

    /// What lies on the glass in front of each scene (`BroadcastGlass`), as Metal draws it: a little,
    /// round the board and never on it.
    func testPicturesOfTheGlass() throws {
        // The whole scene on a screen as wide as a phone's, with the standing board where a phone has it.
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
            let pane = BroadcastGlass.Pane(size: screen, scene: CGRect(origin: .zero, size: screen), hall: hall, clear: [board])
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

    private func run(_ weather: inout BroadcastWeather, _ seconds: Double) {
        for _ in 0..<Int((seconds / tick).rounded()) { weather.step(tick) }
    }

    /// When the light over a scene jumped up, as an eye would see it.
    /// - Parameter beaten: when the rival is beaten, and how long after that he shows it.
    private func flashes(over hall: BroadcastHall, seconds: Double, captures apart: Double?, dimmed: Bool = false,
                         beaten: (at: Double, after: Double)? = nil) -> [Double] {
        var weather = BroadcastWeather(hall: hall)
        weather.flashes = !dimmed
        var rises: [Double] = [], last: Float = 0, now = 0.0, next = 3.0
        while now < seconds {
            if let beaten, now < beaten.at, now + tick >= beaten.at { weather.rivalLoses(in: beaten.after) }
            weather.step(tick)
            now += tick
            if let apart, now >= next {
                weather.pieceFell()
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
        kit.draw(weather, glass: glass, part: whole, shown: 1, people: nil, air: air, glow: glow, with: commands)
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
                let painted = Float(plate[i + channel])
                // A color dodge with half a gray.
                let glowing = painted * (1 - lit) + min(255, painted * 2) * lit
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

    /// The same in one part of the two.
    private func difference(_ a: [UInt8], _ b: [UInt8], in part: CGRect) -> Double {
        var sum = 0
        for y in Int(part.minY)..<Int(part.maxY) {
            for x in Int(part.minX)..<Int(part.maxX) {
                let i = (y * Self.width + x) * 4 + 1
                sum += abs(Int(a[i]) - Int(b[i]))
            }
        }
        return Double(sum) / Double(part.width * part.height)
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
