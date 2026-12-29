import XCTest
@testable import ChessGameKiller

/// From what the living painting shows at one moment to what the graphics chip draws: which cells
/// of a bent picture hold paint, their triangles, what a fold hides of them, and every corner's place.
final class PuppetDrawListTests: XCTestCase {
    private func corners(_ vertices: [Float]) -> [[Float]] {
        stride(from: 0, to: vertices.count, by: PuppetDrawList.floatsPerVertex).map { Array(vertices[$0..<$0 + PuppetDrawList.floatsPerVertex]) }
    }

    private func assertCorner(_ corner: [Float], _ x: Float, _ y: Float, _ u: Float, _ v: Float, _ alpha: Float = 1,
                              file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(corner.count, 5, file: file, line: line)
        guard corner.count == 5 else { return }
        XCTAssertEqual(corner[0], x, accuracy: 1e-3, "x", file: file, line: line)
        XCTAssertEqual(corner[1], y, accuracy: 1e-3, "y", file: file, line: line)
        XCTAssertEqual(corner[2], u, accuracy: 1e-5, "u", file: file, line: line)
        XCTAssertEqual(corner[3], v, accuracy: 1e-5, "v", file: file, line: line)
        XCTAssertEqual(corner[4], alpha, accuracy: 1e-6, "alpha", file: file, line: line)
    }

    /// A picture of `width` by `height` pixels, clear but for the pixels named.
    private func picture(_ width: Int, _ height: Int, painted: [(x: Int, y: Int)]) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for spot in painted { pixels[(spot.y * width + spot.x) * 4 + 3] = 200 }
        return pixels
    }

    // MARK: - Painted cells and their triangles

    func testOnlyCellsWithPaintCount() {
        let alone = picture(4, 4, painted: [(0, 0)])
        XCTAssertEqual(PuppetDrawList.paintedCells(rgba: alone, width: 4, height: 4, cell: 2, cols: 2, rows: 2), [true, false, false, false])
        let far = picture(8, 8, painted: [(7, 7)])
        XCTAssertEqual(PuppetDrawList.paintedCells(rgba: far, width: 8, height: 8, cell: 4, cols: 2, rows: 2), [false, false, false, true])
        let clear = picture(8, 8, painted: [])
        XCTAssertEqual(PuppetDrawList.paintedCells(rgba: clear, width: 8, height: 8, cell: 4, cols: 2, rows: 2), [false, false, false, false])
    }

    func testPaintAtACellsEdgeCountsForItsNeighbourToo() {
        // The pixel (3, 0) is the last of the first cell; drawn softly, it reaches into the second.
        let edge = picture(8, 4, painted: [(3, 0)])
        XCTAssertEqual(PuppetDrawList.paintedCells(rgba: edge, width: 8, height: 4, cell: 4, cols: 2, rows: 1), [true, true])
        let inside = picture(8, 4, painted: [(1, 1)])
        XCTAssertEqual(PuppetDrawList.paintedCells(rgba: inside, width: 8, height: 4, cell: 4, cols: 2, rows: 1), [true, false])
    }

    func testAGridLargerThanItsPictureIsRead() {
        // 10 pixels across with cells of 4: three cells, the last half outside the picture.
        let pixels = picture(10, 4, painted: [(9, 3)])
        XCTAssertEqual(PuppetDrawList.paintedCells(rgba: pixels, width: 10, height: 4, cell: 4, cols: 3, rows: 1), [false, false, true])
        XCTAssertEqual(PuppetDrawList.paintedCells(rgba: [], width: 10, height: 4, cell: 4, cols: 3, rows: 1), [false, false, false])
        XCTAssertEqual(PuppetDrawList.paintedCells(rgba: pixels, width: 10, height: 4, cell: 0, cols: 3, rows: 1), [false, false, false])
    }

    func testTrianglesAreCutAsTheWorkshopCutsThem() {
        // Two cells side by side: corners 0 1 2 above, 3 4 5 below.
        XCTAssertEqual(PuppetDrawList.indices(cols: 2, rows: 1, painted: [true, false]), [0, 1, 4, 0, 4, 3])
        XCTAssertEqual(PuppetDrawList.indices(cols: 2, rows: 1, painted: [true, true]), [0, 1, 4, 0, 4, 3, 1, 2, 5, 1, 5, 4])
        XCTAssertEqual(PuppetDrawList.indices(cols: 1, rows: 2, painted: [false, true]), [2, 3, 5, 2, 5, 4])
        XCTAssertTrue(PuppetDrawList.indices(cols: 2, rows: 1, painted: [true]).isEmpty, "a list that is not the grid's")
        XCTAssertTrue(PuppetDrawList.indices(cols: 300, rows: 300, painted: [Bool](repeating: true, count: 90_000)).isEmpty,
                      "more corners than a sixteen-bit number counts")
    }

    // MARK: - A sleeve that is folded over

    /// Three cells side by side, `cell` pixels each, with its columns where they are told to be: corners 0 1 2 3
    /// above, 4 5 6 7 below.
    private func strip(_ columns: [Double], cell: Double = 10) -> [Double] {
        columns.flatMap { [$0, 0] } + columns.flatMap { [$0, cell] }
    }

    private let three = PuppetDrawList.indices(cols: 3, rows: 1, painted: [true, true, true])

    func testNothingIsLeftOutOfAPictureThatIsNotFolded() {
        XCTAssertNil(PuppetDrawList.unfolded(three[...], corners: strip([0, 10, 20, 30])))
        XCTAssertNil(PuppetDrawList.unfolded(three[...], corners: strip([0, 10, 10.5, 30])), "pressed thin, but nothing shows its back")
        XCTAssertNil(PuppetDrawList.unfolded([], corners: strip([0, 10, 20, 30])))
    }

    func testAFoldHidesOnlyWhatShowsItsBack() throws {
        // The middle cell is turned over; the first is as wide as ever, the last pressed to a tenth of it.
        XCTAssertEqual(PuppetDrawList.unfolded(three[...], corners: strip([0, 12, 9, 10])), [0, 1, 5, 0, 5, 4, 2, 3, 7, 2, 7, 6])
        // All of it turned over: nothing is left.
        XCTAssertEqual(PuppetDrawList.unfolded(three[...], corners: strip([30, 20, 10, 0])), [])
    }

    /// A sleeve is bent further and further, until it folds inside the elbow. Whatever the fold hides,
    /// no spot of the sleeve is left bare: the wall behind him would show there as a bright dot.
    func testNoLightShowsThroughAFold() {
        let cols = 14, rows = 6, cell = 10.0
        let all = PuppetDrawList.indices(cols: cols, rows: rows, painted: [Bool](repeating: true, count: cols * rows))
        var folds = 0
        for bend in [0.6, 1.4, 1.8, 2.2, 2.6] {
            // The elbow is in the middle of it, and the bend is spread over a hand's breadth.
            var corners: [Double] = []
            for row in 0...rows {
                for col in 0...cols {
                    let along = Double(col) * cell - 70, across = Double(row) * cell - 30
                    let turned = bend * min(1, max(0, along / 40 + 0.5))
                    corners.append(along * cos(turned) - across * sin(turned))
                    corners.append(along * sin(turned) + across * cos(turned))
                }
            }
            let kept = PuppetDrawList.unfolded(all[...], corners: corners)
            if kept != nil { folds += 1 }
            let whole = painted(all, corners), seen = painted(kept ?? all, corners)
            let bare = zip(whole, seen).filter { $0 > 0 && $1 <= 0 }.count
            XCTAssertEqual(bare, 0, "bent by \(bend)")
            XCTAssertGreaterThan(whole.filter { $0 > 0 }.count, 3_000, "this looks past the sleeve")
        }
        XCTAssertEqual(folds, 4, "how often the sleeve folds")
    }

    /// How often these triangles paint each of 100 by 100 spots round the elbow, half a pixel apart. One
    /// that shows its back counts against it.
    private func painted(_ triangles: [UInt16], _ corners: [Double]) -> [Int] {
        let first = -24.87, step = 0.5
        var times = [Int](repeating: 0, count: 100 * 100)
        for at in stride(from: 0, to: triangles.count, by: 3) {
            let a = 2 * Int(triangles[at]), b = 2 * Int(triangles[at + 1]), c = 2 * Int(triangles[at + 2])
            let (ax, ay, bx, by, cx, cy) = (corners[a], corners[a + 1], corners[b], corners[b + 1], corners[c], corners[c + 1])
            let front = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax) > 0 ? 1.0 : -1.0
            let left = max(0, Int(((min(ax, bx, cx) - first) / step).rounded(.up))), right = min(99, Int(((max(ax, bx, cx) - first) / step).rounded(.down)))
            let top = max(0, Int(((min(ay, by, cy) - first) / step).rounded(.up))), bottom = min(99, Int(((max(ay, by, cy) - first) / step).rounded(.down)))
            guard left <= right, top <= bottom else { continue }
            for row in top...bottom {
                let y = first + Double(row) * step
                for col in left...right {
                    let x = first + Double(col) * step
                    if front * ((bx - ax) * (y - ay) - (by - ay) * (x - ax)) > 0,
                       front * ((cx - bx) * (y - by) - (cy - by) * (x - bx)) > 0,
                       front * ((ax - cx) * (y - cy) - (ay - cy) * (x - cx)) > 0 { times[row * 100 + col] += Int(front) }
                }
            }
        }
        return times
    }

    /// Its triangles go into the moment's own list, one item's after the other's, and all others are
    /// drawn from the kit's.
    func testAFoldedPictureIsDrawnFromTheMomentsOwnList() {
        let numbers = PuppetDrawList.quad + three
        let sleeve = PuppetArt(texture: 3, width: 30, height: 10, cell: 10, cols: 3, rows: 1, indexStart: 6, indexCount: 18)
        let art = ["rival-reachu": sleeve, "rival-bent": sleeve]
        func item(_ name: String, _ columns: [Double]) -> PuppetItem { .mesh(name: name, cols: 3, rows: 1, vertices: strip(columns), alpha: 1) }
        var moment = PuppetMoment()
        for _ in 0..<2 {        // again: nothing is left of the moment before
            PuppetDrawList.build([item("rival-bent", [0, 12, 9, 10]), item("rival-reachu", [0, 10, 20, 30]), item("rival-reachu", [30, 20, 10, 0]),
                                  item("rival-reachu", [0, 12, 9, 14])], art: art, numbers: numbers, plate: nil, into: &moment)
            XCTAssertEqual(moment.draws, [PuppetDraw(texture: 3, indexStart: 0, indexCount: 12, baseVertex: 0, isFolded: true),
                                          PuppetDraw(texture: 3, indexStart: 6, indexCount: 18, baseVertex: 8),
                                          PuppetDraw(texture: 3, indexStart: 12, indexCount: 12, baseVertex: 16, isFolded: true)])
            XCTAssertEqual(moment.folded, [0, 1, 5, 0, 5, 4, 2, 3, 7, 2, 7, 6] + [0, 1, 5, 0, 5, 4, 2, 3, 7, 2, 7, 6])
            XCTAssertEqual(moment.vertices.count, 24 * PuppetDrawList.floatsPerVertex, "no corners of what shows only its back")
        }
    }

    // MARK: - One moment

    /// The kit's numbers in these tests: a four-cornered picture's, then a grid of two cells and one of one.
    private let numbers = PuppetDrawList.quad + PuppetDrawList.indices(cols: 2, rows: 1, painted: [true, true])
        + PuppetDrawList.indices(cols: 2, rows: 1, painted: [true, false])

    private func moment(_ items: [PuppetItem], art: [String: PuppetArt], plate: Int?) -> (vertices: [Float], draws: [PuppetDraw]) {
        var moment = PuppetMoment()
        PuppetDrawList.build(items, art: art, numbers: numbers, plate: plate, into: &moment)
        XCTAssertTrue(moment.folded.isEmpty)
        return (moment.vertices, moment.draws)
    }

    func testThePlateFillsThePainting() {
        var (vertices, draws) = moment([], art: [:], plate: 7)
        XCTAssertEqual(draws, [PuppetDraw(texture: 7, indexStart: 0, indexCount: 6, baseVertex: 0)])
        let all = corners(vertices)
        XCTAssertEqual(all.count, 4)
        assertCorner(all[0], 0, 0, 0, 0)
        assertCorner(all[1], 1920, 0, 1, 0)
        assertCorner(all[2], 1920, 1080, 1, 1)
        assertCorner(all[3], 0, 1080, 0, 1)

        (vertices, draws) = moment([], art: [:], plate: nil)
        XCTAssertTrue(vertices.isEmpty)
        XCTAssertTrue(draws.isEmpty)
    }

    func testASpriteStandsOnItsAnchor() {
        // A piece 10 by 20 pixels whose foot is the pixel (5, 19), set on the point (100, 200).
        let art = ["wPA": PuppetArt(texture: 3, width: 10, height: 20, anchorX: 5, anchorY: 19)]
        let (vertices, draws) = moment([.sprite(name: "wPA", x: 100, y: 200, scale: 1, alpha: 0.5, turn: 0)], art: art, plate: nil)
        XCTAssertEqual(draws, [PuppetDraw(texture: 3, indexStart: 0, indexCount: 6, baseVertex: 0)])
        let all = corners(vertices)
        // The foot pixel's middle is the point (100, 200) as the workshop counts, (100.5, 200.5) as the chip counts.
        assertCorner(all[0], 95, 181, 0, 0, 0.5)
        assertCorner(all[1], 105, 181, 1, 0, 0.5)
        assertCorner(all[2], 105, 201, 1, 1, 0.5)
        assertCorner(all[3], 95, 201, 0, 1, 0.5)
    }

    func testASpriteIsScaledAndTurnedAboutItsAnchor() {
        let art = ["hand": PuppetArt(texture: 1, width: 10, height: 20, anchorX: 5, anchorY: 19)]
        var all = corners(moment([.sprite(name: "hand", x: 100, y: 200, scale: 2, alpha: 1, turn: 0)], art: art, plate: nil).vertices)
        assertCorner(all[0], 100 - 11 + 0.5, 200 - 39 + 0.5, 0, 0)
        assertCorner(all[2], 100 + 9 + 0.5, 200 + 1 + 0.5, 1, 1)

        // A quarter turn clockwise on the screen: the picture's right now points down, its top to the right.
        all = corners(moment([.sprite(name: "hand", x: 100, y: 200, scale: 1, alpha: 1, turn: .pi / 2)], art: art, plate: nil).vertices)
        assertCorner(all[0], 100 + 19.5 + 0.5, 200 - 5.5 + 0.5, 0, 0)
        assertCorner(all[1], 100 + 19.5 + 0.5, 200 + 4.5 + 0.5, 1, 0)
        assertCorner(all[2], 100 - 0.5 + 0.5, 200 + 4.5 + 0.5, 1, 1)
        assertCorner(all[3], 100 - 0.5 + 0.5, 200 - 5.5 + 0.5, 0, 1)
    }

    func testAMeshShowsItsPictureOnTheBentGrid() {
        // A picture 30 by 20 with cells of 20: two cells across (the second half outside), one down.
        let art = ["rival-body": PuppetArt(texture: 2, width: 30, height: 20, cell: 20, cols: 2, rows: 1, indexStart: 6, indexCount: 12)]
        let grid: [Double] = [10, 10, 30, 12, 50, 10,
                              10, 30, 31, 33, 50, 30]
        let (vertices, draws) = moment([.mesh(name: "rival-body", cols: 2, rows: 1, vertices: grid, alpha: 1)], art: art, plate: 0)
        XCTAssertEqual(draws, [PuppetDraw(texture: 0, indexStart: 0, indexCount: 6, baseVertex: 0),
                               PuppetDraw(texture: 2, indexStart: 6, indexCount: 12, baseVertex: 4)])
        let all = corners(vertices)
        XCTAssertEqual(all.count, 4 + 6)
        assertCorner(all[4], 10.5, 10.5, 0.5 / 30, 0.5 / 20)
        assertCorner(all[5], 30.5, 12.5, 20.5 / 30, 0.5 / 20)
        assertCorner(all[6], 50.5, 10.5, 40.5 / 30, 0.5 / 20)
        assertCorner(all[7], 10.5, 30.5, 0.5 / 30, 20.5 / 20)
        assertCorner(all[8], 31.5, 33.5, 20.5 / 30, 20.5 / 20)
        assertCorner(all[9], 50.5, 30.5, 40.5 / 30, 20.5 / 20)
    }

    func testWhatTheKitDoesNotHaveIsLeftOut() {
        let art = ["rival-body": PuppetArt(texture: 2, width: 30, height: 20, cell: 20, cols: 2, rows: 1, indexStart: 6, indexCount: 12),
                   "empty": PuppetArt(texture: 4, width: 30, height: 20, cell: 20, cols: 2, rows: 1, indexStart: 18, indexCount: 0),
                   "rival-lids": PuppetArt(texture: 6, width: 30, height: 20, cell: 20, cols: 2, rows: 1, indexStart: 18, indexCount: 12),
                   "shadow": PuppetArt(texture: 5, width: 8, height: 4, anchorX: 4, anchorY: 2)]
        let grid = [Double](repeating: 0, count: 12)
        let (vertices, draws) = moment([
            .mesh(name: "rival-body", cols: 3, rows: 1, vertices: [Double](repeating: 0, count: 16), alpha: 1),   // another grid
            .mesh(name: "rival-body", cols: 2, rows: 1, vertices: [Double](repeating: 0, count: 10), alpha: 1),   // too few corners
            .mesh(name: "rival-body", cols: 2, rows: 1, vertices: grid, alpha: 0),                                // not to be seen
            .mesh(name: "empty", cols: 2, rows: 1, vertices: grid, alpha: 1),                                     // no paint
            .mesh(name: "rival-lids", cols: 2, rows: 1, vertices: grid, alpha: 1),                                // not in the kit's numbers
            .mesh(name: "player-body", cols: 2, rows: 1, vertices: grid, alpha: 1),                               // unknown
            .sprite(name: "bQA", x: 1, y: 1, scale: 1, alpha: 1, turn: 0),                                        // unknown
            .sprite(name: "shadow", x: 1, y: 1, scale: 1, alpha: 0, turn: 0),                                     // not to be seen
            .sprite(name: "shadow", x: 1, y: 1, scale: 0, alpha: 1, turn: 0),                                     // no size
            .sprite(name: "shadow", x: 20, y: 30, scale: 1, alpha: 3, turn: 0),
        ], art: art, plate: nil)
        XCTAssertEqual(draws, [PuppetDraw(texture: 5, indexStart: 0, indexCount: 6, baseVertex: 0)])
        XCTAssertEqual(vertices.count, 4 * PuppetDrawList.floatsPerVertex)
        XCTAssertEqual(vertices[4], 1, "never more than solid")
    }

    /// Shut eyes whose picture the kit does not have: the body is drawn, and nothing over it.
    func testShutEyesWithoutAPictureAreLeftOut() {
        let art = ["rival-body": PuppetArt(texture: 2, width: 30, height: 20, cell: 20, cols: 2, rows: 1, indexStart: 6, indexCount: 12)]
        let grid = [Double](repeating: 3, count: 12)
        let draws = moment([.mesh(name: "rival-body", cols: 2, rows: 1, vertices: grid, alpha: 1),
                            .mesh(name: "rival-lids", cols: 2, rows: 1, vertices: grid, alpha: 0.8)], art: art, plate: nil).draws
        XCTAssertEqual(draws, [PuppetDraw(texture: 2, indexStart: 6, indexCount: 12, baseVertex: 0)])
    }

    func testItemsKeepTheirOrderAndTheirOwnCorners() {
        let art = ["shadow": PuppetArt(texture: 5, width: 8, height: 4, anchorX: 4, anchorY: 2),
                   "wKA": PuppetArt(texture: 6, width: 10, height: 30, anchorX: 5, anchorY: 28),
                   "rival-arm": PuppetArt(texture: 9, width: 28, height: 14, cell: 14, cols: 2, rows: 1, indexStart: 6, indexCount: 6)]
        let (vertices, draws) = moment([
            .sprite(name: "shadow", x: 10, y: 10, scale: 1, alpha: 1, turn: 0),
            .sprite(name: "wKA", x: 10, y: 10, scale: 0.4, alpha: 1, turn: 0.1),
            .mesh(name: "rival-arm", cols: 2, rows: 1, vertices: [Double](repeating: 5, count: 12), alpha: 0.8),
            .sprite(name: "shadow", x: 40, y: 10, scale: 1, alpha: 1, turn: 0),
        ], art: art, plate: 0)
        XCTAssertEqual(draws.map(\.texture), [0, 5, 6, 9, 5])
        XCTAssertEqual(draws.map(\.baseVertex), [0, 4, 8, 12, 18])
        XCTAssertEqual(vertices.count, 22 * PuppetDrawList.floatsPerVertex)
        // Every corner's number stays within its own item, so one list of numbers serves them all.
        XCTAssertEqual(draws[3].indexStart, 6)
        XCTAssertEqual(draws[4].indexStart, 0)
    }

    // MARK: - A film of what he feels

    /// A film shows the picture of its moment. The first is up at once, and the last one stays.
    func testAFilmShowsThePictureOfItsMoment() {
        let film = PuppetArt.Film(fps: 60, pictures: 90)
        XCTAssertEqual(film.picture(after: -1), 0)
        XCTAssertEqual(film.picture(after: 0), 0)
        XCTAssertEqual(film.picture(after: 0.9 / 60), 0)
        for picture in 0..<90 { XCTAssertEqual(film.picture(after: Double(picture) / 60), picture, "it begins with its own moment") }
        XCTAssertEqual(film.picture(after: 1.5), 89)
        XCTAssertEqual(film.picture(after: 3600), 89)
    }

    /// It lies in the painting from edge to edge, however many cells its grid has, and bends with it.
    func testAFilmIsStretchedOverItsGrid() {
        // 60 by 40 pixels on two cells by one: 30 pixels to a cell.
        var numbers = PuppetDrawList.quad
        var art = PuppetArt(texture: 1, width: 60, height: 40)
        (art.cols, art.rows, art.indexStart, art.indexCount) = (2, 1, numbers.count, 12)
        art.film = PuppetArt.Film(fps: 60, pictures: 10)
        numbers += PuppetDrawList.indices(cols: 2, rows: 1, painted: [true, true])
        let grid: [Double] = [100, 200, 130, 198, 160, 200,
                              100, 240, 131, 240, 160, 240]
        func shown(_ item: PuppetItem) -> PuppetMoment {
            var moment = PuppetMoment()
            PuppetDrawList.build([item], art: ["rival-lost": art], numbers: numbers, plate: 0, into: &moment)
            return moment
        }
        let moment = shown(.film(name: "rival-lost", cols: 2, rows: 1, vertices: grid, alpha: 0.25, seconds: 0.055))
        XCTAssertEqual(moment.draws, [PuppetDraw(texture: 0, indexStart: 0, indexCount: 6, baseVertex: 0),
                                      PuppetDraw(texture: 1, picture: 3, indexStart: 6, indexCount: 12, baseVertex: 4)])
        let all = corners(moment.vertices)
        XCTAssertEqual(all.count, 4 + 6)
        assertCorner(all[4], 100.5, 200.5, 0.5 / 60, 0.5 / 40, 0.25)
        assertCorner(all[5], 130.5, 198.5, 30.5 / 60, 0.5 / 40, 0.25)
        assertCorner(all[6], 160.5, 200.5, 60.5 / 60, 0.5 / 40, 0.25)
        assertCorner(all[7], 100.5, 240.5, 0.5 / 60, 40.5 / 40, 0.25)
        assertCorner(all[8], 131.5, 240.5, 30.5 / 60, 40.5 / 40, 0.25)
        assertCorner(all[9], 160.5, 240.5, 60.5 / 60, 40.5 / 40, 0.25)

        // What can't be shown is left out, and the painting is drawn all the same.
        let left = [PuppetItem.film(name: "rival-lost", cols: 2, rows: 1, vertices: grid, alpha: 0, seconds: 0),
                    .film(name: "rival-lost", cols: 1, rows: 1, vertices: [Double](repeating: 0, count: 8), alpha: 1, seconds: 0),
                    .film(name: "rival-lost", cols: 2, rows: 1, vertices: [Double](grid.dropLast(2)), alpha: 1, seconds: 0),
                    .film(name: "rival-won", cols: 2, rows: 1, vertices: grid, alpha: 1, seconds: 0)]
        for item in left { XCTAssertEqual(shown(item).draws.count, 1, "\(item)") }
        art.film = nil
        XCTAssertEqual(shown(.film(name: "rival-lost", cols: 2, rows: 1, vertices: grid, alpha: 1, seconds: 0)).draws.count, 1, "a picture is no film")
    }

    // MARK: - Where the painting lies on the phone

    func testThePaintingIsPlacedLikeTheFilmsWere() {
        // A view 800 by 400 points; the painting overflows it: 900 by 506.25 points, from (-50, -30).
        let place = PuppetDrawList.placement(frame: (x: -50, y: -30, width: 900, height: 506.25), view: (width: 800, height: 400))
        func drawn(_ x: Float, _ y: Float) -> (Float, Float) { (x * place.scaleX + place.offsetX, y * place.scaleY + place.offsetY) }
        let topLeft = drawn(0, 0), bottomRight = drawn(1920, 1080), middle = drawn(960, 540)
        XCTAssertEqual(topLeft.0, -1.125, accuracy: 1e-5)
        XCTAssertEqual(topLeft.1, 1.15, accuracy: 1e-5)
        XCTAssertEqual(bottomRight.0, 1.125, accuracy: 1e-5)
        XCTAssertEqual(bottomRight.1, -1.38125, accuracy: 1e-5)
        XCTAssertEqual(middle.0, 0, accuracy: 1e-5)
        XCTAssertEqual(middle.1, 1 - 2 * (-30 + 253.125) / 400, accuracy: 1e-5)

        // A painting that fills its view exactly runs from corner to corner.
        let whole = PuppetDrawList.placement(frame: (x: 0, y: 0, width: 640, height: 360), view: (width: 640, height: 360))
        XCTAssertEqual(whole.scaleX * 1920 + whole.offsetX, 1, accuracy: 1e-5)
        XCTAssertEqual(whole.scaleY * 1080 + whole.offsetY, -1, accuracy: 1e-5)
        XCTAssertEqual(whole.offsetX, -1, accuracy: 1e-6)
        XCTAssertEqual(whole.offsetY, 1, accuracy: 1e-6)

        let none = PuppetDrawList.placement(frame: (x: 0, y: 0, width: 10, height: 10), view: (width: 0, height: 0))
        XCTAssertEqual(none.scaleX, 0)
        XCTAssertEqual(none.scaleY, 0)
    }
}
