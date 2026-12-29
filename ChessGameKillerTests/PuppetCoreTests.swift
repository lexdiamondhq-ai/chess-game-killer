import XCTest
@testable import ChessGameKiller

/// The living painting's engine (PuppetCore.swift) against the workshop's Python it was ported
/// from, on the Cub's kit as it is packed in the app.
///
/// The whole proof runs on Linux (scripts/broadcast/puppet/README.md: 40 games on each hall's kit,
/// hundreds of millions of numbers a hall, each one compared). This is its twin on the phone's own
/// arithmetic: one short game from puppet-golden-cub.json (ten moves, with a castling and a take),
/// every item of every frame, and small scenes for what came later: moves taken back by the hands
/// and by glide, a position asked for that the table already shows, the king laid down (or carried
/// to where it can lie) and what the two feel about it, hands that hurry, the life in the one who
/// watches, and on a rig that has them the acting, the eyelids and the animals.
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
        /// corners, and that sum again with each corner weighed by its place), a film to those three
        /// and how long it has run.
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
                /// reset: when the table stands, whether the hands took the moves back, which way it
                /// went as the workshop names it (hands, glide, none), when each hand is free
                let stands: Double?
                let hands: Bool?
                let way: String?
                let free: [Double]?
                /// end: who lost, and when his hand sets out, his king is down, his hand is home (nil: nothing is laid down);
                /// when your challenger begins to show what he feels about it, and when the rival does
                let loser: String?
                let times: [Double]?
                let feels: [Double]?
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
        func boiled(_ name: String, _ vertices: [Double], _ alpha: Double, _ w: [Double]) {
            var sum = 0.0, weighed = 0.0
            for (n, v) in vertices.enumerated() {
                sum += v
                weighed += v * Double(n % 7 + 1)
            }
            XCTAssertEqual(alpha, w[0], accuracy: 1e-6, "\(name) \(what)")
            XCTAssertEqual(sum, w[1], accuracy: 1e-4, "\(name) \(what)")
            XCTAssertEqual(weighed, w[2], accuracy: 1e-4, "\(name) \(what)")
        }
        for (k, item) in items.enumerated() {
            switch (item, want[k]) {
            case let (.sprite(name, x, y, scale, alpha, turn), .sprite(w)):
                XCTAssertEqual(x + 2 * y + 300 * scale + 500 * alpha + 700 * turn, w, accuracy: 1e-5, "\(name) \(what)")
            case let (.mesh(name, _, _, vertices, alpha), .mesh(w)) where w.count == 3:
                boiled(name, vertices, alpha, w)
            case let (.film(name, _, _, vertices, alpha, seconds), .mesh(w)) where w.count == 4:
                boiled(name, vertices, alpha, w)
                XCTAssertEqual(seconds, w[3], accuracy: 1e-6, "\(name) \(what)")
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
                XCTAssertEqual(Self.name(of: scene.lastReset), try XCTUnwrap(op.way), "which way \(what)")
                XCTAssertEqual(try XCTUnwrap(scene.busyUntil[.player]), free[0], accuracy: 1e-9, "the player is free \(what)")
                XCTAssertEqual(try XCTUnwrap(scene.busyUntil[.rival]), free[1], accuracy: 1e-9, "the rival is free \(what)")
                XCTAssertEqual(scene.placementNow(), placement, "the position the engine holds \(what)")
                out.ways.append(scene.lastReset)
                out.asked.append(placement)
            case "end":
                let loser = op.loser.flatMap { PuppetSide(rawValue: $0) }
                let got = scene.end(at: try XCTUnwrap(op.t), loser: loser)
                if let times = op.times {
                    let mine = try XCTUnwrap(got, "a king is laid down \(what)")
                    XCTAssertEqual(mine.out, times[0], accuracy: 1e-9, "the hand sets out \(what)")
                    XCTAssertEqual(mine.down, times[1], accuracy: 1e-9, "the king is down \(what)")
                    XCTAssertEqual(mine.home, times[2], accuracy: 1e-9, "the hand is home \(what)")
                    let feels = try feel(scene, loser: try XCTUnwrap(loser), mine), want = try XCTUnwrap(op.feels)
                    XCTAssertEqual(try XCTUnwrap(feels[.player]), want[0], accuracy: 1e-9, "your challenger shows what he feels \(what)")
                    XCTAssertEqual(try XCTUnwrap(feels[.rival]), want[1], accuracy: 1e-9, "the rival shows what he feels \(what)")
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

    /// The two begin to show what they feel about the end of a game, as the stage has them do it (`PuppetSceneStage`).
    /// - Returns: when each of them does.
    @discardableResult
    private func feel(_ scene: PuppetScene, loser: PuppetSide, _ times: (out: Double, down: Double, home: Double)) throws -> [PuppetSide: Double] {
        let when = scene.feelingsAt(loser: loser, times)
        for (side, from) in when { scene.feel(side, side == loser ? .lost : .won, from: from) }
        return when
    }

    /// A way of putting a position back, as the workshop names it.
    private static func name(of way: PuppetScene.ResetWay?) -> String {
        switch way {
        case .hands?: return "hands"
        case .glide?: return "glide"
        case .nothing?: return "none"
        case nil: return "never"
        }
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
        case let .film(name, cols, rows, _, _, _): return "f,\(name),\(cols),\(rows)"
        }
    }

    private func numbers(_ items: [PuppetItem]) -> [Double] {
        var out: [Double] = []
        for item in items {
            switch item {
            case let .mesh(_, _, _, vertices, alpha): out += [alpha] + vertices
            case let .sprite(_, x, y, scale, alpha, turn): out += [x, y, scale, alpha, turn]
            case let .film(_, _, _, vertices, alpha, seconds): out += [alpha, seconds] + vertices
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

    /// A picture of a hall's kit: a PNG, or for an animal without see-through parts, or a lit wall, a JPEG.
    private func picture(_ hall: String, _ name: String) -> URL? {
        find("puppet-\(hall)-\(name)", "png")
            ?? (name.hasPrefix("mover-") || name.hasPrefix("light-") ? find("puppet-\(hall)-\(name)", "jpg") : nil)
    }

    func testEveryPictureTheCubNeedsIsInTheApp() throws {
        XCTAssertTrue(try decode(PuppetRig.self, "puppet-cub-rig").isSound)
        XCTAssertTrue(try decode(PuppetPieces.self, "puppet-cub-pieces").isSound)
        let scene = try cub()
        XCTAssertNotNil(find("puppet-cub-plate", "jpg"), "The Cub's painting is missing")
        let meshes = scene.meshInfo()
        // the hands are among them too: their fingers bend. The Cub's arm turns over on its way: twenty pictures
        // of it, hand and all, one after the other, and a sleeve for each bend of his elbow. The paws of the knight's
        // pelt hang free, with his chest painted on behind them
        let needed = Set(meshes.keys.filter { !PuppetScene.canDoWithout($0) }), turns = needed.filter { $0.hasPrefix("rival-turn") }
        XCTAssertEqual(turns.count, 20)
        XCTAssertEqual(needed.subtracting(turns),
                       ["player-body", "player-patch", "player-arm", "player-arm-home", "player-reachu", "player-armu-home", "player-rest",
                        "player-hand-fist", "player-hand-open", "player-hand-pinch", "player-hang0", "player-hang1", "player-hang2",
                        "rival-body", "rival-patch", "rival-knee", "rival-cover", "rival-cover-home", "rival-rest",
                        "rival-reach", "rival-reachu", "rival-cuff", "rival-hand-open", "rival-hand-pinch",
                        "rival-bent", "rival-bent33", "rival-bent35", "rival-bent38",
                        "rival-lit", "rival-lit33", "rival-lit35", "rival-lit38"])
        for name in meshes.keys.sorted() + scene.spriteNames() {
            XCTAssertNotNil(picture("cub", name), "puppet-cub-\(name).png is missing")
        }
        // 24 pieces, the knight's three hands, the Cub's two, the shadow
        XCTAssertEqual(scene.spriteNames().count, 30)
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

    /// Every hall has its kit in the app: the rig and the pieces are sound, every picture and every little
    /// film the scene can name is there, and a game with takes, both castlings, two moves taken back, a king
    /// laid down and what the two feel about it is drawn with whole numbers from the first frame to the last,
    /// on either side.
    func testEveryHallsKitIsWholeAndPlays() throws {
        let moves: [(from: String, to: String, capture: String?, rook: (from: String, to: String)?)] = [
            ("e2", "e4", nil, nil), ("d7", "d5", nil, nil), ("e4", "d5", "d5", nil), ("d8", "d5", "d5", nil),
            ("g1", "f3", nil, nil), ("c8", "g4", nil, nil), ("f1", "e2", nil, nil), ("b8", "c6", nil, nil),
            ("e1", "g1", nil, ("h1", "f1")), ("e8", "c8", nil, ("a8", "d8")),
        ]
        for hall in ["ashenKing", "cub", "apprentice", "hunter", "berserker", "lionheart"] {
            let rig = try decode(PuppetRig.self, "puppet-\(hall)-rig")
            let info = try decode(PuppetPieces.self, "puppet-\(hall)-pieces")
            XCTAssertTrue(rig.isSound, hall)
            XCTAssertTrue(info.isSound, hall)
            XCTAssertNotNil(find("puppet-\(hall)-plate", "jpg"), "\(hall)'s painting is missing")
            for color in ["w", "b"] as [Character] {
                let scene = PuppetScene(rig: rig, pieces: info, playerColor: color)
                let known = Set(scene.meshInfo().keys).union(scene.spriteNames())
                for name in known.sorted() {
                    XCTAssertNotNil(picture(hall, name), "puppet-\(hall)-\(name).png is missing")
                }
                // each of the two has lost before, and has won
                let films = scene.films().map(\.film)
                XCTAssertEqual(films, ["player-lost", "player-won", "rival-lost", "rival-won"], hall)
                for name in films { XCTAssertNotNil(find("puppet-\(hall)-\(name)", "mp4"), "puppet-\(hall)-\(name).mp4 is missing") }
                XCTAssertEqual(scene.films().map { $0.on == nil }, [true, false, true, true], "\(hall): the knight grins with his own body")
                var drawn = 0
                let area = scene.playArea()
                XCTAssertTrue(area.x > 300 && area.y > 400 && area.x + area.w < 1_620 && area.y + area.h < 1_000, "\(hall): \(area)")

                func look(from a: Double, to b: Double, _ what: String) {
                    for step in 0...16 {
                        let t = a + (b - a) * Double(step) / 16
                        let items = scene.frame(at: t)
                        XCTAssertTrue(numbers(items).allSatisfy { $0.isFinite }, "\(hall) \(color), \(what) at \(t)")
                        for item in items {
                            switch item {
                            case let .mesh(name, _, _, _, _), let .sprite(name, _, _, _, _, _):
                                XCTAssertTrue(known.contains(name), "\(hall) \(color), \(what): \(name) is no picture of the kit")
                            case let .film(name, _, _, _, _, _):
                                XCTAssertTrue(films.contains(name), "\(hall) \(color), \(what): \(name) is no film of the kit")
                            }
                            // every piece, standing or taken, is in the part that is kept clear of drops
                            if case let .sprite(name, x, y, _, _, turn) = item, info.sprites[name] != nil, turn == 0 {
                                XCTAssertTrue(x > area.x && x < area.x + area.w && y > area.y && y < area.y + area.h,
                                              "\(hall) \(color), \(what) at \(t): \(name) at \(x), \(y) is outside \(area)")
                            }
                        }
                        drawn += items.count
                    }
                }

                scene.setPosition(Self.start)
                var t = 1.0
                var before = Self.start
                for (n, move) in moves.enumerated() {
                    if n == moves.count - 2 { before = scene.placementNow() }
                    let whites = n % 2 == 0
                    let times = scene.play(at: t, mover: whites == (color == "w") ? .player : .rival, from: move.from, to: move.to,
                                           capture: move.capture, rook: move.rook)
                    look(from: t, to: times.done, "\(move.from)\(move.to)")
                    t = times.land + 0.4
                }
                let after = scene.placementNow()
                XCTAssertEqual(after["g1"], "wK")
                XCTAssertEqual(after["d8"], "bR")
                try assertShows(scene, after, at: (scene.busyUntil.values.max() ?? 0) + 0.5, "\(hall) \(color), ten moves in")
                // both castlings are taken back by the hands that made them
                t = (scene.busyUntil.values.max() ?? 0) + 0.3
                let stands = scene.resetTo(at: t, placement: before)
                XCTAssertEqual(scene.lastReset, .hands, "\(hall) \(color)")
                look(from: t, to: stands + 1, "the castlings taken back")
                try assertShows(scene, before, at: (scene.busyUntil.values.max() ?? 0) + 0.5, "\(hall) \(color), two moves back")
                // and one lays his king down, and both show what they feel
                t = (scene.busyUntil.values.max() ?? 0) + 0.3
                let loser = color == "w" ? PuppetSide.rival : .player
                let over = try XCTUnwrap(scene.end(at: t, loser: loser), "\(hall) \(color)")
                try feel(scene, loser: loser, over)
                look(from: t, to: over.home + 1, "the king laid down")
                look(from: over.home + 1, to: scene.feelsUntil + 3, "what they feel")
                XCTAssertGreaterThan(drawn, 3000, "\(hall) \(color)")
            }
        }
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

    /// The piece that is taken is shoved aside by the one that comes down. It rocks, and stands
    /// upright again until the hand is back for it.
    func testATakenPieceRocksAndStandsAgain() throws {
        let scene = try cub()
        scene.setPosition(["e1": "wK", "e8": "bK", "e4": "wP", "d5": "bP"])
        let square = scene.ij("d5")
        let taken = try XCTUnwrap(scene.pieces.first { $0.i == Double(square.i) && $0.j == Double(square.j) })
        let take = scene.play(at: 1, mover: .player, from: "e4", to: "d5", capture: "d5")
        let degree = Double.pi / 180
        var most = 0.0, was = 0.0
        for step in 0...Int((take.land + 0.3 - 1) * 240) {
            let t = 1 + Double(step) / 240
            _ = scene.frame(at: t)
            XCTAssertLessThan(abs(taken.tilt - was), 2 * degree, "it does not jerk (at \(t))")
            was = taken.tilt
            most = max(most, abs(was))
            if t >= take.land { XCTAssertEqual(was, 0, accuracy: 1e-9, "it stands (at \(t))") }
        }
        XCTAssertGreaterThan(most, 8 * degree)
        XCTAssertLessThan(most, 14 * degree)
        XCTAssertEqual(taken.i - Double(square.i), 0.5, accuracy: 1e-9)
    }

    /// A piece that is taken, and the one that takes its square, are whole in every picture: standing, shoved
    /// aside, carried off, and put back again when the move is taken back. The one that comes stands in front.
    func testATakenPieceIsNeverSeenThrough() throws {
        for (mover, from, king) in [(PuppetSide.player, "e4", "wK"), (.rival, "e6", "bK")] {
            let scene = try cub(), mine = mover == .player ? "wP" : "bP", other = mover == .player ? "bN" : "wN"
            let before = ["e1": "wK", "e8": "bK", from: mine, "d5": other]
            scene.setPosition(before)
            let taken = try XCTUnwrap(scene.pieces.first { $0.i == Double(scene.ij("d5").i) && $0.j == Double(scene.ij("d5").j) })
            XCTAssertEqual(taken.back, 0, "it stands where it stands")
            let take = scene.play(at: 0.2, mover: mover, from: from, to: "d5", capture: "d5")
            var least = 1.0, when = 0.0, back = 0.0
            func look(_ t: Double) {
                var solid: [String: Double] = [:]
                for item in scene.frame(at: t) {
                    guard case let .sprite(name, _, _, _, alpha, _) = item, [mine, other, king].contains(where: { name.hasPrefix($0) }) else { continue }
                    solid[name] = 1 - (1 - solid[name, default: 0]) * (1 - alpha)
                }
                XCTAssertEqual(solid.count, 3, "at \(t)")
                if let now = solid.values.min(), now < least { (least, when) = (now, t) }
                back = max(back, taken.back)
            }
            for step in 0...Int((take.done + 0.2) * 120) { look(Double(step) / 120) }
            XCTAssertEqual(least, 1, accuracy: 1e-9, "seen through at \(when)")
            XCTAssertEqual(back, 1, accuracy: 1e-9, "one row further back while the other one comes")
            XCTAssertEqual(taken.back, 0, "beside the board it stands where it stands")
        }
    }

    /// A taken piece stands half behind the one that came for its square. While the hand that set that one down goes
    /// over to it, it comes out in front of it little by little: they never change places from one picture to the next.
    func testATakenPieceComesOutFromBehindLittleByLittle() throws {
        // (all the men, so that nothing stands beside the board and there is one queen of each color)
        var men: [String: String] = [:]
        for (file, man) in zip("abcdefgh", "RNBQKBNR") {
            for (row, name) in [("1", "w\(man)"), ("2", "wP"), ("7", "bP"), ("8", "b\(man)")] where man != "Q" || name.hasSuffix("P") { men["\(file)\(row)"] = name }
        }
        for (mover, from, to) in [(PuppetSide.player, "d4", "d5"), (.rival, "d5", "d4")] {
            let scene = try cub(), mine = mover == .player ? "wQ" : "bQ", other = mover == .player ? "bQ" : "wQ"
            scene.setPosition(men.merging([from: mine, to: other]) { $1 })
            let take = scene.play(at: 0.2, mover: mover, from: from, to: to, capture: to)
            var shares: [Double] = [], stands: Double?
            for step in Int(take.land * 60)...Int(take.done * 60) {
                var over = 0.0, foot = 0.0          // how much of the taken queen there is over the other one, and where she is
                for case let .sprite(name, x, _, _, alpha, _) in scene.frame(at: Double(step) / 60) {
                    if name.hasPrefix(other) { (over, foot) = (1 - (1 - over) * (1 - alpha), x) }
                    if name.hasPrefix(mine) { over *= 1 - alpha }
                }
                if stands == nil { stands = foot }
                shares.append(over)
                if abs(foot - stands!) > 3 { break }                // the hand has her
            }
            let steps = zip(shares, shares.dropFirst()).map { $1 - $0 }
            XCTAssertEqual(shares.first, 0)
            XCTAssertEqual(shares.last, 1)
            XCTAssertLessThan(steps.max() ?? 1, 0.34, "\(mover): there in less than three pictures")
            XCTAssertGreaterThanOrEqual(steps.min() ?? -1, 0, "\(mover)")
        }
    }

    /// Castling: when the king stands, the rook is lifted over him, on both wings, by both hands, and
    /// when the move is taken back as well.
    func testACastlingRookGoesOverItsKing() throws {
        let home = ["e1": "wK", "a1": "wR", "h1": "wR", "e8": "bK", "a8": "bR", "h8": "bR"]
        let castlings: [(mover: PuppetSide, king: (from: String, to: String), rook: (from: String, to: String))] = [
            (.player, ("e1", "g1"), ("h1", "f1")), (.player, ("e1", "c1"), ("a1", "d1")),
            (.rival, ("e8", "g8"), ("h8", "f8")), (.rival, ("e8", "c8"), ("a8", "d8")),
        ]
        for castling in castlings {
            let scene = try cub(), corner = scene.ij(castling.rook.from), file = Double(scene.ij(castling.king.to).j)
            scene.setPosition(home)
            let rook = try XCTUnwrap(scene.pieces.first { $0.i == Double(corner.i) && $0.j == Double(corner.j) })
            let head = try XCTUnwrap(PuppetScene.height["K"]) * scene.pieceScale.1

            /// How often the rook passes the king's file between two moments, each time over his head.
            func passes(_ from: Double, _ to: Double) -> Int {
                var before = rook.j, count = 0
                for step in 0...Int((to - from) * 120) {
                    _ = scene.frame(at: from + Double(step) / 120)
                    if (before - file) * (rook.j - file) < 0 {
                        count += 1
                        XCTAssertGreaterThan(rook.lift, head, "\(castling.rook) at \(from + Double(step) / 120)")
                    }
                    before = rook.j
                }
                return count
            }
            let go = scene.play(at: 1, mover: castling.mover, from: castling.king.from, to: castling.king.to, rook: castling.rook)
            XCTAssertEqual(passes(1, go.done), 1)
            XCTAssertEqual(scene.placementNow()[castling.rook.to]?.last, "R")
            let stands = scene.resetTo(at: go.done + 0.5, placement: home)
            XCTAssertEqual(scene.lastReset, .hands)
            XCTAssertEqual(passes(go.done + 0.5, stands), 1)
            XCTAssertEqual(rook.j, Double(corner.j))
        }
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
        // the landing that never happened is not told; the pawn his hand sets back down is, as a
        // move taken back: from the square it was on its way to
        let first = Array(run.scene.events.prefix(3))
        XCTAssertEqual(first.map(\.kind), [.lifted, .reset, .landed])
        XCTAssertEqual(first.map(\.back), [false, false, true])
        XCTAssertEqual(first.last?.mover, .rival)
        XCTAssertEqual(first.last?.from, "e4")
        XCTAssertEqual(first.last?.to, "e2")
        XCTAssertGreaterThan(first.last?.time ?? 0, first[1].time)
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

    func testAPositionTheTableAlreadyShowsIsLeftAlone() throws {
        // asked for at rest, with a pawn in the air, with a taken pawn on its way beside the board;
        // then the take is taken back by the hand, and the position asked for again while it is at it
        let run = try replay("again")
        XCTAssertEqual(run.ways, [.nothing, .nothing, .nothing, .hands, .nothing])
        XCTAssertGreaterThan(run.frames, 12)
        // nobody was told of a position put back but for the one the hand took back
        XCTAssertEqual(run.scene.events.filter { $0.kind == .reset }.map(\.byHands), [true])
        // every piece that was lifted came down: nothing was dropped on the way
        XCTAssertEqual(run.scene.events.filter { $0.kind == .lifted }.count, run.scene.events.filter { $0.kind == .landed }.count)
        try assertShows(run.scene, try XCTUnwrap(run.asked.last), at: (run.scene.busyUntil.values.max() ?? 0) + 0.5, "after it all")

        // the hand goes on with its move as if nobody had asked, and can still take it back afterwards
        let asked = try cub(), plain = try cub()
        for scene in [asked, plain] { scene.setPosition(Self.start) }
        let a = asked.play(at: 1, mover: .player, from: "e2", to: "e4")
        let b = plain.play(at: 1, mover: .player, from: "e2", to: "e4")
        let after = asked.placementNow()
        XCTAssertEqual(asked.resetTo(at: (a.lift + a.land) / 2, placement: after), a.land)
        XCTAssertEqual(asked.lastReset, .nothing)
        XCTAssertNil(plain.lastReset)
        for step in 0...20 {
            let t = 1 + (a.done + 0.5 - 1) * Double(step) / 20
            XCTAssertEqual(numbers(asked.frame(at: t)), numbers(plain.frame(at: t)), "at \(t)")
        }
        XCTAssertEqual(asked.busyUntil[.player], b.done)
        asked.resetTo(at: a.done + 1, placement: Self.start)
        XCTAssertEqual(asked.lastReset, .hands)
        try assertShows(asked, Self.start, at: (asked.busyUntil.values.max() ?? 0) + 0.5, "taken back after all")

        // a king that lies is another matter: the same position stands it up again
        let over = try cub()
        over.setPosition(Self.start)
        let times = try XCTUnwrap(over.end(at: 1, loser: .rival))
        over.resetTo(at: times.home + 1, placement: Self.start)
        XCTAssertEqual(over.lastReset, .glide)
        try assertShows(over, Self.start, at: (over.busyUntil.values.max() ?? 0) + 1, "the king stands again")
    }

    // -- the end of a game

    func testTheLoserLaysHisKingDown() throws {
        let degree = Double.pi / 180
        // mated on his own first row, a pawn before him: there is no room for his king to lie where it
        // stands, so he takes it out to the middle of the board and lays it down there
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
        // (it lies on its side with its head a little lower than its foot, which is wider)
        XCTAssertEqual(try king("wKA", mate.scene, times.home + 1), 91 * degree, accuracy: 1e-12)
        XCTAssertEqual(try king("wKA", mate.scene, times.home + 60), 91 * degree, accuracy: 1e-12)       // and it stays down
        XCTAssertEqual(try king("bKB", mate.scene, times.home + 1), 0)

        // only on a board with no room anywhere does it go down over his edge
        let edge = try replay("edge")
        let over = try XCTUnwrap(edge.ends.first ?? nil)
        XCTAssertEqual(try king("wKA", edge.scene, over.home + 1), -97 * degree, accuracy: 1e-12)
        XCTAssertLessThan(over.down - over.out, times.down - times.out)                // it isn't carried anywhere

        // a king in the open is laid down on the board
        let open = try replay("open")
        let lies = try XCTUnwrap(open.ends.first ?? nil)
        XCTAssertEqual(try king("wKB", open.scene, lies.home + 1), -91 * degree, accuracy: 1e-12)
        XCTAssertEqual(try king("bKA", open.scene, lies.home + 1), 0)
        XCTAssertEqual(open.scene.events.map(\.mover), [.rival])

        // where it could only fall over the edge, he carries it to the next square first and lays it
        // down there, in plain view
        let carry = try replay("carry")
        let carried = try XCTUnwrap(carry.ends.first ?? nil)
        XCTAssertGreaterThan(carried.down - carried.out, over.down - over.out)         // the way there takes its time
        XCTAssertEqual(try king("wKA", carry.scene, carried.out), 0)
        XCTAssertEqual(try king("wKA", carry.scene, carried.home + 1), 91 * degree, accuracy: 1e-12)
        func square(_ name: String) -> (i: Double, j: Double) {
            let (i, j) = carry.scene.ij(name)
            return (Double(i), Double(j))
        }
        func kingAt(_ t: Double) throws -> (x: Double, y: Double, scale: Double) {
            let found = carry.scene.frame(at: t, alive: false).compactMap { item -> (x: Double, y: Double, scale: Double)? in
                if case let .sprite(name, x, y, scale, _, _) = item, name == "wKA" { return (x, y, scale) }
                return nil
            }
            XCTAssertEqual(found.count, 1)
            return try XCTUnwrap(found.first)
        }
        let e1 = square("e1"), f1 = square("f1")
        let stood = try kingAt(carried.out), rests = try kingAt(carried.home + 1)
        XCTAssertEqual(stood.x, carry.scene.footPoint(e1.i, e1.j).x, accuracy: 1e-9)
        XCTAssertEqual(stood.y, carry.scene.footPoint(e1.i, e1.j).y, accuracy: 1e-9)
        // f1 is a row nearer to whoever looks at the picture: there the king is drawn that much larger
        let nearer = carry.scene.squarePx(f1.i, f1.j) / carry.scene.squarePx(e1.i, e1.j)
        XCTAssertGreaterThan(nearer, 1)
        XCTAssertEqual(rests.scale / stood.scale, nearer, accuracy: 1e-12)
        // a lying king has a shadow along it: more shadows are drawn than pieces stand
        func shadows(_ t: Double) -> Int {
            carry.scene.frame(at: t, alive: false).filter { if case let .sprite(name, _, _, _, _, _) = $0 { return name == "shadow" } else { return false } }.count
        }
        XCTAssertGreaterThan(shadows(carried.home + 1), shadows(carried.out))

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

    // -- what the two feel when it is over

    private func film(_ side: PuppetSide, _ items: [PuppetItem]) -> (place: Int, name: String, vertices: [Double], alpha: Double, seconds: Double)? {
        for (k, item) in items.enumerated() {
            if case let .film(name, _, _, vertices, alpha, seconds) = item, name.hasPrefix(side.rawValue + "-") { return (k, name, vertices, alpha, seconds) }
        }
        return nil
    }

    /// A table with the two kings alone, and one of them laid down at 1 s.
    private func beaten(_ loser: PuppetSide, feeling: Bool = true) throws -> (scene: PuppetScene, times: (out: Double, down: Double, home: Double), feels: [PuppetSide: Double]) {
        let scene = try cub()
        scene.setPosition(["e3": "wK", "d6": "bK"])
        let times = try XCTUnwrap(scene.end(at: 1, loser: loser))
        return (scene, times, feeling ? try feel(scene, loser: loser, times) : [:])
    }

    /// The loser is seen in his film as his hand comes home from his king, and stays as its last picture shows him,
    /// breathing. It takes the place of all of him, and at no time does one see through him.
    func testTheLoserIsSeenInHisFilm() throws {
        for loser in PuppetSide.allCases {
            let (scene, times, feels) = try beaten(loser)
            let from = try XCTUnwrap(feels[loser]), his = loser.rawValue + "-", body = his + "body"
            XCTAssertEqual(from, times.home - 0.15, accuracy: 1e-9)
            let run = try XCTUnwrap(scene.feels[loser]).seconds
            XCTAssertNil(film(loser, scene.frame(at: from - 0.01)))
            var last = -1.0
            for step in 0...240 {
                let t = from + 0.001 + Double(step) / 40, items = scene.frame(at: t)
                let shown = film(loser, items), puppet = mesh(body, items)
                XCTAssertEqual(max(shown?.alpha ?? 0, puppet?.alpha ?? 0), 1, accuracy: 1e-9, "\(loser) at \(t): one of the two is all there")
                XCTAssertNil(shown.flatMap { $0.name == his + "lost" ? nil : $0.name })
                let ran = shown?.seconds ?? 0
                XCTAssertGreaterThanOrEqual(ran, last)
                XCTAssertLessThanOrEqual(ran, run)
                last = ran
                guard t > from + 0.15, let shown else { continue }
                XCTAssertEqual(shown.alpha, 1)
                for item in items {
                    if case let .mesh(name, _, _, _, _) = item { XCTAssertFalse(name.hasPrefix(his), "\(name) at \(t)") }
                    if case let .sprite(name, _, _, _, _, _) = item { XCTAssertFalse(name.hasPrefix(his), "\(name) at \(t)") }
                }
                // the pieces on the table are in front of him, and his king lies there
                let first = try XCTUnwrap(items.firstIndex { if case .sprite = $0 { return true } else { return false } })
                XCTAssertLessThan(shown.place, first)
            }
            XCTAssertEqual(last, run, "it is over, and its last picture stays")
            // he breathes, but down where he runs out into the painting he keeps still
            let a = try XCTUnwrap(film(loser, scene.frame(at: from + run + 3))).vertices, b = try XCTUnwrap(film(loser, scene.frame(at: from + run + 5))).vertices
            XCTAssertGreaterThan(furthest(a, b), 0.5)
            XCTAssertLessThan(furthest(a, b), 8)
            XCTAssertEqual(Array(a.suffix(10)), Array(b.suffix(10)))
            // nobody breathes: exactly its last picture, where it was cut from
            let box = try XCTUnwrap(scene.feels[loser]).film.box
            let still = try XCTUnwrap(film(loser, scene.frame(at: from + run + 3, alive: false))).vertices
            XCTAssertEqual(Array(still.prefix(2)), Array(box.prefix(2)))
            XCTAssertEqual(Array(still.suffix(2)), [box[0] + box[2], box[1] + box[3]])
        }
    }

    /// The knight who has won grins: the film is only of his face, lies on his own body and goes wherever that goes.
    /// The Cub who has won is seen in a film of all of him, from the moment the king goes over.
    func testTheWinnerIsGlad() throws {
        let (scene, times, feels) = try beaten(.rival)
        let from = try XCTUnwrap(feels[.player]), info = try XCTUnwrap(scene.meshInfo()["player-body"])
        XCTAssertEqual(from, times.down - 0.60, accuracy: 1e-9)
        let on = try XCTUnwrap(scene.feels[.player]?.film.on)
        for step in 1...200 {
            let t = from + Double(step) / 25, items = scene.frame(at: t)
            let body = try XCTUnwrap(mesh("player-body", items)), shown = try XCTUnwrap(film(.player, items))
            XCTAssertEqual(body.alpha, 1)
            XCTAssertEqual(shown.name, "player-won")
            XCTAssertGreaterThan(shown.place, body.place)
            for (row, col) in [(0, 0), (0, on[2]), (on[3], 0), (on[3], on[2]), (3, 5)] {
                let f = 2 * (row * (on[2] + 1) + col), b = 2 * ((on[1] + row) * (info.cols + 1) + on[0] + col)
                XCTAssertEqual(Array(shown.vertices[f...f + 1]), Array(body.vertices[b...b + 1]), "at \(t)")
            }
        }
        let glad = try beaten(.player)
        XCTAssertEqual(try XCTUnwrap(glad.feels[.rival]), glad.times.down - 0.60, accuracy: 1e-9)
        XCTAssertEqual(film(.rival, glad.scene.frame(at: glad.times.down))?.name, "rival-won")
        XCTAssertNil(mesh("rival-body", glad.scene.frame(at: glad.times.down)))
        // whose own hand is still out finishes that first
        let busy = try cub()
        busy.setPosition(["e3": "wK", "d6": "bK", "a7": "bP"])
        let own = busy.play(at: 1, mover: .rival, from: "a7", to: "a5")
        let end = try XCTUnwrap(busy.end(at: own.land - 0.2, loser: .player))
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(busy.feelingsAt(loser: .player, end)[.rival]), own.done - 0.15 - 1e-9)
        // the workshop's numbers, for one game that stays over and one that is called back
        XCTAssertGreaterThan(try replay("feels").frames, 30)
        XCTAssertGreaterThan(try replay("calm").frames, 30)
    }

    /// A move is taken back, or the next game begins: each is his puppet again, at once, and what was seen of his
    /// film fades from over it.
    func testCalledBackHeSitsAtTheTableAgain() throws {
        for after in [-0.3, 0.05, 0.12, 0.3, 1.0, 9.0] {
            let (scene, _, feels) = try beaten(.rival)
            let t = try XCTUnwrap(feels[.rival]) + after
            scene.resetTo(at: t, placement: ["e3": "wK", "d6": "bK"])
            var before = 2.0
            for step in 0...60 {
                let now = t + Double(step) / 100, items = scene.frame(at: now)
                XCTAssertEqual(try XCTUnwrap(mesh("rival-body", items)).alpha, 1, "\(after): at \(now - t) s")
                let left = film(.rival, items)?.alpha ?? 0
                XCTAssertLessThanOrEqual(left, before, "\(after): it only fades")
                before = left
            }
            XCTAssertEqual(before, 0, "\(after)")
            XCTAssertNil(film(.player, scene.frame(at: t + 0.6)))
            XCTAssertEqual(scene.feelsUntil, t + 0.45, accuracy: 1e-9)
        }
        // a position set shows them at once as they sit at the table
        let (scene, _, feels) = try beaten(.rival)
        let t = try XCTUnwrap(feels[.rival]) + 2
        XCTAssertNotNil(film(.rival, scene.frame(at: t)))
        scene.setPosition(["e3": "wK", "d6": "bK"])
        XCTAssertNil(film(.rival, scene.frame(at: t)))
        XCTAssertNotNil(mesh("rival-body", scene.frame(at: t)))
        XCTAssertEqual(scene.feelsUntil, 0)
    }

    /// A phone that has not read his film yet lets him sit there a little longer. One that can't read it at all
    /// has his puppet hang its head, as if there were no film.
    func testAFilmThatIsLateOrLost() throws {
        for loser in PuppetSide.allCases {
            let late = try beaten(loser), from = try XCTUnwrap(late.feels[loser])
            late.scene.feelLater(loser, than: from - 0.5)
            XCTAssertEqual(late.scene.feels[loser]?.from, from, "not before its time")
            late.scene.feelLater(loser, than: from + 0.7)
            XCTAssertNil(film(loser, late.scene.frame(at: from + 0.69)))
            XCTAssertEqual(try XCTUnwrap(mesh(loser.rawValue + "-body", late.scene.frame(at: from + 0.69))).alpha, 1)
            XCTAssertEqual(film(loser, late.scene.frame(at: from + 1.7))?.seconds ?? 0, 1, accuracy: 1e-9)

            let without = try beaten(loser, feeling: false), lost = try beaten(loser), begun = try beaten(loser)
            for side in PuppetSide.allCases { lost.scene.feelNothing(side, from: 1) }
            begun.scene.feelNothing(loser, from: from + 1)
            XCTAssertTrue(lost.scene.feels.isEmpty)
            for step in 0...100 {
                let t = 1 + Double(step) / 10
                XCTAssertTrue(numbers(lost.scene.frame(at: t)) == numbers(without.scene.frame(at: t)), "\(loser) at \(t)")
            }
            let hung = try XCTUnwrap(mesh(loser.rawValue + "-body", begun.scene.frame(at: from + 5, alive: true))).vertices
            let sat = try XCTUnwrap(mesh(loser.rawValue + "-body", begun.scene.frame(at: from + 1.0, alive: true))).vertices
            XCTAssertGreaterThan(furthest(hung, sat), 4, "\(loser) hangs his head from then on")
        }
    }

    /// A film that makes no sense is not sound, and one nobody packed is simply not shown.
    func testAFilmThatMakesNoSenseIsNotSound() throws {
        let url = try XCTUnwrap(find("puppet-cub-rig", "json"))
        func rig(_ side: String, _ which: String, _ change: (inout [String: Any]) -> Void) throws -> PuppetRig {
            var doc = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
            var figures = try XCTUnwrap(doc["figures"] as? [String: Any]), figure = try XCTUnwrap(figures[side] as? [String: Any])
            var feelings = try XCTUnwrap(figure["feelings"] as? [String: Any]), one = try XCTUnwrap(feelings[which] as? [String: Any])
            change(&one)
            feelings[which] = one
            figure["feelings"] = feelings
            figures[side] = figure
            doc["figures"] = figures
            return try JSONDecoder().decode(PuppetRig.self, from: JSONSerialization.data(withJSONObject: doc))
        }
        XCTAssertTrue(try rig("rival", "lost") { _ in }.isSound)
        let broken: [(String, String, (inout [String: Any]) -> Void)] = [
            ("rival", "lost", { $0["box"] = [1180, 300, 420] }), ("rival", "lost", { $0["box"] = [1180, 300, 421, 580] }),
            ("rival", "won", { $0["pictures"] = 0 }), ("rival", "won", { $0["fps"] = 0 }), ("rival", "won", { $0["join"] = nil }),
            ("rival", "won", { $0["grid"] = [14] }), ("rival", "lost", { $0["grid"] = [13, 20] }), ("rival", "lost", { $0["loose"] = [1.0] }),
            ("player", "won", { $0["on"] = [8, 1, 30, 14] }), ("player", "won", { $0["on"] = [8, 1, 10] }),
        ]
        for (n, (side, which, change)) in broken.enumerated() { XCTAssertFalse(try rig(side, which, change).isSound, "\(n)") }
        // a hall whose players have no films ends as it did before there were any
        var doc = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var figures = try XCTUnwrap(doc["figures"] as? [String: [String: Any]])
        for side in figures.keys { figures[side]?["feelings"] = nil }
        doc["figures"] = figures
        let plain = PuppetScene(rig: try JSONDecoder().decode(PuppetRig.self, from: JSONSerialization.data(withJSONObject: doc)),
                                pieces: try decode(PuppetPieces.self, "puppet-cub-pieces"), playerColor: "w")
        plain.setPosition(["e3": "wK", "d6": "bK"])
        let times = try XCTUnwrap(plain.end(at: 1, loser: .rival))
        try feel(plain, loser: .rival, times)
        XCTAssertTrue(plain.feels.isEmpty)
        XCTAssertTrue(plain.films().isEmpty)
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
            // a rig without acting: the small movements of one who watches are all he has
            let scene = PuppetScene(rig: try livingRig(), pieces: try decode(PuppetPieces.self, "puppet-cub-pieces"), playerColor: "w")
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

        /// The Cub's rig with one thing in it changed.
        func rig(_ side: String, _ change: (inout [String: Any]) throws -> Void) throws -> PuppetRig {
            var doc = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
            var figures = try XCTUnwrap(doc["figures"] as? [String: Any]), figure = try XCTUnwrap(figures[side] as? [String: Any])
            try change(&figure)
            figures[side] = figure
            doc["figures"] = figures
            return try JSONDecoder().decode(PuppetRig.self, from: JSONSerialization.data(withJSONObject: doc))
        }
        func arm(_ side: String, _ change: (inout [String: Any]) throws -> Void) throws -> PuppetRig {
            try rig(side) {
                var arm = try XCTUnwrap($0["arm"] as? [String: Any])
                try change(&arm)
                $0["arm"] = arm
            }
        }

        // an arm's second look (`PuppetRig.HomeLook`): it needs two distances, the second one further out, and
        // parts that an arm has; and only an arm that turns over has its forearm twice
        for (side, parts, span, sound) in [("rival", ["arm", "armu"], [24.0, 150.0], true), ("rival", ["arm"], [24], false),
                                           ("rival", ["arm"], [24, 24], false), ("rival", ["leg"], [24, 150], false),
                                           ("player", ["armu"], [24, 150], true), ("player", ["arm", "armu"], [24, 150], false)] {
            XCTAssertEqual(try arm(side) { $0["home_look"] = ["parts": parts, "span": span] as [String: Any] }.isSound, sound, "\(side) \(parts) \(span)")
        }
        // between which bends of the elbow a sleeve gives way to the next: two or three, each bigger than the last
        for (fade, sound) in [([0.3, 2.5, 14], true), ([0.3, 14], true), ([0.3, 14, 2.5], false), ([3], false), ([0.3, 1, 2, 3], false)] {
            XCTAssertEqual(try rig("rival") {
                var reach = try XCTUnwrap($0["reach"] as? [String: Any])
                reach["fade"] = fade
                $0["reach"] = reach
            }.isSound, sound, "\(fade)")
        }
        // an arm that turns over: the pictures of its way in the order of the way, and a sleeve for every bend
        XCTAssertFalse(try arm("rival") { $0["turns"] = Array(try XCTUnwrap($0["turns"] as? [Any]).reversed()) }.isSound)
        XCTAssertFalse(try arm("rival") { $0["bent"] = nil }.isSound)
        XCTAssertFalse(try arm("rival") {
            var sleeves = try XCTUnwrap($0["bents"] as? [[String: Any]])
            sleeves[0]["folds"] = nil
            $0["bents"] = sleeves
        }.isSound)
    }

    // -- the two who act, their eyelids, the animals

    /// The Cub's rig with a life of the test's own instead of whatever it was packed with.
    private func livingRig(player: [String: Any]? = nil, rival: [String: Any]? = nil, movers: [[String: Any]] = []) throws -> PuppetRig {
        let url = try XCTUnwrap(find("puppet-cub-rig", "json"))
        var doc = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var figures = try XCTUnwrap(doc["figures"] as? [String: Any])
        for (side, acting) in [("player", player), ("rival", rival)] {
            var figure = try XCTUnwrap(figures[side] as? [String: Any])
            figure["acting"] = acting
            figures[side] = figure
        }
        doc["figures"] = figures
        doc["movers"] = movers
        return try JSONDecoder().decode(PuppetRig.self, from: JSONSerialization.data(withJSONObject: doc))
    }

    private func living(player: [String: Any]? = nil, rival: [String: Any]? = nil, movers: [[String: Any]] = []) throws -> PuppetScene {
        let rig = try livingRig(player: player, rival: rival, movers: movers)
        XCTAssertTrue(rig.isSound)
        let scene = PuppetScene(rig: rig, pieces: try decode(PuppetPieces.self, "puppet-cub-pieces"), playerColor: "w")
        scene.setPosition(["e1": "wK", "e4": "wP", "e8": "bK", "d5": "bP", "d8": "bQ"])
        return scene
    }

    /// An owl on a grid of three cells by two that ducks when the player takes a piece.
    private var owl: [String: Any] {
        ["name": "owl", "box": [100, 200, 60, 40], "grid": 20, "cols": 3, "rows": 2, "blinks": ["loop": 4, "at": [2.0]],
         "parts": [["w": [[1, 1, 1, 1], [0.5, 0.5, 0.5, 0.5], [0, 0, 0, 0]], "pivot": [130, 240],
                    "answer": ["len": 1.0, "wait": 0.2, "dy": [[0, 0], [0.4, 10], [0.9, 0]]]]]]
    }

    private func mesh(_ name: String, _ items: [PuppetItem]) -> (place: Int, vertices: [Double], alpha: Double)? {
        for (k, item) in items.enumerated() {
            if case let .mesh(n, _, _, vertices, alpha) = item, n == name { return (k, vertices, alpha) }
        }
        return nil
    }

    private func furthest(_ a: [Double]?, _ b: [Double]?) -> Double {
        guard let a, let b, a.count == b.count else { return .infinity }
        return zip(a, b).map { abs($0 - $1) }.max() ?? 0
    }

    func testACurveGoesThroughItsKeysAndNeverPastThem() {
        let curve = PuppetTrack([[1, 0], [2, 5], [3, 5], [4, -2], [5, 1]])
        for (t, v) in [(1.0, 0.0), (2, 5), (2.5, 5), (3, 5), (4, -2), (5, 1), (-3, 0), (99, 1)] {
            XCTAssertEqual(curve.at(t), v, accuracy: 1e-12, "at \(t)")
        }
        for step in 0...400 {
            let v = curve.at(Double(step) / 100 + 1)
            XCTAssertTrue(v > -2 - 1e-9 && v < 5 + 1e-9, "\(v)")
        }
        XCTAssertEqual(PuppetTrack(nil).at(3), 0)
        XCTAssertEqual(PuppetTrack([[2, 7]]).at(3), 7)
    }

    /// The shut eyes lie on the body, on the same grid, right after it and the knee that is drawn by itself
    /// (a hand passes behind it), for the quarter of a second a blink takes; without a picture of them
    /// nothing is asked for.
    func testBothBlink() throws {
        let blinks: [String: Any] = ["loop": 5, "at": [1.0]]
        let scene = try living(player: ["blinks": blinks], rival: ["blinks": blinks, "lids": true])
        XCTAssertNotNil(scene.meshInfo()["rival-lids"])
        XCTAssertNil(scene.meshInfo()["player-lids"])
        var most = 0.0
        for step in 0...300 {
            let t = Double(step) / 50
            let items = scene.frame(at: t)
            XCTAssertNil(mesh("player-lids", items))
            let shut = mesh("rival-lids", items)
            XCTAssertEqual(shut != nil, t > 1.01 && t < 1.23, "at \(t)")
            guard let shut else { continue }
            let body = try XCTUnwrap(mesh("rival-body", items))
            XCTAssertEqual(shut.vertices, body.vertices)
            XCTAssertEqual(mesh("rival-knee", items)?.place, body.place + 1)
            XCTAssertEqual(shut.place, body.place + 2)
            most = max(most, shut.alpha)
        }
        XCTAssertGreaterThan(most, 0.95)
        // a scene that opens in the middle of the while
        scene.idleFrom = 1.0
        XCTAssertNotNil(mesh("rival-lids", scene.frame(at: 0.12)))
        // and nobody blinks when nobody is alive
        XCTAssertNil(mesh("rival-lids", scene.frame(at: 0.12, alive: false)))
    }

    /// A kit may lack shut eyes or an animal (it is simply not drawn), never a body, an arm or a piece.
    func testWhatAKitMayDoWithout() throws {
        for name in ["rival-lids", "player-lids", "mover-owl", "mover-owl-lids", "light-lantern"] { XCTAssertTrue(PuppetScene.canDoWithout(name), name) }
        for name in ["rival-body", "player-arm", "player-patch", "rival-hand-fist", "wKA", "shadow"] { XCTAssertFalse(PuppetScene.canDoWithout(name), name) }
    }

    func testAnAnimalAnswersWhatThePlayerTakesAndNothingElse() throws {
        let scene = try living(movers: [owl])
        XCTAssertEqual(scene.meshInfo()["mover-owl"]?.cols, 3)
        XCTAssertNotNil(scene.meshInfo()["mover-owl-lids"])
        let rest = try XCTUnwrap(mesh("mover-owl", scene.frame(at: 0))).vertices
        XCTAssertEqual(rest.prefix(4), [100, 200, 120, 200])
        let take = scene.play(at: 1, mover: .player, from: "e4", to: "d5", capture: "d5")
        for t in stride(from: 0.0, through: take.land + 0.2, by: 0.1) {
            let items = scene.frame(at: t)
            let owl = try XCTUnwrap(mesh("mover-owl", items))
            XCTAssertEqual(owl.place, 0, "the animals are behind everyone")
            XCTAssertEqual(owl.vertices, rest, "at \(t)")
            XCTAssertEqual(mesh("mover-owl-lids", items) != nil, t > 2.01 && t < 2.23, "at \(t)")
        }
        // it ducks: all of its head, half of its middle, nothing of its feet
        let duck = try XCTUnwrap(mesh("mover-owl", scene.frame(at: take.land + 0.6))).vertices
        XCTAssertEqual(duck[1] - rest[1], 10, accuracy: 1e-9)
        XCTAssertEqual(duck[9] - rest[9], 5, accuracy: 1e-9)
        XCTAssertEqual(Array(duck.suffix(8)), Array(rest.suffix(8)))
        XCTAssertEqual(mesh("mover-owl", scene.frame(at: take.land + 0.6, alive: false))?.vertices, rest)
        // the rival takes: that is nothing to it
        let back = scene.play(at: take.done + 1, mover: .rival, from: "d8", to: "d5", capture: "d5")
        for t in stride(from: back.land, to: back.land + 2, by: 0.1) {
            XCTAssertEqual(mesh("mover-owl", scene.frame(at: t))?.vertices, rest, "at \(t)")
        }
    }

    /// The Berserker's bull stamps when you take a piece, and his kit says when the hoof is down: the
    /// ground shakes then (`PuppetShow.onHoof`). No other animal stamps.
    func testTheHoofIsDownWhenTheKitSaysSo() throws {
        for hall in ["ashenKing", "cub", "apprentice", "hunter", "lionheart"] {
            let rig = try decode(PuppetRig.self, "puppet-\(hall)-rig"), info = try decode(PuppetPieces.self, "puppet-\(hall)-pieces")
            XCTAssertEqual(PuppetScene(rig: rig, pieces: info, playerColor: "w").hoofs, [], hall)
        }
        let scene = PuppetScene(rig: try decode(PuppetRig.self, "puppet-berserker-rig"), pieces: try decode(PuppetPieces.self, "puppet-berserker-pieces"), playerColor: "w")
        XCTAssertEqual(scene.hoofs, [1.42])
        let down = try XCTUnwrap(scene.hoofs.first)
        scene.setPosition(["e1": "wK", "e8": "bK", "e4": "wP", "d5": "bP"])
        let take = scene.play(at: 1, mover: .player, from: "e4", to: "d5", capture: "d5")
        // how high the hoof is over the ground, in the painting's pixels
        func high(_ t: Double) throws -> Double {
            let now = try XCTUnwrap(mesh("mover-bullleg", scene.frame(at: t))).vertices.last
            return try XCTUnwrap(mesh("mover-bullleg", scene.frame(at: t, alive: false))).vertices.last! - now!
        }
        XCTAssertEqual(try high(take.land), 0, accuracy: 6, "he only shifts his weight")
        XCTAssertGreaterThan(try high(take.land + down - 0.16), 35)
        XCTAssertGreaterThan(try high(take.land + down - 0.08), 15)
        XCTAssertEqual(try high(take.land + down), 0, accuracy: 6, "the hoof is down")
        XCTAssertFalse(try livingRig(movers: [owl.merging(["hoofs": [-1]]) { $1 }]).isSound)
    }

    /// A lantern's light on a wall comes and goes, and moves nothing. Whoever asked for less motion sees
    /// it at rest, halfway.
    func testAFiresLightComesAndGoesAndMovesNothing() throws {
        func lantern(_ base: Double, _ waves: [[Double]]) -> [String: Any] {
            ["name": "lantern", "box": [0, 0, 80, 40], "grid": 40, "cols": 2, "rows": 1, "parts": [], "glow": ["base": base, "waves": waves]]
        }
        let scene = try living(movers: [lantern(0.5, [[0.3, 2, 0]])])
        XCTAssertEqual(scene.meshInfo()["light-lantern"]?.cols, 2)
        XCTAssertNil(scene.meshInfo()["mover-lantern"])
        for (t, shine) in [(0.0, 0.5), (0.5, 0.8), (1.0, 0.5), (1.5, 0.2)] {
            let light = try XCTUnwrap(mesh("light-lantern", scene.frame(at: t)))
            XCTAssertEqual(light.alpha, shine, accuracy: 1e-9, "at \(t)")
            XCTAssertEqual(light.vertices, [0, 0, 40, 0, 80, 0, 0, 40, 40, 40, 80, 40])
            XCTAssertEqual(light.place, 0, "the wall is behind everyone")
            XCTAssertEqual(mesh("light-lantern", scene.frame(at: t, alive: false))?.alpha, 0.5)
        }
        // never more than all of it, never less than none
        let wild = try living(movers: [lantern(0.5, [[3, 2, 0]])])
        XCTAssertEqual(mesh("light-lantern", wild.frame(at: 0.5))?.alpha, 1)
        XCTAssertEqual(mesh("light-lantern", wild.frame(at: 1.5))?.alpha, 0)
        XCTAssertFalse(try livingRig(movers: [lantern(1.5, [])]).isSound)
        XCTAssertFalse(try livingRig(movers: [lantern(0.5, [[0.3, 0, 0]])]).isSound)
    }

    /// As a hand goes from one row to the next, the pieces it passes come in front of the sleeve little
    /// by little. Nothing pops, and no piece is ever see-through.
    func testAPieceComesInFrontOfASleeveLittleByLittle() throws {
        let scene = try living()
        let names = Set(try decode(PuppetPieces.self, "puppet-cub-pieces").sprites.keys)
        let take = scene.play(at: 0.5, mover: .player, from: "e4", to: "d5", capture: "d5")
        let back = scene.play(at: take.done + 0.3, mover: .rival, from: "d8", to: "d5", capture: "d5")
        var was: [String: Double] = [:]
        var softly = 0
        for step in 0...Int(back.done * 240) {
            let t = Double(step) / 240
            var behind: [String: Double] = [:], over: [String: Double] = [:], passed = false
            for item in scene.frame(at: t) {
                switch item {
                case let .mesh(name, _, _, _, _):
                    if ["player-arm", "rival-reach"].contains(name) || name.hasPrefix("rival-turn") { passed = true }
                case let .sprite(name, _, _, _, alpha, _):
                    // the kings: nobody's hand holds them in this game, and each is there but once
                    guard names.contains(name), name.contains("K") else { continue }
                    XCTAssertTrue(alpha >= 0 && alpha <= 1)
                    if passed { over[name] = 1 - (1 - over[name, default: 0]) * (1 - alpha) }
                    behind[name] = 1 - (1 - behind[name, default: 0]) * (1 - alpha)
                case .film:
                    XCTFail("Nobody has lost yet")
                }
            }
            XCTAssertEqual(behind.count, 2, "at \(t)")
            for (name, solid) in behind { XCTAssertEqual(solid, 1, accuracy: 1e-9, "\(name) at \(t)") }
            for name in behind.keys {
                let now = over[name, default: 0]
                if let before = was[name], passed { XCTAssertLessThan(abs(now - before), 0.4, "\(name) at \(t)") }
                if now > 0.05, now < 0.95 { softly += 1 }
                was[name] = passed ? now : nil
            }
        }
        XCTAssertGreaterThan(softly, 0)
    }

    /// On its way out an arm is seen in one painted picture after the other, from the one it rests in to the one
    /// that reaches. The next comes while the last is still there, so that together they always hide what is behind
    /// the arm; only neighbours are ever there together, and home again he looks as he is painted. They come and go
    /// little by little.
    func testAnArmGoesFromOnePictureOfItsWayToTheNext() throws {
        let scene = try cub()
        let turns = scene.meshInfo().keys.filter { $0.hasPrefix("rival-turn") }.sorted()
        let way = ["rival-rest"] + turns + ["rival-reach"], sleeves = ["rival-bent", "rival-bent33", "rival-bent35", "rival-bent38", "rival-reachu"]
        let times = scene.play(at: 0.5, mover: .rival, from: "e7", to: "e5")
        var seen: Set<String> = [], last: [String: Double] = [:]
        for step in 0...Int((times.done + 0.5) * 240) {
            let t = Double(step) / 240, items = scene.frame(at: t)
            for row in [way, sleeves] {
                let shown = row.indices.compactMap { k in mesh(row[k], items).map { (place: k, alpha: $0.alpha) } }
                if let first = shown.first, let end = shown.last { XCTAssertLessThanOrEqual(end.place - first.place, 2, "at \(t)") }
                if row == way { XCTAssertLessThan(shown.reduce(1) { $0 * (1 - $1.alpha) }, 0.01, "something shows through at \(t)") }
                for name in row {
                    let now = mesh(name, items)?.alpha ?? 0
                    XCTAssertLessThan(abs(now - last[name, default: 0]), step == 0 ? 2 : 0.8, "\(name) at \(t)")
                    last[name] = now
                    if now > 0.95 { seen.insert(name) }
                }
            }
            // near home the cloth on his shoulder has the painting's own folds, on the very same grid
            if let near = mesh("rival-cover-home", items) {
                let far = try XCTUnwrap(mesh("rival-cover", items), "at \(t)")
                XCTAssertEqual(far.vertices, near.vertices, "at \(t)")
                XCTAssertEqual(near.place, far.place + 1, "at \(t)")
                XCTAssertLessThanOrEqual(near.alpha, far.alpha + 1e-9, "at \(t)")
            }
        }
        XCTAssertTrue(seen.isSuperset(of: way), "never seen: \(Set(way).subtracting(seen).sorted())")
        // out over the board he has his reaching look alone, with a hand of its own; home again nothing but the painted arm
        let out = scene.frame(at: times.land), home = scene.frame(at: times.done + 0.5)
        for name in ["rival-reach", "rival-cuff", "rival-cover", "rival-hand-pinch"] { XCTAssertEqual(mesh(name, out)?.alpha, 1, name) }
        for name in ["rival-cover-home", "rival-patch"] + way.dropLast() { XCTAssertNil(mesh(name, out), name) }
        XCTAssertEqual(mesh("rival-rest", home)?.alpha, 1)
        for name in way.dropFirst() + sleeves + ["rival-cover", "rival-cover-home", "rival-cuff"] { XCTAssertNil(mesh(name, home), name) }
    }

    /// The knight's arm is on his far side: all of it, hand and piece too, is drawn before he is, so his own fur lies
    /// over his shoulder and needs no cloth. The arm as painted, its painted sleeve and the reaching one take over
    /// from each other without showing through.
    func testTheKnightsArmComesFromBehindHim() throws {
        let scene = try cub()
        let times = scene.play(at: 0.5, mover: .player, from: "e2", to: "e4")
        for step in 0...Int((times.done + 0.5) * 120) {
            let t = Double(step) / 120, items = scene.frame(at: t)
            let body = try XCTUnwrap(mesh("player-body", items)).place
            for name in ["player-rest", "player-arm", "player-arm-home", "player-reachu", "player-armu-home", "player-hand-fist", "player-hand-open", "player-hand-pinch"] {
                if let part = mesh(name, items) { XCTAssertLessThan(part.place, body, "\(name) at \(t)") }
            }
            for looks in [["player-armu-home", "player-reachu"], ["player-arm-home", "player-arm"]] {
                let through = (["player-rest"] + looks).reduce(1) { $0 * (1 - (mesh($1, items)?.alpha ?? 0)) }
                XCTAssertLessThan(through, 0.01, "something shows through \(looks) at \(t)")
            }
            XCTAssertFalse(items.contains { if case let .mesh(name, _, _, _, _) = $0 { return name.hasPrefix("player-cover") } else { return false } }, "at \(t)")
        }
        let out = scene.frame(at: times.land), home = scene.frame(at: times.done + 0.5)
        for name in ["player-reachu", "player-arm", "player-hand-pinch"] { XCTAssertEqual(mesh(name, out)?.alpha, 1, name) }
        for name in ["player-rest", "player-armu-home", "player-arm-home"] { XCTAssertNil(mesh(name, out), name) }
        XCTAssertEqual(mesh("player-rest", home)?.alpha, 1)
        for name in ["player-reachu", "player-arm", "player-arm-home", "player-armu-home"] { XCTAssertNil(mesh(name, home), name) }
    }

    /// The knight's hand rests on his knee as a fist. It opens only once it is clear of the knee, and is a fist again
    /// before it touches it, however fast it goes; and the lower fur of his cuff comes out little by little.
    func testTheKnightsHandIsAFistByHisKnee() throws {
        for (to, tempo) in [("e3", 1.0), ("e4", 1.0), ("e4", 2.0)] {
            let scene = try cub(), knee = scene.joints(of: .player, at: 0).t
            let times = scene.play(at: 0.5, mover: .player, from: "e2", to: to, tempo: tempo)
            var wasFist = 1.0, wasFur = 0.0, opened = false, steps = (fist: 0.0, fur: 0.0)
            for step in 0...Int((times.done + 0.5) * 120) {
                let t = Double(step) / 120, items = scene.frame(at: t, alive: false), hand = scene.joints(of: .player, at: t).t
                guard let arm = mesh("player-reachu", items), arm.alpha > 0.99, mesh("player-rest", items) == nil else { continue }
                let far = hypot(hand.x - knee.x, hand.y - knee.y)
                let fist = mesh("player-hand-fist", items)?.alpha ?? 0, fur = mesh("player-arm", items)?.alpha ?? 0
                let open = max(mesh("player-hand-open", items)?.alpha ?? 0, mesh("player-hand-pinch", items)?.alpha ?? 0)
                XCTAssertGreaterThan(1 - (1 - fist) * (1 - open), 0.99, "\(to): a hand to be seen through at \(t)")
                if far < 18 { XCTAssertEqual(open, 0, "\(to): \(open) open, \(far) px from his knee at \(t)") }
                if open > 0.99, fist == 0 { opened = true }
                steps = (max(steps.fist, abs(fist - wasFist)), max(steps.fur, abs(fur - wasFur)))
                (wasFist, wasFur) = (fist, fur)
            }
            // the fingers bend, and one drawing takes over from the other in between: in three pictures or more, on a screen
            // that shows 120 a second. The fur has no shape to go by, it takes longer
            XCTAssertLessThan(steps.fist, 0.5, "\(to), \(tempo) times as fast")
            XCTAssertLessThan(steps.fur, 0.3, "\(to), \(tempo) times as fast")
            XCTAssertTrue(opened, "\(to): never open")
        }
    }

    /// The paws of the wolf's pelt hang over his chest from two clasps. However far he leans they hang straight down, and
    /// his chest is painted on behind them; as long as he sits as he was painted, the painting shows them.
    func testThePawsOfHisPeltHangDownHoweverFarHeLeans() throws {
        let scene = try cub(), info = scene.meshInfo(), rest = scene.frame(at: 0, alive: false)
        for n in 0...2 { XCTAssertNil(mesh("player-hang\(n)", rest), "The painting has them") }
        let times = scene.play(at: 0.5, mover: .player, from: "h1", to: "h7", capture: "h7")
        let far = scene.frame(at: times.land, alive: false)
        /// How far a corner of a picture has gone from where it was painted.
        func way(_ name: String, _ col: Int, _ row: Int, _ items: [PuppetItem]) throws -> (x: Double, y: Double) {
            let grid = try XCTUnwrap(info[name]), v = try XCTUnwrap(mesh(name, items), name).vertices, k = 2 * (row * (grid.cols + 1) + col)
            return (v[k] - grid.box.0 - Double(col) * grid.cell, v[k + 1] - grid.box.1 - Double(row) * grid.cell)
        }
        XCTAssertEqual(mesh("player-hang0", far)?.alpha, 1, "His chest behind them")
        let body = try XCTUnwrap(info["player-body"])
        for name in ["player-hang1", "player-hang2"] {
            let paw = try XCTUnwrap(info[name]), col = paw.cols / 2, x = paw.box.0 + Double(col) * paw.cell, foot = paw.box.1 + Double(paw.rows) * paw.cell
            let clasp = try way(name, col, 0, far), low = try way(name, col, paw.rows, far), above = try way(name, col, paw.rows - 3, far)
            XCTAssertGreaterThan(clasp.x, 40, "\(name): he leans far")
            XCTAssertEqual(low.x, clasp.x, accuracy: 6, "\(name) hangs straight down from its clasp")
            XCTAssertEqual(low.x, above.x, accuracy: 0.01, "\(name) is not stretched")
            XCTAssertEqual(low.y, above.y, accuracy: 0.01, "\(name) is not stretched")
            let behind = try way("player-body", Int((x - body.box.0) / body.cell), Int((foot - body.box.1) / body.cell), far)
            XCTAssertLessThan(behind.x, clasp.x - 25, "\(name): his belly does not come along that far")
        }
        // they come in where the painting has them, and swing evenly
        var last: [String: (x: Double, y: Double)] = [:], were: [String: (x: Double, y: Double)] = [:]
        for step in 0...Int((times.done + 0.5) * 60) {
            let items = scene.frame(at: Double(step) / 60, alive: false)
            for name in ["player-hang1", "player-hang2"] {
                guard mesh(name, items) != nil, let grid = info[name] else { (last[name], were[name]) = (nil, nil); continue }
                let now = try way(name, grid.cols / 2, grid.rows, items)
                if last[name] == nil { XCTAssertLessThan(hypot(now.x, now.y), 1, "\(name) at \(step)") }
                if let a = last[name], let b = were[name] { XCTAssertLessThan(hypot(now.x - 2 * a.x + b.x, now.y - 2 * a.y + b.y), 1.6, "\(name) hops at \(step)") }
                (were[name], last[name]) = (last[name], now)
            }
        }
    }

    /// An arm goes out, carries, sets down and comes back in smooth sweeps: from one picture of the screen to the
    /// next (60 a second) no joint of it changes its speed by more than a pixel or two. An elbow that hops while the
    /// arm is drawn back is what this finds, and a body that snaps back into its seat (the shoulder goes with it),
    /// in every hall, for both, near and far.
    func testNoJointJumpsOnItsWay() throws {
        for hall in ["ashenKing", "cub", "apprentice", "hunter", "berserker", "lionheart"] {
            let rig = try decode(PuppetRig.self, "puppet-\(hall)-rig"), info = try decode(PuppetPieces.self, "puppet-\(hall)-pieces")
            let scene = PuppetScene(rig: rig, pieces: info, playerColor: "w")
            for (side, from, to, taken) in [(PuppetSide.player, "h1", "h8", true), (.player, "e2", "e4", false), (.player, "a1", "a7", true),
                                            (.rival, "h8", "h1", true), (.rival, "e7", "e5", false), (.rival, "a8", "a2", true)] {
                scene.setPosition(["e1": "wK", "a1": "wR", "h1": "wR", "e2": "wP", "a2": "wP", "e8": "bK", "a8": "bR", "h8": "bR", "e7": "bP", "a7": "bP"])
                let times = scene.play(at: 0.1, mover: side, from: from, to: to, capture: taken ? to : nil)
                let way = (0...Int((times.done + 0.2) * 60)).map { step -> [PuppetPoint] in
                    let j = scene.joints(of: side, at: Double(step) / 60)
                    return [j.s, j.e, j.w, j.t]
                }
                for (joint, (name, most)) in [("shoulder", 1.6), ("elbow", 2.4), ("wrist", 2.4), ("fingertips", 2.4)].enumerated() {
                    var worst = (change: 0.0, at: 0.0)
                    for k in 1..<(way.count - 1) {
                        let a = way[k - 1][joint], b = way[k][joint], c = way[k + 1][joint]
                        let change = hypot(c.x - 2 * b.x + a.x, c.y - 2 * b.y + a.y)
                        if change > worst.change { worst = (change, Double(k) / 60) }
                    }
                    XCTAssertLessThan(worst.change, most, "\(hall), \(side.rawValue) \(from) to \(to): \(name) at \(worst.at)")
                }
            }
        }
    }

    /// What he does with himself while he waits is gone while his own hand is out: it takes the same way,
    /// to the last number, as that of a man who sat still.
    func testActingGivesWayToHisOwnHand() throws {
        let fidget: [String: Any] = ["len": 1, "stay": true, "lean": [[0, 3]], "slide": [[0, 4]], "nod": [[0, 5]], "across": [[0, 9]],
                                     "down": [[0, 6]], "turn": [[0, 10]]]
        let busy = try living(player: ["loop": 1000, "acts": [[-1, "fidget", 1.0]], "own": ["fidget": fidget]])
        let calm = try living(player: ["loop": 1000])
        XCTAssertGreaterThan(furthest(mesh("player-body", busy.frame(at: 0.5))?.vertices, mesh("player-body", calm.frame(at: 0.5))?.vertices), 5)
        let times = busy.play(at: 1, mover: .player, from: "e4", to: "d5", capture: "d5")
        XCTAssertEqual(calm.play(at: 1, mover: .player, from: "e4", to: "d5", capture: "d5").land, times.land, "acting never holds a hand up")
        for step in 0...10 {
            let t = times.lift + (times.land - times.lift) * Double(step) / 10
            let a = busy.frame(at: t), b = calm.frame(at: t)
            for name in ["player-body", "player-arm"] {
                XCTAssertLessThan(furthest(mesh(name, a)?.vertices, mesh(name, b)?.vertices), 1e-9, "\(name) at \(t)")
            }
        }
        XCTAssertGreaterThan(furthest(mesh("player-body", busy.frame(at: times.done + 3))?.vertices,
                                      mesh("player-body", calm.frame(at: times.done + 3))?.vertices), 5, "and he is at it again")
    }

    /// The one who loses a piece feels it the moment the piece lands, and not before; the one who took it is
    /// pleased once his hand is home. A move taken back in the middle of it makes nobody jump.
    func testATakenPieceIsFelt() throws {
        let start: [String: Any] = ["len": 2, "rise": [[0, 0], [0.4, 12], [1.8, 0]], "nod": [[0, 0], [0.4, 6], [1.8, 0]]]
        let own: [String: Any] = ["own": ["start": start, "none": ["len": 1]]]
        let feels = try living(player: own.merging(["glad": ["start"]]) { $1 }, rival: own.merging(["hurt": ["start"]]) { $1 })
        let stone = try living(player: own.merging(["glad": ["none"]]) { $1 }, rival: own.merging(["hurt": ["none"]]) { $1 })
        let times = feels.play(at: 1, mover: .player, from: "e4", to: "d5", capture: "d5")
        stone.play(at: 1, mover: .player, from: "e4", to: "d5", capture: "d5")

        func apart(_ side: String, _ t: Double) -> Double {
            furthest(mesh("\(side)-body", feels.frame(at: t))?.vertices, mesh("\(side)-body", stone.frame(at: t))?.vertices)
        }

        XCTAssertEqual(apart("rival", times.land), 0)
        XCTAssertGreaterThan(apart("rival", times.land + 0.4), 4)
        XCTAssertEqual(apart("player", times.done - 0.16), 0)
        XCTAssertGreaterThan(apart("player", times.done + 0.25), 4)
        let t = times.done + 0.1
        let before = feels.frame(at: t)
        feels.resetTo(at: t, placement: ["e1": "wK", "e8": "bK", "a1": "wR"])
        let after = feels.frame(at: t)
        for name in ["player-body", "rival-body"] {
            XCTAssertLessThan(furthest(mesh(name, before)?.vertices, mesh(name, after)?.vertices), 1e-9, name)
        }
    }

    func testALifeThatMakesNoSenseIsNotSound() throws {
        XCTAssertTrue(try livingRig(player: ["acts": [[0, "nod", 1]], "loop": 9], movers: [owl]).isSound)
        let bad: [(String, [String: Any])] = [
            ("an act nobody knows", ["acts": [[0, "somersault", 1]]]),
            ("... for a taken piece", ["hurt": ["somersault"]]),
            ("two keys at one time", ["own": ["odd": ["len": 1, "nod": [[0, 0], [0.5, 1], [0.5, 2]]]]]),
            ("a loop of no time", ["loop": 0]),
            ("more shares than there are things to do", ["scale": [1, 1, 1, 1, 1, 1, 1, 1, 1, 1]]),
            ("wind without a direction", ["wind": ["push": [1, 0], "wave": 90, "dir": [1], "period": 2]]),
        ]
        for (what, acting) in bad { XCTAssertFalse(try livingRig(rival: acting).isSound, what) }
        var short = owl
        short["rows"] = 3                                                      // a row of weights is missing
        XCTAssertFalse(try livingRig(movers: [short]).isSound)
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
