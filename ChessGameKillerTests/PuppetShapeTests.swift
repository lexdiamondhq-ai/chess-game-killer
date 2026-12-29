import Metal
import UIKit
import XCTest
@testable import ChessGameKiller

/// Both players' shape for the weather behind a living painting, drawn by the graphics chip
/// (`PuppetShape`). What it is made of is checked without a chip, in `PuppetCoverTests`.
@MainActor
final class PuppetShapeTests: XCTestCase {
    private let start = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
    private let width = PuppetShape.width, height = PuppetShape.height

    /// A machine without a graphics chip can prove nothing about the drawing: its tests are skipped.
    private func needChip() throws {
        try XCTSkipIf(PuppetKit.chip == nil, "No graphics chip on this machine")
    }

    /// Draws the shape at one moment and reads it back, one gray for each place.
    private func grays(_ shape: PuppetShape, _ items: [PuppetItem]) throws -> [UInt8] {
        let (device, queue, _) = try PuppetKit.shop.get()
        // Rows of a length that every chip takes.
        let row = 768
        let page = try XCTUnwrap(device.makeBuffer(length: row * height, options: .storageModeShared))
        let commands = try XCTUnwrap(queue.makeCommandBuffer())
        let picture = try XCTUnwrap(shape.draw(items, with: commands))
        let copy = try XCTUnwrap(commands.makeBlitCommandEncoder())
        copy.copy(from: picture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: width, height: height, depth: 1),
                  to: page, destinationOffset: 0, destinationBytesPerRow: row, destinationBytesPerImage: row * height)
        copy.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        XCTAssertNil(commands.error)
        let bytes = UnsafeRawBufferPointer(start: page.contents(), count: row * height)
        var all = [UInt8]()
        for y in 0..<height { all.append(contentsOf: bytes[(y * row)..<(y * row + width)]) }
        return all
    }

    /// How much of a place the weather leaves alone, as its shader reads a gray.
    private func hidden(_ gray: UInt8) -> Double {
        let t = min(1, max(0, (Double(gray) / 255 - 0.30) / 0.32))
        return t * t * (3 - 2 * t)
    }

    /// The shader is compiled on the phone, so a slip in it wouldn't stop the build.
    func testTheShaderCanDrawTheShape() throws {
        try needChip()
        let library = try PuppetKit.shop.get().library
        for name in ["puppetHidesStill", "puppetHidesPainted", "puppetHidesWhole", "puppetHidesFilm"] {
            XCTAssertNotNil(library.makeFunction(name: name), name)
        }
    }

    /// While both sit still the weather keeps off the very places it always kept off, and off what the
    /// still's mask was too coarse for: a bow's string, the arrows, the Hunter's horse. When a hand goes
    /// out over the table, it keeps off the arm too, and only while the arm is there.
    func testTheWeatherKeepsOffWhoeverIsThere() throws {
        try needChip()
        for hall in BroadcastHall.allCases {
            let shapes = try XCTUnwrap(BroadcastShapes(hall: hall), hall.rawValue)
            let kit = try PuppetKit(hall, playerColor: "w")
            let scene = kit.scene
            scene.setPosition(PuppetNotation.placement(fen: start))
            let shape = try PuppetShape(kit: kit, shapes: shapes)
            let still = try grays(shape, scene.frame(at: 0, alive: false))

            // The Hunter's table counts as well, so the table is looked at on its own.
            let table = PuppetShape.table(of: hall, playedIn: kit.playArea).insetBy(dx: -24, dy: -24)
            let small = CGFloat(width) / BroadcastLayout.scene.width, finer = width / BroadcastShapes.width
            var bare = 0, more = 0
            for y in 0..<height {
                for x in 0..<width where !table.contains(CGPoint(x: (CGFloat(x) + 0.5) / small, y: (CGFloat(y) + 0.5) / small)) {
                    let change = hidden(still[y * width + x]) - hidden(shapes.rest[y / finer * BroadcastShapes.width + x / finer])
                    if change < -0.5 { bare += 1 } else if change > 0.5 { more += 1 }
                }
            }
            // Out of 230,400 places, a thin line here and there along an edge: 460 to 840 of them.
            XCTAssertLessThan(bare, 1_600, "\(hall.rawValue): the weather is laid over somebody at rest")
            // Up to 4,130, in the Hunter's camp.
            XCTAssertLessThan(more, 6_000, "\(hall.rawValue): the weather keeps off places where nobody is")

            let times = scene.play(at: 1, mover: .rival, from: "a7", to: "a5")
            let out = try grays(shape, scene.frame(at: (times.lift + times.land) / 2, alive: false))
            let reached = still.indices.filter { hidden(still[$0]) < 0.1 && hidden(out[$0]) > 0.9 }.count
            XCTAssertGreaterThan(reached, 240, "\(hall.rawValue): the weather is laid over an arm that is out")
            let home = try grays(shape, scene.frame(at: times.done + 3, alive: false))
            let left = still.indices.filter { abs(hidden(still[$0]) - hidden(home[$0])) > 0.5 }.count
            XCTAssertLessThan(left, 1_200, "\(hall.rawValue): the shape of an arm that is home again stays behind")
        }
    }

    /// The game is over, and both show what they feel, one of them or both in a film of all of him. The weather keeps
    /// off him as he is seen in that very picture: his fist thrown up, his head bowed.
    func testTheWeatherKeepsOffWhoeverIsInAFilm() async throws {
        try needChip()
        let queue = try PuppetKit.shop.get().queue, each = Int(BroadcastLayout.scene.width) / width
        for hall in BroadcastHall.allCases {
            let kit = try PuppetKit(hall, playerColor: "w"), scene = kit.scene
            let shape = try PuppetShape(kit: kit, shapes: try XCTUnwrap(BroadcastShapes(hall: hall), hall.rawValue))
            for loser in PuppetSide.allCases {
                scene.setPosition(PuppetNotation.placement(fen: start))
                _ = PuppetSceneStage(scene).end(at: 0, loser: loser)
                let began = try PuppetSide.allCases.map { try XCTUnwrap(scene.feels[$0]).from }.max() ?? 0
                let items = scene.frame(at: began + 1.2, alive: false)
                // Without them: a chair, his animal, the pieces.
                let bare = try grays(shape, items.filter { if case .film = $0 { return false } else { return true } })
                var films: [(art: PuppetArt, picture: Int, x: Int, y: Int)] = []
                for case let .film(name, _, _, corners, alpha, seconds) in items {
                    let art = try XCTUnwrap(kit.art[name], name), film = kit.films[art.texture]
                    let picture = try XCTUnwrap(art.film).picture(after: seconds)
                    XCTAssertEqual(alpha, 1, accuracy: 1e-9, "\(hall.rawValue): \(name)")
                    let deadline = ContinuousClock.now + .seconds(20)
                    film.want(picture)
                    while !film.has(picture), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(5)) }
                    XCTAssertNil(film.failure, name)
                    if art.hides == .whole { films.append((art, picture, Int(corners[0].rounded()), Int(corners[1].rounded()))) }
                }
                XCTAssertFalse(films.isEmpty, "\(hall.rawValue): nobody is seen in a film of all of him")
                let seen = try grays(shape, items)

                // How solid he is in each place, from the film's own lower half.
                var solid = [Double](repeating: 0, count: width * height)
                for film in films {
                    let commands = try XCTUnwrap(queue.makeCommandBuffer())
                    let light = try XCTUnwrap(kit.films[film.art.texture].take(film.picture, until: commands)).light
                    var pixels = [UInt8](repeating: 0, count: light.width * light.height)
                    light.getBytes(&pixels, bytesPerRow: light.width, from: MTLRegionMake2D(0, 0, light.width, light.height), mipmapLevel: 0)
                    commands.commit()
                    let own = light.height / 2
                    for y in 0..<own {
                        for x in 0..<light.width {
                            let (col, row) = ((film.x + x) / each, (film.y + y) / each)
                            guard film.x + x >= 0, film.y + y >= 0, col < width, row < height else { continue }
                            let gray = (Double(pixels[(own + y) * light.width + x]) - 16) * 255 / 219
                            solid[row * width + col] += min(1, max(0, (gray - 3) / 249)) / Double(each * each)
                        }
                    }
                }
                var off = 0, his = 0
                for at in seen.indices where solid[at] > 0.02 {
                    his += 1
                    let expected = Double(bare[at]) + (255 - Double(bare[at])) * min(1, solid[at])
                    if abs(Double(seen[at]) - expected) > 48 { off += 1 }
                }
                XCTAssertGreaterThan(his, 6_000, "\(hall.rawValue), \(loser) has lost: somebody is in his film")
                // A thin line here and there along his edge.
                XCTAssertLessThan(off, his / 50, "\(hall.rawValue), \(loser) has lost: the weather lies over him, or keeps off where nobody is")
            }
        }
    }

    /// In the Hunter's camp the weather paints the whole wood anew, his table too, with the pieces of
    /// the still on it. The real game has to show there all the same: on the board, in a hand, and
    /// beside the board once a piece is taken.
    func testTheWeatherNeverLiesOverAPiece() throws {
        try needChip()
        let game: [(mover: PuppetSide, from: String, to: String, takes: Bool)] = [
            (.player, "e2", "e4", false), (.rival, "d7", "d5", false), (.player, "e4", "d5", true), (.rival, "d8", "d5", true),
            (.player, "b1", "c3", false), (.rival, "d5", "a2", true), (.player, "c3", "a2", true),
        ]
        func gray(_ map: [UInt8], _ wide: Int, _ high: Int, _ x: Double, _ y: Double) -> UInt8 {
            let col = Int(x * Double(wide) / Double(BroadcastLayout.scene.width)), row = Int(y * Double(high) / Double(BroadcastLayout.scene.height))
            return map[min(high - 1, max(0, row)) * wide + min(wide - 1, max(0, col))]
        }
        for hall in BroadcastHall.allCases {
            let shapes = try XCTUnwrap(BroadcastShapes(hall: hall), hall.rawValue)
            // Where the weather paints over the still.
            let ours = try XCTUnwrap(shapes.mask("ours"), hall.rawValue)
            let kit = try PuppetKit(hall, playerColor: "w")
            kit.scene.setPosition(PuppetNotation.placement(fen: start))
            let shape = try PuppetShape(kit: kit, shapes: shapes)
            var time = 1.0, looked = 0
            for move in game {
                let times = kit.scene.play(at: time, mover: move.mover, from: move.from, to: move.to, capture: move.takes ? move.to : nil)
                for moment in [times.lift + 0.1, (times.lift + times.land) / 2, times.done] {
                    let items = kit.scene.frame(at: moment, alive: false)
                    let people = try grays(shape, items)
                    for case let .sprite(name, x, y, _, alpha, _) in items where alpha > 0.5 && kit.art[name]?.hides == .piece {
                        // Just over its foot, and about where a pawn's head is.
                        for up in [3.0, 14.0] {
                            let own = Double(gray(ours.pixels, ours.width, ours.height, x, y - up)) / 255
                            let over = own * (1 - hidden(gray(people, width, height, x, y - up)))
                            XCTAssertLessThan(over, 0.1, "\(hall.rawValue), \(move.from) to \(move.to): the weather lies over \(name) at \(x), \(y)")
                            looked += 1
                        }
                    }
                }
                time = times.done + 0.2
            }
            XCTAssertGreaterThan(looked, 1_000, hall.rawValue)
        }
    }
}
