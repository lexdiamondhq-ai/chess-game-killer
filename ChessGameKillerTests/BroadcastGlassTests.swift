import XCTest
@testable import ChessGameKiller

/// What lands on the glass in front of a game played sideways (`BroadcastGlass`), Alex's pick "Some
/// run down" (2026-12-25): a few things round the board that slowly fade away, every rival his own,
/// never on the board, the little board on the table, a button, a name, a clock, a face or one of
/// the two players, and now and then a bead of water that slides down a little and leaves a thin
/// wet line.
///
/// Everything is asked of what the shader is told to draw (`lines`), which is all the phone shows.
final class BroadcastGlassTests: XCTestCase {
    private let tick = 1.0 / 30
    /// A phone on its side.
    private let screen = CGSize(width: 874, height: 402)
    /// What the view keeps clear there: the standing board, which is bigger in the King's hall, the
    /// words under it, your corner with its buttons (the King allows no Undo and no Hints, so there it
    /// is shorter), and the rival's name and clock.
    private func clear(_ hall: BroadcastHall) -> [CGRect] {
        let board = BroadcastLayout(size: screen, hall: hall).boardFrame(aspect: 1.25)
        return [board, BroadcastLayout.words(under: board),
                CGRect(x: 20, y: 333, width: hall == .ashenKing ? 124 : 283, height: 61), CGRect(x: 694, y: 370, width: 160, height: 24)]
    }

    // MARK: Where they land

    func testNothingLiesOnTheBoardAButtonANameOrAFace() {
        for hall in BroadcastHall.allCases {
            let pane = pane(hall)
            let glass = CGRect(origin: .zero, size: screen).insetBy(dx: -0.05, dy: -0.05)
            var wet = BroadcastGlass(hall: hall, seed: 11)
            var seen = 0, wrong: String?
            for step in 0..<Int(90 / tick) where wrong == nil {
                // The wind rises now and then, as it does when a piece falls.
                wet.step(tick, on: pane, gust: step % 600 < 90 ? 1 : 0)
                for thing in drawn(wet) {
                    seen += 1
                    // It keeps a little away from what stays clear.
                    let room = thing.box.insetBy(dx: 0.05 - BroadcastGlass.margin, dy: 0.05 - BroadcastGlass.margin)
                    if !glass.contains(thing.box) {
                        wrong = "off the screen at \(thing.box)"
                    } else if let box = pane.boxes.first(where: { $0.intersects(room) }) {
                        wrong = "\(thing.box) is on \(box)"
                    } else if let face = pane.faces.first(where: { distance(from: thing.box, to: $0.at) < $0.reach }) {
                        wrong = "\(thing.box) is on the face at \(face.at)"
                    }
                }
            }
            XCTAssertNil(wrong, "\(hall): \(wrong ?? "")")
            XCTAssertGreaterThan(seen, 5_000, "\(hall): things do land")
        }
    }

    /// The faces are measured on each scene's still, and the glass finds them wherever the film lies.
    func testTheFacesAreWhereTheFilmHasThem() {
        for hall in BroadcastHall.allCases {
            XCTAssertGreaterThanOrEqual(hall.faces.count, 2, "\(hall): yours and the rival's")
            for face in hall.faces {
                XCTAssertTrue(face.x > 0 && face.x < 1920 && face.y > 0 && face.y < 1080, "\(hall): \(face) is in the film")
                XCTAssertTrue(face.z >= 50 && face.z <= 120, "\(hall): \(face) is as large as a face")
            }
        }
        // On a phone the film is 874 points wide for its 1920 pixels, and loses a little of its top.
        let face = pane(.berserker).faces[0]
        let scale: Double = 874 / 1920
        let top: Double = -(1080 * scale - 402) * 0.15
        XCTAssertEqual(Double(face.at.x), 472 * scale, accuracy: 0.01)
        XCTAssertEqual(Double(face.at.y), top + 400 * scale, accuracy: 0.01)
        XCTAssertEqual(face.reach, 82 * scale, accuracy: 0.01)
    }

    /// The little board on the table between the two players is measured on each scene's still as
    /// well, and stays clear like the board you play on.
    func testTheBoardOnTheTableStaysClearToo() {
        // On a phone the film is 874 points wide for its 1920 pixels, and loses a little of its top.
        let scale: Double = 874 / 1920
        let top: Double = -(1080 * scale - 402) * 0.15
        for hall in BroadcastHall.allCases {
            let table = hall.table
            XCTAssertTrue(CGRect(x: 0, y: 540, width: 1920, height: 540).contains(table), "\(hall): it stands in the lower half of the film")
            XCTAssertEqual(Double(table.midX), 960, accuracy: 15, "\(hall): between the two players")
            XCTAssertGreaterThan(table.width, 2 * table.height, "\(hall): a board seen from its side")
            // The glass finds it wherever the film lies, after what the view keeps clear.
            let pane = pane(hall)
            XCTAssertEqual(pane.boxes.count, clear(hall).count + 1, "\(hall)")
            guard let onTable = pane.boxes.last else { return XCTFail("\(hall): no board on the table") }
            XCTAssertEqual(Double(onTable.minX), Double(table.minX) * scale, accuracy: 0.01, "\(hall)")
            XCTAssertEqual(Double(onTable.minY), top + Double(table.minY) * scale, accuracy: 0.01, "\(hall)")
            XCTAssertEqual(Double(onTable.width), Double(table.width) * scale, accuracy: 0.01, "\(hall)")
            XCTAssertEqual(Double(onTable.height), Double(table.height) * scale, accuracy: 0.01, "\(hall)")
            // A minute of weather, and nothing is drawn on it.
            var wet = BroadcastGlass(hall: hall, seed: 3)
            var seen = 0, onIt = 0
            for _ in 0..<Int(60 / tick) {
                wet.step(tick, on: pane)
                for thing in drawn(wet) {
                    seen += 1
                    if thing.box.intersects(onTable) { onIt += 1 }
                }
            }
            XCTAssertEqual(onIt, 0, "\(hall)")
            XCTAssertGreaterThan(seen, 3_000, "\(hall): things do land")
        }
    }

    func testNothingLandsWhereThereIsNoRoom() {
        // The board takes the whole screen; or all that is free is a strip too thin for anything.
        let full = BroadcastGlass.Pane(size: screen, boxes: [CGRect(origin: .zero, size: screen)])
        let strip = BroadcastGlass.Pane(size: screen, boxes: [CGRect(x: 0, y: 5, width: screen.width, height: screen.height)])
        for pane in [full, strip] {
            for hall in BroadcastHall.allCases {
                var wet = BroadcastGlass(hall: hall, seed: 2)
                for _ in 0..<Int(30 / tick) {
                    wet.step(tick, on: pane)
                    XCTAssertTrue(wet.drops.isEmpty, "\(hall)")
                }
                XCTAssertTrue(wet.lines(part: part).isEmpty, "\(hall)")
            }
        }
    }

    func testWhatComesToLieUnderTheBoardIsWipedOff() {
        // No board at first: things land where it will be.
        let board = clear(.berserker)[0], open = BroadcastGlass.Pane(size: screen)
        var wet = BroadcastGlass(hall: .berserker, seed: 4)
        func under(_ drop: BroadcastGlass.Drop) -> Bool {
            drop.reach.insetBy(dx: -BroadcastGlass.margin, dy: -BroadcastGlass.margin).intersects(board)
        }
        var steps = 0
        while wet.drops.filter({ under($0) && $0.strength(at: wet.time) > 0.9 }).isEmpty, steps < 3_000 {
            wet.step(tick, on: open)
            steps += 1
        }
        XCTAssertLessThan(steps, 3_000, "Something lands in the middle of an empty glass")
        // The board comes. What lies under it goes, quickly and not at once.
        let closed = BroadcastGlass.Pane(size: screen, boxes: [board])
        wet.step(tick, on: closed)
        let caught = wet.drops.filter(under)
        XCTAssertTrue(caught.allSatisfy { $0.wiped != nil })
        XCTAssertTrue(wet.drops.filter { !under($0) }.allSatisfy { $0.wiped == nil }, "The others stay")
        // The plainest of them, from picture to picture.
        guard let one = caught.max(by: { $0.strength(at: wet.time) < $1.strength(at: wet.time) }) else {
            return XCTAssertFalse(caught.isEmpty)
        }
        var last = one.strength(at: wet.time)
        XCTAssertGreaterThan(last, 0.8)
        for _ in 0..<5 {
            wet.step(tick, on: closed)
            let now = wet.drops.first { $0.born == one.born }?.strength(at: wet.time)
            XCTAssertNotNil(now, "It is still going")
            XCTAssertLessThan(now ?? 1, last)
            last = now ?? 0
        }
        for _ in 0..<7 { wet.step(tick, on: closed) }
        XCTAssertTrue(wet.drops.filter(under).isEmpty, "And all are gone in a third of a second")
        // And nothing lands there again.
        for _ in 0..<Int(20 / tick) {
            wet.step(tick, on: closed)
            XCTAssertTrue(wet.drops.filter(under).isEmpty)
        }
    }

    // MARK: The two players

    /// Where the players are, their films tell the glass (`BroadcastShapes.Standing`); here it is
    /// told by hand: the left third of the glass is a player.
    func testNothingLandsInFrontOfAPlayer() {
        let his = CGRect(x: 0, y: 0, width: screen.width / 3, height: screen.height)
        var pane = BroadcastGlass.Pane(size: screen)
        pane.players = { $0.intersects(his) }
        for hall in BroadcastHall.allCases {
            var wet = BroadcastGlass(hall: hall, seed: 8)
            var seen = 0, wrong: CGRect?
            for _ in 0..<Int(60 / tick) where wrong == nil {
                wet.step(tick, on: pane)
                for thing in drawn(wet) {
                    seen += 1
                    let room = thing.box.insetBy(dx: 0.05 - BroadcastGlass.margin, dy: 0.05 - BroadcastGlass.margin)
                    if room.intersects(his) { wrong = thing.box }
                }
            }
            XCTAssertNil(wrong, "\(hall): in front of the player")
            XCTAssertGreaterThan(seen, 3_000, "\(hall): things do land beside him")
        }
    }

    /// And where they come while the game goes on (`BroadcastShapes.reach`): a thing that landed
    /// where a head was about to swing was wiped off a moment later, which flickered.
    func testNothingLandsWhereAPlayerIsAboutToCome() {
        let his = CGRect(x: 0, y: 0, width: screen.width / 3, height: screen.height)
        let swings = CGRect(x: 0, y: 0, width: screen.width / 2, height: screen.height)
        var pane = BroadcastGlass.Pane(size: screen)
        pane.players = { $0.intersects(his) }
        pane.comes = { $0.intersects(swings) }
        for hall in BroadcastHall.allCases {
            var wet = BroadcastGlass(hall: hall, seed: 8)
            var seen = 0, wrong: CGRect?
            for _ in 0..<Int(60 / tick) where wrong == nil {
                wet.step(tick, on: pane)
                for thing in drawn(wet) {
                    seen += 1
                    let room = thing.box.insetBy(dx: 0.05 - BroadcastGlass.margin, dy: 0.05 - BroadcastGlass.margin)
                    if room.intersects(swings) { wrong = thing.box }
                }
            }
            XCTAssertNil(wrong, "\(hall): where the player comes")
            XCTAssertGreaterThan(seen, 3_000, "\(hall): things do land on the other half")
        }
        // What already lies where he may come stays until he is there.
        var free = BroadcastGlass.Pane(size: screen)
        var wet = BroadcastGlass(hall: .berserker, seed: 8)
        for _ in 0..<Int(8 / tick) { wet.step(tick, on: free) }
        let there = wet.drops.filter { $0.at.x < swings.maxX && $0.strength(at: wet.time) > 0.5 }
        XCTAssertFalse(there.isEmpty, "Some lie on his half")
        free.comes = { $0.intersects(swings) }
        wet.step(tick, on: free)
        XCTAssertTrue(wet.drops.allSatisfy { $0.wiped == nil })
        XCTAssertTrue(there.allSatisfy { one in wet.drops.contains { $0.born == one.born } })
    }

    func testWhatLiesWhereAPlayerLeansToIsWipedOff() {
        // Both sit still, and things land round them.
        var pane = pane(.lionheart)
        var wet = BroadcastGlass(hall: .lionheart, seed: 5)
        for _ in 0..<Int(6 / tick) { wet.step(tick, on: pane) }
        let plain = wet.drops.filter { $0.wiped == nil && $0.strength(at: wet.time) > 0.8 }
        guard let one = plain.first else { return XCTFail("Nothing lies on the glass") }
        func room(_ drop: BroadcastGlass.Drop) -> CGRect {
            drop.reach.insetBy(dx: -BroadcastGlass.margin, dy: -BroadcastGlass.margin)
        }
        // One of them leans to where it lies.
        let head = CGRect(x: one.at.x - 20, y: one.at.y - 20, width: 40, height: 40)
        pane.players = { $0.intersects(head) }
        wet.step(tick, on: pane)
        let caught = wet.drops.filter { room($0).intersects(head) }
        XCTAssertTrue(caught.contains { $0.born == one.born })
        XCTAssertTrue(caught.allSatisfy { $0.wiped != nil })
        XCTAssertTrue(wet.drops.filter { !room($0).intersects(head) }.allSatisfy { $0.wiped == nil }, "The others stay")
        for _ in 0..<12 { wet.step(tick, on: pane) }
        XCTAssertFalse(wet.drops.contains { $0.born == one.born }, "It is gone in a third of a second")
        // And nothing lands on him while he is there.
        for _ in 0..<Int(20 / tick) {
            wet.step(tick, on: pane)
            XCTAssertFalse(wet.drops.contains { room($0).intersects(head) })
        }
        // He sits back: the glass round there is anybody's again.
        pane.players = { _ in false }
        let round = head.insetBy(dx: -60, dy: -60)
        var back = false
        for _ in 0..<Int(120 / tick) where !back {
            wet.step(tick, on: pane)
            back = wet.drops.contains { round.contains($0.at) }
        }
        XCTAssertTrue(back, "Things land there again")
    }

    func testTurningThePhoneClearsTheGlass() {
        var wet = BroadcastGlass(hall: .cub, seed: 6)
        for _ in 0..<Int(8 / tick) { wet.step(tick, on: pane(.cub)) }
        XCTAssertGreaterThan(wet.drops.count, 2)
        // Another glass: what lay on the old one has no place on it.
        wet.step(tick, on: BroadcastGlass.Pane(size: CGSize(width: 932, height: 430)))
        XCTAssertTrue(wet.drops.allSatisfy { $0.born == wet.time }, "Only what landed just now is there")
        for _ in 0..<Int(8 / tick) { wet.step(tick, on: BroadcastGlass.Pane(size: CGSize(width: 932, height: 430))) }
        XCTAssertGreaterThan(wet.drops.count, 2, "And it goes on there")
    }

    // MARK: How many, and for how long

    func testAboutSixAtATimeAndHalfAsManyOnAHotPhone() {
        for hall in BroadcastHall.allCases {
            let pane = pane(hall)
            for few in [false, true] {
                var wet = BroadcastGlass(hall: hall, seed: 3)
                var most = 0, sum = 0, steps = 0
                for step in 0..<Int(120 / tick) {
                    wet.step(tick, on: pane, few: few)
                    most = max(most, wet.drops.count)
                    // One for each thing, and one more for the wet line of the one that runs.
                    XCTAssertLessThanOrEqual(wet.lines(part: part).count, 3 * (wet.drops.count + 1))
                    // Once the glass has had time to fill.
                    if step > Int(15 / tick) {
                        sum += wet.drops.count
                        steps += 1
                    }
                }
                let usual = Double(sum) / Double(steps)
                XCTAssertEqual(most, few ? BroadcastGlass.fewest : BroadcastGlass.most, "\(hall), few: \(few)")
                XCTAssertGreaterThan(usual, few ? 1.6 : 4, "\(hall), few: \(few): it is not a rare thing")
            }
        }
        XCTAssertEqual(BroadcastGlass.most, 6, "About six on the screen at a time")
    }

    /// Each one lands, sits, and fades away to nothing; and water takes its time to dry.
    func testEachOneLandsSitsAndSlowlyFadesAway() {
        for hall in BroadcastHall.allCases {
            let pane = pane(hall)
            var wet = BroadcastGlass(hall: hall, seed: 8)
            // Each thing's strength from picture to picture, by the moment it landed.
            var lives: [Double: (drop: BroadcastGlass.Drop, strengths: [Double])] = [:]
            var gone: [(drop: BroadcastGlass.Drop, strengths: [Double])] = []
            for _ in 0..<Int(120 / tick) {
                wet.step(tick, on: pane)
                let here = Set(wet.drops.map(\.born))
                for (born, life) in lives where !here.contains(born) {
                    gone.append(life)
                    lives[born] = nil
                }
                for drop in wet.drops {
                    lives[drop.born, default: (drop, [])].strengths.append(drop.strength(at: wet.time))
                }
            }
            XCTAssertGreaterThan(gone.count, 60, "\(hall)")
            for life in gone {
                let name = "\(hall), a \(life.drop.kind) that landed at \(life.drop.born)"
                let top = life.strengths.firstIndex(of: life.strengths.max() ?? 0) ?? 0
                XCTAssertLessThan(life.strengths[0], 0.05, "\(name): it is not there all at once")
                XCTAssertEqual(life.strengths[top], 1, accuracy: 0.001, "\(name): it is all there for a while")
                XCTAssertLessThan(life.strengths[life.strengths.count - 1], 0.05, "\(name): it fades to nothing")
                for i in 1..<life.strengths.count {
                    let rising = i <= top
                    XCTAssertTrue(rising ? life.strengths[i] >= life.strengths[i - 1] : life.strengths[i] <= life.strengths[i - 1],
                                  "\(name): it comes once and goes once")
                }
                XCTAssertTrue(life.drop.lasts >= 2.5 && life.drop.lasts <= 10, "\(name): \(life.drop.lasts) s")
                if life.drop.kind.isWater {
                    XCTAssertGreaterThanOrEqual(life.drop.lasts - life.drop.fades, 2, "\(name): water dries slowly")
                }
            }
        }
    }

    // MARK: Every rival his own

    func testEveryRivalHasHisOwn() {
        let theirs: [BroadcastHall: Set<BroadcastGlass.Kind>] = [
            .berserker: [.drop], .lionheart: [.drop], .ashenKing: [.drop, .ember],
            .hunter: [.flake, .ember], .cub: [.drop, .leaf], .apprentice: [.dust, .mist],
        ]
        for hall in BroadcastHall.allCases {
            let pane = pane(hall)
            var wet = BroadcastGlass(hall: hall, seed: 5)
            var kinds: Set<BroadcastGlass.Kind> = [], mists = 0
            for _ in 0..<Int(240 / tick) {
                wet.step(tick, on: pane)
                kinds.formUnion(wet.drops.map(\.kind))
                mists = max(mists, wet.drops.filter { $0.kind == .mist }.count)
            }
            XCTAssertEqual(kinds, theirs[hall], "\(hall)")
            XCTAssertLessThanOrEqual(mists, 1, "\(hall): one breath of mist at a time")
        }
        // The torches' gold is in the Lionheart's rain, and the King's is cold.
        XCTAssertGreaterThan(BroadcastHall.lionheart.glint.x, BroadcastHall.lionheart.glint.z)
        XCTAssertGreaterThan(BroadcastHall.ashenKing.glint.z, BroadcastHall.ashenKing.glint.x)
    }

    /// A snowflake is white for a while, and then it is a bead of water.
    func testASnowflakeMelts() {
        let pane = pane(.hunter)
        var wet = BroadcastGlass(hall: .hunter, seed: 9)
        var white = 0, melting = 0, water = 0
        for _ in 0..<Int(60 / tick) {
            wet.step(tick, on: pane)
            // The things in the order they lie in; a wet line goes before its bead.
            let things = drawn(wet).filter { $0.kind != 6 }
            XCTAssertEqual(things.count, wet.drops.count)
            for (drop, thing) in zip(wet.drops, things) where drop.kind == .flake {
                XCTAssertEqual(thing.kind, 1)
                let age = wet.time - drop.born, melted = Double(thing.how.y)
                if age <= BroadcastGlass.white {
                    XCTAssertEqual(melted, 0)
                    white += 1
                } else if age >= BroadcastGlass.white + BroadcastGlass.melts {
                    XCTAssertEqual(melted, 1)
                    water += 1
                } else if age > BroadcastGlass.white + 0.1, age < BroadcastGlass.white + BroadcastGlass.melts - 0.1 {
                    XCTAssertTrue(melted > 0 && melted < 1)
                    melting += 1
                }
            }
        }
        for count in [white, melting, water] { XCTAssertGreaterThan(count, 300) }
    }

    // MARK: Some run down

    func testNowAndThenABeadRunsDownAndLeavesAWetLine() {
        for hall in BroadcastHall.allCases where hall != .apprentice {
            let pane = pane(hall)
            var wet = BroadcastGlass(hall: hall, seed: 7)
            var ran: [Double: BroadcastGlass.Drop] = [:], lows: [Double: CGFloat] = [:], lines = 0
            for _ in 0..<Int(300 / tick) {
                wet.step(tick, on: pane)
                let running = wet.drops.filter { $0.run != nil }
                XCTAssertLessThanOrEqual(running.count, 1, "\(hall): one at a time")
                let things = drawn(wet)
                for runner in running {
                    ran[runner.born] = runner
                    XCTAssertTrue(runner.kind.isWater, "\(hall): only water runs")
                    // It only ever goes down.
                    let low = runner.at.y + CGFloat(runner.slid(at: wet.time))
                    XCTAssertGreaterThanOrEqual(low, lows[runner.born] ?? 0, "\(hall)")
                    lows[runner.born] = low
                }
                for (i, line) in things.enumerated() where line.kind == 6 {
                    lines += 1
                    XCTAssertEqual(running.count, 1, "\(hall): a wet line has its bead")
                    // The bead lies on the lower end of its line, and the line is thinner than the bead.
                    let bead = things[i + 1]
                    XCTAssertTrue(bead.kind == 0 || bead.kind == 1, "\(hall)")
                    XCTAssertEqual(Double(bead.middle.x), Double(line.middle.x), accuracy: 0.05, "\(hall)")
                    XCTAssertEqual(Double(bead.middle.y), Double(line.box.maxY), accuracy: 0.05, "\(hall)")
                    XCTAssertLessThan(Double(line.box.width), 2 * bead.size, "\(hall)")
                    XCTAssertEqual(line.strength, bead.strength, "\(hall): they fade together")
                }
            }
            // Now and then: one in a quarter of a minute or so, not all the time.
            XCTAssertTrue(ran.count >= 8 && ran.count <= 45, "\(hall): \(ran.count) ran in five minutes")
            XCTAssertGreaterThan(lines, 1_000, "\(hall)")
            for runner in ran.values {
                let far = runner.run?.far ?? 0
                XCTAssertTrue(far >= 22 && far <= 48, "\(hall): it slides down a little, \(far) points")
                // Those that have had their whole life.
                if wet.drops.contains(where: { $0.born == runner.born }) { continue }
                XCTAssertEqual(Double(lows[runner.born] ?? 0), Double(runner.at.y) + far, accuracy: 0.01, "\(hall): and stops there")
            }
        }
    }

    func testNothingRunsInTheApprenticesDryCellar() {
        var wet = BroadcastGlass(hall: .apprentice, seed: 7)
        for _ in 0..<Int(300 / tick) {
            wet.step(tick, on: pane(.apprentice))
            XCTAssertTrue(wet.drops.allSatisfy { $0.run == nil })
            XCTAssertTrue(drawn(wet).allSatisfy { $0.kind != 6 })
        }
    }

    // MARK: What the shader is told

    func testWhatTheShaderIsTold() {
        for hall in BroadcastHall.allCases {
            let pane = pane(hall)
            var wet = BroadcastGlass(hall: hall, seed: 12)
            XCTAssertTrue(wet.lines(part: part).isEmpty, "\(hall): nothing before the glass is known")
            var kinds: Set<Int> = []
            for _ in 0..<Int(90 / tick) {
                wet.step(tick, on: pane)
                let lines = wet.lines(part: part)
                XCTAssertEqual(lines.count % 3, 0, "\(hall): three lines for each thing")
                for i in stride(from: 0, to: lines.count, by: 3) {
                    let a = lines[i], b = lines[i + 1], c = lines[i + 2]
                    kinds.insert(Int(a.w))
                    XCTAssertTrue(a.w == a.w.rounded() && a.w >= 0 && a.w <= 6, "\(hall): a kind the shader knows, \(a.w)")
                    XCTAssertGreaterThan(a.z, 0, "\(hall): it has a size")
                    XCTAssertTrue(b.x >= 0 && b.x <= 1, "\(hall): how much of it is there, \(b.x)")
                    XCTAssertTrue(b.y >= 0 && b.y <= 1, "\(hall): \(b.y)")
                    XCTAssertTrue(c.x >= 0 && c.x <= 1 && c.y >= 0 && c.y <= 1 && c.z >= 0 && c.z <= 1, "\(hall): a light")
                    XCTAssertGreaterThan(c.w, 0, "\(hall): it is drawn somewhere")
                }
            }
            XCTAssertEqual(kinds.subtracting([6]), Set(hall.lands.map { Int($0.kind.number) }), "\(hall)")
        }
    }

    /// No two games are alike, and a test sees the same glass every time.
    func testTheSameSeedGivesTheSameGlass() {
        func glass(seed: UInt64) -> [SIMD4<Float>] {
            var wet = BroadcastGlass(hall: .lionheart, seed: seed)
            for _ in 0..<Int(20 / tick) { wet.step(tick, on: pane(.lionheart)) }
            return wet.lines(part: part)
        }
        XCTAssertEqual(glass(seed: 1), glass(seed: 1))
        XCTAssertFalse(glass(seed: 1) == glass(seed: 2))
        XCTAssertFalse(glass(seed: 1).isEmpty)
    }

    /// In a living painting the real game is on the table, with the hands that play it: all of that
    /// stays clear, in place of the still's board (`BroadcastWeatherPainter.table`).
    func testNothingLandsWhereTheRealGameIsPlayedOnTheTable() {
        let area = CGRect(x: 640, y: 600, width: 660, height: 280)
        let scale: Double = 874 / 1920
        let top: Double = -(1080 * scale - 402) * 0.15
        for hall in BroadcastHall.allCases {
            let pane = BroadcastGlass.Pane(size: screen, film: film, hall: hall, clear: clear(hall), table: area)
            XCTAssertEqual(pane.boxes.count, clear(hall).count + 1, "\(hall): in place of the still's, not beside it")
            guard let onTable = pane.boxes.last else { return XCTFail("\(hall): no board on the table") }
            XCTAssertEqual(Double(onTable.minX), 640 * scale, accuracy: 0.01, "\(hall)")
            XCTAssertEqual(Double(onTable.minY), top + 600 * scale, accuracy: 0.01, "\(hall)")
            XCTAssertEqual(Double(onTable.width), 660 * scale, accuracy: 0.01, "\(hall)")
            XCTAssertEqual(Double(onTable.height), 280 * scale, accuracy: 0.01, "\(hall)")
            var wet = BroadcastGlass(hall: hall, seed: 5)
            var seen = 0, onIt = 0
            for _ in 0..<Int(60 / tick) {
                wet.step(tick, on: pane)
                for thing in drawn(wet) {
                    seen += 1
                    if thing.box.intersects(onTable) { onIt += 1 }
                }
            }
            XCTAssertEqual(onIt, 0, "\(hall)")
            XCTAssertGreaterThan(seen, 3_000, "\(hall): things do land")
        }
    }

    // MARK: Help

    /// Where the whole film lies on that phone, and the part of it the phone shows, as the painter
    /// works it out (`BroadcastWeatherPainter.part`).
    private var film: CGRect { BroadcastLayout(size: screen).sceneFrame }
    private var part: SIMD4<Float> {
        let scale = BroadcastLayout(size: screen).scale
        return [Float(-film.minX / scale), Float(-film.minY / scale), Float(screen.width / scale), Float(screen.height / scale)]
    }

    private func pane(_ hall: BroadcastHall) -> BroadcastGlass.Pane {
        BroadcastGlass.Pane(size: screen, film: film, hall: hall, clear: clear(hall))
    }

    /// One thing as the shader is told to draw it, back in points on the screen.
    private struct Drawn {
        /// The shader's number for it: 0 a bead, 1 a snowflake, 2 a leaf, 3 dust, 4 an ember, 5 mist, 6 a wet line.
        let kind: Int
        let strength: Float
        /// Its second line: what else the shader is told about it.
        let how: SIMD4<Float>
        let middle: CGPoint
        /// A bead's radius, half a leaf's length.
        let size: Double
        /// All of the screen it is drawn on.
        let box: CGRect
    }

    private func drawn(_ glass: BroadcastGlass) -> [Drawn] {
        let lines = glass.lines(part: part)
        // The film's pixels for each point.
        let scale = Double(part.z) / Double(screen.width)
        return stride(from: 0, to: lines.count, by: 3).map { i in
            let a = lines[i], b = lines[i + 1], c = lines[i + 2]
            let x = Double(a.x - part.x) / scale, y = Double(a.y - part.y) / scale, far = Double(a.z * c.w) / scale
            // A wet line hangs from where its bead began, down to the bead (the shader's `pane`).
            let down = a.w > 5.5 ? Double(b.w) / scale : far
            return Drawn(kind: Int(a.w), strength: b.x, how: b, middle: CGPoint(x: x, y: y), size: Double(a.z) / scale,
                         box: CGRect(x: x - far, y: y - far, width: 2 * far, height: far + down))
        }
    }

    /// How far a point is from a box; nothing when it is in it.
    private func distance(from box: CGRect, to point: CGPoint) -> Double {
        let dx = max(box.minX - point.x, 0, point.x - box.maxX), dy = max(box.minY - point.y, 0, point.y - box.maxY)
        return Double((dx * dx + dy * dy).squareRoot())
    }
}
