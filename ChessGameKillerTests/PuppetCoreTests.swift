import XCTest
@testable import ChessGameKiller

/// The living painting's engine (PuppetCore.swift) against the workshop's Python it was ported
/// from, on the Cub's kit as it is packed in the app.
///
/// The whole proof runs on Linux (scripts/broadcast/puppet/README.md: six games, 52 million numbers,
/// each one compared). This is its twin on the phone's own arithmetic: one short game from
/// puppet-golden-cub.json (ten moves, with a castling and a take), every item of every frame.
final class PuppetCoreTests: XCTestCase {
    // -- the workshop's numbers

    private struct Golden: Decodable {
        struct Play: Decodable {
            let t: Double
            let mover: String
            let from: String
            let to: String
            let capture: String?
            let rook: [String]?
            let promote: String?
            let lift: Double
            let land: Double
            let done: Double
        }

        /// One item boiled down: a sprite to one number, a mesh to three (its alpha, the sum of its
        /// corners, and that sum again with each corner weighed by its place).
        enum Digest: Decodable {
            case sprite(Double)
            case mesh([Double])

            init(from decoder: Decoder) throws {
                let box = try decoder.singleValueContainer()
                if let one = try? box.decode(Double.self) {
                    self = .sprite(one)
                } else {
                    self = .mesh(try box.decode([Double].self))
                }
            }
        }

        struct Frame: Decodable {
            let t: Double
            let alive: Bool
            /// Which of `headers` lists this frame's items.
            let h: Int
            let d: [Digest]
        }

        let player: String
        let placement: [String: String]
        let plays: [Play]
        /// The position after the last move, and a moment when both hands are home again.
        let final: [String: String]
        let end: Double
        let headers: [String]
        let frames: [Frame]
    }

    /// A file these tests read: in the app, in the tests' own bundle, or, when the engine is tried
    /// without Xcode (scripts/broadcast/puppet), in one of the folders PUPPET_TEST_FILES names.
    private func find(_ name: String, _ ext: String) -> URL? {
        for bundle in [Bundle.main, Bundle(for: PuppetCoreTests.self)] {
            if let url = bundle.url(forResource: name, withExtension: ext) { return url }
        }
        for dir in (ProcessInfo.processInfo.environment["PUPPET_TEST_FILES"] ?? "").split(separator: ":") {
            let url = URL(fileURLWithPath: String(dir)).appendingPathComponent("\(name).\(ext)")
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    private func decode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        let url = try XCTUnwrap(find(name, "json"), "\(name).json is missing")
        return try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }

    private func cub(_ color: Character = "w") throws -> PuppetScene {
        PuppetScene(rig: try decode(PuppetRig.self, "puppet-cub-rig"),
                    pieces: try decode(PuppetPieces.self, "puppet-cub-pieces"), playerColor: color)
    }

    /// The workshop's short game, given to a fresh scene.
    private func played(_ golden: Golden) throws -> PuppetScene {
        let scene = try cub(try XCTUnwrap(golden.player.first))
        scene.setPosition(golden.placement)
        for p in golden.plays {
            scene.play(at: p.t, mover: try XCTUnwrap(PuppetSide(rawValue: p.mover)), from: p.from, to: p.to,
                       capture: p.capture, rook: p.rook.map { (from: $0[0], to: $0[1]) }, promote: p.promote?.first)
        }
        return scene
    }

    private static let start: [String: String] = {
        var out: [String: String] = [:]
        let back = Array("RNBQKBNR")
        for (n, file) in "abcdefgh".enumerated() {
            out["\(file)1"] = "w\(back[n])"
            out["\(file)2"] = "wP"
            out["\(file)7"] = "bP"
            out["\(file)8"] = "b\(back[n])"
        }
        return out
    }()

    private func head(_ item: PuppetItem) -> String {
        switch item {
        case let .mesh(name, cols, rows, _, _): return "m,\(name),\(cols),\(rows)"
        case let .sprite(name, _, _, _, _, _): return "s,\(name)"
        }
    }

    private func numbers(_ items: [PuppetItem]) -> [Double] {
        var out: [Double] = []
        for item in items {
            switch item {
            case let .mesh(_, _, _, vertices, alpha): out += [alpha] + vertices
            case let .sprite(_, x, y, scale, alpha, turn): out += [x, y, scale, alpha, turn]
            }
        }
        return out
    }

    /// The pieces in a frame (not their shadows, not the hands): name, where the foot is, alpha, turn.
    private func pieces(in items: [PuppetItem], of scene: PuppetScene) throws -> [(name: String, x: Double, y: Double, alpha: Double, turn: Double)] {
        let names = Set(try decode(PuppetPieces.self, "puppet-cub-pieces").sprites.keys)
        return items.compactMap { item in
            if case let .sprite(name, x, y, _, alpha, turn) = item, names.contains(name) { return (name, x, y, alpha, turn) }
            return nil
        }
    }

    // -- the kit

    func testEveryPictureTheCubNeedsIsInTheApp() throws {
        XCTAssertTrue(try decode(PuppetRig.self, "puppet-cub-rig").isSound)
        XCTAssertTrue(try decode(PuppetPieces.self, "puppet-cub-pieces").isSound)
        let scene = try cub()
        XCTAssertNotNil(find("puppet-cub-plate", "jpg"), "The Cub's painting is missing")
        let meshes = scene.meshInfo()
        XCTAssertEqual(Set(meshes.keys), ["player-body", "player-patch", "player-arm", "player-armu", "player-rest",
                                          "rival-body", "rival-cover", "rival-arm", "rival-armu", "rival-rest"])
        for name in meshes.keys.sorted() + scene.spriteNames() {
            XCTAssertNotNil(find("puppet-cub-\(name)", "png"), "puppet-cub-\(name).png is missing")
        }
        // 24 pieces, the rival's three hands, the shadow
        XCTAssertEqual(scene.spriteNames().count, 28)
        // a mesh's grid just covers its picture
        for (name, mesh) in meshes {
            XCTAssertGreaterThanOrEqual(Double(mesh.cols) * mesh.cell, mesh.box.w, name)
            XCTAssertLessThan(Double(mesh.cols - 1) * mesh.cell, mesh.box.w, name)
            XCTAssertGreaterThanOrEqual(Double(mesh.rows) * mesh.cell, mesh.box.h, name)
            XCTAssertLessThan(Double(mesh.rows - 1) * mesh.cell, mesh.box.h, name)
        }
        // a piece is held by its foot, the shadow by its middle, a hand by its wrist (inside its picture)
        XCTAssertEqual(scene.spriteAnchor("wKA").x, 68)
        XCTAssertEqual(scene.spriteAnchor("wKA").y, 240)
        XCTAssertEqual(scene.spriteAnchor("shadow").x, 76.5)
        XCTAssertEqual(scene.spriteAnchor("shadow").y, 33.5)
        let wrist = scene.spriteAnchor("rival-hand-open")
        XCTAssertTrue(wrist.x > 0 && wrist.x < 133 && wrist.y > 0 && wrist.y < 69, "\(wrist)")
    }

    // -- the short game

    func testAShortGameIsTheWorkshopsNumberForNumber() throws {
        continueAfterFailure = false
        let golden = try decode(Golden.self, "puppet-golden-cub")
        let scene = try cub(try XCTUnwrap(golden.player.first))
        scene.setPosition(golden.placement)
        XCTAssertEqual(golden.plays.count, 10)
        for p in golden.plays {
            let got = scene.play(at: p.t, mover: try XCTUnwrap(PuppetSide(rawValue: p.mover)), from: p.from, to: p.to,
                                 capture: p.capture, rook: p.rook.map { (from: $0[0], to: $0[1]) }, promote: p.promote?.first)
            XCTAssertEqual(got.lift, p.lift, accuracy: 1e-9, "\(p.from)\(p.to) leaves its square")
            XCTAssertEqual(got.land, p.land, accuracy: 1e-9, "\(p.from)\(p.to) stands")
            XCTAssertEqual(got.done, p.done, accuracy: 1e-9, "\(p.from)\(p.to): the hand is home")
        }
        XCTAssertGreaterThan(golden.frames.count, 100)
        var compared = 0
        for frame in golden.frames {
            let items = scene.frame(at: frame.t, alive: frame.alive)
            XCTAssertEqual(items.map(head).joined(separator: ";"), golden.headers[frame.h], "what is drawn at \(frame.t)")
            XCTAssertEqual(items.count, frame.d.count)
            for (k, item) in items.enumerated() {
                switch (item, frame.d[k]) {
                case let (.sprite(name, x, y, scale, alpha, turn), .sprite(want)):
                    XCTAssertEqual(x + 2 * y + 300 * scale + 500 * alpha + 700 * turn, want, accuracy: 1e-5, "\(name) at \(frame.t)")
                case let (.mesh(name, _, _, vertices, alpha), .mesh(want)):
                    var sum = 0.0, weighed = 0.0
                    for (n, v) in vertices.enumerated() {
                        sum += v
                        weighed += v * Double(n % 7 + 1)
                    }
                    XCTAssertEqual(alpha, want[0], accuracy: 1e-6, "\(name) at \(frame.t)")
                    XCTAssertEqual(sum, want[1], accuracy: 1e-4, "\(name) at \(frame.t)")
                    XCTAssertEqual(weighed, want[2], accuracy: 1e-4, "\(name) at \(frame.t)")
                default:
                    XCTFail("item \(k) at \(frame.t) is not the kind the workshop drew")
                }
                compared += 1
            }
        }
        XCTAssertGreaterThan(compared, 9000)
    }

    func testWhenTheHandsAreHomeTheTableShowsTheGame() throws {
        let golden = try decode(Golden.self, "puppet-golden-cub")
        let scene = try played(golden)
        XCTAssertLessThan(scene.busyUntil.values.max() ?? .infinity, golden.end)
        let standing = try pieces(in: scene.frame(at: golden.end, alive: false), of: scene)
        for (square, piece) in golden.final {
            let (i, j) = scene.ij(square)
            let foot = scene.footPoint(Double(i), Double(j))
            let name = piece + (piece.first == golden.player.first ? "A" : "B")
            XCTAssertTrue(standing.contains { $0.name == name && abs($0.x - foot.x) < 1e-6 && abs($0.y - foot.y) < 1e-6 && $0.alpha == 1 && $0.turn == 0 },
                          "\(piece) should stand on \(square)")
        }
        // the pawn that was taken stands beside the board: nothing leaves the table
        XCTAssertEqual(golden.final.count, 31)
        XCTAssertEqual(standing.count, 32)
    }

    func testAMomentIsAlwaysTheSamePicture() throws {
        let golden = try decode(Golden.self, "puppet-golden-cub")
        let scene = try played(golden)
        let once = numbers(scene.frame(at: 17.03))
        _ = scene.frame(at: 26)
        _ = scene.frame(at: 0.4)
        XCTAssertEqual(numbers(scene.frame(at: 17.03)), once)
        // and nothing in it is broken
        for t in stride(from: 0.0, to: golden.end, by: 0.37) {
            XCTAssertTrue(numbers(scene.frame(at: t)).allSatisfy { $0.isFinite }, "at \(t)")
        }
    }

    // -- the order of things

    func testAHandWaitsForItsOwnLastMoveAndForTheOthersPiece() throws {
        let scene = try cub()
        scene.setPosition(Self.start)
        let first = scene.play(at: 1, mover: .player, from: "e2", to: "e4")
        XCTAssertGreaterThan(first.lift, 1)
        XCTAssertGreaterThan(first.land, first.lift)
        XCTAssertGreaterThan(first.done, first.land)
        XCTAssertEqual(scene.busyUntil[.player], first.done)
        XCTAssertEqual(scene.events.map(\.time), [first.lift, first.land])
        XCTAssertEqual(scene.events.map(\.kind), [.lifted, .landed])

        // asked at the same moment, the rival's hand sets out only once the player's pawn stands
        let second = scene.play(at: 1, mover: .rival, from: "e7", to: "e5")
        XCTAssertGreaterThan(second.lift, first.land)
        // and the player's hand goes out again only once it is home
        let third = scene.play(at: 1, mover: .player, from: "g1", to: "f3")
        XCTAssertGreaterThan(third.lift, first.done)
        XCTAssertGreaterThan(third.lift, second.land)

        // a quicker hand makes the same move in less time
        let slow = try cub()
        slow.setPosition(Self.start)
        let quick = try cub()
        quick.setPosition(Self.start)
        let a = slow.play(at: 5, mover: .player, from: "d2", to: "d4")
        let b = quick.play(at: 5, mover: .player, from: "d2", to: "d4", tempo: 2)
        XCTAssertEqual(b.done - 5, (a.done - 5) / 2, accuracy: 1e-9)
    }

    func testPiecesThatAreMissingStandBesideTheBoard() throws {
        let scene = try cub()
        var placement = Self.start
        placement["d1"] = nil
        placement["b8"] = nil
        placement["c7"] = nil
        scene.setPosition(placement)
        let standing = try pieces(in: scene.frame(at: 0), of: scene)
        XCTAssertEqual(standing.count, 32)
        XCTAssertEqual(standing.filter { $0.name == "wQA" }.count, 1)
        XCTAssertEqual(standing.filter { $0.name == "bNB" }.count, 2)
        XCTAssertEqual(standing.filter { $0.name == "bPB" }.count, 8)
    }

    func testAJumpToAnotherPositionShowsIt() throws {
        let scene = try cub()
        scene.setPosition(Self.start)
        scene.play(at: 1, mover: .player, from: "e2", to: "e4")
        // taken back while the hand is still out
        scene.resetTo(at: 1.6, placement: Self.start)
        let standing = try pieces(in: scene.frame(at: 8, alive: false), of: scene)
        XCTAssertEqual(standing.count, 32)
        let (i, j) = scene.ij("e2")
        let foot = scene.footPoint(Double(i), Double(j))
        XCTAssertTrue(standing.contains { $0.name == "wPA" && abs($0.x - foot.x) < 1e-6 && abs($0.y - foot.y) < 1e-6 })
        // and the hands are free again soon after
        XCTAssertLessThan(scene.busyUntil.values.max() ?? .infinity, 8)
    }

    func testARigWithAPieceMissingIsNotSound() throws {
        let url = try XCTUnwrap(find("puppet-cub-rig", "json"))
        var doc = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var table = try XCTUnwrap(doc["table"] as? [String: Any])
        table["quad"] = [[690, 742], [1220, 742], [1262, 868]]                // a board with three corners
        doc["table"] = table
        let broken = try JSONDecoder().decode(PuppetRig.self, from: JSONSerialization.data(withJSONObject: doc))
        XCTAssertFalse(broken.isSound)
    }

    func testNonsenseDoesNotStopTheApp() throws {
        let scene = try cub()
        scene.setPosition(["e4": "wP", "e5": "bP", "z9": "wK", "d5": "x", "": "bQ", "a1": "wX", "h8": "bK"])
        scene.play(at: 0.5, mover: .player, from: "c3", to: "c4")                     // nothing stands on c3
        scene.play(at: 0.5, mover: .rival, from: "e5", to: "e4", capture: "e4", promote: "Z", tempo: 0)
        scene.play(at: 0.5, mover: .player, from: "", to: "e")
        for t in stride(from: 0.0, to: 9.0, by: 0.25) {
            XCTAssertTrue(numbers(scene.frame(at: t)).allSatisfy { $0.isFinite }, "at \(t)")
        }
    }
}
