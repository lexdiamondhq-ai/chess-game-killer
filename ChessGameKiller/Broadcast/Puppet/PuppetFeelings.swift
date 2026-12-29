import Foundation

// What the two show when a game is over: one hangs his head, one shuts his book, one laughs, one throws his
// fist up, each in his own way. Every player has a little film of it in his hall's kit, cut out along his edge.
// It takes the place of his puppet as his hand comes home (`PuppetScene.feel`), and he stays as its last picture
// shows him, breathing. When you win, the knight's film is only of his face: that lies on his own body and goes
// wherever he goes.
//
// Like PuppetCore.swift this follows the workshop's Python engine (puppet/core.py), and is checked against it
// number by number.

private typealias M = PuppetMath

/// How a game went for a player.
enum PuppetFeeling: String {
    case lost, won
}

extension PuppetRig {
    /// One of a player's little films.
    struct Feeling: Decodable {
        /// How he gets from where he sat into the film: the two do not have quite the same shape there.
        struct Start: Decodable {
            /// The pictures it was measured at, from the first on.
            let at: [Double]
            /// For each of them, corner by corner of the film's grid (x and y in turn): how far that place of him
            /// has gone from where he sat to the picture, and how far it is from the picture back to his seat.
            let to: [[Double]]
            let back: [[Double]]
        }

        /// Its name: the kit has it as `puppet-<hall>-<name>.mp4`.
        let film: String
        /// Where it lies in the painting (x, y, width, height), a pixel of it on a pixel of that.
        let box: [Double]
        let pictures: Int
        /// Pictures a second.
        let fps: Double
        /// A film of his face alone: the cells of his body's grid that it covers (the first column and the first row,
        /// how many columns and how many rows). Nil: it shows all of him.
        let on: [Int]?
        /// All of him: at this height he runs out into the painting. From there down he does not breathe.
        let join: Double?
        /// Its own grid, columns and rows, and how much each corner of it goes with his breath (a throne does not).
        let grid: [Int]?
        let loose: [Double]?
        let start: Start?
        /// Once it stands still: px he rises as he breathes in, px he sways, and the seconds one breath takes.
        let breath: Double?
        let sway: Double?
        let period: Double?

        /// The cells of its grid: columns and rows.
        var cells: (cols: Int, rows: Int) {
            if let on { return (on[2], on[3]) }
            let grid = self.grid ?? PuppetFelt.grid
            return (grid[0], grid[1])
        }

        /// Whether everything is there that is read by its place in a list.
        /// - Parameter body: whose face it may lie on.
        func isSound(on body: Body) -> Bool {
            guard box.count == 4, box[2] > 0, box[3] > 0, pictures > 0, fps > 0, period ?? 1 > 0 else { return false }
            // (a film's color is kept at half its size)
            guard box.allSatisfy({ $0 == $0.rounded() }), box[2...].allSatisfy({ $0.truncatingRemainder(dividingBy: 2) == 0 }) else { return false }
            if let on {
                return on.count == 4 && on[0] >= 0 && on[1] >= 0 && on[2] > 0 && on[3] > 0
                    && on[0] + on[2] <= body.cols && on[1] + on[3] <= body.rows
            }
            guard join != nil, grid.map({ $0.count == 2 && $0[0] > 0 && $0[1] > 0 }) ?? true else { return false }
            let corners = grid.map { ($0[0] + 1) * ($0[1] + 1) }
            if let loose, loose.count != corners { return false }
            guard let start else { return true }
            guard let corners, start.at.count > 1, start.at[0] == 0, zip(start.at, start.at.dropFirst()).allSatisfy(<) else { return false }
            return [start.to, start.back].allSatisfy { ways in ways.count == start.at.count && ways.allSatisfy { $0.count == 2 * corners } }
        }
    }
}

/// How far each place in a box has gone: known at the corners of a grid, and between them as much as it is near to
/// each. A place beyond the box goes as the nearest one in it.
struct PuppetDrift {
    /// x, y, width, height.
    let box: [Double]
    let cols: Int
    let rows: Int
    /// For each corner how far it has gone, x and y in turn.
    let way: [Double]

    func at(_ px: Double, _ py: Double) -> (x: Double, y: Double) {
        let gx = PuppetMath.clamp((px - box[0]) / box[2]) * Double(cols), gy = PuppetMath.clamp((py - box[1]) / box[3]) * Double(rows)
        let c = min(Int(gx), cols - 1), r = min(Int(gy), rows - 1), u = gx - Double(c), v = gy - Double(r)
        let n = 2 * (r * (cols + 1) + c), m = 2 * ((r + 1) * (cols + 1) + c)
        func share(_ d: Int) -> Double {
            let above = way[n + d] * (1.0 - u) + way[n + 2 + d] * u
            let below = way[m + d] * (1.0 - u) + way[m + 2 + d] * u
            return above * (1.0 - v) + below * v
        }
        return (share(0), share(1))
    }
}

/// A player who shows what he feels: in which film, since when, and until when.
struct PuppetFelt {
    /// The film begins so long before his hand is quite home.
    static let early = 0.15
    /// So long it takes to take his place, and to give it back.
    static let comes = 0.15
    static let goes = 0.45
    /// So long he glides from where he sat into the film's own first pictures: all along the two have one shape.
    static let glides = 0.45
    /// The grid of a film that brings none.
    static let grid = [6, 12]
    /// What is fainter is not drawn.
    static let faint = 0.003

    let film: PuppetRig.Feeling
    var from: Double
    /// When he was called back: a move was taken back, or a new game begins.
    var until: Double?

    /// Whether it takes the place of all of him, not only of his face.
    var isWhole: Bool { film.on == nil }

    /// How long it runs. Then its last picture stays.
    var seconds: Double { Double(film.pictures) / film.fps }

    /// Whether he is seen in it at a time, all of him, or is just about to be: then he does not sit as he was painted.
    func holdsHim(at t: Double) -> Bool {
        isWhole && t > from - 0.3 && t < (until ?? .infinity) + Self.goes
    }

    /// How solid the film is at a time, how solid his puppet still is, and how long the film has run. It comes in over
    /// the puppet, which then goes: at no time does one see through him.
    func shares(at t: Double) -> (film: Double, puppet: Double, ran: Double) {
        // (called back while it comes in, or before: it comes no further)
        let u = M.clamp((min(t, until ?? t) - from) / Self.comes)
        var film = M.smooth(u * 2.0), puppet = 1.0 - M.smooth(u * 2.0 - 1.0)
        if let until {                          // (the other way: the puppet is there again at once, under the film)
            film *= 1.0 - M.smooth((t - until) / Self.goes)
            puppet = t >= until ? 1.0 : puppet
        }
        return (film, puppet, max(t - from, 0.0))
    }

    /// How far he has come from where he sat to where the film has him, 0 ... 1: in his film, and as his puppet.
    private func glide(at t: Double) -> (film: Double, puppet: Double) {
        guard let until, t >= until else {
            let g = M.smooth((t - from) / Self.glides)
            return (g, g)
        }
        // called back: a puppet that was still to be seen goes back to its seat, one that was gone is there already. So does
        // a film that had just begun; one that had left his seat behind fades where it is
        let came = until - from, g = M.smooth(came / Self.glides) * (1.0 - M.smooth((t - until) / Self.goes))
        return (came < Self.glides ? g : 1.0, g * (1.0 - M.smooth(M.clamp(came / Self.comes) * 2.0 - 1.0)))
    }

    /// The way between his seat and the film's picture after `ran` seconds, at each corner of the film's grid. Nil: the
    /// two have one shape.
    private func way(_ ways: KeyPath<PuppetRig.Feeling.Start, [[Double]]>, ran: Double) -> [Double]? {
        guard let start = film.start else { return nil }
        let ways = start[keyPath: ways], at = start.at
        let k = min(ran * film.fps, at[at.count - 1])
        var i = 0
        for n in 0..<at.count - 1 where at[n] <= k { i = n }
        let w = (k - at[i]) / (at[i + 1] - at[i])
        return zip(ways[i], ways[i + 1]).map { p, q in p + (q - p) * w }
    }

    /// The film's picture at a time, for a film of all of him. It begins as he sits there now, and glides over into its own
    /// first pictures. Once it stands still he breathes: all of him above where he runs out into the painting.
    /// - Parameter seat: how far each place of his body is from where it was painted.
    func item(at t: Double, alive: Bool, off seat: @autoclosure () -> PuppetDrift) -> PuppetItem {
        let (alpha, _, ran) = shares(at: t)
        let x = film.box[0], y = film.box[1], w = film.box[2], h = film.box[3]
        let long = seconds, join = film.join ?? y + h
        let still = alive ? M.smooth((ran - long) / 1.5) : 0.0
        let full = still > 0.0 ? PuppetScene.breathAt(ran - long, film.period ?? 4.6) : 0.0
        let rise = (film.breath ?? 3.0) * full * still
        let sway = (film.sway ?? 1.2) * sin(2 * Double.pi * (ran - long) / 7.3) * still
        let (cols, rows) = film.cells
        let left = 1.0 - glide(at: t).film      // (how much of the way from his seat there still is to go)
        let back = left > 0.0 ? way(\.back, ran: ran) : nil, seat = left > 0.0 ? seat() : nil
        var corners: [Double] = []
        corners.reserveCapacity(2 * (cols + 1) * (rows + 1))
        for r in 0...rows {
            let py = y + h * Double(r) / Double(rows)
            let k = M.smooth((join - py) / max(join - y, 1.0))
            for c in 0...cols {
                let n = r * (cols + 1) + c
                let q = film.loose.map { k * $0[n] } ?? k
                let px = x + w * Double(c) / Double(cols)
                var gx = 0.0, gy = 0.0
                if let seat {                   // (where this place of him was painted, and where it is now)
                    let bx = back?[2 * n] ?? 0.0, by = back?[2 * n + 1] ?? 0.0
                    let d = seat.at(px + bx, py + by)
                    gx = left * (bx + d.x)
                    gy = left * (by + d.y)
                }
                corners.append(px + sway * k * q + gx)
                corners.append(py - rise * q + gy)
            }
        }
        return .film(name: film.film, cols: cols, rows: rows, vertices: corners, alpha: alpha, seconds: min(ran, long))
    }

    /// The film's picture at a time, for a film of his face: it lies on his body and moves with that.
    /// - Parameters:
    ///   - body: the corners of his body's grid now, `cols` cells to a row.
    func item(at t: Double, on body: [Double], cols: Int) -> PuppetItem? {
        guard let on = film.on else { return nil }
        let (alpha, _, ran) = shares(at: t)
        var corners: [Double] = []
        corners.reserveCapacity(2 * (on[2] + 1) * (on[3] + 1))
        for r in on[1]...on[1] + on[3] {
            let first = 2 * (r * (cols + 1) + on[0])
            corners.append(contentsOf: body[first..<first + 2 * (on[2] + 1)])
        }
        return .film(name: film.film, cols: on[2], rows: on[3], vertices: corners, alpha: alpha, seconds: min(ran, seconds))
    }

    /// A film of all of him comes in, or goes: his puppet moves along with it, every place of him the way that place has
    /// gone in the film, and lets go once the film is there.
    /// - Parameters:
    ///   - side: whose pictures of all these are his.
    ///   - seat: how far each place of his body is from where it was painted.
    func handOver(_ items: inout [PuppetItem], of side: PuppetSide, at t: Double, off seat: @autoclosure () -> PuppetDrift) {
        let (_, puppet, ran) = shares(at: t), his = side.rawValue + "-"
        let much = ran > 0.0 ? glide(at: t).puppet : 0.0
        if puppet > Self.faint, much > 0.0 {
            let seat = seat(), (cols, rows) = film.cells
            let to = way(\.to, ran: ran).map { PuppetDrift(box: film.box, cols: cols, rows: rows, way: $0) }
            for n in items.indices where items[n].name.hasPrefix(his) {
                items[n].move { x, y in
                    // (where this place of him was painted: found in two steps)
                    let near = seat.at(x, y), d = seat.at(x - near.x, y - near.y)
                    let gone = to?.at(x - d.x, y - d.y) ?? (x: 0.0, y: 0.0)
                    return (much * (gone.x - d.x), much * (gone.y - d.y))
                }
            }
        }
        guard puppet < 1.0 else { return }
        items = items.compactMap { item in
            guard case let .mesh(name, cols, rows, vertices, alpha) = item, name.hasPrefix(his) else { return item }
            return alpha * puppet > Self.faint ? .mesh(name: name, cols: cols, rows: rows, vertices: vertices, alpha: alpha * puppet) : nil
        }
    }
}

private extension PuppetItem {
    /// Every corner of it goes its own way (a film's picture stays where it is).
    mutating func move(_ way: (Double, Double) -> (x: Double, y: Double)) {
        switch self {
        case .mesh(let name, let cols, let rows, var vertices, let alpha):
            for k in stride(from: 0, to: vertices.count - 1, by: 2) {
                let d = way(vertices[k], vertices[k + 1])
                vertices[k] += d.x
                vertices[k + 1] += d.y
            }
            self = .mesh(name: name, cols: cols, rows: rows, vertices: vertices, alpha: alpha)
        case let .sprite(name, x, y, scale, alpha, turn):
            let d = way(x, y)
            self = .sprite(name: name, x: x + d.x, y: y + d.y, scale: scale, alpha: alpha, turn: turn)
        case .film:
            break
        }
    }
}
