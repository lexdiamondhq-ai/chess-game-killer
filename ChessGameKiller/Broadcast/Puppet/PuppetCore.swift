import Foundation

// The living painting's logic: nothing but arithmetic, no UIKit, no Metal.
//
// A scene has the table (a board seen in perspective, with the real position standing on it), two
// players (a body that leans and nods, and one arm that reaches), and a director that turns every
// chess move into what the mover's hand does. `PuppetScene.frame(at:)` gives everything to draw at
// one moment, back to front.
//
// This file follows the workshop's Python engine (puppet/core.py) function by function, with the
// same names and the same order of arithmetic, so that the two can be checked against each other
// number by number (scripts/broadcast/puppet, PuppetCoreTests). Change one, change the other.
//
// Angles are in radians, measured as on the screen: x to the right, y down. Lengths are pixels of
// the painting (1920 x 1080).

// MARK: - Small maths

struct PuppetPoint: Equatable {
    var x: Double
    var y: Double

    init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }
}

private typealias P = PuppetPoint
private typealias M = PuppetMath

enum PuppetMath {
    static func clamp(_ x: Double, _ lo: Double = 0.0, _ hi: Double = 1.0) -> Double {
        x < lo ? lo : (x > hi ? hi : x)
    }

    static func smooth(_ t0: Double) -> Double {
        let t = clamp(t0)
        return t * t * (3 - 2 * t)
    }

    /// Slow out, slow in, a little softer than smooth().
    static func ease(_ t0: Double) -> Double {
        let t = clamp(t0)
        return t * t * t * (t * (t * 6 - 15) + 10)
    }

    static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }

    static func vlerp(_ a: PuppetPoint, _ b: PuppetPoint, _ t: Double) -> PuppetPoint {
        PuppetPoint(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)
    }

    static func vsub(_ a: PuppetPoint, _ b: PuppetPoint) -> PuppetPoint {
        PuppetPoint(a.x - b.x, a.y - b.y)
    }

    static func vlen(_ a: PuppetPoint) -> Double {
        hypot(a.x, a.y)
    }

    static func vdist(_ a: PuppetPoint, _ b: PuppetPoint) -> Double {
        hypot(a.x - b.x, a.y - b.y)
    }

    static func angleOf(_ a: PuppetPoint) -> Double {
        atan2(a.y, a.x)
    }

    static func rotateAbout(_ p: PuppetPoint, _ c: PuppetPoint, _ ang: Double) -> PuppetPoint {
        let s = sin(ang), co = cos(ang)
        let x = p.x - c.x, y = p.y - c.y
        return PuppetPoint(c.x + x * co - y * s, c.y + x * s + y * co)
    }

    static func wrapAngle(_ a0: Double) -> Double {
        var a = a0
        while a > Double.pi { a -= 2 * Double.pi }
        while a < -Double.pi { a += 2 * Double.pi }
        return a
    }

    /// From a to b, bowing upward (bulge < 0, as a share of the way) so the hand comes down on the piece.
    static func arc(_ a: PuppetPoint, _ b: PuppetPoint, _ t: Double, _ bulge: Double) -> PuppetPoint {
        let x = lerp(a.x, b.x, t), y = lerp(a.y, b.y, t)
        return PuppetPoint(x, y + bulge * vdist(a, b) * sin(Double.pi * t))
    }

    /// A low arch from here to there, as a hand makes it that lifts something and sets it down: straight up
    /// at first, over, straight down at the end. q: the share of the way, wide and high: how far it goes
    /// across and how high it rises, in pixels. Gives how far across and how high, each as a share. The
    /// way is gone at an even pace, so a q that swells and dies once is a hand that speeds up and slows
    /// down once.
    static func arch(_ q: Double, _ wide: Double, _ high: Double) -> (across: Double, up: Double) {
        let r = 2.0 * high / max(wide, 1e-6)
        let k = clamp((r < 1.0 ? 0.33 : 0.50) * (1.0 - r), -0.55, 0.33)
        let a = Double.pi * q + 0.5 * k * sin(2 * Double.pi * q)
        return (0.5 - 0.5 * cos(a), sin(a))
    }

    static func radians(_ degrees: Double) -> Double {
        degrees * (Double.pi / 180.0)
    }

    /// The share t of the way from a to b, round the centre c: a joint that bends keeps its thickness, where the
    /// straight way from a to b would cut the corner.
    static func turnTo(_ c: PuppetPoint, _ a: PuppetPoint, _ b: PuppetPoint, _ t: Double) -> PuppetPoint {
        let ax = a.x - c.x, ay = a.y - c.y, bx = b.x - c.x, by = b.y - c.y
        let ra = hypot(ax, ay), rb = hypot(bx, by)
        if ra < 1e-9 || rb < 1e-9 { return vlerp(a, b, t) }
        let turn = atan2(ax * by - ay * bx, ax * bx + ay * by) * t
        let k = lerp(ra, rb, t) / ra
        let co = cos(turn) * k, si = sin(turn) * k
        return PuppetPoint(c.x + ax * co - ay * si, c.y + ax * si + ay * co)
    }

    /// The n corners of a grid as it is drawn: [x0, y0, x1, y1, ...].
    static func grid(_ n: Int, _ corner: (Int) -> PuppetPoint) -> [Double] {
        [Double](unsafeUninitializedCapacity: 2 * n) { out, count in
            for k in 0..<n {
                let q = corner(k)
                (out.baseAddress! + 2 * k).initialize(to: q.x)
                (out.baseAddress! + 2 * k + 1).initialize(to: q.y)
            }
            count = 2 * n
        }
    }

    /// The unit square (0,0) (1,0) (1,1) (0,1) onto four points; returns h0..h7 (h8 = 1).
    static func homography(_ q: [PuppetPoint]) -> [Double] {
        let x0 = q[0].x, y0 = q[0].y, x1 = q[1].x, y1 = q[1].y
        let x2 = q[2].x, y2 = q[2].y, x3 = q[3].x, y3 = q[3].y
        let dx1 = x1 - x2, dx2 = x3 - x2, sx = x0 - x1 + x2 - x3
        let dy1 = y1 - y2, dy2 = y3 - y2, sy = y0 - y1 + y2 - y3
        let den = dx1 * dy2 - dx2 * dy1
        let g = (sx * dy2 - dx2 * sy) / den
        let hh = (dx1 * sy - sx * dy1) / den
        return [x1 - x0 + g * x1, x3 - x0 + hh * x3, x0, y1 - y0 + g * y1, y3 - y0 + hh * y3, y0, g, hh]
    }

    /// How far the point p is from the stretch a-b.
    static func segDist(_ p: PuppetPoint, _ a: PuppetPoint, _ b: PuppetPoint) -> Double {
        let dx = b.x - a.x, dy = b.y - a.y
        let l2 = dx * dx + dy * dy
        let u = l2 > 0 ? clamp(((p.x - a.x) * dx + (p.y - a.y) * dy) / l2) : 0.0
        return hypot(p.x - (a.x + u * dx), p.y - (a.y + u * dy))
    }
}

// MARK: - Curves, eyelids, wind

/// A smooth curve through keys [[time, value], ...], in the order of time: the first value before
/// them, the last one after. It never goes past a key's value, so a hold is a hold and a peak is
/// where it was asked for. No keys: nothing, all the time.
struct PuppetTrack {
    let times: [Double]
    let values: [Double]
    /// How steep it runs at each key: flat at both ends, at a peak and along a hold.
    private let slopes: [Double]

    init(_ keys: [[Double]]?) {
        let keys = keys ?? []
        times = keys.map { $0[0] }
        values = keys.map { $0[1] }
        var slopes = [Double](repeating: 0.0, count: keys.count)
        if keys.count > 2 {
            for i in 1..<(keys.count - 1) {
                let a = (keys[i][1] - keys[i - 1][1]) / (keys[i][0] - keys[i - 1][0])
                let b = (keys[i + 1][1] - keys[i][1]) / (keys[i + 1][0] - keys[i][0])
                slopes[i] = a * b <= 0.0 ? 0.0 : 2.0 * a * b / (a + b)
            }
        }
        self.slopes = slopes
    }

    func at(_ t: Double) -> Double {
        let n = times.count
        if n == 0 { return 0.0 }
        if t <= times[0] { return values[0] }
        if t >= times[n - 1] { return values[n - 1] }
        var i = 0
        while times[i + 1] < t { i += 1 }
        let h = times[i + 1] - times[i]
        let u = (t - times[i]) / h
        let u2 = u * u
        let u3 = u2 * u
        let a = (2.0 * u3 - 3.0 * u2 + 1.0) * values[i]
        let b = (u3 - 2.0 * u2 + u) * h * slopes[i]
        let c = (3.0 * u2 - 2.0 * u3) * values[i + 1]
        let d = (u3 - u2) * h * slopes[i + 1]
        return a + b + c + d
    }

    /// Keys a curve can be drawn through: pairs, no two neighbours at one time (it would have to be in
    /// two places at once). Keys out of order only make an odd curve; `kit_pack.py` warns of them.
    static func isSound(_ keys: [[Double]]?) -> Bool {
        guard let keys else { return true }
        guard keys.allSatisfy({ $0.count == 2 }) else { return false }
        for i in keys.indices.dropFirst() where keys[i][0] == keys[i - 1][0] { return false }
        return true
    }
}

/// A sum of slow waves: [[how far, seconds a wave, where it starts], ...].
struct PuppetWaves {
    private let terms: [(a: Double, period: Double, phase: Double)]

    init(_ terms: [[Double]]?) {
        self.terms = (terms ?? []).map { ($0[0], $0[1], $0[2]) }
    }

    func at(_ t: Double) -> Double {
        var v = 0.0
        for w in terms {
            v += w.a * sin(2 * Double.pi * t / w.period + w.phase)
        }
        return v
    }

    static func isSound(_ terms: [[Double]]?) -> Bool {
        (terms ?? []).allSatisfy { $0.count == 3 && $0[1] > 0 }
    }
}

/// Eyelids that shut for a moment, each time in `at`, on a loop (all in seconds).
struct PuppetBlinks: Decodable {
    let loop: Double
    let from: Double?
    let at: [Double]
    let len: Double?

    /// How far shut they are at time t (0 open ... 1 shut).
    func shut(_ t: Double) -> Double {
        let u = fmod(t + (from ?? 0.0), loop)
        let n = len ?? 0.24
        var shut = 0.0
        for a in at {
            let x = u - a
            if 0.0 < x && x < n {
                shut = max(shut, M.smooth(x / 0.07) * (1.0 - M.smooth((x - n + 0.11) / 0.11)))
            }
        }
        return shut
    }

    var isSound: Bool { loop > 0 }
}

/// How the wind pushes what is loose: a ripple that runs along `dir`, a crest every `wave` px, in gusts.
struct PuppetWind: Decodable {
    /// [px across, px down]
    let push: [Double]
    let wave: Double
    let dir: [Double]
    let period: Double

    /// The wind at one moment.
    struct Now {
        fileprivate let w: Double
        fileprivate let gusts: Double
        fileprivate let push: PuppetPoint

        /// How far it pushes a loose point at this place along the ripple.
        func at(_ s: Double) -> PuppetPoint {
            let a = (0.62 * sin(w - s) + 0.38 * sin(1.83 * w - 1.6 * s + 1.3)) * gusts
            return P(push.x * a, push.y * a)
        }
    }

    /// Where along the ripple a point is. It never changes, so it is worked out once for every corner.
    func place(_ x: Double, _ y: Double) -> Double {
        2 * Double.pi * (x * dir[0] + y * dir[1]) / wave
    }

    func now(_ t: Double) -> Now {
        let w = 2 * Double.pi * t / period
        return Now(w: w, gusts: 0.70 + 0.30 * sin(0.23 * w + 0.6), push: P(push[0], push[1]))
    }

    var isSound: Bool { push.count == 2 && dir.count == 2 && wave > 0 && period > 0 }
}

/// What a player who acts can do, one number for each (`PuppetScene.actingRaw`). `lean` and `nod` are
/// angles (forward, chin down), `slide` how far his whole upper body goes toward the table, `rise` how
/// far his shoulders go up, `look` how far his head goes toward the table, `lids` how far shut his
/// eyes are, and what his resting hand does: `across` (toward the table), `down`, and its `turn`
/// about the wrist (fingers down).
enum PuppetChannel: Int, CaseIterable {
    case lean, nod, slide, rise, look, lids, across, down, turn

    var isAngle: Bool { self == .lean || self == .nod || self == .turn }
}

/// One thing a player does while he waits, or when the game touches him: seconds against each of
/// `PuppetChannel` (angles in degrees, the rest in px, the lids 1 for shut).
struct PuppetAct {
    let len: Double
    /// It ends in a pose that is kept.
    let stay: Bool
    /// In the order of `PuppetChannel`.
    let tracks: [PuppetTrack]

    init(len: Double, stay: Bool = false, lean: [[Double]]? = nil, nod: [[Double]]? = nil, slide: [[Double]]? = nil,
         rise: [[Double]]? = nil, look: [[Double]]? = nil, lids: [[Double]]? = nil, across: [[Double]]? = nil,
         down: [[Double]]? = nil, turn: [[Double]]? = nil) {
        self.len = len
        self.stay = stay
        tracks = [lean, nod, slide, rise, look, lids, across, down, turn].map { PuppetTrack($0) }
    }

    /// The acts every player knows; a rig may bring some of its own (`PuppetRig.Acting.own`). The
    /// measures were taken from how the two moved in the old films.
    static let all: [String: PuppetAct] = {
        var a: [String: PuppetAct] = [:]
        // while he waits
        a["settle"] = PuppetAct(len: 4.6, lean: [[0, 0], [0.9, -1.2], [2.9, -1.0], [4.6, 0]], nod: [[0, 0], [1.1, 1.0], [2.7, 0.5], [4.6, 0]],
                                slide: [[0, 0], [0.9, -3], [2.9, -2.5], [4.6, 0]], rise: [[0, 0], [0.6, 2.5], [1.5, 0]],
                                lids: [[0.70, 0], [0.76, 1], [0.82, 1], [0.92, 0]])
        a["lean_in"] = PuppetAct(len: 5.4, lean: [[0, 0], [1.3, 3.6], [3.6, 3.4], [5.4, 0]],
                                 nod: [[0, 0], [1.4, 3.2], [2.4, 2.4], [3.4, 3.4], [5.2, 0]], lids: [[3.70, 0], [3.76, 1], [3.82, 1], [3.92, 0]])
        a["nod"] = PuppetAct(len: 2.0, nod: [[0, 0], [0.45, 5.6], [0.85, -1.6], [1.25, 3.4], [1.6, -0.5], [1.9, 0]],
                             lids: [[0.20, 0], [0.26, 1], [0.34, 1], [0.44, 0]])
        a["look_up"] = PuppetAct(len: 3.6, nod: [[0, 0], [0.7, -4.4], [2.6, -4.1], [3.5, 0]], look: [[0, 0], [0.7, -2], [2.6, -2], [3.5, 0]],
                                 lids: [[0.14, 0], [0.20, 1], [0.27, 1], [0.38, 0], [2.70, 0], [2.76, 1], [2.83, 1], [2.94, 0]])
        a["glance"] = PuppetAct(len: 2.4, nod: [[0, 0], [0.4, -2.0], [1.7, -1.8], [2.3, 0]], look: [[0, 0], [0.4, 3.5], [1.7, 3.2], [2.3, 0]],
                                lids: [[0.08, 0], [0.14, 1], [0.21, 1], [0.32, 0]])
        a["aside"] = PuppetAct(len: 3.0, nod: [[0, 0], [0.5, 1.4], [2.1, 1.2], [2.8, 0]], look: [[0, 0], [0.5, -6], [2.1, -5.6], [2.8, 0]],
                               lids: [[0.10, 0], [0.16, 1], [0.24, 1], [0.36, 0], [2.12, 0], [2.18, 1], [2.25, 1], [2.36, 0]])
        a["sigh"] = PuppetAct(len: 4.4, nod: [[0, 0], [1.2, -1.7], [1.7, -1.5], [3.1, 2.2], [4.3, 0]],
                              rise: [[0, 0], [1.3, 6.0], [1.7, 5.7], [3.3, -1.8], [4.3, 0]], lids: [[1.85, 0], [1.98, 1], [2.55, 1], [2.75, 0]])
        a["shake"] = PuppetAct(len: 1.7, nod: [[0, 0], [0.3, 1.8], [1.1, 1.6], [1.6, 0]],
                               look: [[0, 0], [0.25, 3.6], [0.55, -3.6], [0.85, 3.0], [1.15, -2.0], [1.5, 0]], lids: [[0.12, 0], [0.18, 1], [0.28, 1], [0.40, 0]])
        a["stroke"] = PuppetAct(len: 3.4, nod: [[0, 0], [0.5, -1.6], [1.0, -0.6], [1.5, -1.7], [2.0, -0.7], [2.6, -1.4], [3.3, 0]],
                                lids: [[2.60, 0], [2.66, 1], [2.73, 1], [2.84, 0]],
                                across: [[0, 0], [0.45, 2], [0.95, -1], [1.45, 2], [1.95, -1], [2.5, 2], [3.2, 0]],
                                down: [[0, 0], [0.45, 9], [0.95, -3], [1.45, 9], [1.95, -2], [2.5, 7], [3.2, 0]])
        a["drum"] = PuppetAct(len: 2.6, nod: [[0, 0], [0.4, 0.8], [2.0, 0.7], [2.5, 0]],
                              turn: [[0, 0], [0.10, -7], [0.19, 1], [0.30, -6], [0.39, 1], [0.50, -7], [0.60, 0], [1.40, 0], [1.50, -7],
                                     [1.59, 1], [1.70, -6], [1.79, 1], [1.90, -7], [2.02, 0]])
        // a piece of his is taken
        a["wince"] = PuppetAct(len: 2.7, nod: [[0, 0], [0.16, -1.4], [0.5, 4.4], [1.7, 4.0], [2.6, 0]],
                               rise: [[0, 0], [0.12, 3], [0.5, -3], [1.7, -2.6], [2.6, 0]], look: [[0, 0], [0.16, -3], [0.6, 0]],
                               lids: [[0.05, 0], [0.11, 1], [0.62, 1], [0.80, 0]])
        a["upset"] = PuppetAct(len: 2.8, lean: [[0, 0], [0.5, -1.7], [1.7, -1.5], [2.7, 0]],
                               nod: [[0, 0], [0.14, 1.3], [0.45, -4.0], [1.7, -3.7], [2.2, 1.0], [2.7, 0]], rise: [[0, 0], [0.3, 3], [1.7, 1.5], [2.7, 0]],
                               look: [[0, 0], [0.2, -2], [0.5, -7], [1.7, -6.6], [2.4, 0]], lids: [[0.04, 0], [0.10, 1], [0.20, 1], [0.32, 0]])
        // he has taken one
        a["pleased"] = PuppetAct(len: 2.0, nod: [[0, 0], [0.3, 3.2], [0.62, -1.7], [0.95, 1.9], [1.25, -0.4], [1.6, 0]],
                                 rise: [[0, 0], [0.5, 2.6], [1.3, 2.2], [1.9, 0]], lids: [[0.14, 0], [0.20, 1], [0.30, 1], [0.42, 0]])
        // the end
        a["lost"] = PuppetAct(len: 4.6, stay: true, lean: [[0, 0], [1.6, 2.0]], nod: [[0, 0], [0.3, -1.6], [1.7, 8.0], [2.8, 7.2]],
                              rise: [[0, 0], [0.4, 3], [1.7, -7]], look: [[2.2, 0], [2.7, 3], [3.3, -3], [3.9, 2], [4.5, 0]],
                              lids: [[0.5, 0], [0.7, 1], [2.1, 1], [2.4, 0]])
        // (he will be seen in a film of it: until that begins, he has at least seen it)
        a["beaten"] = PuppetAct(len: 2.1, nod: [[0, 0], [0.16, -4.6], [0.55, -3.8], [1.1, 4.0], [1.5, 4.0], [2.1, 0]],
                                rise: [[0, 0], [0.14, 4], [0.6, 2.5], [1.2, -3], [2.1, 0]],
                                lids: [[0.05, 0], [0.11, 1], [0.19, 1], [0.30, 0], [1.0, 0], [1.1, 1], [1.4, 1], [1.55, 0]])
        a["won"] = PuppetAct(len: 3.4, stay: true, lean: [[0, 0], [1.1, -2.0]],
                             nod: [[0, 0], [0.6, -4.4], [1.3, -4.0], [1.75, 3.2], [2.2, -2.8], [2.8, -3.2]], rise: [[0, 0], [0.9, 4.5]],
                             lids: [[1.40, 0], [1.48, 1], [1.62, 1], [1.76, 0]])
        return a
    }()

    /// How much a taken piece is felt.
    static let worth: [Character: Double] = ["P": 0.62, "N": 0.85, "B": 0.85, "R": 1.0, "Q": 1.2]
}

// MARK: - The kit's two files

/// rig.json: where each sprite goes, the joints, and how much every corner of a body's grid leans
/// with the torso and nods with the head (made by the workshop's rig_bake.py).
struct PuppetRig: Decodable {
    struct Figure: Decodable {
        let arm: Arm
        let body: Body
        let reach: Reach?
        /// How he lives while he waits; without it he has only the small watching movements.
        let acting: Acting?
        /// His little films: what he does when he has lost, and when he has won (by `PuppetFeeling`).
        let feelings: [String: Feeling]?
    }

    /// A player who acts: how he breathes, what he does while nothing happens (his plan, on a loop),
    /// and how he takes it when a piece of his is taken or he has taken one.
    struct Acting: Decodable {
        struct Breath: Decodable {
            /// px his shoulders rise as he breathes in, px his chest comes forward, degrees his head
            /// goes back, and the seconds one breath takes.
            let rise: Double?
            let swell: Double?
            let nod: Double?
            let period: Double?
        }

        /// One act of his plan: [seconds into the loop, its name, how strong].
        struct Due: Decodable {
            let at: Double
            let name: String
            let k: Double

            init(from decoder: Decoder) throws {
                var box = try decoder.unkeyedContainer()
                at = try box.decode(Double.self)
                name = try box.decode(String.self)
                k = try box.decode(Double.self)
            }
        }

        /// An act of the rig's own: seconds against each of `PuppetChannel`.
        struct Own: Decodable {
            let len: Double
            let stay: Bool?
            let lean: [[Double]]?
            let nod: [[Double]]?
            let slide: [[Double]]?
            let rise: [[Double]]?
            let look: [[Double]]?
            let lids: [[Double]]?
            let across: [[Double]]?
            let down: [[Double]]?
            let turn: [[Double]]?

            var isSound: Bool {
                [lean, nod, slide, rise, look, lids, across, down, turn].allSatisfy { PuppetTrack.isSound($0) }
            }

            var act: PuppetAct {
                PuppetAct(len: len, stay: stay ?? false, lean: lean, nod: nod, slide: slide, rise: rise, look: look, lids: lids,
                          across: across, down: down, turn: turn)
            }
        }

        let breath: Breath?
        /// How far a hand that rests at the face goes with the head (else: as much as the painting there does).
        let homeHead: Double?
        /// The wind in his fur and hair (`Body.wWind` says where they are loose).
        let wind: PuppetWind?
        let loop: Double?
        let from: Double?
        let acts: [Due]?
        /// What he does when a piece of his is taken, and when he has taken one: these in turn.
        let hurt: [String]?
        let glad: [String]?
        /// How much of each of `PuppetChannel` he makes, in that order.
        let scale: [Double]?
        let blinks: PuppetBlinks?
        let own: [String: Own]?
        /// The kit has a picture of him with his eyes shut (`<side>-lids`).
        let lids: Bool?

        enum CodingKeys: String, CodingKey {
            case breath, wind, loop, from, acts, hurt, glad, scale, blinks, own, lids
            case homeHead = "home_head"
        }

        /// An empty one is none at all.
        var isEmpty: Bool {
            breath == nil && homeHead == nil && wind == nil && loop == nil && from == nil && acts == nil && hurt == nil
                && glad == nil && scale == nil && blinks == nil && own == nil && lids == nil
        }

        /// The act of this name: the rig's own, or one that every player knows.
        func act(_ name: String) -> PuppetAct? {
            own?[name]?.act ?? PuppetAct.all[name]
        }

        var isSound: Bool {
            guard (loop ?? 1.0) > 0, (breath?.period ?? 1.0) > 0, wind?.isSound ?? true, blinks?.isSound ?? true,
                  (scale?.count ?? 0) <= PuppetChannel.allCases.count, (own ?? [:]).values.allSatisfy({ $0.isSound }) else { return false }
            return ((acts ?? []).map { $0.name } + (hurt ?? []) + (glad ?? [])).allSatisfy { act($0) != nil }
        }
    }

    /// Something alive in the painting that is not a player (`PuppetMover`).
    struct Mover: Decodable {
        struct Channel: Decodable {
            let keys: [[Double]]?
            let waves: [[Double]]?

            var isSound: Bool { PuppetTrack.isSound(keys) && PuppetWaves.isSound(waves) }
        }

        /// What it does when the player takes a piece: only keys, from `wait` seconds after the piece lands.
        struct Answer: Decodable {
            let len: Double
            let wait: Double?
            let turn: [[Double]]?
            let dx: [[Double]]?
            let dy: [[Double]]?
            let size: [[Double]]?

            var isSound: Bool { [turn, dx, dy, size].allSatisfy { PuppetTrack.isSound($0) } }
        }

        struct Part: Decodable {
            /// How much each corner of the grid goes with this part, row by row.
            let w: [[Double]]
            let pivot: [Double]?
            let loop: Double?
            let from: Double?
            let turn: Channel?
            let dx: Channel?
            let dy: Channel?
            let size: Channel?
            let answer: Answer?
            let wind: PuppetWind?
        }

        /// A fire's light on a wall: how solid its picture is on average, and the waves about that.
        struct Glow: Decodable {
            let base: Double
            let waves: [[Double]]?

            var isSound: Bool { base >= 0 && base <= 1 && PuppetWaves.isSound(waves) }
        }

        let name: String
        let box: [Double]
        let grid: Double
        let cols: Int
        let rows: Int
        let parts: [Part]
        let blinks: PuppetBlinks?
        let glow: Glow?
        /// When a hoof comes down hard in its answer, in seconds after the player's piece is down: the
        /// ground shakes with it. Only told (`PuppetScene.hoofs`): nothing in the scene moves by it.
        let hoofs: [Double]?

        var isSound: Bool {
            guard box.count == 4, grid > 0, cols > 0, rows > 0, blinks?.isSound ?? true, glow?.isSound ?? true,
                  (hoofs ?? []).allSatisfy({ $0 >= 0 && $0 < 60 }) else { return false }
            for p in parts {
                guard p.w.count == rows + 1, p.w.allSatisfy({ $0.count == cols + 1 }), (p.pivot?.count ?? 2) == 2, (p.loop ?? 1.0) > 0,
                      [p.turn, p.dx, p.dy, p.size].allSatisfy({ $0?.isSound ?? true }), p.answer?.isSound ?? true,
                      p.wind?.isSound ?? true else { return false }
            }
            return true
        }
    }

    struct Joints: Decodable {
        let S: [Double]
        let E: [Double]
        let W: [Double]
        let T: [Double]

        var points: PuppetJoints { (P(S[0], S[1]), P(E[0], E[1]), P(W[0], W[1]), P(T[0], T[1])) }
        var isSound: Bool { [S, E, W, T].allSatisfy { $0.count == 2 } }
    }

    struct Hand: Decodable {
        let box: [Double]
        let W: [Double]
        let T: [Double]
        let scale: Double?
        /// Which way the forearm came into it, in degrees: with it the hand bends softly at the wrist.
        let fore: Double?
        /// Something stiff in it (a quill): corner by corner, how much of the drawing does not bend there.
        let held: [Double]?
    }

    struct Stretch: Decodable {
        let upper: Double?
        let fore: Double?
        let hand: Double?
    }

    /// How many corners the grid of a picture has.
    static func corners(_ box: [Double], _ cell: Double) -> Int {
        (Int((box[2] / cell).rounded(.up)) + 1) * (Int((box[3] / cell).rounded(.up)) + 1)
    }

    /// Two numbers, the first one smaller.
    private static func isSpan(_ s: [Double]?) -> Bool { s.map { $0.count == 2 && $0[1] > $0[0] } ?? true }

    /// A picture on a grid that goes with the bones of an arm (`PuppetLimb`).
    struct Cut: Decodable {
        let box: [Double]
        let grid: Double
        /// Where shoulder, elbow, wrist and fingertip are in it.
        let joints: Joints
        /// How softly it bends at the elbow and at the wrist, in px.
        let elbowSoft: Double?
        let wristSoft: Double?
        /// A plate on its forearm: so far from the wrist its rim is, in px.
        let rim: Double?
        /// Corner by corner, row by row: how much goes with his body (what he wears on that shoulder), and
        /// how much with the hand alone, however near to the sleeve it comes (a quill in it).
        let withBody: [Double]?
        let held: [Double]?

        enum CodingKeys: String, CodingKey {
            case box, grid, joints, rim, held
            case elbowSoft = "elbow_soft"
            case wristSoft = "wrist_soft"
            case withBody = "with_body"
        }

        var isSound: Bool {
            guard box.count == 4, grid > 0, joints.isSound, (elbowSoft ?? 1.0) > 0, (wristSoft ?? 1.0) > 0 else { return false }
            let corners = PuppetRig.corners(box, grid)
            return [withBody, held].allSatisfy { ($0?.count ?? corners) == corners }
        }
    }

    /// How a picture goes over into its neighbour (`PuppetMelt`): how far each corner has gone when it lies as
    /// that one does (x, y, x, y, ...), measured when its bone, and its hand, pointed this way (degrees).
    struct Melt: Decodable {
        let dir: Double
        let d: [Double]
        let hand: Double?
    }

    /// ... into the one before it in its row, and into the one after it.
    struct Melts: Decodable {
        let more: Melt?
        let less: Melt?
        /// ... and, for the last picture of an arm's way, into itself with the fingers closed.
        let grip: Melt?

        func isSound(for corners: Int) -> Bool {
            [more, less, grip].allSatisfy { ($0?.d.count ?? 2 * corners) == 2 * corners }
        }
    }

    /// All of an arm as it looks at one point of its way out (`PuppetTurn`).
    struct Turn: Decodable {
        let cut: Cut
        let pic: String
        /// The share of the way.
        let at: Double
        /// Plate, forearm and hand are a layer of their own, over the upper arm ...
        let layers: Bool?
        /// ... and that one comes from the row of sleeves.
        let folds: [Double]?
        let over: Bool?
        let lit: Double?
        let melt: Melts?

        private enum CodingKeys: String, CodingKey { case pic, at, layers, folds, over, lit, melt }

        init(from decoder: Decoder) throws {
            cut = try Cut(from: decoder)
            let own = try decoder.container(keyedBy: CodingKeys.self)
            pic = try own.decode(String.self, forKey: .pic)
            at = try own.decode(Double.self, forKey: .at)
            layers = try own.decodeIfPresent(Bool.self, forKey: .layers)
            folds = try own.decodeIfPresent([Double].self, forKey: .folds)
            over = try own.decodeIfPresent(Bool.self, forKey: .over)
            lit = try own.decodeIfPresent(Double.self, forKey: .lit)
            melt = try own.decodeIfPresent(Melts.self, forKey: .melt)
        }

        var isSound: Bool { cut.isSound && at > 0 && at < 1 && (melt?.isSound(for: PuppetRig.corners(cut.box, cut.grid)) ?? true) }
    }

    /// An upper arm down to the plate on the forearm, its elbow bent so far (`PuppetSleeve`). The plates on
    /// his shoulder are a picture of the same kind.
    struct Sleeve: Decodable {
        let cut: Cut
        let pic: String
        /// The picture of the same sleeve in the light the arm comes into.
        let lit: String?
        /// Between these bends of the elbow, in degrees, it gives way to the one that is bent more.
        let folds: [Double]?
        /// The bend, in degrees, at which it is itself, where that is another one than it was drawn with. (Two that
        /// were drawn nearly alike would else go over into each other within a degree or two, and that is a jump.)
        let own: Double?
        let melt: Melts?

        private enum CodingKeys: String, CodingKey { case pic, lit, folds, own, melt }

        init(from decoder: Decoder) throws {
            cut = try Cut(from: decoder)
            let rest = try decoder.container(keyedBy: CodingKeys.self)
            pic = try rest.decode(String.self, forKey: .pic)
            lit = try rest.decodeIfPresent(String.self, forKey: .lit)
            folds = try rest.decodeIfPresent([Double].self, forKey: .folds)
            own = try rest.decodeIfPresent(Double.self, forKey: .own)
            melt = try rest.decodeIfPresent(Melts.self, forKey: .melt)
        }

        var isSound: Bool {
            cut.isSound && PuppetRig.isSpan(folds) && (melt?.isSound(for: PuppetRig.corners(cut.box, cut.grid)) ?? true)
        }
    }

    /// The arm that reaches, all of one piece (`PuppetWholeArm`).
    struct Whole: Decodable {
        let box: [Double]
        let grid: Double
        let joints: Joints
        /// Corner by corner, row by row: how much goes with his body, and how much with the forearm.
        let withBody: [Double]
        let withFore: [Double]
        /// From the picture it was cut from to the painting.
        let off: [Double]?
        let covered: Bool?
        let coverHome: Bool?
        let cuff: Bool?
        let slides: Double?
        let slim: Double?
        let flat: [Double]?
        /// As in `Sleeve`: its upper arm is the last of that row.
        let folds: [Double]?
        let own: Double?
        let melt: Melts?

        enum CodingKeys: String, CodingKey {
            case box, grid, joints, off, covered, cuff, slides, slim, flat, folds, own, melt
            case withBody = "with_body"
            case withFore = "with_fore"
            case coverHome = "cover_home"
        }

        var isSound: Bool {
            guard box.count == 4, grid > 0, joints.isSound, (off?.count ?? 2) == 2, PuppetRig.isSpan(flat), PuppetRig.isSpan(folds) else { return false }
            let corners = PuppetRig.corners(box, grid)
            return withBody.count == corners && withFore.count == corners && (melt?.isSound(for: corners) ?? true)
        }
    }

    struct Rest: Decodable {
        let box: [Double]
        /// true: a whole arm that bends softly at the elbow; false: a forearm.
        let upper: Bool?
        let elbowSoft: Double?
        let wristSoft: Double?
        /// Weights of its own, one for each corner, row by row: how much a corner goes with the forearm
        /// and with the hand (a feather held in the hand goes with the hand, however far its tip is).
        let wf: [Double]?
        let wh: [Double]?
        /// ... and with his body (what he wears on that shoulder).
        let withBody: [Double]?
        /// How it goes over into the first picture of an arm that turns over.
        let melt: Melts?

        enum CodingKeys: String, CodingKey {
            case box, upper, wf, wh, melt
            case elbowSoft = "elbow_soft"
            case wristSoft = "wrist_soft"
            case withBody = "with_body"
        }

        func isSound(cell: Double) -> Bool {
            guard box.count == 4, (wf == nil) == (wh == nil) else { return false }
            let corners = PuppetRig.corners(box, cell)
            return [wf, wh, withBody].allSatisfy { ($0?.count ?? corners) == corners } && (melt?.isSound(for: corners) ?? true)
        }
    }

    /// Near home an arm looks as it is painted, fold for fold; its reaching look comes in further out.
    struct HomeLook: Decodable {
        /// "armu": its upper arm has a second picture for that, `<side>-armu-home`. "arm" (only one that turns
        /// over): it is cut out of the painting's own strip over it, so that it may stir there.
        let parts: [String]
        /// Between these distances of the hand from home, in px, the one look becomes the other.
        let span: [Double]
        /// A part that changes its look at other distances than those of `parts` do: "arm", on an arm that shows the
        /// same side all the way. Near home its forearm goes without the lower fur of its cuff, `<side>-arm-home`.
        let spans: [String: [Double]]?

        var isSound: Bool {
            PuppetRig.isSpan(span) && Set(parts).isSubset(of: ["armu", "arm"])
                && (spans ?? [:]).allSatisfy { $0.key == "arm" && PuppetRig.isSpan($0.value) }
        }
    }

    /// Near home the sleeve of the arm that reaches (`whole`) lies under the fur on his shoulder, and the rim of
    /// its cuff (`arm`) behind his forearm, as painted (`PuppetTuck`).
    struct Tuck: Decodable {
        struct Part: Decodable {
            /// How far each corner has gone when it is all tucked in, and between which distances of the hand
            /// from home, in px, it comes out.
            let way: Melt
            let span: [Double]

            private enum CodingKeys: String, CodingKey { case span }

            init(from decoder: Decoder) throws {
                way = try Melt(from: decoder)
                span = try decoder.container(keyedBy: CodingKeys.self).decode([Double].self, forKey: .span)
            }

            func isSound(for corners: Int) -> Bool { PuppetRig.isSpan(span) && way.d.count == 2 * corners }
        }

        let whole: Part?
        let arm: Part?
    }

    struct Arm: Decodable {
        let box: [Double]
        let joints: Joints
        let home: Joints
        let layer: String
        let shoulder: [Double]?
        let bend: Double?
        let scale: Double?
        let stretch: Stretch?
        let acrossHome: Double?
        let handHome: Double?
        let elbowSoft: Double?
        let wristSoft: Double?
        let grid: Double?
        let hands: [String: Hand]?
        /// How one hand drawing becomes another ("open-pinch", "fist-open", "fist-pinch"): how far every
        /// corner of each drawing's grid goes, in its own pixels, to lie where the other has the same place.
        let morphs: [String: Morph]?
        /// The hands' grid, in their own pixels (10).
        let handGrid: Double?
        let rest: Rest?
        let patch: Bool?
        let strip: Bool?
        let homeLook: HomeLook?
        let tuck: Tuck?
        let whole: Whole
        /// An arm that turns over on its way out: its pictures, in the order of the way, ...
        let turns: [Turn]?
        /// ... the plates on his shoulder, for while his fist still lies over them, ...
        let armour: Sleeve?
        /// ... and the row of its upper arms: the most bent one, and each that is bent less than the one before.
        let bent: Sleeve?
        let bents: [Sleeve]?
        /// His elbow leans on a knee or on the arm of a chair, and stays there while he rests: by which shares
        /// of its length his forearm may look longer, and shorter, for that.
        let leans: [Double]?
        /// What he wears on that shoulder hangs from his hood: it nods with his head.
        let nods: Bool?

        enum CodingKeys: String, CodingKey {
            case box, joints, home, layer, shoulder, bend, scale, stretch, grid, hands, morphs, rest, patch, strip
            case tuck, whole, turns, armour, bent, bents, leans, nods
            case homeLook = "home_look"
            case handGrid = "hand_grid"
            case acrossHome = "across_home"
            case handHome = "hand_home"
            case elbowSoft = "elbow_soft"
            case wristSoft = "wrist_soft"
        }

        var isSound: Bool {
            func pair(_ p: [Double]?) -> Bool { (p?.count ?? 2) == 2 }
            let cell = grid ?? 14, fine = handGrid ?? 10
            guard box.count == 4, cell > 0, fine > 0, joints.isSound, home.isSound, pair(shoulder), pair(leans),
                  (leans ?? []).allSatisfy({ $0 > 0 }), homeLook?.isSound ?? true, rest?.isSound(cell: cell) ?? true, whole.isSound,
                  tuck?.whole?.isSound(for: PuppetRig.corners(whole.box, whole.grid)) ?? true,
                  tuck?.arm?.isSound(for: PuppetRig.corners(box, cell)) ?? true else { return false }
            for hand in (hands ?? [:]).values {
                guard hand.box.count == 4, hand.W.count == 2, hand.T.count == 2 else { return false }
                if let held = hand.held, held.count != PuppetRig.corners(hand.box, fine) { return false }
            }
            guard let turns, !turns.isEmpty else { return !(homeLook?.parts.contains("arm") ?? false) }
            // an arm that turns over has a picture for every bit of its way, and its sleeves for every bend
            guard homeLook?.spans == nil, turns.allSatisfy({ $0.isSound }), zip(turns, turns.dropFirst()).allSatisfy({ $0.at < $1.at }), armour?.cut.isSound ?? true,
                  turns.dropLast().allSatisfy({ $0.melt?.grip == nil }), let bent, bent.isSound, whole.folds != nil else { return false }
            return (bents ?? []).allSatisfy { $0.isSound && $0.folds != nil }
        }
    }

    struct Body: Decodable {
        /// The arm he leans on, a cut-out arm of its own.
        struct Lap: Decodable {
            let cut: Cut
            /// Its hand is in the picture too. That stays as it was painted, and the wrist bends.
            let hand: Bool?

            private enum CodingKeys: String, CodingKey { case hand }

            init(from decoder: Decoder) throws {
                cut = try Cut(from: decoder)
                hand = try decoder.container(keyedBy: CodingKeys.self).decodeIfPresent(Bool.self, forKey: .hand)
            }
        }

        /// Something of wood on his back (a bow). It hangs from `at`, and turns about it by so much (radians) for
        /// every px that his shoulder comes forward.
        struct Stiff: Decodable {
            let box: [Double]
            let grid: Double
            let cols: Int
            let rows: Int
            let at: [Double]
            let turn: Double

            var isSound: Bool { box.count == 4 && grid > 0 && cols > 0 && rows > 0 && at.count == 2 }
        }

        /// A piece of what hangs over his chest (the paws of a pelt): it hangs from `at`, and from `soft` px further
        /// down it hangs straight down. One without them lies on him: his chest behind the others.
        struct Hang: Decodable {
            let box: [Double]
            let grid: Double
            let cols: Int
            let rows: Int
            let at: [Double]?
            let soft: Double?

            var isSound: Bool {
                box.count == 4 && grid > 0 && cols > 0 && rows > 0 && (soft == nil) == (at == nil) && soft ?? 1 > 0 && at?.count ?? 2 == 2
            }
        }

        let box: [Double]
        let grid: Double
        let cols: Int
        let rows: Int
        let hip: [Double]
        let neck: [Double]
        let wTorso: [[Double]]
        let wHead: [[Double]]
        /// Where fur, hair and cloth are loose (`Acting.wind` moves them).
        let wWind: [[Double]]?
        /// What goes along when the shoulder of the arm that reaches comes forward and up.
        let wShoulder: [[Double]]?
        /// Pictures of their own on the body's grid, each before something that moves behind it: his chin before
        /// the shoulder that comes up, his knee before the coat that comes down, his other hand on the table
        /// before the elbow, and what hangs from his shoulder over the arm he leans on.
        let chin: Bool?
        let knee: Bool?
        let stays: Bool?
        let fringe: Bool?
        let lap: Lap?
        let stiff: Stiff?
        let hangs: [Hang]?

        enum CodingKeys: String, CodingKey {
            case box, grid, cols, rows, hip, neck, chin, knee, stays, fringe, lap, stiff, hangs
            case wTorso = "w_torso"
            case wHead = "w_head"
            case wWind = "w_wind"
            case wShoulder = "w_shoulder"
        }

        var isSound: Bool {
            guard box.count == 4, grid > 0, cols > 0, rows > 0, hip.count == 2, neck.count == 2,
                  lap?.cut.isSound ?? true, stiff?.isSound ?? true, hangs?.allSatisfy(\.isSound) ?? true else { return false }
            return [wTorso, wHead, wWind, wShoulder].allSatisfy { w in
                w.map { $0.count == rows + 1 && $0.allSatisfy { $0.count == cols + 1 } } ?? true
            }
        }
    }

    /// One pair of hands: {"open": [dx, dy, ...], "pinch": [dx, dy, ...], "in": [from, over], "out": [from, over]}.
    struct Morph: Decodable {
        /// By the hand's name.
        let moves: [String: [Double]]
        /// When the second one comes in over the first, and when the first one lets go.
        let come: (from: Double, over: Double)
        let go: (from: Double, over: Double)

        private struct Key: CodingKey {
            let stringValue: String
            var intValue: Int? { nil }
            init(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { return nil }
        }

        init(from decoder: Decoder) throws {
            let all = try decoder.container(keyedBy: Key.self)
            var moves: [String: [Double]] = [:], spans: [String: [Double]] = [:]
            for key in all.allKeys {
                let list = try all.decode([Double].self, forKey: key)
                if key.stringValue == "in" || key.stringValue == "out" {
                    spans[key.stringValue] = list
                } else {
                    moves[key.stringValue] = list
                }
            }
            guard let come = spans["in"], let go = spans["out"], come.count == 2, go.count == 2, come[1] > 0, go[1] > 0 else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "a hand's way needs in and out"))
            }
            self.moves = moves
            self.come = (come[0], come[1])
            self.go = (go[0], go[1])
        }
    }

    struct Reach: Decodable {
        /// Something right before him he sets down with his fingers pointing down more and his elbow at his side.
        struct Close: Decodable {
            /// How far before his shoulder that begins, and from where on it is all so, in arm's lengths.
            let span: [Double]
            /// How far his fingers point down more, in degrees, and how long his upper arm looks then, as a share.
            let hand: Double?
            let upper: Double?
            /// So far back from hanging straight down his elbow goes, and softly to it, in degrees: his forearm
            /// comes toward us instead, and looks shorter.
            let elbow: [Double]

            var isSound: Bool { span.count == 2 && span[0] > span[1] && elbow.count == 2 && elbow[1] > 0 }
        }

        let leanMax: Double?
        let shift: Double?
        let protract: Double?
        let grow: Double?
        let stretchMax: Double?
        let stretchUpper: Double?
        let stretchFore: Double?
        let handNear: Double?
        let handFar: Double?
        let always: Double?
        let nod: Double?
        let grip: [Double]?
        let fade: [Double]?
        let fadeSpan: Double?
        let patchSpan: Double?
        let fist: [Double]?
        let swingBow: Double?
        let swingThin: Double?
        let handLead: Double?
        let fistTurn: [Double]?
        /// ... or: in this time after the hand set out (and again before it is back), in seconds.
        let fistTime: [Double]?
        /// ... and with that it is a fist this near to home whatever the time, open from so far on, in px.
        let fistHome: [Double]?
        /// How much of the small watching movements this figure makes (1 unless the rig says; 0: none).
        let life: Double?
        /// How far a hand at rest goes with the body when it leans to watch (1 for a hand at the face).
        let homeFollows: Double?
        /// Below 1: he leans in first, and slides forward only for what is far.
        let leanFirst: Double?
        /// How far the cloth and the fur on his shoulder come forward with it (`protract` unless it says), and how
        /// far the shoulder goes up as the arm comes off its rest, in px.
        let push: Double?
        let rise: Double?
        /// Above 1: his arm goes first, and his body comes after it.
        let follow: Double?
        /// He does not lean for what is close beside him: not at all where the arm is asked for less than the
        /// first of these shares of its length.
        let near: [Double]?
        /// [most, from, to]: for a square close by his elbow is out toward us, and his forearm looks shorter by up
        /// to `most` of its length, from where the arm is this straight to where it is only that straight.
        let foreNear: [Double]?
        let close: Close?
        /// The way of an arm that turns over (`PuppetWay`).
        let path: [[Double]]?

        enum CodingKeys: String, CodingKey {
            case shift, protract, grow, always, nod, grip, fade, fist, life, push, rise, follow, near, close, path
            case homeFollows = "home_follows"
            case leanMax = "lean_max"
            case leanFirst = "lean_first"
            case stretchMax = "stretch_max"
            case stretchUpper = "stretch_upper"
            case stretchFore = "stretch_fore"
            case handNear = "hand_near"
            case handFar = "hand_far"
            case foreNear = "fore_near"
            case fadeSpan = "fade_span"
            case patchSpan = "patch_span"
            case swingBow = "swing_bow"
            case swingThin = "swing_thin"
            case handLead = "hand_lead"
            case fistTurn = "fist_turn"
            case fistTime = "fist_time"
            case fistHome = "fist_home"
        }

        var isSound: Bool {
            func pair(_ p: [Double]?) -> Bool { (p?.count ?? 2) == 2 }
            guard pair(grip), pair(fist), fade.map({ [2, 3].contains($0.count) && zip($0, $0.dropFirst()).allSatisfy(<) }) ?? true, PuppetRig.isSpan(near), PuppetRig.isSpan(fistHome),
                  close?.isSound ?? true,
                  (follow ?? 1.0) > 0, (leanFirst ?? 1.0) > 0 else { return false }
            if let f = foreNear, f.count != 3 || f[1] <= f[2] { return false }
            guard let path else { return true }
            return path.count > 1 && path.allSatisfy { $0.count == 8 } && zip(path, path.dropFirst()).allSatisfy { $0[0] < $1[0] }
        }
    }

    struct Taken: Decodable {
        let player: [[Double]]?
        let rival: [[Double]]?
    }

    struct Table: Decodable {
        /// far-left, far-right, near-right, near-left corners of the board's top.
        let quad: [[Double]]
        /// The frame around the 64 squares: [side, far, near], as shares of the board.
        let margin: [Double]
        /// Where each side stands the pieces it has taken, beside the board.
        let taken: Taken?
    }

    let figures: [String: Figure]
    let table: Table
    /// The painting's size, [1920, 1080].
    let size: [Double]?
    /// The animals and whatever else lives in the painting.
    let movers: [Mover]?

    /// True when the rig has everything the scene reads by its place in a list: two figures, a
    /// board with four corners, pairs that are pairs, a weight for every corner of a body's grid.
    /// `PuppetScene.init` takes this for granted: a kit that is not sound must not be staged.
    var isSound: Bool {
        guard table.quad.count == 4, table.quad.allSatisfy({ $0.count == 2 }), table.margin.count == 3 else { return false }
        guard (table.taken?.player ?? []).allSatisfy({ $0.count == 2 }),
              (table.taken?.rival ?? []).allSatisfy({ $0.count == 2 }) else { return false }
        for side in PuppetSide.allCases {
            guard let f = figures[side.rawValue], f.arm.isSound, f.body.isSound, f.reach?.isSound ?? true,
                  f.acting?.isSound ?? true, (f.feelings ?? [:]).values.allSatisfy({ $0.isSound(on: f.body) }) else { return false }
            // (an arm that turns over goes the way of a real one)
            if !(f.arm.turns ?? []).isEmpty, f.reach?.path == nil { return false }
        }
        return (movers ?? []).allSatisfy { $0.isSound }
    }
}

/// pieces.json: the little table pieces' sprites.
struct PuppetPieces: Decodable {
    /// Sprite pixels for one square of the board.
    let pxPerSquare: Double
    let canvas: [Double]?
    /// The middle of a piece's base in its sprite.
    let foot: [Double]
    /// Sprite name ("wKA") to file name.
    let sprites: [String: String]
    /// [across, up]: how much slimmer and taller than the sculpted set the table pieces were
    /// rendered. A hand takes a piece by its height, so the kit says it (1.15, 1.6 when it does not).
    let pieceScale: [Double]?

    enum CodingKeys: String, CodingKey {
        case canvas, foot, sprites
        case pxPerSquare = "px_per_square"
        case pieceScale = "piece_scale"
    }

    /// True when the scene can read it: a size for a square, a foot that is a point, a scale that is a pair.
    var isSound: Bool { pxPerSquare > 0 && foot.count == 2 && (pieceScale.map { $0.count == 2 } ?? true) }
}

// MARK: - What a frame is made of

enum PuppetSide: String, CaseIterable {
    case player, rival

    var other: PuppetSide { self == .player ? .rival : .player }
}

/// One thing to draw. Items come back to front.
enum PuppetItem {
    /// A sprite on a bent grid: `vertices` holds (cols + 1) * (rows + 1) corners, row by row,
    /// x0, y0, x1, y1, ... Corner (c, r) shows the sprite's own pixel (c * cell, r * cell).
    case mesh(name: String, cols: Int, rows: Int, vertices: [Double], alpha: Double)
    /// A sprite scaled by `scale` and turned by `turn` about its anchor, with its anchor at (x, y).
    case sprite(name: String, x: Double, y: Double, scale: Double, alpha: Double, turn: Double)
    /// A little film's picture `seconds` after it began, on a bent grid that reaches from edge to edge of it.
    case film(name: String, cols: Int, rows: Int, vertices: [Double], alpha: Double, seconds: Double)

    /// Which picture (or little film) it shows.
    var name: String {
        switch self {
        case let .mesh(name, _, _, _, _): return name
        case let .sprite(name, _, _, _, _, _): return name
        case let .film(name, _, _, _, _, _): return name
        }
    }
}

/// Where a mesh's sprite lies in the painting, and its grid.
struct PuppetMeshInfo {
    let box: (x: Double, y: Double, w: Double, h: Double)
    let cell: Double
    let cols: Int
    let rows: Int
}

/// What the stage is told: a piece leaves its square, a piece stands on its new one, the position
/// was put back, a king lies down.
struct PuppetEvent {
    enum Kind: String { case lifted, landed, reset, kingDown }

    let time: Double
    let kind: Kind
    /// Whose hand it is (for `kingDown`: who lost; for `reset` it says nothing).
    let mover: PuppetSide
    let from: String
    let to: String
    /// A move being taken back by the hand that made it: `from` is where the piece stood after the move.
    var back = false
    /// `reset` only: the hands take the moves back themselves (otherwise the pieces glide).
    var byHands = false
}

// MARK: - The table

/// The board on the table. A square is (i, j): i counts from the player's side (left) to the
/// rival's (right), j from the far edge to the near one. Points are in squares: centres at .5.
struct PuppetTable {
    let h: [Double]
    let mSide: Double
    let mFar: Double
    let mNear: Double

    init(_ spec: PuppetRig.Table) {
        h = M.homography(spec.quad.map { P($0[0], $0[1]) })
        mSide = spec.margin[0]
        mFar = spec.margin[1]
        mNear = spec.margin[2]
    }

    func point(_ i: Double, _ j: Double) -> PuppetPoint {
        let u = mSide + i / 8.0 * (1 - 2 * mSide)
        let v = mFar + j / 8.0 * (1 - mFar - mNear)
        let w = h[6] * u + h[7] * v + 1.0
        return P((h[0] * u + h[1] * v + h[2]) / w, (h[3] * u + h[4] * v + h[5]) / w)
    }

    /// How wide one square is in the picture around (i, j), in pixels.
    func square(_ i: Double, _ j: Double) -> Double {
        point(i + 0.5, j).x - point(i - 0.5, j).x
    }

    /// The point of the board's plane, in squares, that is seen at (x, y) in the picture.
    func inverse(_ x: Double, _ y: Double) -> PuppetPoint {
        let a = h[0] - h[6] * x, b = h[1] - h[7] * x, c = h[3] - h[6] * y, d = h[4] - h[7] * y
        let det = a * d - b * c
        let u = ((x - h[2]) * d - b * (y - h[5])) / det
        let v = (a * (y - h[5]) - (x - h[2]) * c) / det
        return P((u - mSide) * 8.0 / (1 - 2 * mSide), (v - mFar) * 8.0 / (1 - mFar - mNear))
    }
}

// MARK: - The players

/// How one player holds himself at one moment.
struct PuppetPose {
    var lean = 0.0
    var shift = 0.0
    var nod = 0.0
    var breath = 0.0
    /// Shoulder, elbow, wrist, the hand's tip.
    var joints: PuppetJoints = (P(0, 0), P(0, 0), P(0, 0), P(0, 0))
    /// The share (0...1) of all the body can give: lean, slide, shoulder forward.
    var body = 0.0
    var away = 0.0
    var stretch = 1.0
    var across = 1.0
    var handK = 1.0
    var grip = 0.0
    /// Where the hand rests right now: as painted, or gone with the body by as much as it leans to watch.
    var home = PuppetPoint(0, 0)
    /// A player who acts: his head toward the table and his chest forward (px), how far shut his eyes
    /// are, the time when the wind is in his fur, and how far his resting hand has stirred (px).
    var look = 0.0
    var swell = 0.0
    var lids = 0.0
    var blow: Double?
    var stir = 0.0
    /// 1 while the hand is at work over the board, 0 at home: only near 0 may the painted arm stand in for the reaching one.
    var out = 0.0
    /// How far the cloth and the fur on his shoulder have come forward and up with it (px).
    var push = 0.0
    var lift = 0.0
    /// How far an arm that turns over has turned (0 as painted, 1 out over the board), and how thick the pictures
    /// of its way are drawn.
    var turned = 0.0
    var film = 1.0
}

/// A point of a player as he is painted, and how much it goes with what of him.
struct PuppetHold {
    let at: PuppetPoint
    /// With his torso, that leans and slides ...
    var torso = 0.0
    /// ... with his head, his chest (it comes forward as he breathes in) and the shoulder of the arm that reaches ...
    var head = 0.0
    var chest = 0.0
    var shoulder = 0.0
    /// ... and with the wind: how loose it is there, and where along the wind's ripple it lies.
    var wind = 0.0
    var ripple = 0.0
}

/// A player's body as it is at one moment. What is the same for all of its points is worked out once.
struct PuppetStance {
    private let hip: PuppetPoint, neck: PuppetPoint
    private let leanS: Double, leanC: Double, nodS: Double, nodC: Double
    private let slide: Double, full: Double, look: Double
    private let chest: Double, push: Double, lift: Double
    private let air: PuppetWind.Now?

    init(_ fig: PuppetFigure, _ pose: PuppetPose) {
        let f = fig.facing
        hip = fig.hip
        neck = fig.withTorso(fig.neck, pose.lean, pose.shift, pose.breath)
        leanS = sin(f * pose.lean)
        leanC = cos(f * pose.lean)
        nodS = sin(f * pose.nod)
        nodC = cos(f * pose.nod)
        slide = f * pose.shift
        full = 1.0 + pose.breath
        look = f * pose.look
        chest = f * pose.swell
        push = f * pose.push
        lift = pose.lift
        air = pose.blow.flatMap { t in fig.wind?.now(t) }
    }

    /// Where a point goes that is all torso: a turn about the hip, a breath, a slide toward the table.
    func torso(_ p: PuppetPoint) -> PuppetPoint {
        let x = p.x - hip.x, y = p.y - hip.y
        return P(hip.x + x * leanC - y * leanS + slide, hip.y + (x * leanS + y * leanC) * full)
    }

    /// Where any point of him goes.
    func place(_ h: PuppetHold) -> PuppetPoint {
        if h.torso <= 0 { return h.at }
        var q = torso(h.at)
        q = P(q.x + chest * h.chest + push * h.shoulder, q.y - lift * h.shoulder)
        if h.head > 0 {
            let x = q.x - neck.x, y = q.y - neck.y
            q = M.vlerp(q, P(neck.x + x * nodC - y * nodS + look, neck.y + x * nodS + y * nodC), h.head)
        }
        if h.wind > 0 {
            let g = gust(h)
            q = P(q.x + g.x, q.y + g.y)
        }
        return M.vlerp(h.at, q, h.torso)
    }

    /// How far the wind pushes a point of him.
    func gust(_ h: PuppetHold) -> PuppetPoint {
        guard let air, h.wind > 0 else { return P(0, 0) }
        let g = air.at(h.ripple)
        return P(g.x * h.wind, g.y * h.wind)
    }
}

/// One player: a body on a grid that leans about the hip and nods about the neck, and an arm of
/// three bones (upper arm, forearm, hand) that reaches by bending at the elbow. PuppetArm.swift has the
/// pictures of the arm, and draws him.
final class PuppetFigure {
    struct Hand {
        let W: PuppetPoint
        let T: PuppetPoint
        let box: [Double]
        let scale: Double
        let len: Double
        let angle: Double
        /// Its grid, for a hand that bends into another one.
        let cols: Int
        let rows: Int
        /// Which way the forearm came into it: with it the hand bends softly at the wrist.
        let fore: Double?
        /// Something stiff in it: corner by corner, how much does not bend there.
        let held: [Double]?
    }

    /// The arm he leans on: its shoulder goes with his body, its hand stays where it is.
    struct Lap {
        let limb: PuppetLimb
        let shoulder: PuppetHold
        /// The hand is in the picture too, and stays as it was painted: the wrist bends.
        let hand: Bool
    }

    /// Something of wood on his back: all of it goes with him in one piece, the cloth moves under it.
    struct Stiff {
        let box: [Double]
        let cell: Double
        let cols: Int
        let rows: Int
        let at: PuppetPoint
        let turn: Double
        let corners: [PuppetPoint]
    }

    /// A piece of what hangs over his chest from a clasp, or his chest behind it.
    struct Hang {
        let box: [Double]
        let cell: Double
        let cols: Int
        let rows: Int
        /// Its corners as they would go with his body, and how much each hangs instead: 0 ... 1.
        let corners: [PuppetHold]
        let loose: [Double]
        /// Where it hangs from. (The wind is not in it: that has every corner where it is.) None: it lies on him.
        let from: PuppetHold?
    }

    let side: PuppetSide
    /// +1 looks to the right (the player), -1 to the left.
    let facing: Double
    let box: [Double]
    let cell: Double
    let cols: Int
    let rows: Int
    let hip: PuppetPoint
    let neck: PuppetPoint
    /// The corners of his body's grid, row by row.
    private let corners: [PuppetHold]
    /// Which pictures of their own there are on that grid, each before something that moves behind it: his chin
    /// before the shoulder that comes up, his knee before the coat that comes down, his other hand on the table
    /// before the elbow, and what hangs from his shoulder over the arm he leans on.
    let chin: Bool
    let knee: Bool
    let stays: Bool
    let fringe: Bool
    let lap: Lap?
    let stiff: Stiff?
    let hangs: [Hang]
    let armLayer: String
    let hS: PuppetPoint, hE: PuppetPoint, hW: PuppetPoint, hT: PuppetPoint
    /// The shoulder once the arm is out.
    let rS: PuppetPoint
    let bend: Double
    /// The cut-out arm is drawn this much smaller or bigger.
    let scale: Double
    let reachLen: (Double, Double, Double)
    let homeLen: (Double, Double, Double)
    let homeAcross: Double
    /// At home the arm is drawn as wide as the painted one (an arm that points at you looks short and
    /// thick); it thins to its own width as it unfolds. The hand has a size of its own there.
    let acrossHome: Double
    let handHome: Double
    let homeHand: Double
    let reachHand: Double
    /// Hands that swap on the wrist: name -> wrist and tip in its own cut-out, length, angle, scale.
    let hands: [String: Hand]
    /// How one of them becomes another, so that the fingers close and open instead of jumping.
    let morphs: [String: PuppetRig.Morph]
    let handCell: Double
    /// The arm that reaches.
    let whole: PuppetWholeArm
    /// An arm that turns over on its way out: its way, its pictures, the plates on his shoulder under the first of
    /// them, and its upper arms by how far the elbow is bent. All empty for one that does not.
    let way: PuppetWay?
    let turns: [PuppetTurn]
    let armour: PuppetSleeve?
    let sleeves: [PuppetSleeve]
    /// One that does not has a painted forearm, and near home a painted upper arm.
    let fore: PuppetLimb
    let upper: PuppetLimb
    /// The arm as painted, at home: it moves with the same joints and gives way to the reaching arm.
    let rest: PuppetLimb?
    /// ... and goes over into the first picture of the way meanwhile.
    let restMelt: PuppetMelt?
    /// The painting itself lies over the arm while the hand is home.
    let patch: Bool
    /// ... and may go where the arm goes: his fingers drum, his shoulder breathes.
    let strip: PuppetLimb?
    /// The parts of the arm that have a second look at home (`PuppetRig.HomeLook`), and between which
    /// distances from home that one lets go.
    let homeParts: Set<String>
    let homeFrom: Double
    let homeTo: Double
    /// ... and between which the lower fur of his cuff comes out, where that has distances of its own.
    let cuffHome: (Double, Double)?
    /// Near home the sleeve of the arm that reaches is tucked in, and so is the rim of its cuff.
    let sleeveTuck: PuppetTuck?
    let cuffTuck: PuppetTuck?
    /// By which shares of its length his forearm may look longer, and shorter, so that his elbow stays where it leans.
    let leans: (longer: Double, shorter: Double)?
    let leanMax: Double
    /// Below 1 he leans in first, and slides forward only for what is far.
    let leanFirst: Double
    /// How far the torso slides toward the table.
    let shiftMax: Double
    /// How far the shoulder comes forward, how far the cloth and the fur on it go with it, and how far it goes up.
    let protractMax: Double
    let pushMax: Double
    let rise: Double
    /// His body follows his arm: at the share e of the way it has gone e to this power.
    let follow: Double
    /// The arm a little bigger at full reach.
    let growMax: Double
    let stretchUpper: Double
    let stretchFore: Double
    /// The hand's angle close by, and at full stretch.
    let handNear: Double
    let handFar: Double
    /// How much shorter his forearm looks at most for a square close by, where his elbow is out toward us; from
    /// where the arm is this straight to where it is only that straight.
    let foreNear: (most: Double, from: Double, to: Double)?
    /// What he does for something right before him (`PuppetRig.Reach.Close`), in radians.
    let close: (from: Double, to: Double, hand: Double, upper: Double, back: Double, soft: Double)?
    /// The share of the body that comes along on any move, and where the arm is asked for so little that it does not.
    let always: Double
    let near: (from: Double, to: Double)?
    let nodMax: Double
    /// From the hand's tip to the piece's head in it.
    let grip: PuppetPoint
    /// Between these distances from home the painted arm gives way: up to the middle one the arm that moves comes in
    /// under it, and from there on it goes itself.
    let fade: (from: Double, mid: Double, to: Double)
    /// ... and while the painting over it lets go.
    let patchSpan: Double
    /// This near home the hand is a fist.
    let fistFrom: Double
    let fistTo: Double
    /// How high the wrist bows on its way out and back.
    let swingBow: Double
    let swingThin: Double
    /// How much sooner the hand has turned than the arm.
    let handLead: Double
    /// ... or: a fist until the hand has turned this far.
    let fistTurn: (Double, Double)?
    /// ... or: in this time after the hand set out (and again before it is back), in seconds.
    let fistTime: (Double, Double)?
    /// ... and with that: a fist this near to home whatever the time, open from so far on, in pixels.
    let fistHome: (Double, Double)?
    /// An arm painted all but straight: there the bones would make the elbow hop with every breath, so it
    /// keeps its painted place between shoulder and wrist instead (how much so: 0 ... 1; how far along, as
    /// a share; how far aside, in pixels).
    let lies: Double
    let liesAt: (along: Double, aside: Double)
    /// How much of the small watching movements he makes.
    let life: Double
    /// A hand that rests at the face (a fist under the chin) goes with the body when it leans to
    /// watch; one that rests on a knee or on the table stays where it is.
    let homeFollows: Double
    /// How he lives while he waits (`PuppetScene.actingAt`): he breathes, looks about, nods, starts, is
    /// pleased. Nil: he has only the small watching movements (`PuppetScene.lifeRaw`).
    let acting: PuppetRig.Acting?
    /// px his shoulders rise as he breathes in, px his chest comes forward, how far his head goes back,
    /// and the seconds one breath takes.
    let breathRise: Double
    let breathSwell: Double
    let breathNod: Double
    let breathPeriod: Double
    /// From his neck to his hip.
    let tall: Double
    /// How far a hand at the face goes with the head.
    let homeHead: Double
    /// His plan for the while, and what he does when a piece of his is taken or he has taken one.
    let plan: [(at: Double, act: PuppetAct, k: Double)]
    let hurt: [PuppetAct]
    let glad: [PuppetAct]
    /// The wind in his fur and hair.
    let wind: PuppetWind?
    /// Little films of him: what he does when he has lost, and when he has won (`PuppetScene.feel`).
    let feelings: [PuppetFeeling: PuppetRig.Feeling]

    /// How softly an arm bends at the elbow and at the wrist, in px, unless its rig says.
    static let elbowSoft = 28.0
    static let wristSoft = 12.0

    /// What a player does with himself while his hand is home (`homeAct`): his slide (px), his nod, his
    /// head toward the table (px), and his hand's own small movements: across and down (px), and a turn
    /// about the wrist.
    struct AtHome {
        var slide = 0.0
        var nod = 0.0
        var look = 0.0
        var across = 0.0
        var down = 0.0
        var turn = 0.0
    }

    init(_ side: PuppetSide, _ spec: PuppetRig.Figure, facing: Double) {
        self.side = side
        self.facing = facing
        let b = spec.body
        box = b.box
        cell = b.grid
        cols = b.cols
        rows = b.rows
        hip = P(b.hip[0], b.hip[1])
        neck = P(b.neck[0], b.neck[1])
        feelings = Dictionary(uniqueKeysWithValues: (spec.feelings ?? [:]).compactMap { name, film in
            PuppetFeeling(rawValue: name).map { ($0, film) }
        })
        let acting = spec.acting.flatMap { $0.isEmpty ? nil : $0 }
        self.acting = acting
        let wind = b.wWind != nil ? acting?.wind : nil
        self.wind = wind
        let corners = Self.corners(b, acts: acting != nil, wind)
        self.corners = corners
        func hold(_ p: PuppetPoint, nods: Bool = true) -> PuppetHold { Self.hold(p, nods: nods, in: corners, b, wind) }
        chin = b.chin ?? false
        knee = b.knee ?? false
        stays = b.stays ?? false
        fringe = b.fringe ?? false
        lap = b.lap.map { spec in
            let hand = spec.hand ?? false, limb = PuppetLimb(spec.cut, hand: hand), s = hold(limb.S)
            return Lap(limb: limb, shoulder: PuppetHold(at: limb.S, torso: s.torso, chest: s.chest), hand: hand)
        }
        stiff = b.stiff.map { s in
            Stiff(box: s.box, cell: s.grid, cols: s.cols, rows: s.rows, at: P(s.at[0], s.at[1]), turn: s.turn,
                  corners: Self.grid(s.box, s.grid, s.cols, s.rows))
        }
        hangs = (b.hangs ?? []).map { h in
            let places = Self.grid(h.box, h.grid, h.cols, h.rows)
            var from = h.at.map { hold(P($0[0], $0[1])) }
            from?.wind = 0.0
            let loose = places.map { p in from.map { M.smooth((p.y - $0.at.y) / (h.soft ?? 1.0)) } ?? 0.0 }
            return Hang(box: h.box, cell: h.grid, cols: h.cols, rows: h.rows, corners: places.map { hold($0) }, loose: loose, from: from)
        }

        let a = spec.arm
        armLayer = a.layer
        let cut = a.joints.points
        let (S, E, W, T) = a.home.points
        (hS, hE, hW, hT) = (S, E, W, T)
        rS = a.shoulder.map { P($0[0], $0[1]) } ?? S
        bend = a.bend ?? 1
        scale = a.scale ?? 1.0
        let st = a.stretch, far = a.whole.joints.points
        reachLen = (M.vdist(far.s, far.e) * scale * (st?.upper ?? 1.0),
                    M.vdist(far.e, far.w) * scale * (st?.fore ?? 1.0),
                    M.vdist(far.w, far.t) * scale * (st?.hand ?? 1.0))
        homeLen = (M.vdist(S, E), M.vdist(E, W), M.vdist(W, T))
        let d0 = M.vdist(S, W)
        let vx = (W.x - S.x) / d0, vy = (W.y - S.y) / d0
        lies = M.smooth((d0 / (homeLen.0 + homeLen.1) - 0.90) / 0.08)
        liesAt = (((E.x - S.x) * vx + (E.y - S.y) * vy) / d0, (E.y - S.y) * vx - (E.x - S.x) * vy)
        homeAcross = (homeLen.1 + homeLen.2) / (M.vdist(cut.e, cut.w) + M.vdist(cut.w, cut.t))
        acrossHome = a.acrossHome ?? homeAcross
        handHome = a.handHome ?? acrossHome
        homeHand = M.angleOf(M.vsub(T, W))
        reachHand = M.angleOf(M.vsub(far.t, far.w))
        let elbowSoft = a.elbowSoft ?? Self.elbowSoft, wristSoft = a.wristSoft ?? Self.wristSoft, armCell = a.grid ?? 14
        let handCell = a.handGrid ?? 10
        self.handCell = handCell
        var hands: [String: Hand] = [:]
        for (name, hd) in a.hands ?? [:] {
            let w = P(hd.W[0], hd.W[1]), t = P(hd.T[0], hd.T[1])
            let k = hd.scale ?? 1.0
            hands[name] = Hand(W: w, T: t, box: hd.box, scale: k, len: M.vdist(w, t) * k, angle: M.angleOf(M.vsub(t, w)),
                               cols: Int((hd.box[2] / handCell).rounded(.up)), rows: Int((hd.box[3] / handCell).rounded(.up)),
                               fore: hd.fore.map(M.radians), held: hd.held)
        }
        self.hands = hands
        let drawn = hands
        morphs = (a.morphs ?? [:]).filter { pair, morph in      // only those made for these very drawings
            pair.split(separator: "-").allSatisfy { part in
                guard let hd = drawn[String(part)], let move = morph.moves[String(part)] else { return false }
                return move.count == 2 * (hd.cols + 1) * (hd.rows + 1)
            }
        }

        // the arm that reaches, and its pictures
        let turnsOver = !(a.turns ?? []).isEmpty, slides = a.whole.slides ?? 0.0
        // (what he wears on a shoulder that turns over does not nod with his head, however near to his chin it comes)
        let worn = { (p: PuppetPoint) in hold(p, nods: !turnsOver || a.nods ?? false) }
        let onArm = { (p: PuppetPoint) in hold(p, nods: a.nods ?? false) }
        whole = PuppetWholeArm(a.whole, worn)
        way = spec.reach?.path.map { PuppetWay($0) }
        turns = (a.turns ?? []).map { PuppetTurn($0, slides: slides, onArm) }
        armour = turnsOver ? a.armour.map { PuppetSleeve($0, slides: 0.0, onArm) } : nil
        sleeves = turnsOver ? ([a.bent].compactMap { $0 } + (a.bents ?? [])).map { PuppetSleeve($0, slides: slides, onArm) }
            + [PuppetSleeve(a.whole, name: side.rawValue + "-reachu")] : []
        fore = PuppetLimb(box: a.box, joints: cut, cell: armCell, elbowSoft: elbowSoft, wristSoft: wristSoft, bones: .fore, hand: hands.isEmpty)
        upper = PuppetLimb(box: a.box, joints: cut, cell: armCell, elbowSoft: elbowSoft, wristSoft: wristSoft, bones: .upper, hand: false)
        if let r0 = a.rest {
            rest = PuppetLimb(box: r0.box, joints: (S, E, W, T), cell: armCell,
                              elbowSoft: r0.elbowSoft ?? elbowSoft, wristSoft: r0.wristSoft ?? wristSoft,
                              bones: (r0.upper ?? true) ? .whole : .fore,
                              own: r0.wf.flatMap { wf in r0.wh.map { (wf, $0) } }).wearing(r0.withBody, onArm)
        } else {
            rest = nil
        }
        restMelt = turnsOver ? a.rest?.melt?.less.map { PuppetMelt($0) } : nil
        patch = a.patch ?? false
        if let r0 = a.rest, a.patch ?? false, a.strip ?? false {
            strip = PuppetLimb(box: box, joints: (S, E, W, T), cell: cell,
                               elbowSoft: r0.elbowSoft ?? elbowSoft, wristSoft: r0.wristSoft ?? wristSoft,
                               bones: (r0.upper ?? true) ? .whole : .fore)
        } else {
            strip = nil
        }
        homeParts = Set(a.homeLook?.parts ?? [])
        homeFrom = a.homeLook?.span[0] ?? 0.0
        homeTo = a.homeLook?.span[1] ?? 1.0
        cuffHome = (a.homeLook?.spans?["arm"]).map { ($0[0], $0[1]) }
        sleeveTuck = a.tuck?.whole.map { PuppetTuck($0) }
        cuffTuck = a.tuck?.arm.map { PuppetTuck($0) }
        leans = a.leans.map { ($0[0], $0[1]) }
        let r = spec.reach
        leanMax = M.radians(r?.leanMax ?? 8)
        leanFirst = r?.leanFirst ?? 1.0
        shiftMax = r?.shift ?? 0.0
        protractMax = r?.protract ?? 0.0
        pushMax = r?.push ?? r?.protract ?? 0.0
        rise = r?.rise ?? 0.0
        follow = r?.follow ?? 1.0
        growMax = r?.grow ?? 1.0
        stretchUpper = r?.stretchUpper ?? r?.stretchMax ?? 1.0
        stretchFore = r?.stretchFore ?? r?.stretchMax ?? 1.0
        handNear = r?.handNear.map(M.radians) ?? reachHand
        handFar = r?.handFar.map(M.radians) ?? reachHand
        foreNear = r?.foreNear.map { ($0[0], $0[1], $0[2]) }
        close = r?.close.map { c in
            (c.span[0], c.span[1], M.radians(c.hand ?? 0.0), c.upper ?? 1.0, M.radians(c.elbow[0]), M.radians(c.elbow[1]))
        }
        always = r?.always ?? 0.12
        near = r?.near.map { ($0[0], $0[1]) }
        nodMax = M.radians(r?.nod ?? 3.0)
        let g = r?.grip ?? [0.0, 0.0]
        grip = P(g[0], g[1])
        let fd = r?.fade ?? [0.0, r?.fadeSpan ?? 70.0]
        fade = (fd[0], fd.count > 2 ? fd[1] : (fd[0] + fd[1]) / 2.0, fd[fd.count - 1])
        patchSpan = r?.patchSpan ?? 8.0
        let fi = r?.fist ?? [60.0, 170.0]
        fistFrom = fi[0]
        fistTo = fi[1]
        swingBow = r?.swingBow ?? -0.10
        swingThin = r?.swingThin ?? 1.6
        handLead = r?.handLead ?? 2.2
        fistTurn = (r?.fistTurn).flatMap { $0.count < 2 ? nil : (M.radians($0[0]), M.radians($0[1])) }
        fistTime = (r?.fistTime).flatMap { $0.count < 2 ? nil : ($0[0], $0[1]) }
        fistHome = (r?.fistHome).flatMap { $0.count < 2 ? nil : ($0[0], $0[1]) }
        life = r?.life ?? 1.0
        let atFace = T.y < neck.y + 0.25 * (hip.y - neck.y)
        homeFollows = r?.homeFollows ?? (atFace ? 1.0 : 0.0)
        // how he lives while he waits
        breathRise = acting?.breath?.rise ?? 3.0
        breathSwell = acting?.breath?.swell ?? 1.5
        breathNod = M.radians(acting?.breath?.nod ?? 0.4)
        breathPeriod = acting?.breath?.period ?? 4.4
        tall = hip.y - neck.y
        homeHead = acting?.homeHead ?? hold(T).head
        plan = (acting?.acts ?? []).compactMap { due in acting?.act(due.name).map { (due.at, $0, due.k) } }
        func known(_ names: [String]?, _ others: [String]) -> [PuppetAct] {
            let names = names.flatMap { $0.isEmpty ? nil : $0 } ?? others
            return names.compactMap { acting?.act($0) }
        }
        hurt = known(acting?.hurt, ["wince", "upset"])
        glad = known(acting?.glad, ["pleased"])
    }

    /// Whether the wind plays in his fur and hair.
    var isInTheWind: Bool { wind != nil }

    // -- the body

    /// The places of a grid's corners, row by row.
    private static func grid(_ box: [Double], _ cell: Double, _ cols: Int, _ rows: Int) -> [PuppetPoint] {
        (0...rows).flatMap { r in (0...cols).map { c in P(box[0] + Double(c) * cell, box[1] + Double(r) * cell) } }
    }

    /// The corners of a body's grid. His chest comes forward only when he acts (`acts`).
    private static func corners(_ b: PuppetRig.Body, acts: Bool, _ wind: PuppetWind?) -> [PuppetHold] {
        let hip = P(b.hip[0], b.hip[1]), neck = P(b.neck[0], b.neck[1])
        let mid = M.vlerp(hip, neck, 0.62), span = 0.70 * M.vdist(hip, neck)
        return grid(b.box, b.grid, b.cols, b.rows).enumerated().map { k, p in
            let (r, c) = k.quotientAndRemainder(dividingBy: b.cols + 1)
            return PuppetHold(at: p, torso: b.wTorso[r][c], head: b.wHead[r][c],
                              chest: acts ? M.smooth(1.0 - M.vdist(p, mid) / span) : 0.0, shoulder: b.wShoulder?[r][c] ?? 0.0,
                              wind: wind == nil ? 0.0 : b.wWind?[r][c] ?? 0.0, ripple: wind?.place(p.x, p.y) ?? 0.0)
        }
    }

    /// Any point of him: it goes as the four corners round it do, with each as much as it is near to it.
    /// - Parameter nods: false for what sits on his shoulder: his head nods without it, however near it comes.
    private static func hold(_ p: PuppetPoint, nods: Bool, in corners: [PuppetHold], _ b: PuppetRig.Body, _ wind: PuppetWind?) -> PuppetHold {
        let x = M.clamp((p.x - b.box[0]) / b.grid, 0.0, Double(b.cols) - 1e-9)
        let y = M.clamp((p.y - b.box[1]) / b.grid, 0.0, Double(b.rows) - 1e-9)
        let c = Int(x), r = Int(y), u = x - Double(c), v = y - Double(r)
        let a = corners[r * (b.cols + 1) + c], a1 = corners[r * (b.cols + 1) + c + 1]
        let d = corners[(r + 1) * (b.cols + 1) + c], d1 = corners[(r + 1) * (b.cols + 1) + c + 1]
        func share(_ of: (PuppetHold) -> Double) -> Double { M.lerp(M.lerp(of(a), of(a1), u), M.lerp(of(d), of(d1), u), v) }
        return PuppetHold(at: p, torso: share { $0.torso }, head: nods ? share { $0.head } : 0.0, chest: share { $0.chest },
                          shoulder: share { $0.shoulder }, wind: share { $0.wind }, ripple: wind?.place(p.x, p.y) ?? 0.0)
    }

    /// Where a point of the upper body goes: a turn about the hip, a breath, a slide toward the table.
    func withTorso(_ p: PuppetPoint, _ lean: Double, _ shift: Double, _ breath: Double) -> PuppetPoint {
        let q = M.rotateAbout(p, hip, facing * lean)
        return P(q.x + facing * shift, hip.y + (q.y - hip.y) * (1.0 + breath))
    }

    /// The body's grid: [x0, y0, x1, y1, ...].
    func bodyVertices(_ body: PuppetStance) -> [Double] {
        M.grid(corners.count) { body.place(corners[$0]) }
    }

    /// The same as it was painted: for what never moves.
    var atRest: [Double] { M.grid(corners.count) { corners[$0].at } }

    /// The arm he leans on: its shoulder is where the body has it, its hand where it was painted, and its elbow
    /// as the two bones need it.
    func lapVertices(_ lap: Lap, _ body: PuppetStance) -> [Double] {
        let S = lap.limb.S, E = lap.limb.E, W = lap.limb.W, T = lap.limb.T
        let s = body.place(lap.shoulder)
        let a = M.vdist(S, E), b = M.vdist(E, W), d = M.vdist(s, W)
        let ux = (W.x - s.x) / d, uy = (W.y - s.y) / d
        let x = (a * a - b * b + d * d) / (2.0 * d)
        var y = max(a * a - x * x, 0.0).squareRoot()
        if (E.x - S.x) * (W.y - S.y) - (E.y - S.y) * (W.x - S.x) > 0 { y = -y }
        let e = P(s.x + ux * x - uy * y, s.y + uy * x + ux * y)
        let turn = lap.hand ? 0.0 : M.angleOf(M.vsub(W, e)) - M.angleOf(M.vsub(W, E))
        return lap.limb.vertices((s, e, W, M.rotateAbout(T, W, turn)))
    }

    /// The stiff thing on his back: it goes with his torso, and hanging from its upper end it comes a little along
    /// with the shoulder.
    func stiffVertices(_ stiff: Stiff, _ pose: PuppetPose, _ body: PuppetStance) -> [Double] {
        let turn = -facing * stiff.turn * pose.push
        return M.grid(stiff.corners.count) { body.torso(M.rotateAbout(stiff.corners[$0], stiff.at, turn)) }
    }

    /// What hangs over his chest now, each piece with its grid and how much of it shows: up at its clasp it goes with
    /// his body, further down it hangs straight down, however far he leans.
    /// As long as nothing hangs otherwise than it was painted the painting shows it, and there is none of this. Then
    /// the pieces come in over the painted ones, where those are, and what lies behind them comes in under them, softly.
    func hanging(_ body: PuppetStance) -> [(hang: Hang, grid: [Double], alpha: Double)] {
        var most = 0.0
        let grids = hangs.map { hang in
            let clasp = hang.from.map { body.place($0) }
            return M.grid(hang.corners.count) { k in
                let hold = hang.corners[k], loose = hang.loose[k], q = body.place(hold)
                guard let from = hang.from, let clasp, loose > 0 else { return q }
                let gust = body.gust(hold)
                let d = P(clasp.x + hold.at.x - from.at.x + gust.x - q.x, clasp.y + hold.at.y - from.at.y + gust.y - q.y)
                most = max(most, (d.x * d.x + d.y * d.y).squareRoot() * loose)
                return P(q.x + d.x * loose, q.y + d.y * loose)
            }
        }
        let own = M.smooth(most / Self.hangsAt)
        return own > 0.003 ? zip(hangs, grids).map { ($0, $1, $0.from == nil ? own : 1.0) } : []
    }

    /// What hangs from him is a thing of its own, all of it, once it hangs so far (px) from where it was painted.
    private static let hangsAt = 5.0

    // -- the arm

    /// The hand's length out over the board: an open hand is longer than fingers that pinch.
    func handLen(_ grip: Double) -> Double {
        if let open = hands["open"], let pinch = hands["pinch"] {
            return M.lerp(open.len, pinch.len, grip) * scale
        }
        return reachLen.2
    }

    /// Where the hand rests: as painted, and gone with the body by as much as it leans to watch.
    func homeTip(_ life: Double) -> PuppetPoint {
        if life == 0.0 || homeFollows <= 0.0 { return hT }
        let q = withTorso(hT, life, 0.0, 0.0)
        return P(hT.x + (q.x - hT.x) * homeFollows, hT.y + (q.y - hT.y) * homeFollows)
    }

    /// Where the hand rests while its owner acts: a fist under the chin goes with the whole head, a hand
    /// on a knee stays; and what the hand itself does there (it strokes a beard, taps a knee, writes).
    /// The turn is about the wrist, which it leaves where it is.
    func homeAct(_ lean: Double, _ breath: Double, _ act: AtHome) -> PuppetPoint {
        var x = hT.x, y = hT.y
        if homeFollows > 0.0 {
            var q = withTorso(hT, lean, act.slide, breath)
            let h = M.rotateAbout(q, withTorso(neck, lean, act.slide, breath), facing * act.nod)
            q = P(q.x + (h.x + facing * act.look - q.x) * homeHead, q.y + (h.y - q.y) * homeHead)
            x += (q.x - x) * homeFollows
            y += (q.y - y) * homeFollows
        }
        if act.turn != 0.0 {
            let l3 = homeLen.2, a = homeHand + facing * act.turn
            x += l3 * (cos(a) - cos(homeHand))
            y += l3 * (sin(a) - sin(homeHand))
        }
        return P(x + facing * act.across, y + act.down)
    }

    private struct ArmAt {
        let s: PuppetPoint, w: PuppetPoint
        let l1: Double, l2: Double, l3: Double
        let hand: Double, lean: Double, shift: Double

        /// How much of its length the arm is asked for.
        var asked: Double { M.vdist(s, w) / (l1 + l2) }
    }

    /// How much the tip is right before him (0 to 1), for one who sets things down there in a way of his own.
    private func closeBy(_ tip: PuppetPoint) -> Double {
        guard let close else { return 0.0 }
        let far = facing * (tip.x - hS.x) / (reachLen.0 + reachLen.1)
        return M.smooth((close.from - far) / (close.from - close.to))
    }

    /// Shoulder, wrist, bone lengths and hand angle for a hand tip at `tip`, when the body gives
    /// the share n (0..1) of all it can: lean, slide, shoulder forward, a bigger arm, a flatter hand.
    /// `life` is a lean of its own, on top: the body watching the game; `slide` the same for the slide,
    /// `turn` for the hand while it rests.
    private func armAt(_ tip: PuppetPoint, _ away: Double, _ n: Double, _ breath: Double, _ sway: Double, _ grip: Double,
                       _ life: Double, _ slide: Double, _ turn: Double) -> ArmAt {
        let lean = leanMax * (leanFirst == 1.0 ? n : pow(n, leanFirst)) + sway + life
        let shift = shiftMax * n + slide
        let grow = 1.0 + (growMax - 1.0) * n
        var l1 = M.lerp(homeLen.0, reachLen.0, away) * grow
        let l2 = M.lerp(homeLen.1, reachLen.1, away) * grow
        let l3 = M.lerp(homeLen.2, handLen(grip), away) * grow
        let out = handNear + M.wrapAngle(handFar - handNear) * n
        var hand = homeHand + M.wrapAngle(out - homeHand) * away
        if turn != 0.0 { hand += facing * turn * (1.0 - away) }
        var s = withTorso(M.vlerp(hS, rS, M.smooth(away)), lean, shift, breath)
        s = P(s.x + facing * protractMax * n, s.y - rise * away)
        if let close {
            let c = closeBy(tip) * away
            hand += facing * close.hand * c
            l1 *= 1.0 - (1.0 - close.upper) * c
        }
        let w = P(tip.x - l3 * cos(hand), tip.y - l3 * sin(hand))
        return ArmAt(s: s, w: w, l1: l1, l2: l2, l3: l3, hand: hand, lean: lean, shift: shift)
    }

    /// The grid of one hand on the wrist: [x0, y0, x1, y1, ...], gone the share m of its way to another
    /// hand (move: how far each corner goes for that, in the drawing's own pixels; other: that hand).
    /// `fore`: where the forearm points. What of the drawing lies before the wrist goes with it, softly.
    func handVertices(_ hd: Hand, _ wrist: PuppetPoint, _ turn: Double, _ scale: Double, _ move: [Double], _ m: Double,
                      to other: Hand, fore: Double) -> [Double] {
        var bent = 0.0, along = P(0, 0)
        if var came = hd.fore {
            if let there = other.fore {         // (as the forearm comes into the other one, turned as this one is)
                came += m * M.wrapAngle(there - other.angle + hd.angle - came)
            }
            bent = M.wrapAngle(fore - turn - came)
            along = P(cos(came), sin(came))
        }
        let c = cos(turn) * scale, s = sin(turn) * scale
        let x0 = hd.box[0] - hd.W.x, y0 = hd.box[1] - hd.W.y
        return M.grid((hd.rows + 1) * (hd.cols + 1)) { k in
            let (r, q) = k.quotientAndRemainder(dividingBy: hd.cols + 1)
            let x = x0 + Double(q) * handCell + m * move[2 * k]
            let y = y0 + Double(r) * handCell + m * move[2 * k + 1]
            // (from 6 px before the wrist on, over 30 px)
            let w = bent == 0.0 ? 0.0 : M.smooth((6.0 - x * along.x - y * along.y) / 30.0) * (1.0 - (hd.held?[k] ?? 0.0))
            if w > 0.0 {
                let c = cos(turn + w * bent) * scale, s = sin(turn + w * bent) * scale
                return P(wrist.x + x * c - y * s, wrist.y + x * s + y * c)
            }
            return P(wrist.x + x * c - y * s, wrist.y + x * s + y * c)
        }
    }

    /// How much of an arm's length is left for the elbow while the body begins to come along.
    static let easeIn = 0.18
    /// From this share of all it can give the body gives more and more slowly, and the sleeve makes up
    /// for it: a body that came along at full speed and stopped dead at its end made the shoulder jump.
    static let give = 0.70
    /// This near to its full length (as a share of it) an arm begins to give in the sleeve.
    static let sleeve = 0.05
    /// Where what the arm asks of the body and what the body is on its way to are less apart than this, the one goes
    /// over into the other. (Any quicker, and the elbow of an arm that begins to bend hops.)
    static let more = 0.2

    /// x itself while it is well below `full`; from `soft` below it bends over, and it never gets past `full`.
    static func nearly(_ x: Double, _ full: Double, _ soft: Double) -> Double {
        if x <= full - soft { return x }
        if x >= full + soft { return full }
        let rest = full + soft - x
        return full - rest * rest / (4.0 * soft)
    }

    /// The pose for a hand whose tip is at `tip`. `away` runs from 0 (the hand at home, as painted)
    /// to 1 (out over the board). The body gives as little as lets the arm get there, but at least the
    /// share `least` of all it can (it is on its way from one place to the next: `PuppetScene.layBody`).
    /// `act`: how he is acting, for a figure that acts.
    func reach(_ tip0: PuppetPoint, _ away: Double, _ breath: Double = 0.0, _ sway: Double = 0.0, _ grip: Double = 0.0,
               _ life: Double = 0.0, _ act: AtHome? = nil, least: Double? = nil) -> PuppetPose {
        let straight = 1.0 - 0.015 * away       // out over the board the elbow never locks; at home it is as painted
        var home = act.map { homeAct(sway + life, breath, $0) } ?? homeTip(life)
        let slide = act?.slide ?? 0.0, turn = act?.turn ?? 0.0
        var tip = tip0
        if away < 1.0 && (act != nil || (life != 0.0 && homeFollows > 0.0)) {     // a hand at the face goes with the face
            tip = P(tip.x + (home.x - hT.x) * (1.0 - away), tip.y + (home.y - hT.y) * (1.0 - away))
        }

        func at(_ n: Double) -> ArmAt { armAt(tip, away, n, breath, sway, grip, life, slide, turn) }
        func gap(_ n: Double, _ bent: Double) -> Double {
            let q = at(n)
            return M.vdist(q.s, q.w) - (q.l1 + q.l2) * bent
        }

        var lo = always * away
        if let near {                           // (for what is close beside him he does not lean: his arm would only fold up)
            lo *= M.smooth((at(lo).asked - near.from) / (near.to - near.from))
        }
        lo -= lo * closeBy(tip)
        // the body starts to give a little before the arm is straight, more and more the farther it is: a
        // body that waited until then, and stopped dead when the arm could bend again, made the elbow jump
        let asked = at(lo).asked, soft = Self.easeIn * away
        var bent = straight
        if soft > 0.0 && asked > straight - soft {
            bent = straight - soft * exp(-(asked - (straight - soft)) / soft)
        }
        let most = 2.0 - Self.give
        var n: Double
        if gap(lo, bent) <= 0 {
            n = lo
        } else if gap(most, bent) > 0 {
            n = most
        } else {
            var a = lo, b = most
            for _ in 0..<14 {
                let m = (a + b) * 0.5
                if gap(m, bent) > 0 {
                    a = m
                } else {
                    b = m
                }
            }
            n = b
        }
        n = Self.nearly(n, 1.0, 1.0 - Self.give)
        if let least {
            let least = least - 0.5 * Self.more     // (so that at the places themselves the arm alone says how far)
            let h = M.clamp(0.5 + 0.5 * (n - least) / Self.more)
            n = M.lerp(least, n, h) + Self.more * h * (1.0 - h)
        }
        let q = at(n)
        let s = q.s
        var w = q.w, l1 = q.l1, l2 = q.l2
        let l3 = q.l3, hand = q.hand
        var d = M.vdist(s, w)
        var stretch = 1.0
        if let foreNear, away > 0.0 {
            l2 *= 1.0 - foreNear.most * M.smooth((foreNear.from - d / (l1 + l2)) / (foreNear.from - foreNear.to)) * away
        }
        let far = d / (l1 + l2), may = Self.nearly(far, straight, Self.sleeve * away)
        if far > may {                          // nearly straight, or still too far: the sleeve gives a little, then the hand falls short
            let extra = d / may - (l1 + l2)
            let e1 = l1 * (stretchUpper - 1.0), e2 = l2 * (stretchFore - 1.0)
            let f = e1 + e2 > 0 ? min(extra / (e1 + e2), 1.0) : 0.0
            stretch = 1.0 + f * (e1 + e2) / (l1 + l2)
            (l1, l2) = (l1 + f * e1, l2 + f * e2)
            if d > (l1 + l2) * straight {
                w = M.vlerp(s, w, (l1 + l2) * straight / d)
                d = (l1 + l2) * straight
            }
        }
        d = max(d, abs(l1 - l2) + 1e-3)
        let a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
        let hgt = sqrt(max(l1 * l1 - a * a, 0.0))
        let ux = (w.x - s.x) / d, uy = (w.y - s.y) / d
        let e1 = P(s.x + a * ux - hgt * uy, s.y + a * uy + hgt * ux)
        let e2 = P(s.x + a * ux + hgt * uy, s.y + a * uy - hgt * ux)
        // of the two ways to bend, the one with the lower elbow (bend > 0) or the higher (bend < 0)
        var e = (e1.y > e2.y) == (bend > 0) ? e1 : e2
        if let close, away > 0.0 {
            // an elbow that would go behind him stays at his side, and the forearm comes toward us instead
            let back = atan2(-facing * (e.x - s.x), e.y - s.y), most = Self.nearly(back, close.back, close.soft)
            if most < back {
                let a = M.lerp(back, most, away)
                e = P(s.x - facing * l1 * sin(a), s.y + l1 * cos(a))
            }
        }
        if away <= 0.0 && lies > 0.0 {
            let along = liesAt.along * d, aside = liesAt.aside
            e = M.vlerp(e, P(s.x + along * ux - aside * uy, s.y + along * uy + aside * ux), lies)
        }
        if away <= 0.0, let leans {
            // his elbow leans on something: his forearm turns about it, and a head that goes further leaves the fist
            e = hE
            let d = max(M.vdist(e, w), 1e-3), more = d / homeLen.1 - 1.0
            let give = more > 0.0 ? leans.longer : leans.shorter
            w = M.vlerp(e, w, homeLen.1 * (1.0 + give * tanh(more / give)) / d)
            home = P(w.x + l3 * cos(hand), w.y + l3 * sin(hand))
        }
        let t = P(w.x + l3 * cos(hand), w.y + l3 * sin(hand))
        var p = PuppetPose()
        p.lean = q.lean
        p.shift = q.shift
        p.breath = breath
        p.away = away
        p.body = n
        p.stretch = stretch
        p.grip = grip
        p.push = pushMax * n
        p.lift = rise * away
        p.nod = nodMax * n
        p.joints = (s, e, w, t)
        let grow = 1.0 + (growMax - 1.0) * n
        p.across = M.lerp(acrossHome, scale, away) * grow * (1.0 + 0.3 * (stretch - 1.0))
        p.handK = M.lerp(handHome, scale, away) * grow
        p.home = home
        p.turned = away > 0.0 ? 1.0 : 0.0
        p.film = away > 0.0 ? p.across : 1.0
        return p
    }

    /// The pose at the share e of a swing between home (e = 0, as painted) and the hand's tip at
    /// `far`, out over the board (e = 1), made the way an arm does it: the wrist goes over on a low
    /// bow, the elbow follows from it (so it stays on the knee at first and never jumps), and the hand
    /// turns toward the board early. An arm that turns over goes the way of a real one (`PuppetWay`).
    func swing(_ far: PuppetPoint, _ e: Double, _ breath: Double = 0.0, _ sway: Double = 0.0, _ grip: Double = 0.0,
               _ life: Double = 0.0, _ act: AtHome? = nil, least: Double? = nil) -> PuppetPose {
        let p1 = reach(far, 1.0, breath, sway, grip, life, act, least: least)
        if e >= 1.0 { return p1 }
        let p0 = reach(hT, 0.0, breath, sway, 0.0, life, act)
        if e <= 0.0 { return p0 }
        let u = follow == 1.0 ? e : pow(e, follow)      // (the arm goes first, the body comes after it)
        let n = M.lerp(p0.body, p1.body, u)
        var p = PuppetPose()
        p.lean = M.lerp(p0.lean, p1.lean, u)
        p.shift = M.lerp(p0.shift, p1.shift, u)
        p.breath = breath
        p.body = n
        p.grip = grip
        p.push = pushMax * n
        p.lift = rise * u
        p.away = e
        p.stretch = M.lerp(1.0, p1.stretch, e)
        p.nod = M.lerp(p0.nod, p1.nod, u)
        let th = M.smooth(e * swingThin)        // the sleeve and the hand get their own size early in the swing
        p.across = M.lerp(p0.across, p1.across, th)
        p.handK = M.lerp(p0.handK, p1.handK, th)
        p.home = p0.home
        var s = withTorso(M.vlerp(hS, rS, M.smooth(e)), p.lean, p.shift, breath)
        s = P(s.x + facing * protractMax * n, s.y - rise * u)
        if let way {
            let q = way.at(e, from: p0.joints, to: p1.joints)
            p.joints = (s, q.e, q.w, q.t)
            p.turned = e
            p.film = M.lerp(1.0, p1.across, e)  // (the pictures of the way are as big as the painting)
            return p
        }
        let w = M.arc(p0.joints.w, p1.joints.w, e, swingBow)
        let b0 = [M.vsub(p0.joints.e, p0.joints.s), M.vsub(p0.joints.w, p0.joints.e), M.vsub(p0.joints.t, p0.joints.w)]
        let b1 = [M.vsub(p1.joints.e, p1.joints.s), M.vsub(p1.joints.w, p1.joints.e), M.vsub(p1.joints.t, p1.joints.w)]
        var l1 = M.lerp(M.vlen(b0[0]), M.vlen(b1[0]), e)
        var l2 = M.lerp(M.vlen(b0[1]), M.vlen(b1[1]), e)
        let l3 = M.lerp(M.vlen(b0[2]), M.vlen(b1[2]), e)
        var d = M.vdist(s, w)
        let asked = d / (l1 + l2), may = Self.nearly(asked, 0.999, 0.007 + 0.03 * (1.0 - e))
        if asked > may {                        // the bow asks for a little more arm than there is: the sleeve gives
            let k = asked / may
            (l1, l2) = (l1 * k, l2 * k)
        }
        d = max(d, abs(l1 - l2) + 1e-3)
        let a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
        let hgt = sqrt(max(l1 * l1 - a * a, 0.0))
        let ux = (w.x - s.x) / d, uy = (w.y - s.y) / d
        let e1 = P(s.x + a * ux - hgt * uy, s.y + a * uy + hgt * ux)
        let e2 = P(s.x + a * ux + hgt * uy, s.y + a * uy - hgt * ux)
        var el = (e1.y > e2.y) == (bend > 0) ? e1 : e2
        // an arm that lies all but straight on its rest leaves its painted place evenly (and finds it again the same way)
        let lying = lies * (1.0 - M.smooth((e - 0.04) / 0.72))
        if lying > 0.0 {
            let along = liesAt.along * d, aside = liesAt.aside
            el = M.vlerp(el, P(s.x + along * ux - aside * uy, s.y + along * uy + aside * ux), lying)
        }
        // the hand turns toward the board ahead of the arm, as a hand does that knows where it is going, and on its
        // wrist: only the bend between it and the forearm changes
        let k = 1.0 - pow(1.0 - e, handLead)
        let was = M.wrapAngle(M.angleOf(b0[2]) - M.angleOf(b0[1])), then = M.wrapAngle(M.angleOf(b1[2]) - M.angleOf(b1[1]))
        let hand = M.angleOf(M.vsub(w, el)) + M.lerp(was, then, k)
        p.joints = (s, el, w, P(w.x + l3 * cos(hand), w.y + l3 * sin(hand)))
        p.turned = 1.0
        p.film = 1.0
        return p
    }
}

// MARK: - What else lives in the painting

/// Something alive in the painting that is not a player (a horse, an owl, a lantern in the wind): the
/// painting's own pixels on a grid. Every corner goes with one or more parts, each by its own weight;
/// a part turns, slides and grows about a point of its own, on a loop of keys and on slow waves, and
/// may have an answer to a piece the player takes.
///
/// A fire's light on a wall is one of these too, without parts: its picture is the wall as it looks when
/// the fire burns high, laid over the painting now more, now less (`shineAt`).
final class PuppetMover {
    private struct Channel {
        let keys: PuppetTrack
        let waves: PuppetWaves

        init?(_ spec: PuppetRig.Mover.Channel?) {
            guard let spec else { return nil }
            keys = PuppetTrack(spec.keys)
            waves = PuppetWaves(spec.waves)
        }
    }

    private struct Answer {
        let len: Double
        let wait: Double
        /// turn, dx, dy, size
        let tracks: [PuppetTrack]
    }

    private struct Part {
        let loop: Double
        let from: Double
        let pivot: PuppetPoint
        /// turn (degrees), dx, dy (px), size (a share)
        let channels: [Channel?]
        let answer: Answer?
        let wind: PuppetWind?
        /// The corners that go with it at all: which, by how much, where they are at rest, and where
        /// along the wind's ripple.
        let corners: [(k: Int, w: Double, x: Double, y: Double, place: Double)]
    }

    /// What its picture is called: "mover-horse", or "light-lantern" for a fire's light.
    let name: String
    let box: [Double]
    let cell: Double
    let cols: Int
    let rows: Int
    /// When it shuts its eyes (the picture "mover-horse-lids").
    let blinks: PuppetBlinks?
    private let glow: (base: Double, waves: PuppetWaves)?
    private let parts: [Part]
    /// The grid at rest.
    private let still: [Double]

    init(_ spec: PuppetRig.Mover) {
        name = (spec.glow == nil ? "mover-" : "light-") + spec.name
        box = spec.box
        cell = spec.grid
        cols = spec.cols
        rows = spec.rows
        blinks = spec.blinks
        glow = spec.glow.map { ($0.base, PuppetWaves($0.waves)) }
        var still: [Double] = []
        still.reserveCapacity((rows + 1) * (cols + 1) * 2)
        for r in 0...rows {
            for c in 0...cols {
                still.append(box[0] + Double(c) * cell)
                still.append(box[1] + Double(r) * cell)
            }
        }
        self.still = still
        parts = spec.parts.map { p in
            var corners: [(k: Int, w: Double, x: Double, y: Double, place: Double)] = []
            var k = 0
            for row in p.w {
                for w in row {
                    if w > 0 {
                        let x = still[2 * k], y = still[2 * k + 1]
                        corners.append((k, w, x, y, p.wind?.place(x, y) ?? 0.0))
                    }
                    k += 1
                }
            }
            let answer = p.answer.map { a in
                Answer(len: a.len, wait: a.wait ?? 0.0, tracks: [a.turn, a.dx, a.dy, a.size].map { PuppetTrack($0) })
            }
            let pivot = p.pivot.map { P($0[0], $0[1]) } ?? P(spec.box[0] + spec.box[2] / 2.0, spec.box[1] + spec.box[3] / 2.0)
            return Part(loop: p.loop ?? 1.0, from: p.from ?? 0.0, pivot: pivot,
                        channels: [Channel(p.turn), Channel(p.dx), Channel(p.dy), Channel(p.size)], answer: answer, wind: p.wind, corners: corners)
        }
    }

    /// How solid its picture is at time t: always 1, but for a fire's light.
    func shineAt(_ t: Double, alive: Bool) -> Double {
        guard let glow else { return 1.0 }
        return M.clamp(glow.base + (alive ? glow.waves.at(t) : 0.0))
    }

    /// How far shut its eyes are at time t (0 open ... 1 shut).
    func lidsAt(_ t: Double) -> Double { blinks?.shut(t) ?? 0.0 }

    /// (turn, dx, dy, size) of a part at time t. `taken`: seconds since the player last took a piece.
    private func partAt(_ part: Part, _ t: Double, _ taken: Double?) -> (turn: Double, dx: Double, dy: Double, size: Double) {
        let u = fmod(t + part.from, part.loop)
        var x: Double?
        if let ans = part.answer, let taken {
            let since = taken - ans.wait
            if since > 0.0 && since < ans.len { x = since }
        }

        func value(_ n: Int) -> Double {
            var v = 0.0
            if let ch = part.channels[n] {
                v = ch.keys.at(u) + ch.waves.at(t)
            }
            if let x, let ans = part.answer {
                let own = M.smooth(x / 0.18) * (1.0 - M.smooth((x - ans.len + 0.35) / 0.35))
                v = v * (1.0 - own) + ans.tracks[n].at(x)
            }
            return v
        }

        return (M.radians(value(0)), value(1), value(2), value(3))
    }

    /// The grid at time t: [x0, y0, x1, y1, ...].
    func vertices(_ t: Double, alive: Bool, taken: Double?) -> [Double] {
        var out = still
        if !alive { return out }
        out.withUnsafeMutableBufferPointer { q in
            for part in parts {
                let now = partAt(part, t, taken)
                let s = sin(now.turn), co = cos(now.turn)
                let px = part.pivot.x, py = part.pivot.y, grown = 1.0 + now.size
                let air = part.wind?.now(t)
                for corner in part.corners {
                    let x = corner.x, y = corner.y
                    let ax = x - px, ay = y - py
                    let turnedX = px + ax * co - ay * s, turnedY = py + ax * s + ay * co
                    var hx = px + (turnedX - px) * grown + now.dx
                    var hy = py + (turnedY - py) * grown + now.dy
                    if let air {
                        let g = air.at(corner.place)
                        hx += g.x
                        hy += g.y
                    }
                    q[2 * corner.k] += (hx - x) * corner.w
                    q[2 * corner.k + 1] += (hy - y) * corner.w
                }
            }
        }
        return out
    }
}

// MARK: - The pieces

/// One piece on the table (or beside it, once taken).
final class PuppetPiece {
    /// After the position was put back (`PuppetScene.resetTo`): the piece on its way from where it
    /// was to where it belongs.
    struct Glide {
        /// `from` that place (as it was there: lifted, leaning, half faded in a hand), in a low hop;
        /// `appear` out of nothing; `vanish` into nothing, where it stood.
        enum How { case from, appear, vanish }

        let how: How
        let i: Double
        let j: Double
        let lift: Double
        let t0: Double
        let t1: Double
        let tilt: Double
        let kind: Character
        let alpha: Double
        let back: Double
        let front: Double
        /// It was another piece there, or on its way into one: see `turning(into:)`.
        let turning: (kind: Character, share: Double)?
    }

    let id: Int
    let color: Character
    let kind0: Character
    let i0: Double
    let j0: Double
    var kind: Character
    /// Where its foot is, in squares (the centre of square (i, j)).
    var i: Double
    var j: Double
    /// How high above the board, in squares.
    var lift = 0.0
    var alpha = 1.0
    /// Leaning, in radians (it rocks when it is pushed aside, and a king is laid down).
    var tilt = 0.0
    var gone = false
    /// While a hand carries it off the board.
    var inHand = false
    /// So many rows further back it counts as standing, for what is drawn over what: 1 while another piece comes
    /// down on its square. (Else the one would show through the other as the arm passes them.)
    var back = 0.0
    /// 1: it stands in front of the others of its own row (a taken piece as the hand comes for it).
    var front = 0.0
    /// On its way into another piece: what it was, what it becomes, how far it is. See `looks`.
    var grown: (from: Character, into: Character, share: Double)?
    /// Set when the position is put back: see `glideAt`.
    var glide: Glide?
    /// Its place in a pile of taken pieces, once it is taken.
    var slot: Int?
    /// A pawn that became this piece (kept through `resetTo`).
    var wasPawn = false
    /// What it is in the game as the moves given so far leave it.
    var now: Character

    init(_ id: Int, _ color: Character, _ kind: Character, _ i: Double, _ j: Double) {
        self.id = id
        self.color = color
        kind0 = kind
        i0 = i
        j0 = j
        self.kind = kind
        self.i = i
        self.j = j
        now = kind
    }

    func reset(_ t: Double = 0.0) {
        kind = kind0
        i = i0
        j = j0
        lift = 0.0
        alpha = 1.0
        tilt = 0.0
        gone = false
        inHand = false
        back = 0.0
        front = 0.0
        grown = nil
        if glide != nil { glideAt(t) }
    }

    private func glideAt(_ t: Double) {
        guard let g = glide else { return }
        let u = M.clamp((t - g.t0) / (g.t1 - g.t0))
        if u >= 1.0 {
            gone = g.how == .vanish
            return
        }
        switch g.how {
        case .from:
            let e = M.ease(u)
            let way = hypot(g.i - i0, g.j - j0)
            i = M.lerp(g.i, i0, e)
            j = M.lerp(g.j, j0, e)
            lift = g.lift * (1.0 - e) + 0.3 * M.clamp(way) * sin(Double.pi * e)
            tilt = g.tilt * (1.0 - e)
            alpha = M.lerp(g.alpha, 1.0, M.smooth(u / 0.4))
            back = g.back * (1.0 - M.smooth(u / 0.4))
            front = g.front * (1.0 - M.smooth(u / 0.4))
            if let was = g.turning {
                grown = (was.kind, kind0, was.share + (1.0 - was.share) * M.clamp((u - 0.25) / 0.5))
            }
            if u < 0.5 { kind = g.kind }
        case .appear:
            alpha = M.smooth(u)
        case .vanish:
            i = g.i
            j = g.j
            lift = g.lift
            tilt = g.tilt
            kind = g.kind
            alpha = g.alpha * (1.0 - M.smooth(u))
            back = g.back
            front = g.front
        }
    }

    /// What it has to do to be the piece `kind`: what it is now and how far it is on the way, or nil.
    func turning(into kind: Character) -> (kind: Character, share: Double)? {
        if let grown {
            if grown.into == kind { return (grown.from, grown.share) }
            if grown.from == kind { return (grown.into, 1.0 - grown.share) }
        }
        return self.kind != kind ? (self.kind, 0.0) : nil
    }

    /// What is seen of it: which piece, how big, how much of it is there. A piece that becomes another one
    /// grows into it: the tall one comes over the small one while it is no taller, then it grows.
    func looks() -> [(kind: Character, size: Double, there: Double)] {
        guard var (a, b, w) = grown else { return [(kind, 1.0, 1.0)] }
        let height = PuppetScene.height
        if height[a]! > height[b]! {            // a move taken back: the same way backwards
            (a, b, w) = (b, a, 1.0 - w)
        }
        let h = M.lerp(height[a]!, height[b]!, M.smooth(w))
        return [(a, h / height[a]!, 1.0 - M.smooth((w - 0.25) / 0.25)), (b, h / height[b]!, M.smooth(w / 0.35))]
    }
}

// MARK: - The director

final class PuppetScene {
    /// The set's heights, in squares.
    static let height: [Character: Double] = ["K": 1.47, "Q": 1.01, "B": 1.10, "R": 0.82, "P": 0.62, "N": 0.91]
    /// A hand takes a piece this far up its height.
    static let grab = 0.88
    /// What a side starts with, the king aside, in the order the piles are filled.
    static let full: [(kind: Character, count: Int)] = [("P", 8), ("N", 2), ("B", 2), ("R", 2), ("Q", 1)]
    /// The watcher's small movements, in degrees (`lifeRaw`).
    static let lifeDegrees = (watchNod: 1.4, startLean: 0.6, startNod: 1.0, thinkLean: 0.8, lostNod: 2.2)

    /// What one step of a hand is.
    enum What { case fetch, bring, next, back, tip, home }

    /// How long a hand takes, in seconds: a part that is always there and one that grows with the way.
    enum Pace {
        /// From home onto the piece it takes.
        static let fetch = (0.78, 0.22)
        /// From there to where it sets it down.
        static let bring = (0.62, 0.28)
        /// From a piece it let go of to the next one it takes.
        static let next = (0.48, 0.24)
        /// Home again.
        static let home = (0.80, 0.22)
        /// A piece in the air is set back down.
        static let back = (0.40, 0.30)
        /// The fingers close before the hand is there, and open once it lets go.
        static let closing = 0.24
        static let opening = 0.24
        /// A hand that is called back keeps its speed for about this long, in seconds.
        static let backRun = 0.10
        /// This far into `bring` the piece is off the board (the event `lifted`) ...
        static let lifted = 0.18
        /// ... and a taken piece is out of the other's way.
        static let clear = 0.34
        /// So far, in squares, the piece that is taken is shoved aside by the one that comes down ...
        static let aside = 0.5
        /// ... it rocks by so many degrees, and stands again.
        static let rocks = 11.0
        /// So far, in squares, the foot of a castling rook passes over the king's head.
        static let overHim = 0.08
        /// How high over a piece the hand comes in, in squares.
        static let hover = 0.62
        /// A piece comes in front of a sleeve while the hand goes this many rows.
        static let passing = 1.0
        /// By this share of it the piece is solid over the sleeve; then the one behind the sleeve goes.
        static let passed = 0.8
        /// A hand at rest is before a piece or behind it; it passes them softly once it is this far on
        /// its way.
        static let leaves = 0.10
        /// The game is over: so long after the last piece stands he reaches for his king, a little quicker than in
        /// the game. If that piece took one, his hand sets out while the other's still carries it off: it is away by
        /// the time he is there.
        static let sees = 0.15
        static let clears = 0.45
        static let ends = 0.90
    }

    /// How the position was last put back: the hands took the moves back, the pieces glided, or
    /// the table showed it already (or will, once the hands are done) and nothing was touched.
    enum ResetWay { case hands, glide, nothing }

    /// What a step needs to know (the Python keeps these in a dict).
    struct StepData {
        var piece: PuppetPiece?
        var i = 0.0
        var j = 0.0
        var i0 = 0.0
        var j0 = 0.0
        var i1 = 0.0
        var j1 = 0.0
        var promote: Character?
        /// `bring`, a move taken back: the kind the piece stops being (it is the pawn it was again).
        var demote: Character?
        /// The piece on whose square this one comes down, and how far that is shoved aside.
        var victim: PuppetPiece?
        var push = 0.0
        /// `next`: over to that one, which stands aside.
        var aside = false
        /// `bring`: how high the piece has to go at least, in squares (a rook over its king).
        var over = 0.0
        /// `back`: how high the piece was when the position was put back, and how high its bow is.
        var lift0 = 0.0
        var bow = 0.0
        /// `tip`: how far the king turns, and how far from its middle the edge of its base is.
        var turn = 0.0
        var base = 0.0
        /// How long the step takes, in seconds, before any hurry (`hurry`, `tempo`).
        var dur = 1.0
        /// `back`: how fast the piece was going, in squares a second (i, j, up).
        var drift = (i: 0.0, j: 0.0, up: 0.0)
        /// `home`: from the middle of a swing (after `resetTo`), and the speed it keeps for a
        /// moment: (x and y in pixels a second, swing a second, the seconds it lasts).
        var e0 = 1.0
        var coast: (vx: Double, vy: Double, sv: Double, tau: Double)?
        /// How much of his body the place asks for where the step ends, as a share of all it can give (`layBody`).
        var body: Double?
    }

    struct Step {
        let t0: Double
        let t1: Double
        let side: PuppetSide
        let what: What
        var d: StepData
        /// The order the steps were added in: two that start together keep it.
        let order: Int
    }

    /// Where a hand is: its tip, how far out it is, the row it is over, what it holds, how closed
    /// it is, how far along a swing (nil when it is not swinging), and how open.
    struct HandState {
        var tip: PuppetPoint
        var away = 0.0
        var row = 8.0
        var held: PuppetPiece?
        var grip = 0.0
        var swing: Double?
        /// 0 a fist ... 1 a hand, for a figure whose fist follows time (`PuppetFigure.fistTime`).
        var openness = 0.0
        /// The share of all it can that his body gives at least. Nil: only what the arm asks.
        var gives: Double?
    }

    /// One move the hands were given: when the hand set out, when the piece left its square, when
    /// it stood, when the hand was home, whether it took a piece, and which.
    struct Move {
        let mover: PuppetSide
        let t0: Double
        let lift: Double
        let land: Double
        let done: Double
        let capture: Bool
        let took: Character?
    }

    /// A move as `play` was given it, kept so the hand that made it can take it back.
    private struct Played {
        let mover: PuppetSide
        let frm: String
        let to: String
        let capture: String?
        let rook: (from: String, to: String)?
        let promote: Character?
        let piece: PuppetPiece
        let victim: PuppetPiece?
        let rp: PuppetPiece?
        let before: [String: String]
    }

    let table: PuppetTable
    let playerColor: Character
    /// Sprite pixels for one square.
    let px: Double
    /// [across, up]: the painted pieces are slim and tall.
    let pieceScale: (Double, Double)
    let figs: [PuppetSide: PuppetFigure]
    /// The animals and whatever else lives in the painting.
    let movers: [PuppetMover]
    /// When an animal's hoof comes down hard, in seconds after the player's piece is down where it
    /// takes: whoever shows the scene may shake the ground with it (`PuppetShow.onHoof`).
    let hoofs: [Double]
    /// The small movements of the one who watches (see `lifeAt`), the acting and the animals. Off: the
    /// numbers of the engine before it had them.
    var life = true
    /// How far into their waiting the two (and the animals) are when the scene opens, in seconds.
    var idleFrom = 0.0
    /// A move taken back is taken back by the hands when it can be.
    var byHand = true
    /// How the last `resetTo` was done.
    private(set) var lastReset: ResetWay?
    private(set) var busyUntil: [PuppetSide: Double] = [.player: 0.0, .rival: 0.0]
    /// When the piece each side last moved stands on its square.
    private(set) var standsAt: [PuppetSide: Double] = [.player: 0.0, .rival: 0.0]
    /// (t0, t1, side, what, data), in the order they start.
    private(set) var steps: [Step] = []
    private(set) var pieces: [PuppetPiece] = []
    /// Every move the hands were given, in the order given.
    private(set) var moves: [Move] = []
    /// The end of the game: when it was called, who lost, when his king is down.
    private(set) var over: (t: Double, loser: PuppetSide?, down: Double)?
    /// Who shows what he feels about it, in a little film of him.
    private(set) var feels: [PuppetSide: PuppetFelt] = [:]
    /// Whose film could not be seen after all: from then on his puppet shows what he feels (`feelNothing`).
    private var feltSince: [PuppetSide: Double] = [:]
    /// The square each piece will stand on once every hand is done.
    private var at: [Int: PuppetPiece] = [:]
    /// What the stage is told (a piece lifts, a piece lands), in the order the moves were given.
    private(set) var events: [PuppetEvent] = []
    /// Where each side stands the pieces it has taken, beside the board (as square numbers, like a piece's).
    private let spots: [PuppetSide: [PuppetPoint]]
    private var pile: [PuppetSide: [PuppetPiece]] = [.player: [], .rival: []]
    /// How each hand is before its first step: at home, or where it was when the position was put back.
    private var hand0: [PuppetSide: HandState]
    /// The moves given since the position was last set: see `play`, `handBack`.
    private var history: [Played] = []
    /// When the position was last put back.
    private var resetAt = -1e9
    /// What was left of each watcher's life when the position was last put back: (when, lean, nod).
    private var lifeCarry: [PuppetSide: (t: Double, lean: Double, nod: Double)] = [.player: (-1e9, 0.0, 0.0), .rival: (-1e9, 0.0, 0.0)]
    /// ... and of the acting of a player who acts: (when, one number for each of `PuppetChannel`).
    private var actCarry: [PuppetSide: (t: Double, was: [Double])] = [:]
    private var added = 0
    private let pieceFoot: PuppetPoint
    private let pieceNames: [String]

    /// `pieceScale` is [across, up]; left out, the kit's own (pieces.json "piece_scale"), else 1.15 and 1.6.
    init(rig: PuppetRig, pieces info: PuppetPieces, playerColor: Character, pieceScale: (Double, Double)? = nil) {
        let table = PuppetTable(rig.table)
        self.table = table
        self.playerColor = playerColor
        px = info.pxPerSquare
        if let pieceScale {
            self.pieceScale = pieceScale
        } else if let own = info.pieceScale, own.count == 2 {
            self.pieceScale = (own[0], own[1])
        } else {
            self.pieceScale = (1.15, 1.6)
        }
        pieceFoot = P(info.foot[0], info.foot[1])
        pieceNames = info.sprites.keys.sorted()
        var figs: [PuppetSide: PuppetFigure] = [:]
        if let spec = rig.figures["player"] { figs[.player] = PuppetFigure(.player, spec, facing: +1) }
        if let spec = rig.figures["rival"] { figs[.rival] = PuppetFigure(.rival, spec, facing: -1) }
        precondition(figs.count == 2, "A rig needs a player and a rival")
        self.figs = figs
        movers = (rig.movers ?? []).map { PuppetMover($0) }
        hoofs = (rig.movers ?? []).flatMap { $0.hoofs ?? [] }.sorted()
        var hand0: [PuppetSide: HandState] = [:]
        var spots: [PuppetSide: [PuppetPoint]] = [:]
        for side in PuppetSide.allCases {
            hand0[side] = HandState(tip: figs[side]!.hT)
            let pts = (side == .player ? rig.table.taken?.player : rig.table.taken?.rival) ?? []
            spots[side] = pts.map { xy in
                let q = table.inverse(xy[0], xy[1])
                return P(q.x - 0.5, q.y - 0.5)
            }
        }
        self.hand0 = hand0
        self.spots = spots
    }

    // -- squares

    /// The square's place on the table: i from the player's side to the rival's, j from far to near.
    func ij(_ square: String) -> (i: Int, j: Int) {
        let s = Array(square.utf8)
        guard s.count >= 2 else { return (0, 0) }
        let f = min(max(Int(s[0]) - 97, 0), 7), r = min(max(Int(s[1]) - 49, 0), 7)
        return playerColor == "w" ? (r, f) : (7 - r, 7 - f)
    }

    private func key(_ i: Int, _ j: Int) -> Int { i * 16 + j }

    /// A placement's entries that are a piece on a square, by square name (the workshop's engine
    /// would stop at anything else; here it is left out).
    private func sound(_ placement: [String: String]) -> [(square: String, color: Character, kind: Character)] {
        var out: [(square: String, color: Character, kind: Character)] = []
        for sq in placement.keys.sorted() {
            let cp = Array(placement[sq] ?? "")
            guard sq.utf8.count == 2, cp.count == 2, cp[0] == "w" || cp[0] == "b", PuppetScene.height[cp[1]] != nil else { continue }
            out.append((sq, cp[0], cp[1]))
        }
        return out
    }

    /// placement: ["e4": "wP", ...]. The pieces that are missing from a full set stand beside the
    /// board, with the side that took them.
    func setPosition(_ placement: [String: String]) {
        clearHands()
        pieces = []
        at = [:]
        pile = [.player: [], .rival: []]
        for (sq, color, kind) in sound(placement) {
            let (i, j) = ij(sq)
            let p = PuppetPiece(pieces.count, color, kind, Double(i), Double(j))
            pieces.append(p)
            at[key(i, j)] = p
        }
        for (color, kind, side) in missing(placement) {
            let k = freeSlot(side)
            let s = spotAt(side, k)
            let p = PuppetPiece(pieces.count, color, kind, s.x, s.y)
            p.slot = k
            pieces.append(p)
            pile[side]!.append(p)
        }
    }

    /// Nothing is scheduled and both hands are at home.
    private func clearHands() {
        steps = []
        for side in PuppetSide.allCases {
            hand0[side] = HandState(tip: figs[side]!.hT)
        }
        busyUntil = [.player: 0.0, .rival: 0.0]
        standsAt = [.player: 0.0, .rival: 0.0]
        moves = []
        over = nil
        feels = [:]
        feltSince = [:]
        history = []
    }

    /// What a position lacks of two full sets: (colour, kind, the side that took it), white's
    /// first, pawns first. A side with more of a kind than it started with made them from pawns.
    private func missing(_ placement: [String: String]) -> [(color: Character, kind: Character, side: PuppetSide)] {
        var out: [(color: Character, kind: Character, side: PuppetSide)] = []
        for color in "wb" {
            let side: PuppetSide = color == playerColor ? .rival : .player     // who took this colour's pieces
            if spots[side]!.isEmpty { continue }
            var have: [Character: Int] = [:]
            for (k, _) in PuppetScene.full { have[k] = 0 }
            for value in placement.values {
                let cp = Array(value)
                if cp.count == 2, cp[0] == color, have[cp[1]] != nil { have[cp[1]]! += 1 }
            }
            var extra = 0                                                       // pawns that became pieces
            for (k, n) in PuppetScene.full { extra += max(0, have[k]! - n) }
            for (kind, n0) in PuppetScene.full {
                let n = n0 - have[kind]! - (kind == "P" ? extra : 0)
                if n <= 0 { continue }
                for _ in 0..<n { out.append((color, kind, side)) }
            }
        }
        return out
    }

    /// Where `side` stands the next piece it takes: its spots in turn, and once they are full a
    /// second row of them, a little to the front.
    private func spot(_ side: PuppetSide) -> PuppetPoint? {
        if spots[side]!.isEmpty { return nil }
        return spotAt(side, freeSlot(side))
    }

    /// The first place in `side`'s pile that no piece stands on (the pile's length, unless a taken
    /// piece went back into the game from the middle of it).
    private func freeSlot(_ side: PuppetSide) -> Int {
        let used = Set(pile[side]!.compactMap { $0.slot })
        var k = 0
        while used.contains(k) { k += 1 }
        return k
    }

    private func spotAt(_ side: PuppetSide, _ k: Int) -> PuppetPoint {
        let spots = self.spots[side]!
        if spots.isEmpty { return P(0.0, 0.0) }
        let s = spots[k % spots.count]
        let lap = Double(k / spots.count)
        return P(s.x + 0.33 * lap * (side == .rival ? 1 : -1), s.y + 0.45 * lap)
    }

    // -- where things are in the picture

    func squarePx(_ i: Double, _ j: Double) -> Double {
        table.square(i + 0.5, j + 0.5)
    }

    func footPoint(_ i: Double, _ j: Double, _ lift: Double = 0.0) -> PuppetPoint {
        let q = table.point(i + 0.5, j + 0.5)
        return P(q.x, q.y - lift * squarePx(i, j))
    }

    /// Where a hand takes hold of a piece of this height (in squares) standing on (i, j).
    func grabPoint(_ height: Double, _ i: Double, _ j: Double, _ lift: Double = 0.0) -> PuppetPoint {
        let q = footPoint(i, j, lift)
        return P(q.x, q.y - height * pieceScale.1 * squarePx(i, j) * PuppetScene.grab)
    }

    /// The part of the painting the game is played in, in its pixels: the board with whatever can
    /// stand on it, the places beside it for the pieces that are taken, and where both hands rest.
    /// What lands on the glass in front of the scene (`BroadcastGlass`) keeps off all of it. The
    /// workshop's engine has no use for this: it is the app's own.
    func playArea() -> (x: Double, y: Double, w: Double, h: Double) {
        var left = Double.infinity, top = Double.infinity, right = -Double.infinity, foot = -Double.infinity

        func hold(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) {
            left = min(left, x0)
            top = min(top, y0)
            right = max(right, x1)
            foot = max(foot, y1)
        }

        func stand(_ i: Double, _ j: Double) {
            let q = footPoint(i, j), s = squarePx(i, j)
            hold(q.x - 0.5 * s, q.y - PuppetScene.height["K"]! * pieceScale.1 * s, q.x + 0.5 * s, q.y + 0.2 * s)
        }

        for i in 0..<8 {
            for j in 0..<8 { stand(Double(i), Double(j)) }
        }
        for side in PuppetSide.allCases {
            if !spots[side]!.isEmpty {
                for k in 0..<16 {
                    let s = spotAt(side, k)
                    stand(s.x, s.y)
                }
            }
            let hand = figs[side]!.hT
            hold(hand.x, hand.y, hand.x, hand.y)
        }
        return (left, top, right - left, foot - top)
    }

    // -- moves

    private func data(_ piece: PuppetPiece?, _ i: Double, _ j: Double) -> StepData {
        var d = StepData()
        d.piece = piece
        d.i = i
        d.j = j
        return d
    }

    private func carry(_ piece: PuppetPiece?, _ i0: Double, _ j0: Double, _ i1: Double, _ j1: Double) -> StepData {
        var d = StepData()
        d.piece = piece
        d.i0 = i0
        d.j0 = j0
        d.i1 = i1
        d.j1 = j1
        return d
    }

    /// Schedules one move for `mover`, starting no sooner than t. from/to are squares ("e2"),
    /// capture the square of the piece taken (for en passant the pawn's own square), rook = (from,
    /// to) when castling, promote the new kind. Returns when the piece leaves its square, when it
    /// stands on its new one, and when the hand is home again.
    ///
    /// A hand that had to wait before it could set out works faster (`hurry`), so the table catches
    /// up with a game that is played fast; `tempo` is the caller's own extra on top.
    @discardableResult
    func play(at t: Double, mover: PuppetSide, from frm: String, to: String, capture: String? = nil,
              rook: (from: String, to: String)? = nil, promote: Character? = nil,
              tempo: Double = 1) -> (lift: Double, land: Double, done: Double) {
        let fig = figs[mover]!
        let other = mover.other
        // a hand sets out once its own last move is done and the other's piece stands (it may be the one to take)
        let t0 = max(t, busyUntil[mover]!, standsAt[other]! + 0.12)
        let (fi, fj) = ij(frm)
        let (ti, tj) = ij(to)
        let piece = at[key(fi, fj)]
        let before = placementNow()
        var rp: PuppetPiece?
        let k = 1.0 / ((tempo > 0 ? tempo : 1.0) * hurry(t0 - t))
        let promote = promote.flatMap { PuppetScene.height[$0] != nil ? $0 : nil }
        let fromFoot = footPoint(Double(fi), Double(fj))
        let way = M.clamp(M.vdist(fromFoot, footPoint(Double(ti), Double(tj))) / 300.0)
        let far = M.clamp(M.vdist(fromFoot, fig.hT) / 520.0)
        var steps: [Step] = []

        @discardableResult
        func add(_ dur: Double, _ what: What, _ data: StepData) -> Double {
            let start = steps.last?.t1 ?? t0
            var d = data
            d.dur = dur
            steps.append(Step(t0: start, t1: start + dur * k, side: mover, what: what, d: d, order: added))
            added += 1
            return start + dur * k
        }

        let fI = Double(fi), fJ = Double(fj), tI = Double(ti), tJ = Double(tj)
        // out to the piece, over with it to its square, and home: the hand only rests where it takes hold and where it lets go
        var victim: PuppetPiece?
        if let capture {
            let c = ij(capture)
            victim = at[key(c.i, c.j)]
        }
        // the piece that is taken is nudged on, away from the hand; on the farthest row back toward it, or no arm would reach it
        let nudge = (0 < ti && ti < 7) || (ti == 0) == (mover == .player) ? Pace.aside : -Pace.aside
        let push = victim != nil && capture == to ? nudge * fig.facing : 0.0
        var out = data(piece, fI, fJ)
        out.victim = push != 0 ? victim : nil
        let tGrab = add(Pace.fetch.0 + Pace.fetch.1 * far, .fetch, out)
        var over = carry(piece, fI, fJ, tI, tJ)
        over.promote = promote
        over.victim = push != 0 ? victim : nil
        over.push = push
        let tLand = add(Pace.bring.0 + Pace.bring.1 * way, .bring, over)
        let tLift = tGrab + Pace.lifted * (tLand - tGrab)
        var last = (tI, tJ)
        var tOff = 0.0
        var tRookLand = 0.0
        if let victim, let capture {
            let c = ij(capture)
            let ci = Double(c.i), cj = Double(c.j)
            // over to the piece that is taken (nudged aside, or for en passant the pawn that was passed)
            var next = carry(victim, tI, tJ, 0.0, 0.0)
            next.i = ci + push
            next.j = cj
            next.aside = push != 0
            let tHold = add(nextTime(tI, tJ, ci + push, cj), .next, next)
            let tAway: Double
            if let s = spot(mover) {            // it is stood beside the board, on the taker's side
                victim.slot = freeSlot(mover)
                let off = M.clamp(M.vdist(footPoint(ci + push, cj), footPoint(s.x, s.y)) / 300.0)
                tAway = add(Pace.bring.0 + Pace.bring.1 * off, .bring, carry(victim, ci + push, cj, s.x, s.y))
                add(Pace.home.0 + Pace.home.1 * far, .home, data(nil, s.x, s.y))
                pile[mover]!.append(victim)
            } else {
                tAway = add(Pace.home.0 + Pace.home.1 * far, .home, data(victim, ci + push, cj))
            }
            tOff = tHold + Pace.clear * (tAway - tHold)
            at[key(c.i, c.j)] = nil
        } else {
            if let rook {
                let r = ij(rook.from), s = ij(rook.to)
                let ri = Double(r.i), rj = Double(r.j), si = Double(s.i), sj = Double(s.j)
                rp = at[key(r.i, r.j)]
                var next = carry(rp, tI, tJ, 0.0, 0.0)
                next.i = ri
                next.j = rj
                add(nextTime(tI, tJ, ri, rj), .next, next)
                var over = carry(rp, ri, rj, si, sj)
                over.over = hop(rj, tJ, sj)
                let off = M.clamp((M.vdist(footPoint(ri, rj), footPoint(si, sj)) + 2.0 * over.over * squarePx(ri, rj)) / 300.0)
                tRookLand = add(Pace.bring.0 + Pace.bring.1 * off, .bring, over)
                at[key(r.i, r.j)] = nil
                if let rp { at[key(s.i, s.j)] = rp }
                last = (si, sj)
            }
            add(Pace.home.0 + Pace.home.1 * far, .home, data(nil, last.0, last.1))
        }
        at[key(fi, fj)] = nil
        if let piece { at[key(ti, tj)] = piece }
        layBody(mover, &steps)
        self.steps.append(contentsOf: steps)
        sortSteps()
        let done = steps[steps.count - 1].t1
        busyUntil[mover] = done
        // the move stands once the piece is down, a castled rook too, and a taken piece is off the board
        standsAt[mover] = victim != nil ? tOff : (rook != nil ? max(tLand, tRookLand) : tLand)
        events.append(PuppetEvent(time: tLift, kind: .lifted, mover: mover, from: frm, to: to))
        events.append(PuppetEvent(time: tLand, kind: .landed, mover: mover, from: frm, to: to))
        moves.append(Move(mover: mover, t0: t0, lift: tLift, land: tLand, done: done, capture: victim != nil, took: victim?.now))
        if let piece {
            if let promote { piece.now = promote }
            history.append(Played(mover: mover, frm: frm, to: to, capture: victim != nil ? capture : nil,
                                  rook: victim == nil ? rook : nil, promote: promote, piece: piece, victim: victim,
                                  rp: rp, before: before))
        } else {
            history = []
        }
        return (tLift, tLand, done)
    }

    /// Writes into the steps of one move how much of the body each place on the way asks for.
    private func layBody(_ side: PuppetSide, _ steps: inout [Step]) {
        for n in steps.indices { steps[n].d.body = bodyAsked(side, steps[n].what, steps[n].d) }
    }

    /// How much of his body the place asks for where a step ends, as a share of all it can give. Nil for the way home.
    private func bodyAsked(_ side: PuppetSide, _ what: What, _ d: StepData) -> Double? {
        guard what != .home else { return nil }
        let fig = figs[side]!, carries = what == .bring || what == .back
        let kind = d.promote ?? d.piece.map { d.demote != nil ? $0.kind0 : $0.now } ?? "K"
        let p = grabPoint(PuppetScene.height[kind]!, carries ? d.i1 : d.i, carries ? d.j1 : d.j)
        return fig.reach(P(p.x - fig.grip.x, p.y - fig.grip.y), 1.0, 0.0, 0.0, 1.0).body
    }

    /// How high, in squares, a castling rook goes on its way from file j0 to j1, so that it passes
    /// over the king who stands on file j between them.
    private func hop(_ j0: Double, _ j: Double, _ j1: Double) -> Double {
        let s = (j - j0) / (j1 - j0)            // the share of the way at which it is over him; an arch is 2 sqrt(s (1 - s)) high there
        return (PuppetScene.height["K"]! * pieceScale.1 + Pace.overHim) / (2.0 * (s * (1.0 - s)).squareRoot())
    }

    /// How long a hand takes from the piece it let go of to the next one it takes, in seconds.
    private func nextTime(_ i0: Double, _ j0: Double, _ i1: Double, _ j1: Double) -> Double {
        Pace.next.0 + Pace.next.1 * M.clamp(M.vdist(footPoint(i0, j0), footPoint(i1, j1)) / 300.0)
    }

    /// Steps by their start; two that start together stay in the order they were added.
    private func sortSteps() {
        steps.sort { $0.t0 != $1.t0 ? $0.t0 < $1.t0 : $0.order < $1.order }
    }

    /// The position as the moves given so far leave it: ["e4": "wP", ...].
    func placementNow() -> [String: String] {
        var out: [String: String] = [:]
        for (k, p) in at {
            out[squareName(k / 16, k % 16)] = String(p.color) + String(p.now)
        }
        return out
    }

    /// The name ("e4") of the square (i, j) of the table.
    func squareName(_ i: Int, _ j: Int) -> String {
        let (r, f) = playerColor == "w" ? (i, j) : (7 - i, 7 - j)
        return String(UnicodeScalar(UInt8(97 + f))) + String(r + 1)
    }

    /// Schedules the taking back of one move by the hand that made it, starting no sooner than t:
    /// the piece goes back to where it came from (a castled rook first, then the king; a pawn that
    /// became a piece is a pawn again), and a piece that was taken comes back from beside the board
    /// to its square. Returns when the table stands.
    private func unplay(at t: Double, _ h: Played, tempo: Double = 1.0) -> Double {
        let mover = h.mover
        let fig = figs[mover]!
        let other = mover.other
        let t0 = max(t, busyUntil[mover]!, standsAt[other]! + 0.12)
        let (fi, fj) = ij(h.frm)
        let (ti, tj) = ij(h.to)
        let piece = h.piece, victim = h.victim, rp = h.rp
        let k = 1.0 / (tempo * hurry(t0 - t))
        // what goes where, in order: (piece, from, to, the kind it stops being, how high it has to go)
        var back: [(p: PuppetPiece, a: PuppetPoint, b: PuppetPoint, demote: Character?, over: Double)] = []
        if let rook = h.rook, let rp {
            let a = ij(rook.to), b = ij(rook.from)
            back.append((rp, P(Double(a.i), Double(a.j)), P(Double(b.i), Double(b.j)), nil, hop(Double(a.j), Double(tj), Double(b.j))))
        }
        back.append((piece, P(Double(ti), Double(tj)), P(Double(fi), Double(fj)), h.promote, 0.0))
        if let victim, let capture = h.capture {
            let c = ij(capture)
            back.append((victim, spotAt(mover, victim.slot ?? 0), P(Double(c.i), Double(c.j)), nil, 0.0))
        }
        let far = M.clamp(M.vdist(footPoint(back[0].a.x, back[0].a.y), fig.hT) / 520.0)
        var steps: [Step] = []

        @discardableResult
        func add(_ dur: Double, _ what: What, _ data: StepData) -> Double {
            let start = steps.last?.t1 ?? t0
            var d = data
            d.dur = dur
            steps.append(Step(t0: start, t1: start + dur * k, side: mover, what: what, d: d, order: added))
            added += 1
            return start + dur * k
        }

        var tLift = t0, tLand = t0, tStand = t0
        for (n, item) in back.enumerated() {
            let p = item.p, a = item.a, b = item.b
            let tGrab: Double
            if n == 0 {
                tGrab = add(Pace.fetch.0 + Pace.fetch.1 * far, .fetch, data(p, a.x, a.y))
            } else {
                let l = back[n - 1].b
                var next = carry(p, l.x, l.y, 0.0, 0.0)
                next.i = a.x
                next.j = a.y
                tGrab = add(nextTime(l.x, l.y, a.x, a.y), .next, next)
            }
            let way = M.clamp((M.vdist(footPoint(a.x, a.y), footPoint(b.x, b.y)) + 2.0 * item.over * squarePx(a.x, a.y)) / 300.0)
            var over = carry(p, a.x, a.y, b.x, b.y)
            over.demote = item.demote
            over.over = item.over
            tStand = add(Pace.bring.0 + Pace.bring.1 * way, .bring, over)
            if p === piece {
                tLift = tGrab + Pace.lifted * (tStand - tGrab)
                tLand = tStand
            }
        }
        let l = back[back.count - 1].b
        add(Pace.home.0 + Pace.home.1 * far, .home, data(nil, l.x, l.y))
        // the table, as the game now stands
        if let rook = h.rook, let rp {
            let a = ij(rook.to), b = ij(rook.from)
            at[key(a.i, a.j)] = nil
            at[key(b.i, b.j)] = rp
        }
        at[key(ti, tj)] = nil
        at[key(fi, fj)] = piece
        if h.promote != nil { piece.now = piece.kind0 }
        if let victim, let capture = h.capture {
            pile[mover]!.removeAll { $0 === victim }
            victim.slot = nil
            let c = ij(capture)
            at[key(c.i, c.j)] = victim
        }
        layBody(mover, &steps)
        self.steps.append(contentsOf: steps)
        sortSteps()
        let done = steps[steps.count - 1].t1
        busyUntil[mover] = done
        standsAt[mover] = tStand
        events.append(PuppetEvent(time: tLift, kind: .lifted, mover: mover, from: h.to, to: h.frm, back: true))
        events.append(PuppetEvent(time: tLand, kind: .landed, mover: mover, from: h.to, to: h.frm, back: true))
        moves.append(Move(mover: mover, t0: t0, lift: tLift, land: tLand, done: done, capture: false, took: nil))
        return tStand
    }

    /// A move taken back by the hands. If `placement` is the game as it stood one to four moves
    /// ago, the piece of the last move is down by time t (its hand may still be putting a taken
    /// piece away or castling the rook: it finishes that first), and the king is not laid down, the
    /// hands take those moves back themselves, the last one first, a little briskly: returns when
    /// the table stands. Otherwise nil (`resetTo` then lets the pieces glide).
    private func handBack(at t: Double, _ placement: [String: String]) -> Double? {
        if !byHand || over != nil || history.isEmpty { return nil }
        var n: Int?
        for k in 1...min(4, history.count) where history[history.count - k].before == placement {
            n = k
            break
        }
        guard let n else { return nil }
        if let last = moves.last, t < last.land {
            return nil                          // the last piece is not down yet (in a hand, or its move still to come)
        }
        for h in history[(history.count - n)...] {
            if let victim = h.victim, victim.slot == nil || !pile[h.mover]!.contains(where: { $0 === victim }) {
                return nil                      // a taken piece that does not stand beside the board cannot come back in a hand
            }
        }
        var end = t
        for _ in 0..<n {
            end = max(end, unplay(at: t, history.removeLast(), tempo: 1.35))
        }
        events.append(PuppetEvent(time: t, kind: .reset, mover: .player, from: "", to: "", byHands: true))
        return end
    }

    /// How much quicker than usual a hand works that had to wait `late` seconds before it could set
    /// out: not at all for a wait of up to a second (the other's castling takes that long), up to 2.2
    /// times for a long one, so the table catches up with a game that is played fast.
    func hurry(_ late: Double) -> Double {
        1.0 + 1.2 * M.smooth((late - 1.0) / 1.2)
    }

    // -- one moment

    /// One step of a hand at the share u (0..1) of its time: where the tip is, how far out the hand
    /// is, the row it is over, what it holds, how much the body gives at least; and it moves the pieces
    /// that the step moves.
    private func step(_ st: inout HandState, _ side: PuppetSide, _ what: What, _ d: StepData, _ u: Double) {
        let fig = figs[side]!
        let gx = fig.grip.x, gy = fig.grip.y
        let p = d.piece
        let hgt = p.map { PuppetScene.height[$0.kind]! } ?? 1.0

        /// The hand's tip when it holds a piece that stands on (i, j), `lift` over the board.
        func over(_ i: Double, _ j: Double, _ lift: Double = 0.0, _ h: Double? = nil) -> PuppetPoint {
            let f = footPoint(i, j, lift)
            let r = (h ?? hgt) * pieceScale.1 * squarePx(i, j) * PuppetScene.grab
            return P(f.x - gx, f.y - r - gy)
        }

        var held: PuppetPiece?
        let was = st.tip, grip0 = st.grip       // where the step before left the hand, how closed it was, how far out the body
        var gives = st.gives
        let dur = d.dur
        var grip = 1.0, openness = 1.0
        var swing: Double?
        let tip: PuppetPoint
        let away = 1.0
        let row: Double
        switch what {
        case .fetch:                            // out from home and down onto the piece, in one sweep; the fingers close as it comes in
            tip = over(d.i, d.j, Pace.hover * (1.0 - M.ease((u - 0.44) / 0.56)))
            swing = M.ease(u / 0.94)
            row = M.lerp(8.0, d.j, M.smooth(u / 0.72))
            grip = M.smooth((u - 1.0) * dur / Pace.closing + 1.0)
            if let ft = fig.fistTime { openness = M.clamp((u * dur - ft.0) / (ft.1 - ft.0)) }
            // the piece on whose square this one comes down is behind it from the start, or the one would show through the other on the way
            d.victim?.back = M.smooth(u / 0.3)
        case .bring:                            // up with the piece, over, and down on its square: one low arch
            let wide = M.vdist(footPoint(d.i0, d.j0), footPoint(d.i1, d.j1))
            let sq = squarePx(M.lerp(d.i0, d.i1, 0.5), M.lerp(d.j0, d.j1, 0.5))
            let top = max(min(0.22 + 0.28 * wide / sq, 1.15), d.over)       // how high it goes, in squares
            let q = M.arch(M.ease(u), wide, top * sq)
            var i = M.lerp(d.i0, d.i1, q.across), j = M.lerp(d.j0, d.j1, q.across), lift = top * q.up
            var h = hgt
            if u >= 1.0 { (i, j, lift) = (d.i1, d.j1, 0.0) }
            if let p {
                p.i = i
                p.j = j
                p.lift = lift
                p.back = 0.0
                p.front = 0.0
                held = u < 1.0 ? p : nil
                var into = d.promote, wasKind = p.kind0
                if let demote = d.demote {      // a move taken back: the piece is the pawn it was again
                    into = p.kind0
                    wasKind = demote
                }
                if let into {                   // it becomes another piece as it comes down
                    let w = M.clamp((u - 0.64) / 0.36)
                    h = M.lerp(PuppetScene.height[wasKind]!, PuppetScene.height[into]!, M.smooth(w))
                    p.grown = 0.0 < w && w < 1.0 ? (wasKind, into, w) : nil
                    if u >= 0.82 { p.kind = into }
                }
            }
            if let v = d.victim {               // the piece that is taken is shoved aside as the other comes down: it rocks and stands again
                v.back = 1.0
                let w = M.clamp((u - 0.60) / 0.40)
                v.i = d.i1 + d.push * M.ease((u - 0.62) / 0.34)
                v.tilt = M.radians(Pace.rocks) * (d.push > 0 ? 1 : -1) * M.smooth(w / 0.4) * (1.0 - M.smooth((w - 0.4) / 0.6))
            }
            tip = over(i, j, lift, h)
            row = j
        case .next:                             // the fingers let go, the hand goes over in a low arch and takes the next piece
            let to = over(d.i, d.j)
            let wide = M.vdist(was, to)
            let high = 0.34 * squarePx(d.i0, d.j0) + 0.12 * wide
            let q = M.arch(M.ease(u), wide, high)
            tip = P(M.lerp(was.x, to.x, q.across), M.lerp(was.y, to.y, q.across) - high * q.up)
            row = M.lerp(d.j0, d.j, q.across)
            grip = max(1.0 - M.smooth(u * dur / Pace.opening), M.smooth((u - 1.0) * dur / Pace.closing + 1.0))
            if d.aside, let p {                 // as the fingers come down on it, it comes in front of the one that took its square: it did stand behind that
                p.front = M.smooth((u - 0.4) / 0.6)
                p.back = 1.0 - p.front
            }
        case .back:                             // the position was put back while this piece was in the hand: it is taken to where it belongs
            // it keeps the speed it had, and loses it fast
            let run = Pace.backRun * (1.0 - exp(-u * dur / Pace.backRun)) * (1.0 - M.ease(u))
            let e = M.ease(u / 0.92)
            var i = M.lerp(d.i0, d.i1, e) + d.drift.i * run
            var j = M.lerp(d.j0, d.j1, e) + d.drift.j * run
            var lift = d.lift0 * (1.0 - M.ease((u - 0.12) / 0.88)) + d.bow * sin(Double.pi * M.ease(u)) + d.drift.up * run
            lift = max(lift, 0.0)
            if u >= 1.0 { (i, j, lift) = (d.i1, d.j1, 0.0) }
            if let p {
                p.i = i
                p.j = j
                p.lift = lift
                held = u < 1.0 ? p : nil
            }
            tip = over(i, j, lift)
            row = j
        case .tip:                              // the king is laid down: it turns about the edge of its base, the hand on its head
            let turn = d.turn * M.ease(u)
            let q = tipped(hgt, d.i, d.j, turn, d.base)
            if let p {
                p.i = d.i + q.di
                p.lift = q.lift
                p.tilt = turn
            }
            tip = P(q.head.x - gx, q.head.y - gy)
            row = d.j
        case .home:
            if let c = d.coast {                // from the middle of something (after resetTo): it keeps the speed it had, and loses it fast
                let run = c.tau * (1.0 - exp(-u * dur / c.tau))
                tip = P(was.x + c.vx * run, was.y + c.vy * run)
                swing = M.clamp(d.e0 + c.sv * run) * (1.0 - M.ease(u))
                row = M.lerp(d.j, 8.0, M.smooth(u))
                grip = M.lerp(grip0, 0.0, M.smooth(u * dur / Pace.opening))
                openness = st.openness
                if let ft = fig.fistTime {      // a fist again by the time he is home, from as open as it was
                    let shut = { (left: Double) in M.clamp((left - ft.0) / (ft.1 - ft.0)) }
                    openness = shut(dur) >= openness ? min(openness, shut((1.0 - u) * dur)) : openness * (1.0 - M.ease(u))
                }
            } else {                            // the fingers let go, the hand comes off the piece and the arm swings back, in one sweep
                tip = P(was.x, was.y - 0.35 * squarePx(d.i, d.j) * M.ease(u / 0.55))
                swing = 1.0 - M.ease(u)
                row = M.lerp(d.j, 8.0, M.smooth((u - 0.10) / 0.90))
                if let p {                      // a taken piece goes home in the hand and is put away
                    held = p
                    p.inHand = true
                    p.alpha = 1.0 - M.smooth((u - 0.45) / 0.4)
                    p.gone = u >= 1.0
                } else {
                    grip = M.lerp(grip0, 0.0, M.smooth(u * dur / Pace.opening))
                }
                if let ft = fig.fistTime { openness = M.clamp(((1.0 - u) * dur - ft.0) / (ft.1 - ft.0)) }
            }
        }
        // the body takes all of the step to go from what the one place asks of it to what the next one does: left to
        // the arm alone it would stay where it was for half the way and then snap back in a fifth of a second
        if what == .fetch {
            gives = d.body
        } else if let before = gives, let body = d.body {
            gives = M.lerp(before, body, M.ease(u))
        }
        st.tip = tip
        st.away = away
        st.row = row
        st.held = held
        st.grip = grip
        st.swing = swing
        st.openness = openness
        st.gives = gives
    }

    /// Puts every piece where it is at time t and returns what each hand is doing (the player's, the rival's).
    private func run(_ t: Double) -> [HandState] {
        for p in pieces { p.reset(t) }
        var state: [HandState] = PuppetSide.allCases.map { hand0[$0]! }
        for s in steps {
            if t < s.t0 { break }
            let u = s.t1 > s.t0 ? M.clamp((t - s.t0) / (s.t1 - s.t0)) : 1.0
            step(&state[s.side == .player ? 0 : 1], s.side, s.what, s.d, u)
        }
        return state
    }

    /// A piece of this height on (i, j), turned by `turn` about the edge of its base (`base` squares
    /// from its middle): how far its foot has gone across and up, in squares, and where its head
    /// (the place a hand holds it) is in the picture.
    private func tipped(_ height: Double, _ i: Double, _ j: Double, _ turn: Double, _ base: Double) -> (di: Double, lift: Double, head: PuppetPoint) {
        let side = turn >= 0 ? 1.0 : -1.0
        let di = side * base * (1.0 - cos(turn))
        let lift = base * sin(abs(turn))
        let f = footPoint(i + di, j, lift)
        let h = height * pieceScale.1 * squarePx(i, j) * PuppetScene.grab
        return (di, lift, P(f.x + h * sin(turn), f.y - h * cos(turn)))
    }

    // -- the life in the one who watches

    /// How far a player leans in to think (0 ... 1): from half a second after a piece of the other's has come
    /// down, over `dur` seconds, until the next hand sets out, his own or, when moves are taken back, the
    /// other's once more. Two landings may count for a moment (the older one dies away while the newer one has
    /// not begun): the stronger one is what he does, so he never starts afresh with a jump.
    private func thinks(_ side: PuppetSide, _ t: Double, over dur: Double) -> Double {
        var gone = -1e9                         // a landing before a hand that set out this long ago is over
        for m in moves where m.t0 <= t - 0.4 && m.t0 > gone {
            gone = m.t0
        }
        var best = 0.0
        for m in moves {
            let land = m.land
            if m.mover == side || land > t || land < gone || land <= resetAt { continue }
            var w = M.smooth((t - land - 0.5) / dur)
            for q in moves where land < q.t0 && q.t0 <= t {
                w *= 1.0 - M.smooth((t - q.t0) / 0.4)
            }
            best = max(best, w)
        }
        return best
    }

    /// The small movements of a player beyond his own reach: he watches the other's hand set a
    /// piece down (a nod toward the board), starts a little when a piece of his is taken, leans in
    /// while it is his move, and hangs his head once his king is down. In radians. Only what has
    /// begun by t counts, so it is the same whether the moves were given ahead of time or as they happen.
    private func lifeRaw(_ side: PuppetSide, _ t: Double) -> (lean: Double, nod: Double) {
        let deg = PuppetScene.lifeDegrees
        var lean = 0.0, nod = 0.0, watch = 0.0
        for m in moves {
            if m.t0 > t || m.mover == side { continue }
            let x = t - m.land
            if -0.30 < x && x < 1.2 {
                let w = M.smooth((x + 0.30) / 0.30) * (1.0 - M.smooth((x - 0.25) / 0.9))
                if w > watch { watch = w }
                if m.capture && x > 0.0 {
                    let s = M.smooth(x / 0.10) * (1.0 - M.smooth((x - 0.10) / 0.7))
                    lean -= M.radians(deg.startLean) * s
                    nod -= M.radians(deg.startNod) * s
                }
            }
        }
        nod += M.radians(deg.watchNod) * watch
        var think = thinks(side, t, over: 2.5)
        if think > 0.0 {
            if let over {
                think *= 1.0 - M.smooth((t - over.t) / 0.6)
            }
            lean += M.radians(deg.thinkLean) * think
        }
        if let over, over.loser == side, !isInAFilm(side) {
            nod += M.radians(deg.lostNod) * M.smooth((t - (feltSince[side] ?? over.down)) / 0.9)
        }
        return (lean, nod)
    }

    /// `lifeRaw`, and what was left of it when the position was last put back, dying away.
    private func lifeWhole(_ side: PuppetSide, _ t: Double) -> (lean: Double, nod: Double) {
        let raw = lifeRaw(side, t)
        let carry = lifeCarry[side]!
        let f = 1.0 - M.smooth((t - carry.t) / 0.6)
        return (raw.lean + carry.lean * f, raw.nod + carry.nod * f)
    }

    /// (lean, nod) to add to a player's pose at t. The lean gives way as his own hand goes out.
    private func lifeAt(_ side: PuppetSide, _ t: Double, _ st: HandState) -> (lean: Double, nod: Double) {
        let fig = figs[side]!
        let whole = lifeWhole(side, t)
        let out = st.away <= 0.0 ? 0.0 : (st.swing ?? 1.0)
        return (whole.lean * fig.life * (1.0 - out), whole.nod * fig.life)
    }

    // -- a player who acts

    /// Adds to v (one number for each of `PuppetChannel`) what an act does x seconds after it began,
    /// k strong. The lids are not added up: the most closed counts.
    private func addAct(_ v: inout [Double], _ act: PuppetAct, _ x: Double, _ k: Double) {
        if x <= 0.0 || (x >= act.len && !act.stay) { return }
        for channel in PuppetChannel.allCases {
            let n = channel.rawValue
            let curve = act.tracks[n]
            if curve.times.isEmpty { continue }
            let w = curve.at(x)
            if channel == .lids {
                if k > 0.0 { v[n] = max(v[n], w * M.smooth(k / 0.25)) }
            } else {
                v[n] += k * (channel.isAngle ? M.radians(w) : w)
            }
        }
    }

    /// What a player who acts does beyond his own reach and his breath, one number for each of
    /// `PuppetChannel` (angles in radians). While nothing happens he goes through his plan (acts at
    /// their times on a loop); he watches the other's hand; he winces or is upset when a piece of his is
    /// taken, is pleased when his hand is home from taking one; he leans in on his turn; and at the end
    /// one hangs his head and the other holds his up. Only what has begun by t counts, so it is the same
    /// whether the moves were given ahead of time or as they happen.
    private func actingRaw(_ side: PuppetSide, _ t: Double) -> [Double] {
        let fig = figs[side]!
        let lean = PuppetChannel.lean.rawValue, nod = PuppetChannel.nod.rawValue
        let look = PuppetChannel.look.rawValue, lids = PuppetChannel.lids.rawValue
        var v = [Double](repeating: 0.0, count: PuppetChannel.allCases.count)
        guard let plan = fig.acting else { return v }
        var idle = 1.0, watch = 0.0
        var hurt = 0, glad = 0
        var felt: [(act: PuppetAct, begun: Double, k: Double)] = []
        for m in moves {
            if m.t0 > t { continue }
            if m.mover == side {
                idle *= 1.0 - M.smooth((t - m.t0) / 0.35) * (1.0 - M.smooth((t - m.done) / 1.0))
                if let took = m.took, !fig.glad.isEmpty {
                    felt.append((fig.glad[glad % fig.glad.count], m.done - 0.15, PuppetAct.worth[took] ?? 1.0))
                    glad += 1
                }
                continue
            }
            let x = t - m.land
            idle *= 1.0 - 0.85 * M.smooth((t - m.t0) / 0.35) * (1.0 - M.smooth((x - 0.5) / 1.0))
            let w = M.smooth((t - m.t0 - 0.15) / 0.5) * (1.0 - M.smooth((x - 0.35) / 0.9))
            watch = max(watch, 0.55 * w)
            if -0.30 < x && x < 1.2 {
                watch = max(watch, 0.55 * w + 0.45 * M.smooth((x + 0.30) / 0.30) * (1.0 - M.smooth((x - 0.25) / 0.9)))
            }
            if let took = m.took, !fig.hurt.isEmpty {
                felt.append((fig.hurt[hurt % fig.hurt.count], m.land, PuppetAct.worth[took] ?? 1.0))
                hurt += 1
            }
        }
        var ended = 1.0
        if let over, t >= over.t {
            ended = 1.0 - M.smooth((t - over.t) / 0.6)
        }
        // his plan for the while
        let u = fmod(t + idleFrom + (plan.from ?? 0.0), plan.loop ?? 1.0)
        for due in fig.plan {
            addAct(&v, due.act, u - due.at, due.k * idle * ended)
        }
        // he watches the other's hand, and leans in on his own turn
        v[nod] += M.radians(2.8) * watch * ended
        v[look] += 2.0 * watch * ended
        let think = thinks(side, t, over: 2.0) * ended
        if think > 0.0 {
            v[lean] += M.radians(1.1) * think
            v[nod] += M.radians(0.8) * think
        }
        // what the game did to him, until his own hand goes out again
        for (act, begun, k) in felt {
            if t - begun >= act.len && !act.stay { continue }       // it is over
            var f = ended
            for m in moves where m.mover == side && begun < m.t0 && m.t0 <= t {
                f *= 1.0 - M.smooth((t - m.t0) / 0.4)
            }
            addAct(&v, act, t - begun, k * f)
        }
        if let over, t >= over.t {
            if over.loser == nil {
                if let act = plan.act("nod") { addAct(&v, act, t - over.t - (side == .player ? 0.4 : 0.8), 1.0) }
            } else if isInAFilm(side) {         // (his film shows it; until it begins, he has at least seen it)
                if over.loser == side, let act = plan.act("beaten") { addAct(&v, act, t - over.t, 1.0) }
            } else if over.loser == side {
                if let act = plan.act("lost") { addAct(&v, act, t - (feltSince[side] ?? over.down), 1.0) }
            } else if let act = plan.act("won") {
                addAct(&v, act, t - (feltSince[side] ?? over.t + 0.5), 1.0)
            }
        }
        // his eyelids
        if let blinks = plan.blinks {
            v[lids] = max(v[lids], blinks.shut(t + idleFrom))
        }
        for (n, k) in (plan.scale ?? []).enumerated() where n < v.count {
            v[n] *= k
        }
        return v
    }

    /// `actingRaw`, and what was left of it when the position was last put back, dying away.
    private func actingWhole(_ side: PuppetSide, _ t: Double) -> [Double] {
        var v = actingRaw(side, t)
        guard let carry = actCarry[side] else { return v }
        let f = 1.0 - M.smooth((t - carry.t) / 0.6)
        for n in v.indices where n != PuppetChannel.lids.rawValue {
            v[n] += carry.was[n] * f
        }
        return v
    }

    /// What to add to a player's pose at t. His lean and slide, and what his resting hand does, give way
    /// as his own hand goes out.
    private func actingAt(_ side: PuppetSide, _ t: Double, _ st: HandState) -> [Double] {
        var v = actingWhole(side, t)
        let out = st.away <= 0.0 ? 0.0 : (st.swing ?? 1.0)
        for channel in [PuppetChannel.lean, .slide, .across, .down, .turn] {
            v[channel.rawValue] *= 1.0 - out
        }
        return v
    }

    /// How full a chest is (0 ... 1): in, a moment held, out, a moment's rest; never quite even.
    static func breathAt(_ t: Double, _ period: Double) -> Double {
        var u = t / period + 0.045 * sin(2 * Double.pi * t / (period * 5.3))
        u -= u.rounded(.down)
        if u < 0.40 { return M.ease(u / 0.40) }
        if u < 0.47 { return 1.0 }
        if u < 0.92 { return 1.0 - M.ease((u - 0.47) / 0.45) }
        return 0.0
    }

    // -- the position put back, and the end

    /// Is the piece src simply held in this hand right now (upright, solid, the hand's tip on it,
    /// the fingers closed), and of the kind it is to be? Then the hand can carry it on.
    private func heldAsDrawn(_ side: PuppetSide, _ st: HandState, _ src: PuppetPiece, _ kind: Character) -> Bool {
        if st.swing != nil || st.grip < 1.0 || src.kind != kind || src.inHand || abs(src.tilt) > 1e-6 || src.alpha < 1.0 {
            return false
        }
        let g = figs[side]!.grip
        let q = grabPoint(PuppetScene.height[kind]!, src.i, src.j, src.lift)
        return abs(q.x - g.x - st.tip.x) + abs(q.y - g.y - st.tip.y) < 0.01
    }

    /// Sets the new piece p on its way from the piece it was (src), or out of nothing. Returns
    /// when it stands.
    private func glideFrom(_ p: PuppetPiece, _ src: PuppetPiece?, _ t: Double) -> Double {
        guard let src else {
            p.glide = PuppetPiece.Glide(how: .appear, i: p.i0, j: p.j0, lift: 0.0, t0: t, t1: t + 0.3, tilt: 0.0, kind: p.kind0,
                                        alpha: 0.0, back: 0.0, front: 0.0, turning: nil)
            return t + 0.3
        }
        let way = hypot(src.i - p.i0, src.j - p.j0)
        if way < 1e-6 && src.lift < 1e-6 && abs(src.tilt) < 1e-6 && src.turning(into: p.kind0) == nil && src.alpha >= 1.0 && src.back <= 0.0 && src.front <= 0.0 {
            return t                            // it stands where it stood
        }
        let dur = 0.30 + 0.12 * M.clamp(way / 4.0)
        p.glide = PuppetPiece.Glide(how: .from, i: src.i, j: src.j, lift: src.lift, t0: t, t1: t + dur, tilt: src.tilt, kind: src.kind,
                                    alpha: src.alpha, back: src.back, front: src.front, turning: src.turning(into: p.kind0))
        return t + dur
    }

    /// A move taken back, or any jump to another position, at time t. Returns when the table stands;
    /// `lastReset` says which way it went.
    ///
    /// If the table already shows the position asked for, or will once the hands are done with the
    /// moves they were given, nothing is touched (unless a king is laid down: it stands up again).
    ///
    /// If the position asked for is the game one to four moves ago and the table is at rest, the
    /// hands take the moves back themselves (`handBack`): nothing else changes, and earlier frames
    /// can still be drawn.
    ///
    /// Otherwise what the hands were doing is dropped: each goes home from wherever it is; a hand
    /// with a piece in it first sets that piece down where it now belongs (a move taken back while
    /// the piece is in the air: the hand puts it back). Every other piece glides to where it stands
    /// in `placement`: what is on the table is matched to the new position by colour and kind,
    /// nearest first; taken pieces that stay taken keep their places beside the board; only what has
    /// no match fades. Afterwards `play` works as after `setPosition`. Frames before t can then no
    /// longer be drawn.
    @discardableResult
    func resetTo(at t: Double, placement: [String: String]) -> Double {
        if over == nil, placement == placementNow() {
            lastReset = .nothing
            return max(t, standsAt[.player]!, standsAt[.rival]!)
        }
        if let back = handBack(at: t, placement) {
            lastReset = .hands
            return back
        }
        lastReset = .glide
        history = []
        let h = 1.0 / 120.0
        let earlier = run(t - h)                // a moment before: how fast each hand was going
        let carriedWas = earlier.map { st in st.held.map { (i: $0.i, j: $0.j, lift: $0.lift) } }
        let state = run(t)                      // ... and now (the pieces are left as they are at t)
        let wasLife = PuppetSide.allCases.map { lifeWhole($0, t) }
        let wasActing = PuppetSide.allCases.map { figs[$0]!.acting != nil ? actingWhole($0, t) : [] }
        let old = pieces.filter { !$0.gone && $0.alpha > 0.02 }
        var stands: [Int: PuppetSide] = [:]     // the taken pieces that stand in a pile right now: id -> side
        for side in PuppetSide.allCases {
            for p in pile[side]! {
                if let slot = p.slot {
                    let s = spotAt(side, slot)
                    if abs(p.i - s.x) + abs(p.j - s.y) + p.lift < 1e-6 { stands[p.id] = side }
                }
            }
        }
        var want: [(color: Character, kind: Character, i: Int, j: Int)] = []        // the board
        for (sq, color, kind) in sound(placement) {
            let (i, j) = ij(sq)
            want.append((color, kind, i, j))
        }
        // the taken pieces that stay taken keep their places
        var used = Set<Int>()
        var slots: [PuppetSide: [Int]] = [.player: [], .rival: []]
        // (colour, kind, i, j, side, slot, the piece it was or nil)
        var piles: [(color: Character, kind: Character, i: Double, j: Double, side: PuppetSide, slot: Int, src: PuppetPiece?)] = []
        var later: [(color: Character, kind: Character, side: PuppetSide)] = []
        for (color, kind, side) in missing(placement) {
            var keep: PuppetPiece?
            for p in old {
                if !used.contains(p.id) && stands[p.id] == side && p.color == color
                    && (p.kind == kind || (kind == "P" && (p.kind0 == "P" || p.wasPawn))) {
                    keep = p
                    break
                }
            }
            if let keep, let slot = keep.slot {
                used.insert(keep.id)
                slots[side]!.append(slot)
                piles.append((color, keep.kind, keep.i, keep.j, side, slot, keep))
            } else {
                later.append((color, kind, side))
            }
        }
        // what else is on the table finds its square: the same colour and kind, nearest first; then a
        // pawn for the piece it had become (or the other way), close by
        let free = old.filter { !used.contains($0.id) }
        var match: [Int: PuppetPiece] = [:]
        for same in [true, false] {
            var pairs: [(way: Double, a: Int, b: Int)] = []
            for (a, p) in free.enumerated() {
                if used.contains(p.id) { continue }
                for (b, w) in want.enumerated() {
                    if match[b] != nil || p.color != w.color { continue }
                    let way = hypot(p.i - Double(w.i), p.j - Double(w.j))
                    if same ? p.kind == w.kind : ((p.kind == "P" || w.kind == "P") && way <= 1.5) {
                        pairs.append((way, a, b))
                    }
                }
            }
            pairs.sort { x, y in
                if x.way != y.way { return x.way < y.way }
                if x.a != y.a { return x.a < y.a }
                return x.b < y.b
            }
            for (_, a, b) in pairs {
                if used.contains(free[a].id) || match[b] != nil { continue }
                match[b] = free[a]
                used.insert(free[a].id)
            }
        }
        // pieces that are taken in the new position and stand in no pile yet go to their taker's
        for (color, kind, side) in later {
            var k = 0
            while slots[side]!.contains(k) { k += 1 }
            slots[side]!.append(k)
            let s = spotAt(side, k)
            var src: PuppetPiece?
            var best = 0.0
            for p in free {
                if used.contains(p.id) || p.color != color || p.kind != kind { continue }
                let way = hypot(p.i - s.x, p.j - s.y)
                if src == nil || way < best {
                    src = p
                    best = way
                }
            }
            if let src { used.insert(src.id) }
            piles.append((color, kind, s.x, s.y, side, k, src))
        }
        // the new table
        pieces = []
        at = [:]
        pile = [.player: [], .rival: []]
        var end = t
        var holds: [Int: Int] = [:]             // the id of a piece in a hand -> whose (0 the player's, 1 the rival's)
        for n in 0..<2 {
            if let held = state[n].held { holds[held.id] = n }
        }
        // a piece in a hand that belongs on the board: that hand takes it there
        var carried: [(p: PuppetPiece, ci: Double, cj: Double, cl: Double, ti: Double, tj: Double)?] = [nil, nil]
        for (b, w) in want.enumerated() {
            let p = PuppetPiece(pieces.count, w.color, w.kind, Double(w.i), Double(w.j))
            let src = match[b]
            p.wasPawn = w.kind != "P" && src != nil && (src!.wasPawn || src!.kind0 == "P")
            if let src, let n = holds[src.id], byHand, heldAsDrawn(PuppetSide.allCases[n], state[n], src, w.kind) {
                carried[n] = (p, src.i, src.j, src.lift, Double(w.i), Double(w.j))
            } else {
                end = max(end, glideFrom(p, src, t))
            }
            pieces.append(p)
            at[key(w.i, w.j)] = p
        }
        for item in piles {
            let p = PuppetPiece(pieces.count, item.color, item.kind, item.i, item.j)
            p.slot = item.slot
            p.wasPawn = item.src.map { $0.wasPawn || ($0.kind0 == "P" && $0.kind != "P") } ?? false
            end = max(end, glideFrom(p, item.src, t))
            pieces.append(p)
            pile[item.side]!.append(p)
        }
        for q in old where !used.contains(q.id) {       // nothing like it is in the new position: it fades where it is
            let p = PuppetPiece(pieces.count, q.color, q.kind, q.i, q.j)
            p.glide = PuppetPiece.Glide(how: .vanish, i: q.i, j: q.j, lift: q.lift, t0: t, t1: t + 0.3, tilt: q.tilt, kind: q.kind,
                                        alpha: q.alpha, back: q.back, front: q.front, turning: nil)
            pieces.append(p)
        }
        // the hands go home from wherever they are, keeping for a moment the speed they had
        steps = []
        // the pieces a hand sets back down: when it stands, whose hand, its square
        var setDown: [(time: Double, side: PuppetSide, i: Int, j: Int)] = []

        func push(_ t0: Double, _ t1: Double, _ side: PuppetSide, _ what: What, _ d: StepData) {
            steps.append(Step(t0: t0, t1: t1, side: side, what: what, d: d, order: added))
            added += 1
        }

        for (n, side) in PuppetSide.allCases.enumerated() {
            let fig = figs[side]!
            let st = state[n]
            if st.away <= 0.0 || (st.swing != nil && st.swing! <= 0.0) {       // at home already
                hand0[side] = HandState(tip: fig.hT)
                busyUntil[side] = end
                continue
            }
            if let c = carried[n] {             // it has a piece in it: it sets the piece down where it belongs, then goes home
                let way = M.clamp(M.vdist(footPoint(c.ci, c.cj, c.cl), footPoint(c.ti, c.tj)) / 300.0)
                let far = M.clamp(M.vdist(footPoint(c.ti, c.tj), fig.hT) / 520.0)
                let before = carriedWas[n] ?? (i: c.ci, j: c.cj, lift: c.cl)
                var back = carry(c.p, c.ci, c.cj, c.ti, c.tj)
                back.dur = Pace.back.0 + Pace.back.1 * way
                back.lift0 = c.cl
                back.bow = 0.12 + 0.2 * way
                back.drift = (M.clamp((c.ci - before.i) / h, -12.0, 12.0), M.clamp((c.cj - before.j) / h, -12.0, 12.0),
                              M.clamp((c.cl - before.lift) / h, -12.0, 12.0))
                back.body = bodyAsked(side, .back, back)
                var home = data(nil, c.ti, c.tj)
                home.dur = Pace.home.0 + Pace.home.1 * far
                let t2 = t + back.dur
                let t4 = t2 + home.dur
                hand0[side] = HandState(tip: st.tip, away: 1.0, row: st.row, held: nil, grip: st.grip, swing: nil, openness: 1.0,
                                        gives: st.gives)
                push(t, t2, side, .back, back)
                push(t2, t4, side, .home, home)
                end = max(end, t2)
                busyUntil[side] = t4
                setDown.append((t2, side, Int(c.ti), Int(c.tj)))
                continue
            }
            let before = earlier[n]
            let e0 = st.swing ?? 1.0
            let eWas = before.away <= 0.0 ? 0.0 : (before.swing ?? 1.0)
            let sv = M.clamp((e0 - eWas) / h, -6.0, 6.0)
            var vx = 0.0, vy = 0.0
            if st.swing == nil && before.swing == nil && before.away > 0.0 {
                vx = (st.tip.x - before.tip.x) / h
                vy = (st.tip.y - before.tip.y) / h
                let speed = hypot(vx, vy)
                if speed > 1500.0 {
                    vx = vx * 1500.0 / speed
                    vy = vy * 1500.0 / speed
                }
            }
            let far = M.clamp(M.vdist(st.tip, fig.hT) / 520.0)
            let dur = (0.36 + 0.24 * far) * (0.55 + 0.45 * e0)
            hand0[side] = HandState(tip: st.tip, away: 1.0, row: st.row, held: nil, grip: st.grip, swing: st.swing, openness: st.openness,
                                    gives: st.gives)
            var home = data(nil, 0.0, st.row)
            home.e0 = e0
            home.dur = dur
            home.coast = (vx, vy, sv, 0.09)
            push(t, t + dur, side, .home, home)
            busyUntil[side] = max(t + dur, end)
        }
        sortSteps()
        standsAt = [.player: end, .rival: end]
        // what the watchers were doing dies away instead of stopping dead
        moves = moves.filter { $0.land <= t }
        events = events.filter { $0.time <= t }
        over = nil
        feelNoMore(from: t)
        feltSince = [:]
        resetAt = t
        for (n, side) in PuppetSide.allCases.enumerated() {
            let raw = lifeRaw(side, t)
            lifeCarry[side] = (t, wasLife[n].lean - raw.lean, wasLife[n].nod - raw.nod)
            if !wasActing[n].isEmpty {
                let now = actingRaw(side, t)
                actCarry[side] = (t, now.indices.map { wasActing[n][$0] - now[$0] })
            }
        }
        events.append(PuppetEvent(time: t, kind: .reset, mover: .player, from: "", to: ""))
        for down in setDown {
            // a piece that was lifted and never landed is told to stand after all: `from` is the
            // square it was on its way to ("" when what the hand held was not on a move of its own:
            // a taken piece, a castling rook)
            var was = ""
            for e in events where e.mover == down.side {
                if e.kind == .lifted {
                    was = e.to
                } else if e.kind == .landed {
                    was = ""
                }
            }
            events.append(PuppetEvent(time: down.time, kind: .landed, mover: down.side, from: was,
                                      to: squareName(down.i, down.j), back: true))
        }
        return end
    }

    /// The game is over at time t. The loser reaches for his own king and lays it down along its
    /// file, on the board: where it stands, if the two squares beside it are free (toward the
    /// middle, or toward his own edge) and nothing stands in front of it, or else he first carries it
    /// to the nearest square where it lies in plain view. Only on a board too full for that does it go
    /// over the edge, its head on the table. Nobody does after a draw (`loser` nil). The king stays
    /// down until `setPosition` or `resetTo`. Returns when his hand sets out, when the king is down
    /// and when the hand is home, or nil when nothing is laid down.
    @discardableResult
    func end(at t: Double, loser: PuppetSide?) -> (out: Double, down: Double, home: Double)? {
        guard let loser else {
            over = (t, nil, t)
            return nil
        }
        let fig = figs[loser]!
        let other = loser.other
        let color: Character = loser == .player ? playerColor : (playerColor == "w" ? "b" : "w")
        var king: PuppetPiece?
        var ki = 0, kj = 0
        for k in at.keys.sorted() {
            if let p = at[k], p.color == color, p.kind0 == "K" {
                king = p
                ki = k / 16
                kj = k % 16
            }
        }
        guard let king else {
            over = (t, loser, t)
            return nil
        }
        // he has seen it a moment after the piece that beats him stands
        var seen = standsAt[other]! + Pace.sees
        if let last = moves.last, last.mover == other, last.capture {
            seen = max(last.land + Pace.sees, standsAt[other]! - Pace.clears)
        }
        let t0 = max(t, busyUntil[loser]!, seen)
        let out = loser == .player ? -1 : 1     // toward his own edge of the board

        /// The two squares the king would lie on, that way: 2 they are free, 1 they are past the
        /// edge of the board (it lies over the rim, its head on the table), 0 a piece is in the way.
        func room(_ w: Int) -> Int {
            let a = ki + w, b = ki + 2 * w
            if !(0...7).contains(a) { return 1 }
            if at[key(a, kj)] != nil || ((0...7).contains(b) && at[key(b, kj)] != nil) { return 0 }
            return 2
        }

        /// How many pieces would stand between the king lying that way (from the square (bi, bj);
        /// its own unless given) and whoever looks at the picture: on the rows nearer than its own
        /// (the larger j), along the two squares and a half that it covers.
        func cover(_ w: Int, _ bi: Int? = nil, _ bj: Int? = nil) -> Int {
            let bI = Double(bi ?? ki), bJ = Double(bj ?? kj)
            let x = bI + 0.4 * Double(w), y = bI + 2.6 * Double(w)
            let lo = min(x, y), hi = max(x, y)
            var n = 0
            for k in at.keys where k != key(ki, kj) {
                let i = Double(k / 16), j = Double(k % 16)
                if lo <= i && i <= hi && 0.3 < j - bJ && j - bJ <= 4.0 { n += 1 }
            }
            for side in PuppetSide.allCases {
                for p in pile[side]! {
                    let q = p.slot.map { spotAt(side, $0) } ?? P(p.i0, p.j0)
                    if lo <= q.x && q.x <= hi && 0.3 < q.y - bJ && q.y - bJ <= 4.0 { n += 1 }
                }
            }
            return n
        }

        // where it can lie: on the board toward the middle, on the board toward his own edge; only where
        // neither is free, over his own edge, over the far edge. Of these, the way it is hidden least,
        // the earlier one first
        var ways = [-out, out].filter { room($0) == 2 }
        let onBoard = !ways.isEmpty
        if !onBoard { ways = [out, -out].filter { room($0) == 1 } }
        var way = out, deg = 91.0               // on its side it lies a little head down: its foot is wider than its crown
        if !ways.isEmpty {
            var best = 0, least = cover(ways[0])
            for k in 1..<ways.count {
                let c = cover(ways[k])
                if c < least {
                    best = k
                    least = c
                }
            }
            way = ways[best]
            deg = onBoard ? 91.0 : 97.0
        }
        // Where it stands it may have no room to lie on the board (over the edge it would hang in the air
        // where the table is no wider than the board), or would lie hidden behind other pieces. Then he
        // picks it up and lays it down on the board where it is in plain view: the nearest square with two
        // free squares beside it along the file and fewer pieces in front, its head toward himself if it can be.
        var li = ki, lj = kj                    // the square it is laid down from
        let hidden = onBoard ? cover(way) : 99
        if hidden > 0 {
            // (how many pieces in front, how far to carry it, which way, the square): the least wins
            var spot: (cover: Int, far: Double, n: Int, bi: Int, bj: Int, w: Int)?
            for bi in 0..<8 {
                for bj in 0..<8 where at[key(bi, bj)] == nil {
                    for (n, w) in [out, -out].enumerated() {
                        let a = bi + w, b = bi + 2 * w
                        if !((0...7).contains(a) && (0...7).contains(b)) || at[key(a, bj)] != nil || at[key(b, bj)] != nil {
                            continue
                        }
                        let c = cover(w, bi, bj), d = hypot(Double(bi - ki), Double(bj - kj))
                        // bi and bj only ever grow from one candidate to the next, so of two that are
                        // level in the first three, the earlier one stays
                        if let s = spot, !(c < s.cover || (c == s.cover && (d < s.far || (d == s.far && n < s.n)))) {
                            continue
                        }
                        spot = (c, d, n, bi, bj, w)
                    }
                }
            }
            if let spot, spot.cover < hidden {
                li = spot.bi
                lj = spot.bj
                way = spot.w
                deg = 91.0
            }
        }
        let turn = Double(way) * M.radians(deg), base = 0.30
        let kI = Double(ki), kJ = Double(kj), lI = Double(li), lJ = Double(lj)
        let far = M.clamp(M.vdist(footPoint(kI, kJ), fig.hT) / 520.0)
        var steps: [Step] = []

        @discardableResult
        func add(_ dur: Double, _ what: What, _ data: StepData) -> Double {
            let start = steps.last?.t1 ?? t0
            var d = data
            d.dur = dur
            steps.append(Step(t0: start, t1: start + dur, side: loser, what: what, d: d, order: added))
            added += 1
            return start + dur
        }

        add(Pace.ends * (Pace.fetch.0 + Pace.fetch.1 * far), .fetch, data(king, kI, kJ))
        if li != ki || lj != kj {               // carried to where it will lie
            let off = M.clamp(M.vdist(footPoint(kI, kJ), footPoint(lI, lJ)) / 300.0)
            add(Pace.bring.0 + Pace.bring.1 * off, .bring, carry(king, kI, kJ, lI, lJ))
        }
        var tip = data(king, lI, lJ)
        tip.turn = turn
        tip.base = base
        let tDown = add(0.50, .tip, tip)
        let tHome = add(Pace.ends * (Pace.home.0 + Pace.home.1 * far), .home, data(nil, lI, lJ))
        layBody(loser, &steps)
        self.steps.append(contentsOf: steps)
        sortSteps()
        busyUntil[loser] = tHome
        over = (t0, loser, tDown)
        events.append(PuppetEvent(time: tDown, kind: .kingDown, mover: loser, from: "", to: ""))
        return (t0, tDown, tHome)
    }

    // -- what they feel when it is over

    /// When each of the two begins to show what he feels, if he has a film of it: the loser as his hand comes home
    /// from his king, the other as the king goes over.
    /// - Parameter times: what `end(at:loser:)` returned.
    func feelingsAt(loser: PuppetSide, _ times: (out: Double, down: Double, home: Double)) -> [PuppetSide: Double] {
        [loser: times.home - PuppetFelt.early, loser.other: max(busyUntil[loser.other]! - PuppetFelt.early, times.down - 0.60)]
    }

    /// From the time t on this side is seen in a little film of himself in place of his puppet. It begins as he sits
    /// at rest, and he stays as its last picture shows him, breathing, until the position is set or put back.
    /// Without such a film nothing happens.
    func feel(_ side: PuppetSide, _ which: PuppetFeeling, from t: Double) {
        guard let film = figs[side]!.feelings[which] else { return }
        feels[side] = PuppetFelt(film: film, from: t)
    }

    /// The phone has not read his film yet: it begins no sooner than the time t. Only for one that is not to be
    /// seen yet.
    func feelLater(_ side: PuppetSide, than t: Double) {
        guard let felt = feels[side], felt.until == nil, felt.from < t else { return }
        feels[side]?.from = t
    }

    /// Nobody moves (Reduce Motion): at the time t he is as his film's last picture shows him, however late the film came.
    func feelLongSince(_ side: PuppetSide, at t: Double) {
        guard let felt = feels[side], felt.until == nil else { return }
        feels[side]?.from = min(felt.from, t - felt.seconds - 1)
    }

    /// The phone can't show his film at all: from the time t on his puppet shows what he feels, as well as it can.
    func feelNothing(_ side: PuppetSide, from t: Double) {
        guard let felt = feels.removeValue(forKey: side), felt.isWhole, felt.until == nil, let over else { return }
        feltSince[side] = max(t, over.loser == side ? over.down : over.t + 0.5)
    }

    /// Until when what they feel moves: their films run or fade, or they have only just come to rest.
    var feelsUntil: Double {
        feels.values.map { $0.until.map { $0 + PuppetFelt.goes } ?? $0.from + $0.seconds + 1.5 }.max() ?? 0
    }

    /// Whether this side is seen, or will be, in a film that takes the place of all of him, not only of his face.
    func isInAFilm(_ side: PuppetSide) -> Bool { feels[side]?.isWhole ?? false }

    /// Both puppets are back from the time t on.
    private func feelNoMore(from t: Double) {
        for side in feels.keys where feels[side]?.until == nil { feels[side]?.until = t }
    }

    /// Where the two are at time t, each with his arm, in the order of `PuppetSide.allCases`.
    private func portraits(at t: Double, alive: Bool, _ state: [HandState]) -> [PuppetPortrait] {
        var players: [PuppetPortrait] = []
        for (n, side) in PuppetSide.allCases.enumerated() {
            let fig = figs[side]!
            let st = state[n]
            let ph = side == .player ? 0.0 : 1.7
            let sway = alive ? M.radians(0.22) * sin(2 * Double.pi * t / 7.1 + ph * 1.3) : 0.0
            // a hand at work over the board is never the painted one, however near to its resting place it comes
            let out = st.swing.map { M.smooth(($0 - 0.25) / 0.60) } ?? (st.away > 0.0 ? 1.0 : 0.0)
            if fig.acting != nil && alive && life {
                // he breathes and acts, all of him: a fist under his chin goes with his head
                let v = actingAt(side, t, st)
                func value(_ channel: PuppetChannel) -> Double { v[channel.rawValue] }
                let full = PuppetScene.breathAt(t + (side == .player ? 0.0 : 1.9), fig.breathPeriod)
                let breath = (fig.breathRise * full + value(.rise)) / fig.tall
                let nod = value(.nod) + (M.radians(0.35) * sin(2 * Double.pi * t / 5.3 + ph) - fig.breathNod * full)
                let act = PuppetFigure.AtHome(slide: value(.slide), nod: nod, look: value(.look), across: value(.across),
                                              down: value(.down), turn: value(.turn))
                var pose: PuppetPose
                if let swing = st.swing {
                    pose = fig.swing(st.tip, swing, breath, sway, st.grip, value(.lean), act, least: st.gives)
                } else {
                    pose = fig.reach(st.tip, st.away, breath, sway, st.grip, value(.lean), act, least: st.gives)
                }
                pose.nod += nod
                pose.look = act.look
                pose.swell = fig.breathSwell * full
                pose.lids = value(.lids)
                pose.blow = fig.isInTheWind ? t : nil
                pose.stir = hypot(act.across, act.down) + abs(act.turn) * fig.homeLen.2
                pose.out = out
                players.append(PuppetPortrait(fig, pose, row: st.row, held: st.held, openness: st.openness))
                continue
            }
            let breath = alive ? 0.0035 * sin(2 * Double.pi * t / 4.3 + ph) : 0.0
            let living = (alive && life) ? lifeAt(side, t, st) : (0.0, 0.0)
            var pose: PuppetPose
            if let swing = st.swing {
                pose = fig.swing(st.tip, swing, breath, sway, st.grip, living.0, least: st.gives)
            } else {
                pose = fig.reach(st.tip, st.away, breath, sway, st.grip, living.0, least: st.gives)
            }
            if alive {
                pose.nod += M.radians(0.35) * sin(2 * Double.pi * t / 5.3 + ph)
                pose.nod += living.1
            }
            pose.out = out
            players.append(PuppetPortrait(fig, pose, row: st.row, held: st.held, openness: st.openness))
        }
        return players
    }

    /// Where shoulder, elbow, wrist and fingertips of an arm are at time t when nobody breathes or watches. A
    /// joint that hops on its way is looked for in these.
    func joints(of side: PuppetSide, at t: Double) -> PuppetJoints {
        portraits(at: t, alive: false, run(t))[side == .player ? 0 : 1].pose.joints
    }

    /// Everything to draw at time t, back to front. With `alive` false nobody breathes, sways or watches.
    func frame(at t: Double, alive: Bool = true) -> [PuppetItem] {
        let state = run(t), players = portraits(at: t, alive: alive, state)
        var items: [PuppetItem] = []

        if !movers.isEmpty {                    // the animals, behind everyone
            var took: Double?                   // seconds since the player last took a piece
            for m in moves where m.mover == .player && m.took != nil && m.land <= t && (took == nil || t - m.land < took!) {
                took = t - m.land
            }
            let going = alive && life
            for mover in movers {
                let v = mover.vertices(t + idleFrom, alive: going, taken: took)
                items.append(.mesh(name: mover.name, cols: mover.cols, rows: mover.rows, vertices: v,
                                   alpha: mover.shineAt(t + idleFrom, alive: going)))
                let shut = going ? mover.lidsAt(t + idleFrom) : 0.0
                if shut > 0.003 {
                    items.append(.mesh(name: mover.name + "-lids", cols: mover.cols, rows: mover.rows, vertices: v, alpha: shut))
                }
            }
        }

        // a body whose arm is in front of it is drawn first; one whose arm comes from behind it, last. What he feels lies
        // over his body, and under his painted arm until that has gone; what shows on his face alone is part of him
        func body(_ n: Int) -> [PuppetItem] {
            players[n].bodyItems(feels[players[n].fig.side].flatMap { $0.isWhole || $0.shares(at: t).film <= PuppetFelt.faint ? nil : $0 }, at: t)
        }
        for n in [1, 0] {
            if players[n].fig.armLayer == "front" { items += body(n) }
            if let felt = feels[players[n].fig.side], felt.isWhole, felt.shares(at: t).film > PuppetFelt.faint {
                items.append(felt.item(at: t, alive: alive, off: players[n].offSeat))
            }
        }
        let heldNow = players.compactMap { $0.held }
        let standing = pieces.filter { p in !p.gone && !heldNow.contains { $0 === p } }
        for p in standing {                     // the soft shadows first, all of them on the board
            shadowItem(&items, p)
        }
        for p in heldNow where !p.gone && !p.inHand {
            shadowItem(&items, p)
        }
        // the hands in the order of the rows they are over (the player's first when both are over one)
        let arms = players[0].row <= players[1].row ? [0, 1] : [1, 0]
        // pieces from the far row to the near one, one that is being taken before the one that takes it; `standing` is in
        // id order, which settles a tie. A piece that goes behind those of its own row, or comes out in front of them, does
        // that little by little too: for as long as it takes it stands in both places
        var places: [(piece: PuppetPiece, depth: Double, solid: Double)] = []
        for p in standing {
            let off = p.back + p.front
            if p.back > 0.0 { places.append((p, p.j - 0.01, M.smooth(p.back * 2.0))) }
            if off < 1.0 { places.append((p, p.j, 1.0 - M.smooth(off * 2.0 - 1.0))) }
            if p.front > 0.0 { places.append((p, p.j + 0.01, M.smooth(p.front * 2.0))) }
        }
        let order = places.enumerated().sorted { a, b in
            if a.element.depth != b.element.depth { return a.element.depth < b.element.depth }
            if a.element.piece.i != b.element.piece.i { return a.element.piece.i < b.element.piece.i }
            return a.offset < b.offset
        }.map { $0.element }

        /// How much of a piece is in front of a hand: none, all, or some of it while the hand goes
        /// from its row to the next.
        func before(_ p: PuppetPiece, _ n: Int) -> Double {
            let hand = state[n], x = p.j - p.back - 0.5 - hand.row
            let wide = hand.away <= 0.0 ? 0.0 : Pace.passing * (hand.swing.map { M.smooth($0 / Pace.leaves) } ?? 1.0)
            return wide < 1e-6 ? (x > 0.0 ? 1.0 : 0.0) : M.clamp(x / wide + 0.5)
        }

        /// How solid a piece still is behind the hand that comes next. It goes once the one over the
        /// sleeve is solid: two of them, one on the other, have a harder rim than one.
        func behind(_ p: PuppetPiece, _ next: Int) -> Double {
            next < arms.count ? 1.0 - M.smooth((before(p, arms[next]) - Pace.passed) / (1.0 - Pace.passed)) : 1.0
        }

        /// An arm (with what it holds, when that is off the board), and once more over it, as solid as they
        /// are in front of it, the pieces it is just passing: they come in front of a sleeve (or go behind
        /// it) little by little.
        func passOver(_ n: Int) {
            let player = players[arms[n]]
            if let held = player.held, !held.gone { pieceItem(&items, held, player.fig, player.pose.joints.t) }
            items += player.armItems()
            for (p, _, solid) in order {
                let b = before(p, arms[n]), f = M.smooth(b / Pace.passed) * behind(p, n + 1) * solid
                if b < 1.0, f > 0.003 { pieceItem(&items, p, nil, nil, solid: f) }
            }
        }

        var ai = 0
        for (p, _, solid) in order {
            while ai < arms.count, before(p, arms[ai]) >= 1.0 {
                passOver(ai)
                ai += 1
            }
            let f = behind(p, ai) * solid
            if f > 0.003 { pieceItem(&items, p, nil, nil, solid: f) }
        }
        while ai < arms.count {
            passOver(ai)
            ai += 1
        }
        for n in [1, 0] where players[n].fig.armLayer != "front" {
            items += body(n)
        }
        for player in players {
            if let felt = feels[player.fig.side], felt.isWhole { felt.handOver(&items, of: player.fig.side, at: t, off: player.offSeat) }
        }
        return items
    }

    private func shadowItem(_ items: inout [PuppetItem], _ p: PuppetPiece) {
        let q = footPoint(p.i, p.j)
        let s = squarePx(p.i, p.j) / px
        items.append(.sprite(name: "shadow", x: q.x + 0.14 * px * s, y: q.y + 0.02 * px * s,
                             scale: s * (1 + 0.35 * p.lift), alpha: 0.9 * p.alpha / (1 + 2.4 * p.lift), turn: 0.0))
        let lie = M.smooth((abs(p.tilt) - M.radians(30.0)) / M.radians(40.0))
        if lie > 0.0 {
            // a piece laid down (only a king is): its shadow lies along it, as far as the board goes
            let side = p.tilt > 0 ? 1.0 : -1.0
            let reach = PuppetScene.height[p.kind]! * pieceScale.1 * abs(sin(p.tilt))       // how far it lies, in squares
            for f in [0.3, 0.6, 0.9] {
                let i = p.i + side * f * reach
                if -0.5 <= i && i <= 7.5 {
                    let along = footPoint(i, p.j)
                    items.append(.sprite(name: "shadow", x: along.x + 0.06 * px * s, y: along.y + 0.03 * px * s,
                                         scale: 0.8 * s, alpha: 0.6 * lie * p.alpha, turn: 0.0))
                }
            }
        }
    }

    private func pieceItem(_ items: inout [PuppetItem], _ p: PuppetPiece, _ fig: PuppetFigure?, _ tip: PuppetPoint?, solid: Double = 1.0) {
        let name = String(p.color) + String(p.kind) + (p.color == playerColor ? "A" : "B")
        let s = squarePx(p.i, p.j) / px
        if p.inHand, let fig, let tip {
            // on its way off the board: it hangs from the hand
            let x = tip.x + fig.grip.x
            let y = tip.y + fig.grip.y + PuppetScene.height[p.kind]! * pieceScale.1 * px * s * PuppetScene.grab
            items.append(.sprite(name: name, x: x, y: y, scale: s, alpha: p.alpha, turn: p.tilt))
            return
        }
        let q = footPoint(p.i, p.j, p.lift)
        guard p.grown != nil else {
            items.append(.sprite(name: name, x: q.x, y: q.y, scale: s, alpha: p.alpha * solid, turn: p.tilt))
            return
        }
        for look in p.looks() where look.there > 0.003 {
            let name = String(p.color) + String(look.kind) + (p.color == playerColor ? "A" : "B")
            items.append(.sprite(name: name, x: q.x, y: q.y, scale: s * look.size, alpha: p.alpha * solid * look.there, turn: p.tilt))
        }
    }

    // -- for the drawer

    /// Every mesh this rig has: where its sprite lies in the painting, and its grid.
    func meshInfo() -> [String: PuppetMeshInfo] {
        var out: [String: PuppetMeshInfo] = [:]
        for side in PuppetSide.allCases { out.merge(figs[side]!.meshInfo()) { $1 } }
        for mover in movers {
            let b = mover.box
            let info = PuppetMeshInfo(box: (b[0], b[1], b[2], b[3]), cell: mover.cell, cols: mover.cols, rows: mover.rows)
            out[mover.name] = info
            if mover.blinks != nil { out[mover.name + "-lids"] = info }
        }
        return out
    }

    /// The little films in which the two show what they feel (`feel`).
    func films() -> [PuppetRig.Feeling] {
        PuppetSide.allCases.flatMap { figs[$0]!.feelings.values }.sorted { $0.film < $1.film }
    }

    /// Whether a kit may do without this picture: shut eyes, an animal, a fire's light. What it lacks is
    /// simply not drawn; a player without his body, or a move without its piece, must never be.
    static func canDoWithout(_ name: String) -> Bool {
        name.hasPrefix("mover-") || name.hasPrefix("light-") || name.hasSuffix("-lids")
    }

    /// Every sprite `frame(at:)` can name that is not a mesh: the hands, the pieces, the shadow.
    func spriteNames() -> [String] {
        var out: [String] = []
        for side in PuppetSide.allCases {
            for hn in figs[side]!.hands.keys.sorted() {
                out.append(side.rawValue + "-hand-" + hn)
            }
        }
        out.append(contentsOf: pieceNames)
        out.append("shadow")
        return out
    }

    /// A sprite's anchor in its own pixels: a piece's foot, the shadow's middle, a hand's wrist.
    func spriteAnchor(_ name: String) -> (x: Double, y: Double) {
        if name == "shadow" {
            // the soft oval is (px * 1.6) by (px * 0.7) pixels, cut to whole pixels
            return ((px * 1.6).rounded(.towardZero) / 2.0, (px * 0.7).rounded(.towardZero) / 2.0)
        }
        for side in PuppetSide.allCases {
            let prefix = side.rawValue + "-hand-"
            if name.hasPrefix(prefix), let hd = figs[side]!.hands[String(name.dropFirst(prefix.count))] {
                return (hd.W.x - hd.box[0], hd.W.y - hd.box[1])
            }
        }
        return (pieceFoot.x, pieceFoot.y)
    }
}
