import Foundation

// PuppetCheck: the app's own PuppetCore.swift against the workshop's Python engine, number by number.
//
//   swift run -c release PuppetCheck [golden dir] [--kit DIR --hall NAME] [--game NAME] [--tolerance X]
//
// The golden dir is what /home/user/scenes/tools/golden.py writes: index.json (the scripts: every
// call in order, and what each frame lists), one .bin of little-endian float64 per game (every
// number), and the rig.json and pieces.json the Python played on. This replays every script on a
// PuppetScene and compares what comes back: the times `play`, `resetTo` and `end` return, which way a
// position was put back, the position the engine holds after every move, what the stage was told
// (the events), when each hand is free, and for every frame the kinds, names and counts of its
// items and every one of their numbers.
//
// With --kit it reads the rig and the pieces from a packed kit (puppet-<hall>-rig.json, ...) instead,
// and checks that every picture the engine can name is in that folder.
//
// It exits with 1 when anything differs by more than the tolerance (1e-6 unless given).

struct GoldenIndex: Decodable {
    struct Op: Decodable {
        let op: String
        let placement: [String: String]?
        let mover: String?
        let from: String?
        let to: String?
        let capture: String?
        let rook: [String]?
        let promote: String?
        let alive: Bool?
        let h: Int?
        let loser: String?
        // "events": what the stage was told, in order
        let kinds: [String]?
        let movers: [String?]?
        let froms: [String?]?
        let tos: [String?]?
        let back: [Bool]?
        let hands: [Bool]?
    }

    struct Game: Decodable {
        let name: String
        let player: String
        let bin: String
        let count: Int
        let ops: [Op]
        let headers: [String]
        /// A rig of this game's own (the hall's with its options changed), in the golden dir.
        let rig: String?
        /// Pieces of this game's own.
        let pieces: String?
        /// The watcher's small movements, on or off; a move taken back by the hands when it can be, or never.
        let life: Bool?
        let by_hand: Bool?
        /// How far into their waiting the two are when the scene opens, in seconds.
        let idle_from: Double?
    }

    let rig: String
    let pieces: String
    let hall: String?
    let engine: String?
    /// 2: a reset carries five numbers (see golden.py); before that, two.
    let format: Int?
    let games: [Game]
    /// name -> [x, y, w, h, cell, cols, rows], as the Python drawer works them out
    let meshes: [String: [Double]]?
    /// name -> [x, y]
    let anchors: [String: [Double]]?
}

func stop(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(2)
}

func load<T: Decodable>(_ type: T.Type, _ path: String) -> T {
    guard let data = FileManager.default.contents(atPath: path) else { stop("cannot read \(path)") }
    do {
        return try JSONDecoder().decode(type, from: data)
    } catch {
        stop("cannot decode \(path): \(error)")
    }
}

// -- arguments

var dir = "/scenes/out/golden"
var kit: String?
var hall: String?
var only: String?
var tolerance = 1e-6
do {
    var rest = Array(CommandLine.arguments.dropFirst())
    while !rest.isEmpty {
        let a = rest.removeFirst()
        func value() -> String {
            guard !rest.isEmpty else { stop("\(a) needs a value") }
            return rest.removeFirst()
        }
        switch a {
        case "--kit": kit = value()
        case "--hall": hall = value()
        case "--game": only = value()
        case "--tolerance": tolerance = Double(value()) ?? tolerance
        case "-h", "--help":
            print("usage: PuppetCheck [golden dir] [--kit DIR --hall NAME] [--game NAME] [--tolerance X]")
            exit(0)
        default: dir = a
        }
    }
}

let index = load(GoldenIndex.self, dir + "/index.json")
let hallName = hall ?? index.hall ?? "cub"
let rigPath = kit.map { "\($0)/puppet-\(hallName)-rig.json" } ?? "\(dir)/\(index.rig)"
let piecesPath = kit.map { "\($0)/puppet-\(hallName)-pieces.json" } ?? "\(dir)/\(index.pieces)"
let rig = load(PuppetRig.self, rigPath)
let pieces = load(PuppetPieces.self, piecesPath)
print("PuppetCheck: golden \(dir) (engine \(index.engine ?? "?"))")
print("             rig \(rigPath)")

// -- counting

struct Tally {
    var numbers = 0
    var differing = 0
    var over = 0
    var shapes = 0
    var worst = 0.0
    var worstAt = ""
    var notes: [String] = []

    mutating func note(_ s: String) {
        if notes.count < 8 { notes.append(s) }
    }

    /// Two numbers that are not the same: how far apart, and is that too far.
    mutating func differ(_ got: Double, _ want: Double, _ at: () -> String) {
        if got.isNaN && want.isNaN { return }
        differing += 1
        let d = abs(got - want)
        if d.isNaN || d > tolerance {
            over += 1
            note("\(at()): got \(got), want \(want)")
        }
        if d.isNaN {
            worst = .infinity
            worstAt = at()
        } else if d > worst {
            worst = d
            worstAt = at()
        }
    }

    mutating func add(_ other: Tally) {
        numbers += other.numbers
        differing += other.differing
        over += other.over
        shapes += other.shapes
        if other.worst > worst {
            worst = other.worst
            worstAt = other.worstAt
        }
        for n in other.notes { note(n) }
    }
}

func pad(_ s: String, _ n: Int) -> String {
    s.count >= n ? s : s + String(repeating: " ", count: n - s.count)
}

func sci(_ x: Double) -> String {
    x == 0 ? "0" : String(format: "%.3g", x)
}

// -- the kit's facts: mesh boxes and grids, sprite anchors

var total = Tally()
var failed = false
do {
    let scene = PuppetScene(rig: rig, pieces: pieces, playerColor: "w")
    var facts = Tally()
    if let meshes = index.meshes {
        let got = scene.meshInfo()
        if Set(got.keys) != Set(meshes.keys) {
            facts.shapes += 1
            facts.note("meshes: got \(got.keys.sorted()), want \(meshes.keys.sorted())")
        }
        for (name, want) in meshes.sorted(by: { $0.key < $1.key }) {
            guard let m = got[name] else { continue }
            let mine = [m.box.x, m.box.y, m.box.w, m.box.h, m.cell, Double(m.cols), Double(m.rows)]
            for k in 0..<7 {
                facts.numbers += 1
                if mine[k] != want[k] { facts.differ(mine[k], want[k]) { "mesh \(name) #\(k)" } }
            }
        }
    }
    if let anchors = index.anchors {
        let names = scene.spriteNames()
        if Set(names) != Set(anchors.keys) {
            facts.shapes += 1
            facts.note("sprites: got \(names.sorted()), want \(anchors.keys.sorted())")
        }
        for (name, want) in anchors.sorted(by: { $0.key < $1.key }) {
            let a = scene.spriteAnchor(name)
            facts.numbers += 2
            if a.x != want[0] { facts.differ(a.x, want[0]) { "anchor \(name) x" } }
            if a.y != want[1] { facts.differ(a.y, want[1]) { "anchor \(name) y" } }
        }
    }
    if !rig.isSound || !pieces.isSound {
        facts.shapes += 1
        facts.note("the app would refuse this kit: its \(rig.isSound ? "pieces" : "rig") is not sound (`isSound`)")
    }
    print("\(pad("kit facts", 9)) meshes \(index.meshes?.count ?? 0)  sprites \(index.anchors?.count ?? 0)  numbers \(facts.numbers)  differing \(facts.differing)  worst \(sci(facts.worst))")
    total.add(facts)

    // a packed kit must hold every picture the engine can name
    if let kit = kit {
        var missing: [String] = [], without: [String] = []
        func isThere(_ f: String) -> Bool { FileManager.default.fileExists(atPath: "\(kit)/\(f)") }
        let files = ["puppet-\(hallName)-rig.json", "puppet-\(hallName)-pieces.json", "puppet-\(hallName)-plate.jpg"]
        for f in files where !isThere(f) { missing.append(f) }
        let pictures = scene.meshInfo().keys.sorted() + scene.spriteNames()
        let films = scene.films()
        for film in films where !isThere("puppet-\(hallName)-\(film.film).mp4") { missing.append("puppet-\(hallName)-\(film.film).mp4") }
        for item in pictures where !isThere("puppet-\(hallName)-\(item).png") {
            // an animal without see-through parts may be a JPEG; shut eyes and animals may be left out
            if item.hasPrefix("mover-"), isThere("puppet-\(hallName)-\(item).jpg") { continue }
            if PuppetScene.canDoWithout(item) { without.append(item) } else { missing.append("puppet-\(hallName)-\(item).png") }
        }
        print("\(pad("kit files", 9)) \(files.count + pictures.count + films.count) named, \(missing.count) missing \(missing.joined(separator: " "))"
              + (without.isEmpty ? "" : "; done without \(without.joined(separator: " "))"))
        if !missing.isEmpty { failed = true }
    }
}

// -- the games

var frames = 0
var plays = 0
var frameSeconds = 0.0
var backByHands = 0
var backByGlide = 0
var backNothing = 0
var events = 0
var gamesRun = 0

for game in index.games where only == nil || only == game.name {
    guard let data = FileManager.default.contents(atPath: "\(dir)/\(game.bin)") else { stop("cannot read \(game.bin)") }
    guard data.count == game.count * 8 else { stop("\(game.bin): \(data.count) bytes, wanted \(game.count * 8)") }
    var nums = [Double](repeating: 0, count: game.count)
    nums.withUnsafeMutableBufferPointer { _ = data.copyBytes(to: $0) }

    // how many numbers each item of a frame has, by the golden's own list
    let sizes: [[Int]] = game.headers.map { head in
        head.split(separator: ";").map { item -> Int in
            let f = item.split(separator: ",")
            // (a little film has its alpha and its seconds before its corners, a mesh only its alpha)
            return f[0] == "s" ? 5 : (f[0] == "f" ? 2 : 1) + (Int(f[2])! + 1) * (Int(f[3])! + 1) * 2
        }
    }

    let scene = PuppetScene(rig: game.rig.map { load(PuppetRig.self, "\(dir)/\($0)") } ?? rig,
                            pieces: game.pieces.map { load(PuppetPieces.self, "\(dir)/\($0)") } ?? pieces,
                            playerColor: Character(game.player))
    scene.life = game.life ?? true
    scene.byHand = game.by_hand ?? true
    scene.idleFrom = game.idle_from ?? 0.0
    var tally = Tally()
    var pos = 0
    var gameFrames = 0
    var gamePlays = 0
    var gameSeconds = 0.0
    var gameEvents = 0
    var resets = [0, 0, 0]                      // by the hands, by glide, nothing to do
    var lastEnd: (out: Double, down: Double, home: Double)?
    for (n, op) in game.ops.enumerated() {
        switch op.op {
        case "set":
            scene.setPosition(op.placement ?? [:])
        case "play":
            let t = nums[pos], tempo = nums[pos + 1]
            let got = scene.play(at: t, mover: PuppetSide(rawValue: op.mover!)!, from: op.from!, to: op.to!,
                                 capture: op.capture, rook: op.rook.map { (from: $0[0], to: $0[1]) },
                                 promote: op.promote?.first, tempo: tempo)
            let mine = [got.lift, got.land, got.done]
            for k in 0..<3 {
                tally.numbers += 1
                if mine[k] != nums[pos + 2 + k] {
                    tally.differ(mine[k], nums[pos + 2 + k]) { "\(game.name) op \(n) play \(op.from!)\(op.to!) return #\(k)" }
                }
            }
            pos += 5
            gamePlays += 1
        case "frame":
            let t = nums[pos]
            pos += 1
            let before = ProcessInfo.processInfo.systemUptime
            let items = scene.frame(at: t, alive: op.alive ?? true)
            gameSeconds += ProcessInfo.processInfo.systemUptime - before
            gameFrames += 1
            let head = items.map { item -> String in
                switch item {
                case let .mesh(name, cols, rows, _, _): return "m,\(name),\(cols),\(rows)"
                case let .sprite(name, _, _, _, _, _): return "s,\(name)"
                case let .film(name, cols, rows, _, _, _): return "f,\(name),\(cols),\(rows)"
                }
            }
            let want = game.headers[op.h!]
            if head.joined(separator: ";") != want {
                // not the same things to draw: say where the lists part, and step over this frame's numbers
                let wanted = want.split(separator: ";").map(String.init)
                var k = 0
                while k < min(head.count, wanted.count), head[k] == wanted[k] { k += 1 }
                tally.shapes += 1
                tally.note("\(game.name) op \(n) t=\(t): item \(k) is \(k < head.count ? head[k] : "nothing"), want \(k < wanted.count ? wanted[k] : "nothing") (\(head.count) items, want \(wanted.count))")
                pos += sizes[op.h!].reduce(0, +)
                continue
            }
            for (k, item) in items.enumerated() {
                switch item {
                case let .mesh(name, _, _, vertices, alpha):
                    tally.numbers += 1 + vertices.count
                    if alpha != nums[pos] {
                        tally.differ(alpha, nums[pos]) { "\(game.name) op \(n) t=\(t) item \(k) \(name) alpha" }
                    }
                    pos += 1
                    for v in 0..<vertices.count where vertices[v] != nums[pos + v] {
                        tally.differ(vertices[v], nums[pos + v]) { "\(game.name) op \(n) t=\(t) item \(k) \(name) corner \(v / 2) \(v % 2 == 0 ? "x" : "y")" }
                    }
                    pos += vertices.count
                case let .film(name, _, _, vertices, alpha, seconds):
                    let mine = [alpha, seconds] + vertices
                    tally.numbers += mine.count
                    for v in mine.indices where mine[v] != nums[pos + v] {
                        tally.differ(mine[v], nums[pos + v]) { "\(game.name) op \(n) t=\(t) item \(k) \(name) #\(v) (its alpha, its seconds, its corners)" }
                    }
                    pos += mine.count
                case let .sprite(name, x, y, scale, alpha, turn):
                    let mine = [x, y, scale, alpha, turn]
                    tally.numbers += 5
                    for v in 0..<5 where mine[v] != nums[pos + v] {
                        tally.differ(mine[v], nums[pos + v]) { "\(game.name) op \(n) t=\(t) item \(k) \(name) \(["x", "y", "scale", "alpha", "turn"][v])" }
                    }
                    pos += 5
                }
            }
        case "reset":
            // [t, when the table stands], and from format 2: [1 if by the hands (0 the pieces glided,
            // 2 the table showed it already and nothing was touched), when each hand is free]
            let stands = scene.resetTo(at: nums[pos], placement: op.placement ?? [:])
            tally.numbers += 1
            if stands != nums[pos + 1] {
                tally.differ(stands, nums[pos + 1]) { "\(game.name) op \(n) reset: when the table stands" }
            }
            pos += 2
            if (index.format ?? 1) >= 2 {
                let way = scene.lastReset == .hands ? 1.0 : (scene.lastReset == .nothing ? 2.0 : 0.0)
                let mine = [way, scene.busyUntil[.player]!, scene.busyUntil[.rival]!]
                for k in 0..<3 {
                    tally.numbers += 1
                    if mine[k] != nums[pos + k] {
                        tally.differ(mine[k], nums[pos + k]) { "\(game.name) op \(n) reset \(["which way (0 glide, 1 hands, 2 nothing to do)", "player free", "rival free"][k])" }
                    }
                }
                pos += 3
                resets[mine[0] == 1.0 ? 0 : (mine[0] == 2.0 ? 2 : 1)] += 1
            }
        case "now":
            // the position as the engine holds it
            let mine = scene.placementNow()
            tally.numbers += 1
            if mine != (op.placement ?? [:]) {
                tally.shapes += 1
                let want = op.placement ?? [:]
                let odd = Set(mine.keys).union(want.keys).filter { mine[$0] != want[$0] }.sorted()
                tally.note("\(game.name) op \(n): the position differs at \(odd.map { "\($0) \(mine[$0] ?? "-")/\(want[$0] ?? "-")" }.joined(separator: " "))")
            }
        case "events":
            // every event's time, then when each hand is free
            let kinds = op.kinds ?? []
            let got = scene.events
            if got.count != kinds.count {
                tally.shapes += 1
                tally.note("\(game.name): \(got.count) events, want \(kinds.count)")
                pos += kinds.count + 2
                continue
            }
            for (k, e) in got.enumerated() {
                let kind = e.kind == .kingDown ? "king_down" : e.kind.rawValue
                var same = kind == kinds[k] && e.back == (op.back?[k] ?? false) && e.byHands == (op.hands?[k] ?? false)
                if let m = op.movers?[k] ?? nil { same = same && e.mover.rawValue == m }
                if let f = op.froms?[k] ?? nil { same = same && e.from == f }
                if let t = op.tos?[k] ?? nil { same = same && e.to == t }
                tally.numbers += 2
                if !same {
                    tally.shapes += 1
                    tally.note("\(game.name) event \(k): got \(kind) \(e.mover.rawValue) \(e.from)\(e.to) back \(e.back) hands \(e.byHands), want \(kinds[k])")
                }
                if e.time != nums[pos + k] {
                    tally.differ(e.time, nums[pos + k]) { "\(game.name) event \(k) \(kind) time" }
                }
            }
            pos += kinds.count
            let free = [scene.busyUntil[.player]!, scene.busyUntil[.rival]!]
            for k in 0..<2 {
                tally.numbers += 1
                if free[k] != nums[pos + k] {
                    tally.differ(free[k], nums[pos + k]) { "\(game.name) at the end: when the \(k == 0 ? "player" : "rival") is free" }
                }
            }
            pos += 2
            gameEvents += got.count
        case "end":
            // [t, 1 if a king is laid down, when the hand sets out, when the king is down, when the hand is home]
            let got = scene.end(at: nums[pos], loser: op.loser.flatMap { PuppetSide(rawValue: $0) })
            let mine = got.map { [1.0, $0.out, $0.down, $0.home] } ?? [0.0, nums[pos], nums[pos], nums[pos]]
            for k in 0..<4 {
                tally.numbers += 1
                if mine[k] != nums[pos + 1 + k] {
                    tally.differ(mine[k], nums[pos + 1 + k]) { "\(game.name) op \(n) end return #\(k)" }
                }
            }
            pos += 5
            lastEnd = got
        case "feels":
            // [when the player begins to show what he feels about the end, when the rival does]
            let loser = PuppetSide(rawValue: op.loser!)!, when = lastEnd.map { scene.feelingsAt(loser: loser, $0) } ?? [:]
            for (k, side) in PuppetSide.allCases.enumerated() {
                tally.numbers += 1
                let mine = when[side] ?? .nan
                if mine != nums[pos + k] {
                    tally.differ(mine, nums[pos + k]) { "\(game.name) op \(n): when the \(side.rawValue) shows what he feels" }
                }
                scene.feel(side, side == loser ? .lost : .won, from: mine)
            }
            pos += 2
        default:
            stop("\(game.name): unknown op \(op.op)")
        }
    }
    if pos != game.count {
        tally.shapes += 1
        tally.note("\(game.name): read \(pos) numbers of \(game.count)")
    }
    frames += gameFrames
    plays += gamePlays
    frameSeconds += gameSeconds
    backByHands += resets[0]
    backByGlide += resets[1]
    backNothing += resets[2]
    events += gameEvents
    print("\(pad(game.name, 9)) \(game.rig.map { "on \($0)  " } ?? "")\(game.pieces.map { "with \($0)  " } ?? "")\(game.life == false ? "life off  " : "")\(game.by_hand == false ? "never by hand  " : "")player \(game.player)  plays \(gamePlays)\(resets[0] + resets[1] + resets[2] > 0 ? "  back \(resets[0]) by hand, \(resets[1]) by glide\(resets[2] > 0 ? ", \(resets[2]) nothing to do" : "")" : "")  frames \(gameFrames)  numbers \(tally.numbers)  \(String(format: "%.3f", gameFrames > 0 ? gameSeconds / Double(gameFrames) * 1000 : 0)) ms a frame  differing \(tally.differing)  worst \(sci(tally.worst))\(tally.worst > 0 ? "  at \(tally.worstAt)" : "")\(tally.shapes > 0 ? "  LISTS DIFFER \(tally.shapes)" : "")\(tally.over > 0 ? "  OVER \(tally.over)" : "")")
    total.add(tally)
    gamesRun += 1
}

for n in total.notes { print("  ! " + n) }
let ms = frames > 0 ? frameSeconds / Double(frames) * 1000 : 0
print("total     games \(gamesRun)  plays \(plays)  positions put back \(backByHands) by hand, \(backByGlide) by glide, \(backNothing) already there  events \(events)  frames \(frames)  numbers \(total.numbers)  bit-identical \(total.numbers - total.differing)  differing \(total.differing)  worst error \(sci(total.worst))")
print("          frame(at:) took \(String(format: "%.3f", ms)) ms on average here")
if total.over > 0 || total.shapes > 0 || failed {
    print("FAILED: \(total.over) numbers over \(tolerance), \(total.shapes) lists that differ")
    exit(1)
}
print("OK: every number within \(tolerance)")
