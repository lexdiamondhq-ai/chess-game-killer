import XCTest
@testable import ChessGameKiller

/// What of a living painting hides the weather behind it: which pictures count, what of the still's
/// mask never moves, and what is drawn into the players' shape.
final class PuppetCoverTests: XCTestCase {
    // MARK: Which pictures count

    func testPlayersArmsAndAnimalsHideTheWeatherAndNothingElseDoes() {
        for hall in BroadcastHall.allCases {
            for name in ["mover-horsebody", "mover-bullhead", "mover-pelt"] {
                XCTAssertEqual(PuppetCover(name, in: hall), .painted, "\(name), \(hall.rawValue)")
            }
            for name in ["player-body", "rival-body", "player-rest", "rival-rest", "rival-chin", "rival-knee", "rival-stays", "rival-fringe",
                         "player-lap", "rival-stiff", "player-hang1", "player-reachu", "rival-reach", "rival-turn24", "rival-turn24u", "rival-bent", "rival-bent32",
                         "rival-lit32", "rival-armour", "player-cover", "rival-cover-home", "player-arm", "player-armu-home", "player-hand-open",
                         "rival-hand-pinch", "player-hand-fist"] {
                XCTAssertEqual(PuppetCover(name, in: hall), .whole, "\(name), \(hall.rawValue)")
            }
            for name in ["shadow", "player-lids", "rival-lids", "mover-horse-lids", "player-patch", "rival-cuff", "light-lantern"] {
                XCTAssertEqual(PuppetCover(name, in: hall), .nothing, "\(name), \(hall.rawValue)")
            }
            for name in ["wKA", "bPB"] { XCTAssertEqual(PuppetCover(name, in: hall), .piece, name) }
        }
        XCTAssertEqual(PuppetCover("mover-horse", in: .hunter), .whole, "cut out like its rider")
        XCTAssertEqual(PuppetCover("mover-horse", in: .cub), .painted, "with some of the wood round it")
    }

    // MARK: What is drawn

    private let grid = [Double](repeating: 3, count: 12)
    private var art: [String: PuppetArt] {
        var body = PuppetArt(texture: 2, width: 30, height: 20, cell: 20, cols: 2, rows: 1, indexStart: 6, indexCount: 12)
        body.left = 480
        body.top = 270
        var art = ["mover-bullhead": body, "player-body": body, "player-lids": body, "player-hand-open": body,
                   "wKA": PuppetArt(texture: 6, width: 10, height: 30), "shadow": PuppetArt(texture: 5, width: 8, height: 4)]
        for name in art.keys { art[name]?.hides = PuppetCover(name, in: .berserker) }
        return art
    }

    private func shape(of items: [PuppetItem]) -> [PuppetDraw] {
        var moment = PuppetMoment(vertices: [1, 2, 3], draws: [], folded: [7])
        let numbers = PuppetDrawList.quad + PuppetDrawList.indices(cols: 2, rows: 1, painted: [true, true])
        PuppetDrawList.buildShape(items, art: art, numbers: numbers, still: -1, into: &moment)
        let draws = moment.draws
        XCTAssertEqual(moment.vertices.count, (4 + 4 * max(0, draws.filter { $0.indexCount == 6 }.count - 1) + 6 * draws.filter { $0.indexCount == 12 }.count)
                       * PuppetDrawList.floatsPerVertex, "no corners of what is left out")
        XCTAssertTrue(moment.folded.isEmpty)
        return draws
    }

    func testTheShapeHasWhatHidesTheWeatherAndWhereItWasPainted() {
        let items: [PuppetItem] = [.mesh(name: "mover-bullhead", cols: 2, rows: 1, vertices: grid, alpha: 1),
                                   .mesh(name: "player-body", cols: 2, rows: 1, vertices: grid, alpha: 1),
                                   .mesh(name: "player-lids", cols: 2, rows: 1, vertices: grid, alpha: 1),
                                   .sprite(name: "shadow", x: 1, y: 1, scale: 1, alpha: 1, turn: 0),
                                   .sprite(name: "wKA", x: 1, y: 1, scale: 1, alpha: 1, turn: 0),
                                   .mesh(name: "player-hand-open", cols: 2, rows: 1, vertices: grid, alpha: 0.5),
                                   .mesh(name: "rival-body", cols: 2, rows: 1, vertices: grid, alpha: 1)]
        let still = PuppetDraw(texture: -1, indexStart: 0, indexCount: 6, baseVertex: 0)
        let bull = PuppetDraw(texture: 2, indexStart: 6, indexCount: 12, baseVertex: 4, cut: SIMD4<Float>(0.25, 0.25, 30 / 1920, 20 / 1080))
        let body = PuppetDraw(texture: 2, indexStart: 6, indexCount: 12, baseVertex: 10)
        XCTAssertEqual(shape(of: items), [still, bull, body, PuppetDraw(texture: 6, indexStart: 0, indexCount: 6, baseVertex: 16),
                                          PuppetDraw(texture: 2, indexStart: 6, indexCount: 12, baseVertex: 20)])
    }

    /// Who shows what he feels in a film of all of him hides the weather as he is seen in that very picture. A film
    /// of his face lies on his body, which hides it already.
    func testAPlayerInAFilmHidesTheWeatherToo() {
        let numbers = PuppetDrawList.quad + PuppetDrawList.indices(cols: 2, rows: 1, painted: [true, true])
        var film = PuppetArt(texture: 0, width: 60, height: 40, cols: 2, rows: 1, indexStart: 6, indexCount: 12, hides: .whole)
        film.film = PuppetArt.Film(fps: 60, pictures: 60)
        var face = film
        (face.texture, face.hides) = (1, .nothing)
        var body = PuppetArt(texture: 2, width: 30, height: 20, cell: 20, cols: 2, rows: 1, indexStart: 6, indexCount: 12)
        body.hides = PuppetCover("player-body", in: .cub)
        var moment = PuppetMoment()
        PuppetDrawList.buildShape([.mesh(name: "player-body", cols: 2, rows: 1, vertices: grid, alpha: 1),
                                   .film(name: "player-won", cols: 2, rows: 1, vertices: grid, alpha: 1, seconds: 0.5),
                                   .film(name: "rival-lost", cols: 2, rows: 1, vertices: grid, alpha: 1, seconds: 0.5)],
                                  art: ["player-body": body, "player-won": face, "rival-lost": film], numbers: numbers, still: -1, into: &moment)
        XCTAssertEqual(moment.draws, [PuppetDraw(texture: -1, indexStart: 0, indexCount: 6, baseVertex: 0),
                                      PuppetDraw(texture: 2, indexStart: 6, indexCount: 12, baseVertex: 4),
                                      PuppetDraw(texture: 0, picture: 30, indexStart: 6, indexCount: 12, baseVertex: 10)])
    }

    /// A hand's picture has an anchor and a grid: whole or bent, the same picture is drawn, and a bent
    /// one's last column and row run past the picture's edge, as the workshop's do.
    func testAHandIsDrawnWholeOrBent() {
        // 25 by 14 pixels, cut every 10: three columns and two rows.
        let hand = PuppetArt(texture: 4, width: 25, height: 14, anchorX: 5, anchorY: 7, cell: 10, cols: 3, rows: 2, indexStart: 6, indexCount: 36)
        var corners: [Double] = []
        for row in 0...2 { for col in 0...3 { corners += [Double(col * 10), Double(row * 10)] } }
        var moment = PuppetMoment()
        PuppetDrawList.build([.mesh(name: "rival-hand-open", cols: 3, rows: 2, vertices: corners, alpha: 1),
                              .sprite(name: "rival-hand-open", x: 5, y: 7, scale: 1, alpha: 1, turn: 0)], art: ["rival-hand-open": hand],
                             numbers: PuppetDrawList.quad + PuppetDrawList.indices(cols: 3, rows: 2, painted: [Bool](repeating: true, count: 6)),
                             plate: nil, into: &moment)
        let vertices = moment.vertices
        XCTAssertEqual(moment.draws, [PuppetDraw(texture: 4, indexStart: 6, indexCount: 36, baseVertex: 0),
                               PuppetDraw(texture: 4, indexStart: 0, indexCount: 6, baseVertex: 12)])
        let last = Array(vertices[(11 * 5)..<(12 * 5)])
        XCTAssertEqual(last[0], 30.5)
        XCTAssertEqual(last[1], 20.5)
        XCTAssertEqual(last[2], 30.5 / 25, accuracy: 1e-6)
        XCTAssertEqual(last[3], 20.5 / 14, accuracy: 1e-6)
        // Unbent, both ways put every pixel at the same place: the picture's own corner is at (0, 0).
        XCTAssertEqual(Array(vertices[(12 * 5)..<(12 * 5 + 4)]), [0, 0, 0, 0])
        XCTAssertEqual(vertices[2] * 25, 0.5, accuracy: 1e-6, "and the grid's first corner is the middle of its first pixel")
        XCTAssertEqual(vertices[0], 0.5)
    }

    // MARK: The still's mask, taken apart

    private let width = 40, height = 30

    private func map(_ value: (Int, Int) -> UInt8) -> [UInt8] {
        (0..<height).flatMap { y in (0..<width).map { x in value(x, y) } }
    }

    /// A body in front of its chair: the chair stays, the body goes along with its picture, and the
    /// thin rim where the two were cut a little differently does not stay behind like a ghost.
    func testWhatNeverMovesIsWhatIsLeftWithoutAThinRim() {
        let body = { (x: Int, y: Int) in x >= 10 && x < 20 && y >= 5 && y < 20 }
        let rim = { (x: Int, y: Int) in x >= 9 && x < 21 && y >= 4 && y < 20 }
        let legs = { (x: Int, y: Int) in x >= 8 && x < 24 && y >= 20 && y < 28 }
        // A thin post, far from anything that moves.
        let post = { (x: Int, y: Int) in x == 34 }
        let rest = map { rim($0, $1) || legs($0, $1) || post($0, $1) ? 255 : 0 }
        let covered = map { body($0, $1) ? 255 : 0 }
        let still = PuppetCover.still(rest: rest, covered: covered, width: width, height: height)
        for y in 0..<height {
            // Where the rim runs into the legs, two pixels of it are taken for theirs.
            for x in 0..<width where !(rim(x, y) && y >= 18) {
                XCTAssertEqual(still[y * width + x], legs(x, y) || post(x, y) ? 255 : 0, "\(x), \(y)")
            }
        }
    }

    func testAPictureIsLaidWhereItWasCutFrom() {
        // Four by three of the map's pixels, one of them half filled, over the map's left edge.
        var pixels = [UInt8](repeating: 0, count: 24 * 18 * 4)
        for y in 0..<18 { for x in 0..<21 { pixels[(y * 24 + x) * 4 + 3] = 255 } }
        var covered = [UInt8](repeating: 0, count: width * height)
        PuppetCover.lay(rgba: pixels, width: 24, height: 18, left: -6, top: 12, into: &covered, mapWidth: width, mapHeight: height)
        XCTAssertEqual(Array(covered[(2 * width)..<(2 * width + 4)]), [255, 255, 127, 0])
        XCTAssertEqual(covered.reduce(0) { $0 + Int($1) }, 3 * (255 + 255 + 127))
        // Again: it covers more of the half, never more than all of it. And one that lies outside, not at all.
        PuppetCover.lay(rgba: pixels, width: 24, height: 18, left: -6, top: 12, into: &covered, mapWidth: width, mapHeight: height)
        XCTAssertEqual(Array(covered[(2 * width)..<(2 * width + 4)]), [255, 255, 190, 0])
        for (left, top) in [(-24, 0), (240, 0), (300, 0), (0, -18), (0, 180), (0, 500)] {
            var none = [UInt8](repeating: 0, count: width * height)
            PuppetCover.lay(rgba: pixels, width: 24, height: 18, left: left, top: top, into: &none, mapWidth: width, mapHeight: height)
            XCTAssertEqual(none.max(), 0, "\(left), \(top)")
        }
    }

    func testTheTablesBoxFadesOutSoftly() {
        var map = [UInt8](repeating: 0, count: width * height)
        map[0] = 9
        PuppetCover.add(box: (x: 10, y: 10, width: 10, height: 6), soft: 3, to: &map, width: width, height: height)
        XCTAssertEqual(map[12 * width + 15], 255)
        XCTAssertEqual(map[12 * width + 9], 212, "half a pixel outside")
        XCTAssertEqual(map[12 * width + 8], 127)
        XCTAssertEqual(map[12 * width + 6], 0)
        XCTAssertEqual(map[0], 9, "what was there stays")
    }
}
