import XCTest
@testable import ChessGameKiller

/// The living painting's engine (PuppetCore.swift) against the workshop's Python it was ported
/// from, on the Cub's kit as it is packed in the app.
///
/// The whole proof runs on Linux (scripts/broadcast/puppet/README.md: 31 games, 179 million numbers,
/// each one compared). This is its twin on the phone's own arithmetic: one short game from
/// puppet-golden-cub.json (ten moves, with a castling and a take), every item of every frame, and
/// small scenes for what came later: moves taken back by the hands and by glide, the king laid
/// down, hands that hurry, the life in the one who watches.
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

        /// One small scene: its calls in order, what each returned, and its frames boiled down.
        struct Script: Decodable {
            struct Op: Decodable {
                /// set, play, reset, end or frame
                let op: String
                let t: Double?
                let placement: [String: String]?
                let mover: String?
                let from: String?
                let to: String?
                let capture: String?
                let rook: [String]?
                let promote: String?
                let tempo: Double?
                let lift: Double?
                let land: Double?
                let done: Double?
                /// reset: when the table stands, whether the hands took the moves back, when each hand is free
                let stands: Double?
                let hands: Bool?
                let free: [Double]?
                /// end: who lost, and when his hand sets out, his king is down, his hand is home (nil: nothing is laid down)
                let loser: String?
                let times: [Double]?
                /// frame: the names of its items as one number (`fnv`), and each item boiled down
                let alive: Bool?
                let h: UInt32?
                let d: [Digest]?
            }

            let name: String
            let player: String
            let life: Bool
            let by_hand: Bool
            let ops: [Op]
            let event_kinds: [String]
            let event_times: [Double]
        }

        let player: String
        let placement: [String: String]
        let plays: [Play]
        /// The position after the last move, and a moment when both hands are home again.
        let final: [String: String]
        let end: Double
        let headers: [String]
        let frames: [Frame]
        let scenes: [Script]?
    }

    /// What a scene's replay leaves behind.
    private struct Replayed {
        let scene: PuppetScene
        var plays: [(lift: Double, land: Double, done: Double)] = []
        var ways: [PuppetScene.ResetWay?] = []
        var asked: [[String: String]] = []
        var ends: [(out: Double, down: Double, home: Double)?] = []
        var frames = 0
        var items = 0
    }

    /// A list of names as one number (FNV-1a, 32 bits), as tools/golden.py does it.
    private func fnv(_ text: String) -> UInt32 {
        var h: UInt32 = 0x811c9dc5
        for b in text.utf8 { h = (h ^ UInt32(b)) &* 0x01000193 }
        return h
    }

    /// One frame against the workshop's: every item boiled down the same way. Returns how many items.
    private func compare(_ items: [PuppetItem], _ want: [Golden.Digest], _ what: String) -> Int {
        XCTAssertEqual(items.count, want.count, what)
        guard items.count == want.count else { return 0 }
        for (k, item) in items.enumerated() {
            switch (item, want[k]) {
            case let (.sprite(name, x, y, scale, alpha, turn), .sprite(w)):
                XCTAssertEqual(x + 2 * y + 300 * scale + 500 * alpha + 700 * turn, w, accuracy: 1e-5, "\(name) \(what)")
            case let (.mesh(name, _, _, vertices, alpha), .mesh(w)):
                var sum = 0.0, weighed = 0.0
                for (n, v) in vertices.enumerated() {
                    sum += v
                    weighed += v * Double(n % 7 + 1)
                }
                XCTAssertEqual(alpha, w[0], accuracy: 1e-6, "\(name) \(what)")
                XCTAssertEqual(sum, w[1], accuracy: 1e-4, "\(name) \(what)")
                XCTAssertEqual(weighed, w[2], accuracy: 1e-4, "\(name) \(what)")
            default:
                XCTFail("item \(k) \(what) is not the kind the workshop drew")
            }
        }
        return items.count
    }

    /// Plays one of the fixture's small scenes on a fresh table and holds every call's answer and
    /// every frame against the workshop's.
    private func replay(_ name: String) throws -> Replayed {
        let golden = try decode(Golden.self, "puppet-golden-cub")
        let script = try XCTUnwrap(golden.scenes?.first { $0.name == name }, "the fixture has no scene \(name)")
        let scene = try cub(try XCTUnwrap(script.player.first))
        scene.life = script.life
        scene.byHand = script.by_hand
        var out = Replayed(scene: scene)
        for (n, op) in script.ops.enumerated() {
            let what = "(\(name), call \(n))"
            switch op.op {
            case "set":
                scene.setPosition(op.placement ?? [:])
            case "play":
                let got = scene.play(at: try XCTUnwrap(op.t), mover: try XCTUnwrap(PuppetSide(rawValue: op.mover ?? "")),
                                     from: op.from ?? "", to: op.to ?? "", capture: op.capture,
                                     rook: op.rook.map { (from: $0[0], to: $0[1]) }, promote: op.promote?.first, tempo: op.tempo ?? 1)
                XCTAssertEqual(got.lift, try XCTUnwrap(op.lift), accuracy: 1e-9, "leaves its square \(what)")
                XCTAssertEqual(got.land, try XCTUnwrap(op.land), accuracy: 1e-9, "stands \(what)")
                XCTAssertEqual(got.done, try XCTUnwrap(op.done), accuracy: 1e-9, "the hand is home \(what)")
                out.plays.append(got)
            case "reset":
                let placement = op.placement ?? [:]
                let stands = scene.resetTo(at: try XCTUnwrap(op.t), placement: placement)
                let free = try XCTUnwrap(op.free)
                XCTAssertEqual(stands, try XCTUnwrap(op.stands), accuracy: 1e-9, "the table stands \(what)")
                XCTAssertEqual(scene.lastReset == .hands, try XCTUnwrap(op.hands), "by the hands \(what)")
                XCTAssertEqual(try XCTUnwrap(scene.busyUntil[.player]), free[0], accuracy: 1e-9, "the player is free \(what)")
                XCTAssertEqual(try XCTUnwrap(scene.busyUntil[.rival]), free[1], accuracy: 1e-9, "the rival is free \(what)")
                XCTAssertEqual(scene.placementNow(), placement, "the position the engine holds \(what)")
                out.ways.append(scene.lastReset)
                out.asked.append(placement)
            case "end":
                let got = scene.end(at: try XCTUnwrap(op.t), loser: op.loser.flatMap { PuppetSide(rawValue: $0) })
                if let times = op.times {
                    let mine = try XCTUnwrap(got, "a king is laid down \(what)")
                    XCTAssertEqual(mine.out, times[0], accuracy: 1e-9, "the hand sets out \(what)")
                    XCTAssertEqual(mine.down, times[1], accuracy: 1e-9, "the king is down \(what)")
                    XCTAssertEqual(mine.home, times[2], accuracy: 1e-9, "the hand is home \(what)")
                } else {
                    XCTAssertNil(got, "nothing is laid down \(what)")
                }
                out.ends.append(got)
            case "frame":
                let t = try XCTUnwrap(op.t)
                let items = scene.frame(at: t, alive: op.alive ?? true)
                XCTAssertEqual(fnv(items.map(head).joined(separator: ";")), try XCTUnwrap(op.h), "what is drawn at \(t) \(what)")
                out.items += compare(items, try XCTUnwrap(op.d), "at \(t) \(what)")
                out.frames += 1
            default:
                XCTFail("\(op.op)? \(what)")
            }
        }
        // what the stage was told, and when
        XCTAssertEqual(scene.events.map { $0.kind == .kingDown ? "king_down" : $0.kind.rawValue }, script.event_kinds, name)
        XCTAssertEqual(scene.events.count, script.event_times.count, name)
        for (e, t) in zip(scene.events, script.event_times) {
            XCTAssertEqual(e.time, t, accuracy: 1e-9, name)
        }
        return out
    }

    /// The table once every hand is home: each piece of `placement` stands on its square, upright and whole.
    private func assertShows(_ scene: PuppetScene, _ placement: [String: String], at t: Double, _ what: String) throws {
        let standing = try pieces(in: scene.frame(at: t, alive: false), of: scene)
        for (square, piece) in placement {
            let (i, j) = scene.ij(square)
            let foot = scene.footPoint(Double(i), Double(j))
            let name = piece + (piece.first == scene.playerColor ? "A" : "B")
            XCTAssertTrue(standing.contains { $0.name == name && abs($0.x - foot.x) < 1e-6 && abs($0.y - foot.y) < 1e-6 && $0.alpha == 1 && $0.turn == 0 },
                          "\(piece) should stand on \(square) \(what)")
        }
        XCTAssertEqual(standing.count, 32, what)                 // nothing leaves the table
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
        XCTAssertEqual(scene.lastReset, .glide)
        XCTAssertEqual(scene.placementNow(), Self.start)
    }

    // -- a move taken back

    func testMovesTakenBackGoBackInTheHandsThatMadeThem() throws {
        // the player takes the queen, the rival castles; then both moves are taken back at once
        let run = try replay("back")
        let scene = run.scene
        XCTAssertEqual(run.ways, [.hands])
        XCTAssertGreaterThan(run.frames, 12)
        // the last move first: the rival's king goes back from g8 (after its rook), then the player's
        // queen from d5, and the queen it took comes back from beside the board
        let back = scene.events.filter { $0.back }
        XCTAssertEqual(back.map(\.kind), [.lifted, .landed, .lifted, .landed])
        XCTAssertEqual(back.map(\.mover), [.rival, .rival, .player, .player])
        XCTAssertEqual(back.map(\.from), ["g8", "g8", "d5", "d5"])
        XCTAssertEqual(back.map(\.to), ["e8", "e8", "d1", "d1"])
        XCTAssertEqual(scene.events.last?.kind, .reset)
        XCTAssertEqual(scene.events.last?.byHands, true)
        let asked = try XCTUnwrap(run.asked.last)
        XCTAssertEqual(asked["d5"], "bQ")
        XCTAssertEqual(asked["d1"], "wQ")
        XCTAssertEqual(asked["e8"], "bK")
        XCTAssertEqual(asked["h8"], "bR")
        try assertShows(scene, asked, at: (scene.busyUntil.values.max() ?? 0) + 0.5, "after the takeback")
        // the game goes on from there: the queen can take again
        let again = scene.play(at: 20, mover: .player, from: "d1", to: "d5", capture: "d5")
        XCTAssertGreaterThan(again.lift, 20)
        XCTAssertEqual(scene.placementNow()["d5"], "wQ")
    }

    func testAMoveTakenBackInTheAirAndALongJumpBackGlide() throws {
        // the rival's pawn is in his hand when its move is taken back; later six moves go back at once
        let run = try replay("glide")
        XCTAssertEqual(run.ways, [.glide, .glide])
        XCTAssertEqual(run.scene.events.filter { $0.kind == .reset }.map(\.byHands), [false, false])
        // the landing that never happened is not told
        XCTAssertEqual(run.scene.events.prefix(2).map(\.kind), [.lifted, .reset])
        try assertShows(run.scene, try XCTUnwrap(run.asked.last), at: (run.scene.busyUntil.values.max() ?? 0) + 0.5, "after the jump")

        // one move back, the table at rest: by the hands, unless the app says never
        XCTAssertEqual(try replay("never").ways, [.glide])
        for byHand in [true, false] {
            let scene = try cub()
            scene.byHand = byHand
            scene.setPosition(Self.start)
            let a = scene.play(at: 1, mover: .player, from: "e2", to: "e4")
            let b = scene.play(at: a.land + 0.5, mover: .rival, from: "d7", to: "d5")
            let before = scene.placementNow()
            let c = scene.play(at: b.land + 0.5, mover: .player, from: "e4", to: "d5", capture: "d5")
            XCTAssertEqual(scene.placementNow()["d5"], "wP")
            let stands = scene.resetTo(at: c.land + 0.8, placement: before)
            XCTAssertEqual(scene.lastReset, byHand ? .hands : .glide)
            XCTAssertGreaterThan(stands, c.land + 0.8)
            XCTAssertEqual(scene.placementNow(), before)
            try assertShows(scene, before, at: (scene.busyUntil.values.max() ?? 0) + 0.5, byHand ? "by hand" : "by glide")
        }
    }

    // -- the end of a game

    func testTheLoserLaysHisKingDown() throws {
        let degree = Double.pi / 180
        // mated on his own first row, a pawn before him: the king goes down over his edge of the board
        let mate = try replay("mate")
        let times = try XCTUnwrap(mate.ends.first ?? nil)
        XCTAssertGreaterThan(times.down, times.out)
        XCTAssertGreaterThan(times.home, times.down)
        XCTAssertEqual(mate.scene.busyUntil[.player], times.home)
        XCTAssertEqual(mate.scene.events.last?.kind, .kingDown)
        XCTAssertEqual(mate.scene.events.last?.time, times.down)
        XCTAssertEqual(mate.scene.events.last?.mover, .player)
        func king(_ name: String, _ scene: PuppetScene, _ t: Double) throws -> Double {
            let found = try pieces(in: scene.frame(at: t, alive: false), of: scene).filter { $0.name == name }
            XCTAssertEqual(found.count, 1, name)
            return found.first?.turn ?? .nan
        }
        XCTAssertEqual(try king("wKA", mate.scene, times.out), 0)                       // it stands until the hand is on it
        XCTAssertEqual(try king("wKA", mate.scene, times.home + 1), -97 * degree, accuracy: 1e-12)
        XCTAssertEqual(try king("wKA", mate.scene, times.home + 60), -97 * degree, accuracy: 1e-12)      // and it stays down
        XCTAssertEqual(try king("bKB", mate.scene, times.home + 1), 0)

        // a king in the open is laid down on the board
        let open = try replay("open")
        let lies = try XCTUnwrap(open.ends.first ?? nil)
        XCTAssertEqual(try king("wKB", open.scene, lies.home + 1), -86 * degree, accuracy: 1e-12)
        XCTAssertEqual(try king("bKA", open.scene, lies.home + 1), 0)
        XCTAssertEqual(open.scene.events.map(\.mover), [.rival])

        // after a draw nobody's is
        let draw = try replay("draw")
        XCTAssertEqual(draw.ends.count, 1)
        XCTAssertNil(draw.ends[0])
        XCTAssertFalse(draw.scene.events.contains { $0.kind == .kingDown })
        XCTAssertEqual(try king("wKA", draw.scene, 30), 0)
        XCTAssertEqual(try king("bKB", draw.scene, 30), 0)

        // a new game stands the king up again
        mate.scene.setPosition(Self.start)
        XCTAssertEqual(try king("wKA", mate.scene, 0.5), 0)
    }

    // -- a game played fast

    func testAHandThatHadToWaitHurries() throws {
        let scene = try cub()
        XCTAssertEqual(scene.hurry(0), 1)
        XCTAssertEqual(scene.hurry(1), 1)                        // the other's castling takes that long
        XCTAssertEqual(scene.hurry(1.6), 1.6, accuracy: 1e-12)
        XCTAssertEqual(scene.hurry(2.2), 2.2, accuracy: 1e-12)
        XCTAssertEqual(scene.hurry(60), 2.2, accuracy: 1e-12)

        // ten moves, one every 0.4 s: each one's times are the workshop's, and so is every frame
        let run = try replay("rush")
        XCTAssertEqual(run.plays.count, 10)
        XCTAssertGreaterThan(run.frames, 15)
        // the first pawn takes its time; the same kind of move, given while the hands are far behind, takes less than half of it
        XCTAssertLessThan(run.plays[8].done - run.plays[8].lift, (run.plays[0].done - run.plays[0].lift) / 2)

        // the same move by the same hand: on time, and after waiting for its own move before
        scene.setPosition(Self.start)
        let onTime = scene.play(at: 1, mover: .player, from: "e2", to: "e4")
        let late = try cub()
        late.setPosition(Self.start)
        let first = late.play(at: 1, mover: .player, from: "g1", to: "f3")
        let second = late.play(at: 1, mover: .player, from: "e2", to: "e4")
        XCTAssertGreaterThan(first.done - 1, 1)                  // it waited more than a second
        XCTAssertEqual(second.done - first.done, (onTime.done - 1) / late.hurry(first.done - 1), accuracy: 1e-9)
        XCTAssertLessThan(second.done - first.done, onTime.done - 1)
    }

    // -- the one who watches

    func testTheOneWhoWatchesLives() throws {
        // with life off the table is the workshop's without it, frame for frame
        let still = try replay("still")
        XCTAssertFalse(still.scene.life)
        XCTAssertGreaterThan(still.frames, 15)

        func game(life: Bool) throws -> PuppetScene {
            let scene = try cub()
            scene.life = life
            scene.setPosition(Self.start)
            scene.play(at: 1, mover: .player, from: "e2", to: "e4")
            return scene
        }
        func body(_ side: String, _ items: [PuppetItem]) -> [Double] {
            for item in items {
                if case let .mesh(name, _, _, vertices, _) = item, name == side + "-body" { return vertices }
            }
            return []
        }
        let on = try game(life: true), off = try game(life: false)
        let land = try XCTUnwrap(on.events.last?.time)
        // before anybody has moved there is nothing to watch
        XCTAssertEqual(numbers(on.frame(at: 0.5)), numbers(off.frame(at: 0.5)))
        // as the pawn comes down the rival looks at it: his body is drawn another way, the player's own is not
        // (his hand is out, and a nod is all the watcher's)
        let a = on.frame(at: land + 0.1), b = off.frame(at: land + 0.1)
        XCTAssertFalse(body("rival", a).isEmpty)
        XCTAssertNotEqual(body("rival", a), body("rival", b))
        XCTAssertEqual(body("player", a), body("player", b))
        // long after, he leans in over his move
        XCTAssertNotEqual(body("rival", on.frame(at: land + 9)), body("rival", off.frame(at: land + 9)))
        // a still picture (nobody alive) has no life in it either way
        XCTAssertEqual(numbers(on.frame(at: land + 0.1, alive: false)), numbers(off.frame(at: land + 0.1, alive: false)))
        XCTAssertTrue(numbers(a).allSatisfy { $0.isFinite })
    }

    // -- the kit's own piece scale

    func testAKitCanBringItsOwnPieceScale() throws {
        let rig = try decode(PuppetRig.self, "puppet-cub-rig")
        let plain = try decode(PuppetPieces.self, "puppet-cub-pieces")
        let usual = plain.pieceScale ?? [1.15, 1.6]
        XCTAssertEqual(try cub().pieceScale.0, usual[0])
        XCTAssertEqual(try cub().pieceScale.1, usual[1])

        let url = try XCTUnwrap(find("puppet-cub-pieces", "json"))
        var doc = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        doc["piece_scale"] = [1.05, 1.3]
        let slim = try JSONDecoder().decode(PuppetPieces.self, from: JSONSerialization.data(withJSONObject: doc))
        XCTAssertTrue(slim.isSound)
        let scene = PuppetScene(rig: rig, pieces: slim, playerColor: "w")
        XCTAssertEqual(scene.pieceScale.0, 1.05)
        XCTAssertEqual(scene.pieceScale.1, 1.3)
        // the app can still say its own
        XCTAssertEqual(PuppetScene(rig: rig, pieces: slim, playerColor: "w", pieceScale: (1.0, 2.0)).pieceScale.1, 2.0)
        // a hand takes hold of a piece at 88% of its drawn height: lower for a shorter piece
        let foot = scene.footPoint(0, 4)
        XCTAssertEqual(foot.y - scene.grabPoint(1.47, 0, 4).y, 1.47 * 1.3 * scene.squarePx(0, 4) * 0.88, accuracy: 1e-9)
        // one number is not a scale
        doc["piece_scale"] = [1.2]
        XCTAssertFalse(try JSONDecoder().decode(PuppetPieces.self, from: JSONSerialization.data(withJSONObject: doc)).isSound)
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
