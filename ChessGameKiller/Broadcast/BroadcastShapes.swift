import Accelerate
import Foundation

/// Where the two players are in every film of a scene, so that the weather stays behind them: far
/// rain, rolling clouds, far snow and falling leaves pass behind a head, never over a face, also
/// while it moves. The shapes were traced from the films (scripts/broadcast/weather/trace.py) and
/// packed, one file for each scene (`weather-<scene>.shapes`), with the other masks its weather needs.
///
/// The file: the length of its table of contents (four bytes, the lowest first), the table (JSON),
/// then the pictures, one byte to a pixel, deflated in blocks: a mask is one, a film's shapes are
/// eight to a block, so that reading on through a film never takes long.
final class BroadcastShapes {
    static let width = 320
    static let height = 180
    private static let together = 8
    /// How far down the films' shapes go: as far as there is anything behind the players that moves,
    /// the sky in a storm and all of the Hunter's forest. Below that they sit as they do at rest.
    let rows: Int
    private var size: Int { Self.width * rows }

    /// One film's shapes: at which of its pictures each was traced. In between, the shape is halfway
    /// from one to the next, which moves the edge: a shape is a soft ramp, half gray at its edge.
    struct Film: Decodable {
        let name: String
        let frames: Int
        let keys: [Int]
        /// Where its blocks begin, and how long each is.
        fileprivate let at: Int
        fileprivate let bytes: [Int]
    }

    private struct Mask: Decodable {
        let name: String
        let width: Int
        let height: Int
        let at: Int
        let bytes: [Int]
    }

    private struct Contents: Decodable {
        let rows: Int
        let films: [Film]
        let masks: [Mask]
    }

    private let data: Data
    private let body: Int
    private let masks: [Mask]
    let films: [String: Film]
    /// Both players at rest, as in the still, all the way down.
    let rest: [UInt8]
    /// Everywhere a player comes while the game goes on, all the way down: where the two sit at
    /// rest, and wherever a film has one of them but an ending, in which he rises or falls
    /// (scripts/broadcast/weather/pack.py). A file packed before there was one has them at rest.
    let reach: [UInt8]
    /// Each of them alone, as far down as the films' shapes go.
    private let resting: (left: [UInt8], right: [UInt8])
    /// The blocks read last, unpacked: the films on show go through them one after another.
    private var unpacked: [(film: String, block: Int, shapes: [UInt8])] = []
    /// Two ask for them: the weather's painter on its own queue, and the glass in front of the scene
    /// on the main one (`standing`). One at a time.
    private let turn = NSLock()

    init?(_ data: Data) {
        guard data.count > 4 else { return nil }
        let length = data.prefix(4).reversed().reduce(0) { $0 << 8 | Int($1) }
        guard data.count >= 4 + length,
              let contents = try? JSONDecoder().decode(Contents.self, from: data.dropFirst(4).prefix(length)) else { return nil }
        self.data = data
        body = 4 + length
        rows = contents.rows
        masks = contents.masks
        films = Dictionary(contents.films.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        guard (1...Self.height).contains(contents.rows),
              let mask = contents.masks.first(where: { $0.name == "rest" }), mask.width == Self.width, mask.height == Self.height,
              let rest = Self.unpack(data, from: body + mask.at, bytes: mask.bytes[0], count: mask.width * mask.height) else { return nil }
        self.rest = rest
        var reach = rest
        if let mask = contents.masks.first(where: { $0.name == "reach" }), mask.width == Self.width, mask.height == Self.height,
           let bytes = mask.bytes.first, let most = Self.unpack(data, from: body + mask.at, bytes: bytes, count: rest.count) {
            reach = most
        }
        self.reach = reach
        let sides = rest.prefix(Self.width * contents.rows).enumerated()
        resting = (sides.map { $0 % Self.width < Self.width / 2 ? $1 : 0 }, sides.map { $0 % Self.width < Self.width / 2 ? 0 : $1 })
    }

    convenience init?(hall: BroadcastHall, in bundle: Bundle = .main) {
        guard let url = bundle.url(forResource: "weather-\(hall.rawValue)", withExtension: "shapes"),
              let data = try? Data(contentsOf: url) else { return nil }
        self.init(data)
    }

    private static func unpack(_ data: Data, from: Int, bytes: Int, count: Int) -> [UInt8]? {
        guard from >= 0, bytes > 0, from + bytes <= data.count else { return nil }
        let packed = data.subdata(in: data.startIndex + from ..< data.startIndex + from + bytes)
        guard let plain = try? (packed as NSData).decompressed(using: .zlib) as Data, plain.count == count else { return nil }
        return [UInt8](plain)
    }

    /// A mask of the scene, one byte to a pixel.
    func mask(_ name: String) -> (width: Int, height: Int, pixels: [UInt8])? {
        guard let mask = masks.first(where: { $0.name == name }),
              let pixels = Self.unpack(data, from: body + mask.at, bytes: mask.bytes[0], count: mask.width * mask.height) else { return nil }
        return (mask.width, mask.height, pixels)
    }

    /// One block of a film's shapes, one picture after the other.
    private func shapes(of film: Film, block: Int) -> [UInt8]? {
        turn.lock()
        defer { turn.unlock() }
        if let i = unpacked.firstIndex(where: { $0.film == film.name && $0.block == block }) {
            if i > 0 { unpacked.insert(unpacked.remove(at: i), at: 0) }
            return unpacked[0].shapes
        }
        guard film.bytes.indices.contains(block) else { return nil }
        let pictures = min(Self.together, film.keys.count - block * Self.together)
        guard var shapes = Self.unpack(data, from: body + film.at + film.bytes[..<block].reduce(0, +), bytes: film.bytes[block],
                                       count: pictures * size) else { return nil }
        // Each is kept as its difference from the one before, in 32 steps from nothing to all.
        shapes.withUnsafeMutableBufferPointer { all in
            for i in stride(from: size, to: all.count, by: 1) { all[i] = all[i] &+ all[i - size] }
            for i in all.indices { all[i] = UInt8((Int(min(all[i], 31)) * 255 + 15) / 31) }
        }
        unpacked.insert((film.name, block, shapes), at: 0)
        // Two for each film that can be on show at once.
        if unpacked.count > 8 { unpacked.removeLast() }
        return shapes
    }

    /// A film on show, for the shapes: which, at which of its pictures, and how much of it is seen
    /// (less than all of it while it fades into the next).
    struct Showing {
        let name: String
        let frame: Double
        let share: Double
    }

    /// The players of one track: its films on show, how much of the track itself is there (none once
    /// the knight's film has stood aside for the rival's ending, which holds them both), and his side
    /// of the picture, for when no film of him shows yet.
    struct Player {
        enum Side { case left, right }

        var showing: [Showing] = []
        var presence = 1.0
        let side: Side
    }

    /// What a player is made of just now: pictures of shapes, and how much of each.
    private typealias Part = (shapes: [UInt8], picture: Int, weight: Double)

    private func parts(of player: Player) -> [Part] {
        var parts: [Part] = []
        var seen = 0.0
        for film in player.showing where film.share > 0.001 {
            guard let info = films[film.name], !info.keys.isEmpty else { continue }
            let after = info.keys.firstIndex { Double($0) > film.frame } ?? info.keys.count - 1
            let before = max(0, after - 1)
            let gap = Double(max(1, info.keys[after] - info.keys[before]))
            let on = min(1, max(0, (film.frame - Double(info.keys[before])) / gap))
            for (picture, share) in [(before, film.share * (1 - on)), (after, film.share * on)] where share > 0 {
                guard let shapes = shapes(of: info, block: picture / Self.together) else { continue }
                parts.append((shapes, picture % Self.together, share * player.presence))
                seen += share
            }
        }
        // Nothing of him on the screen yet: he sits as in the still.
        if seen < 0.999 {
            parts.append((player.side == .left ? resting.left : resting.right, 0, (1 - seen) * player.presence))
        }
        return parts
    }

    /// Lays the players into `out` (`width` by `height`), as they are in the films just now.
    func lay(_ players: [Player], into out: inout [UInt8]) {
        guard out.count == rest.count else { return }
        let count = vDSP_Length(size)
        var both = [Float](repeating: 0, count: size)
        both.withUnsafeMutableBufferPointer { both in
            for player in players where player.presence > 0.001 {
                var his = [Float](repeating: 0, count: size)
                his.withUnsafeMutableBufferPointer { his in
                    for part in parts(of: player) { add(part.shapes, picture: part.picture, part.weight, to: his) }
                    vDSP_vmax(both.baseAddress!, 1, his.baseAddress!, 1, both.baseAddress!, 1, count)
                }
            }
            out.withUnsafeMutableBufferPointer { vDSP_vfixru8(both.baseAddress!, 1, $0.baseAddress!, 1, count) }
        }
    }

    /// The players as they are in the films just now, for whoever asks about one place at a time:
    /// what lands on the glass in front of them (`BroadcastGlass`) keeps off them, also while they
    /// move. `lay` lays the same players down whole.
    struct Standing {
        fileprivate var players: [[(shapes: [UInt8], from: Int, weight: Float)]] = []
        fileprivate let rest: [UInt8]
        fileprivate let reach: [UInt8]
        /// How many of the shapes' pixels the films' shapes hold; below them the players sit as they
        /// do at rest.
        fileprivate let size: Int

        /// How much of a player is at a pixel of the shapes, from 0 to 255: half of that at his edge.
        func cover(x: Int, y: Int) -> Float {
            guard x >= 0, x < BroadcastShapes.width, y >= 0, y < BroadcastShapes.height else { return 0 }
            let at = y * BroadcastShapes.width + x
            guard at < size else { return Float(rest[at]) }
            var most: Float = 0
            for player in players {
                var his: Float = 0
                for part in player { his += part.weight * Float(part.shapes[part.from + at]) }
                most = max(most, his)
            }
            return most
        }

        /// Whether a player is behind a part of the screen.
        /// - Parameters:
        ///   - box: the part, in the screen's points.
        ///   - film: where the whole film lies on that screen (`BroadcastLayout.sceneFrame`).
        func isBehind(_ box: CGRect, film: CGRect) -> Bool {
            guard let under = pixels(under: box, film: film) else { return false }
            for y in under.y {
                for x in under.x where cover(x: x, y: y) >= BroadcastShapes.edge { return true }
            }
            return false
        }

        /// Whether a player is behind a part of the screen, or comes there at any time while the
        /// game goes on (`BroadcastShapes.reach`): what lands on the glass keeps off all of that,
        /// for a head that swings under a thing a moment after it landed would wipe it off again.
        func comesBehind(_ box: CGRect, film: CGRect) -> Bool {
            guard let under = pixels(under: box, film: film) else { return false }
            for y in under.y {
                for x in under.x where Float(reach[y * BroadcastShapes.width + x]) >= BroadcastShapes.edge { return true }
            }
            // An ending is not in the reach: there he is where its film has him.
            return isBehind(box, film: film)
        }

        /// The shapes' pixels under a part of the screen; none when it is off the film.
        private func pixels(under box: CGRect, film: CGRect) -> (x: ClosedRange<Int>, y: ClosedRange<Int>)? {
            guard film.width > 1, film.height > 1, !box.isEmpty else { return nil }
            let wide = CGFloat(BroadcastShapes.width) / film.width, high = CGFloat(BroadcastShapes.height) / film.height
            let left = max(0, Int(((box.minX - film.minX) * wide).rounded(.down)))
            let right = min(BroadcastShapes.width - 1, Int(((box.maxX - film.minX) * wide).rounded(.down)))
            let top = max(0, Int(((box.minY - film.minY) * high).rounded(.down)))
            let bottom = min(BroadcastShapes.height - 1, Int(((box.maxY - film.minY) * high).rounded(.down)))
            guard left <= right, top <= bottom else { return nil }
            return (left...right, top...bottom)
        }
    }

    /// A little outside a player's edge, which is at half: a shape is a soft ramp, and between two of
    /// its pictures the edge is where it is halfway.
    static let edge: Float = 96

    func standing(_ players: [Player]) -> Standing {
        var standing = Standing(rest: rest, reach: reach, size: size)
        for player in players where player.presence > 0.001 {
            standing.players.append(parts(of: player).map { ($0.shapes, $0.picture * size, Float($0.weight)) })
        }
        return standing
    }

    /// Adds one picture of some shapes to a player's, by its weight.
    private func add(_ shapes: [UInt8], picture: Int, _ weight: Double, to sum: UnsafeMutableBufferPointer<Float>) {
        guard weight > 0 else { return }
        var weight = Float(weight)
        let count = vDSP_Length(size)
        withUnsafeTemporaryAllocation(of: Float.self, capacity: size) { plain in
            shapes.withUnsafeBufferPointer { vDSP_vfltu8($0.baseAddress! + picture * size, 1, plain.baseAddress!, 1, count) }
            vDSP_vsma(plain.baseAddress!, 1, &weight, sum.baseAddress!, 1, sum.baseAddress!, 1, count)
        }
    }
}
