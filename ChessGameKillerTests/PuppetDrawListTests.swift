import XCTest
@testable import ChessGameKiller

/// From what the living painting shows at one moment to what the graphics chip draws: which cells
/// of a bent picture hold paint, their triangles, and every corner's place.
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

    // MARK: - One moment

    func testThePlateFillsThePainting() {
        var vertices: [Float] = [], draws: [PuppetDraw] = []
        PuppetDrawList.build([], art: [:], plate: 7, vertices: &vertices, draws: &draws)
        XCTAssertEqual(draws, [PuppetDraw(texture: 7, indexStart: 0, indexCount: 6, baseVertex: 0)])
        let all = corners(vertices)
        XCTAssertEqual(all.count, 4)
        assertCorner(all[0], 0, 0, 0, 0)
        assertCorner(all[1], 1920, 0, 1, 0)
        assertCorner(all[2], 1920, 1080, 1, 1)
        assertCorner(all[3], 0, 1080, 0, 1)

        PuppetDrawList.build([], art: [:], plate: nil, vertices: &vertices, draws: &draws)
        XCTAssertTrue(vertices.isEmpty)
        XCTAssertTrue(draws.isEmpty)
    }

    func testASpriteStandsOnItsAnchor() {
        // A piece 10 by 20 pixels whose foot is the pixel (5, 19), set on the point (100, 200).
        let art = ["wPA": PuppetArt(texture: 3, width: 10, height: 20, anchorX: 5, anchorY: 19)]
        var vertices: [Float] = [], draws: [PuppetDraw] = []
        PuppetDrawList.build([.sprite(name: "wPA", x: 100, y: 200, scale: 1, alpha: 0.5, turn: 0)], art: art, plate: nil,
                             vertices: &vertices, draws: &draws)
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
        var vertices: [Float] = [], draws: [PuppetDraw] = []
        PuppetDrawList.build([.sprite(name: "hand", x: 100, y: 200, scale: 2, alpha: 1, turn: 0)], art: art, plate: nil,
                             vertices: &vertices, draws: &draws)
        var all = corners(vertices)
        assertCorner(all[0], 100 - 11 + 0.5, 200 - 39 + 0.5, 0, 0)
        assertCorner(all[2], 100 + 9 + 0.5, 200 + 1 + 0.5, 1, 1)

        // A quarter turn clockwise on the screen: the picture's right now points down, its top to the right.
        PuppetDrawList.build([.sprite(name: "hand", x: 100, y: 200, scale: 1, alpha: 1, turn: .pi / 2)], art: art, plate: nil,
                             vertices: &vertices, draws: &draws)
        all = corners(vertices)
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
        var vertices: [Float] = [], draws: [PuppetDraw] = []
        PuppetDrawList.build([.mesh(name: "rival-body", cols: 2, rows: 1, vertices: grid, alpha: 1)], art: art, plate: 0,
                             vertices: &vertices, draws: &draws)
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
                   "shadow": PuppetArt(texture: 5, width: 8, height: 4, anchorX: 4, anchorY: 2)]
        let grid = [Double](repeating: 0, count: 12)
        var vertices: [Float] = [], draws: [PuppetDraw] = []
        PuppetDrawList.build([
            .mesh(name: "rival-body", cols: 3, rows: 1, vertices: [Double](repeating: 0, count: 16), alpha: 1),   // another grid
            .mesh(name: "rival-body", cols: 2, rows: 1, vertices: [Double](repeating: 0, count: 10), alpha: 1),   // too few corners
            .mesh(name: "rival-body", cols: 2, rows: 1, vertices: grid, alpha: 0),                                // not to be seen
            .mesh(name: "empty", cols: 2, rows: 1, vertices: grid, alpha: 1),                                     // no paint
            .mesh(name: "player-body", cols: 2, rows: 1, vertices: grid, alpha: 1),                               // unknown
            .sprite(name: "bQA", x: 1, y: 1, scale: 1, alpha: 1, turn: 0),                                        // unknown
            .sprite(name: "shadow", x: 1, y: 1, scale: 1, alpha: 0, turn: 0),                                     // not to be seen
            .sprite(name: "shadow", x: 1, y: 1, scale: 0, alpha: 1, turn: 0),                                     // no size
            .sprite(name: "shadow", x: 20, y: 30, scale: 1, alpha: 3, turn: 0),
        ], art: art, plate: nil, vertices: &vertices, draws: &draws)
        XCTAssertEqual(draws, [PuppetDraw(texture: 5, indexStart: 0, indexCount: 6, baseVertex: 0)])
        XCTAssertEqual(vertices.count, 4 * PuppetDrawList.floatsPerVertex)
        XCTAssertEqual(vertices[4], 1, "never more than solid")
    }

    /// Shut eyes whose picture the kit does not have: the body is drawn, and nothing over it.
    func testShutEyesWithoutAPictureAreLeftOut() {
        let art = ["rival-body": PuppetArt(texture: 2, width: 30, height: 20, cell: 20, cols: 2, rows: 1, indexStart: 6, indexCount: 12)]
        let grid = [Double](repeating: 3, count: 12)
        var vertices: [Float] = [], draws: [PuppetDraw] = []
        PuppetDrawList.build([.mesh(name: "rival-body", cols: 2, rows: 1, vertices: grid, alpha: 1),
                              .mesh(name: "rival-lids", cols: 2, rows: 1, vertices: grid, alpha: 0.8)],
                             art: art, plate: nil, vertices: &vertices, draws: &draws)
        XCTAssertEqual(draws, [PuppetDraw(texture: 2, indexStart: 6, indexCount: 12, baseVertex: 0)])
    }

    func testItemsKeepTheirOrderAndTheirOwnCorners() {
        let art = ["shadow": PuppetArt(texture: 5, width: 8, height: 4, anchorX: 4, anchorY: 2),
                   "wKA": PuppetArt(texture: 6, width: 10, height: 30, anchorX: 5, anchorY: 28),
                   "rival-arm": PuppetArt(texture: 9, width: 28, height: 14, cell: 14, cols: 2, rows: 1, indexStart: 6, indexCount: 6)]
        var vertices: [Float] = [], draws: [PuppetDraw] = []
        PuppetDrawList.build([
            .sprite(name: "shadow", x: 10, y: 10, scale: 1, alpha: 1, turn: 0),
            .sprite(name: "wKA", x: 10, y: 10, scale: 0.4, alpha: 1, turn: 0.1),
            .mesh(name: "rival-arm", cols: 2, rows: 1, vertices: [Double](repeating: 5, count: 12), alpha: 0.8),
            .sprite(name: "shadow", x: 40, y: 10, scale: 1, alpha: 1, turn: 0),
        ], art: art, plate: 0, vertices: &vertices, draws: &draws)
        XCTAssertEqual(draws.map(\.texture), [0, 5, 6, 9, 5])
        XCTAssertEqual(draws.map(\.baseVertex), [0, 4, 8, 12, 18])
        XCTAssertEqual(vertices.count, 22 * PuppetDrawList.floatsPerVertex)
        // Every corner's number stays within its own item, so one list of numbers serves them all.
        XCTAssertEqual(draws[3].indexStart, 6)
        XCTAssertEqual(draws[4].indexStart, 0)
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
