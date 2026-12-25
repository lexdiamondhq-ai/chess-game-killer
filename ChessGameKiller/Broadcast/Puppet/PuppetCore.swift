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

    static func radians(_ degrees: Double) -> Double {
        degrees * (Double.pi / 180.0)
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

// MARK: - The kit's two files

/// rig.json: where each sprite goes, the joints, and how much every corner of a body's grid leans
/// with the torso and nods with the head (made by the workshop's rig_bake.py).
struct PuppetRig: Decodable {
    struct Figure: Decodable {
        let arm: Arm
        let body: Body
        let reach: Reach?
    }

    struct Joints: Decodable {
        let S: [Double]
        let E: [Double]
        let W: [Double]
        let T: [Double]
    }

    struct Hand: Decodable {
        let box: [Double]
        let W: [Double]
        let T: [Double]
        let scale: Double?
    }

    struct Stretch: Decodable {
        let upper: Double?
        let fore: Double?
        let hand: Double?
    }

    struct Rest: Decodable {
        let box: [Double]
        /// true: a whole arm that bends softly at the elbow; false: a forearm.
        let upper: Bool?
        let elbowSoft: Double?
        let wristSoft: Double?

        enum CodingKeys: String, CodingKey {
            case box, upper
            case elbowSoft = "elbow_soft"
            case wristSoft = "wrist_soft"
        }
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
        let rest: Rest?
        let patch: Bool?
        let cover: Bool?

        enum CodingKeys: String, CodingKey {
            case box, joints, home, layer, shoulder, bend, scale, stretch, grid, hands, rest, patch, cover
            case acrossHome = "across_home"
            case handHome = "hand_home"
            case elbowSoft = "elbow_soft"
            case wristSoft = "wrist_soft"
        }
    }

    struct Body: Decodable {
        let box: [Double]
        let grid: Double
        let cols: Int
        let rows: Int
        let hip: [Double]
        let neck: [Double]
        let wTorso: [[Double]]
        let wHead: [[Double]]

        enum CodingKeys: String, CodingKey {
            case box, grid, cols, rows, hip, neck
            case wTorso = "w_torso"
            case wHead = "w_head"
        }
    }

    struct Reach: Decodable {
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
        /// How much of the small watching movements this figure makes (1 unless the rig says; 0: none).
        let life: Double?
        /// How far a hand at rest goes with the body when it leans to watch (1 for a hand at the face).
        let homeFollows: Double?

        enum CodingKeys: String, CodingKey {
            case shift, protract, grow, always, nod, grip, fade, fist, life
            case homeFollows = "home_follows"
            case leanMax = "lean_max"
            case stretchMax = "stretch_max"
            case stretchUpper = "stretch_upper"
            case stretchFore = "stretch_fore"
            case handNear = "hand_near"
            case handFar = "hand_far"
            case fadeSpan = "fade_span"
            case patchSpan = "patch_span"
            case swingBow = "swing_bow"
            case swingThin = "swing_thin"
            case handLead = "hand_lead"
            case fistTurn = "fist_turn"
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

    /// True when the rig has everything the scene reads by its place in a list: two figures, a
    /// board with four corners, pairs that are pairs, a weight for every corner of a body's grid.
    /// `PuppetScene.init` takes this for granted: a kit that is not sound must not be staged.
    var isSound: Bool {
        func pair(_ p: [Double]?) -> Bool { p.map { $0.count == 2 } ?? true }
        guard table.quad.count == 4, table.quad.allSatisfy({ $0.count == 2 }), table.margin.count == 3 else { return false }
        guard (table.taken?.player ?? []).allSatisfy({ $0.count == 2 }),
              (table.taken?.rival ?? []).allSatisfy({ $0.count == 2 }) else { return false }
        for side in PuppetSide.allCases {
            guard let f = figures[side.rawValue] else { return false }
            let a = f.arm, b = f.body
            guard a.box.count == 4, b.box.count == 4, b.grid > 0, b.cols > 0, b.rows > 0, (a.grid ?? 14) > 0 else { return false }
            guard [a.joints.S, a.joints.E, a.joints.W, a.joints.T, a.home.S, a.home.E, a.home.W, a.home.T, b.hip, b.neck]
                .allSatisfy({ $0.count == 2 }) else { return false }
            guard pair(a.shoulder), pair(f.reach?.grip), pair(f.reach?.fade), pair(f.reach?.fist) else { return false }
            guard b.wTorso.count == b.rows + 1, b.wHead.count == b.rows + 1,
                  b.wTorso.allSatisfy({ $0.count == b.cols + 1 }), b.wHead.allSatisfy({ $0.count == b.cols + 1 }) else { return false }
            if let rest = a.rest, rest.box.count != 4 { return false }
            for hand in (a.hands ?? [:]).values where hand.box.count != 4 || hand.W.count != 2 || hand.T.count != 2 { return false }
        }
        return true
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
    var joints: (s: PuppetPoint, e: PuppetPoint, w: PuppetPoint, t: PuppetPoint) = (P(0, 0), P(0, 0), P(0, 0), P(0, 0))
    /// The share (0...1) of all the body can give: lean, slide, shoulder forward.
    var body = 0.0
    var away = 0.0
    var stretch = 1.0
    var across = 1.0
    var handK = 1.0
    var grip = 0.0
    /// Where the hand rests right now: as painted, or gone with the body by as much as it leans to watch.
    var home = PuppetPoint(0, 0)
}

/// A cut-out arm on a grid. Every corner goes with the bone it is nearest to (upper arm, forearm,
/// hand) and blends between two bones at their joint.
struct PuppetLimb {
    /// Which bones it has: a whole arm that bends softly at the elbow (the painted arm, which hardly
    /// moves), a stiff upper arm, or a forearm (with a hand that bends softly at the wrist).
    enum Bones { case whole, upper, fore }

    let box: [Double]
    let cell: Double
    let S: PuppetPoint
    let E: PuppetPoint
    let W: PuppetPoint
    let T: PuppetPoint
    let cols: Int
    let rows: Int
    private let at: [PuppetPoint]
    private let wf: [Double]
    private let wh: [Double]

    init(box: [Double], joints: (PuppetPoint, PuppetPoint, PuppetPoint, PuppetPoint), cell: Double = 14,
         elbowSoft: Double = 28, wristSoft: Double = 12, bones: Bones = .whole, hand: Bool = true) {
        self.box = box
        self.cell = cell
        (S, E, W, T) = joints
        cols = Int((box[2] / cell).rounded(.up))
        rows = Int((box[3] / cell).rounded(.up))
        var at: [PuppetPoint] = [], wf: [Double] = [], wh: [Double] = []
        at.reserveCapacity((rows + 1) * (cols + 1))
        for r in 0...rows {
            for c in 0...cols {
                let p = P(box[0] + Double(c) * cell, box[1] + Double(r) * cell)
                let d1 = M.segDist(p, S, E), d2 = M.segDist(p, E, W), d3 = M.segDist(p, W, T)
                at.append(p)
                if bones == .upper {            // a stiff piece: all of it goes with the upper arm
                    wf.append(0.0)
                    wh.append(0.0)
                    continue
                }
                wf.append(bones == .whole ? M.smooth(0.5 + (d1 - d2) / (2.0 * elbowSoft)) : 1.0)
                wh.append(hand ? M.smooth(0.5 + (d2 - d3) / (2.0 * wristSoft)) : 0.0)
            }
        }
        self.at = at
        self.wf = wf
        self.wh = wh
    }

    /// The grid for these joints: [x0, y0, x1, y1, ...].
    func vertices(_ joints: (s: PuppetPoint, e: PuppetPoint, w: PuppetPoint, t: PuppetPoint), _ across: Double = 1.0) -> [Double] {
        let b1 = PuppetBone(S, E, joints.s, joints.e, across)
        let b2 = PuppetBone(E, W, joints.e, joints.w, across)
        let b3 = PuppetBone(W, T, joints.w, joints.t, across)
        var out: [Double] = []
        out.reserveCapacity(at.count * 2)
        for k in 0..<at.count {
            let p = at[k], f = wf[k], h = wh[k]
            var x = 0.0, y = 0.0
            if f < 1 {
                let q = b1.apply(p)
                x = q.x
                y = q.y
            }
            if f > 0 {
                var fore = b2.apply(p)
                if h > 0 {
                    let hand = b3.apply(p)
                    fore = P(fore.x + (hand.x - fore.x) * h, fore.y + (hand.y - fore.y) * h)
                }
                x = x + (fore.x - x) * f
                y = y + (fore.y - y) * f
            }
            out.append(x)
            out.append(y)
        }
        return out
    }
}

/// Takes the bone a-b of the cut-out to a2-b2: a turn, a stretch along the bone, and `across` it.
struct PuppetBone {
    let ax: Double, ay: Double, bx: Double, by: Double
    let c: Double, s: Double, c2: Double, s2: Double
    let k: Double, across: Double

    init(_ a: PuppetPoint, _ b: PuppetPoint, _ a2: PuppetPoint, _ b2: PuppetPoint, _ across: Double) {
        let d = M.vsub(b, a), d2 = M.vsub(b2, a2)
        let len = M.vlen(d), len2 = M.vlen(d2)
        let l = len == 0 ? 1.0 : len, l2 = len2 == 0 ? 1.0 : len2
        let ang = M.angleOf(d), ang2 = M.angleOf(d2)
        ax = a.x
        ay = a.y
        bx = a2.x
        by = a2.y
        c = cos(-ang)
        s = sin(-ang)
        c2 = cos(ang2)
        s2 = sin(ang2)
        k = l2 / l
        self.across = across
    }

    func apply(_ p: PuppetPoint) -> PuppetPoint {
        let x = p.x - ax, y = p.y - ay
        let lx = (x * c - y * s) * k, ly = (x * s + y * c) * across
        return P(bx + lx * c2 - ly * s2, by + lx * s2 + ly * c2)
    }
}

/// One player: a body on a grid that leans about the hip and nods about the neck, and an arm of
/// three bones (upper arm, forearm, hand) that reaches by bending at the elbow.
final class PuppetFigure {
    struct Hand {
        let W: PuppetPoint
        let T: PuppetPoint
        let box: [Double]
        let scale: Double
        let len: Double
        let angle: Double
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
    let wTorso: [[Double]]
    let wHead: [[Double]]
    let armBox: [Double]
    let armLayer: String
    let jS: PuppetPoint, jE: PuppetPoint, jW: PuppetPoint, jT: PuppetPoint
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
    let elbowSoft: Double
    let wristSoft: Double
    let armCell: Double
    /// Hands that swap on the wrist: name -> wrist and tip in its own cut-out, length, angle, scale.
    let hands: [String: Hand]
    let arm: PuppetLimb
    let armU: PuppetLimb
    /// The arm as painted, at home: it moves with the same joints and gives way to the reaching arm.
    let rest: PuppetLimb?
    /// The painting itself lies over the arm while the hand is home.
    let patch: Bool
    /// The body's own cloth over the shoulder, drawn over the upper arm.
    let cover: Bool
    let leanMax: Double
    /// How far the torso slides toward the table.
    let shiftMax: Double
    /// How far the shoulder comes forward.
    let protractMax: Double
    /// The arm a little bigger at full reach.
    let growMax: Double
    let stretchUpper: Double
    let stretchFore: Double
    /// The hand's angle close by, and at full stretch.
    let handNear: Double
    let handFar: Double
    /// The share of the body that comes along on any move.
    let always: Double
    let nodMax: Double
    /// From the hand's tip to the piece's head in it.
    let grip: PuppetPoint
    /// Between these distances from home the painted arm gives way.
    let fadeFrom: Double
    let fadeTo: Double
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
    /// How much of the small watching movements he makes.
    let life: Double
    /// A hand that rests at the face (a fist under the chin) goes with the body when it leans to
    /// watch; one that rests on a knee or on the table stays where it is.
    let homeFollows: Double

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
        wTorso = b.wTorso
        wHead = b.wHead
        let a = spec.arm
        armBox = a.box
        armLayer = a.layer
        let J = a.joints, H = a.home
        jS = P(J.S[0], J.S[1])
        jE = P(J.E[0], J.E[1])
        jW = P(J.W[0], J.W[1])
        jT = P(J.T[0], J.T[1])
        hS = P(H.S[0], H.S[1])
        hE = P(H.E[0], H.E[1])
        hW = P(H.W[0], H.W[1])
        hT = P(H.T[0], H.T[1])
        rS = a.shoulder.map { P($0[0], $0[1]) } ?? hS
        bend = a.bend ?? 1
        scale = a.scale ?? 1.0
        let st = a.stretch
        reachLen = (M.vdist(jS, jE) * scale * (st?.upper ?? 1.0),
                    M.vdist(jE, jW) * scale * (st?.fore ?? 1.0),
                    M.vdist(jW, jT) * scale * (st?.hand ?? 1.0))
        homeLen = (M.vdist(hS, hE), M.vdist(hE, hW), M.vdist(hW, hT))
        homeAcross = (homeLen.1 + homeLen.2) / (M.vdist(jE, jW) + M.vdist(jW, jT))
        acrossHome = a.acrossHome ?? homeAcross
        handHome = a.handHome ?? acrossHome
        homeHand = M.angleOf(M.vsub(hT, hW))
        reachHand = M.angleOf(M.vsub(jT, jW))
        elbowSoft = a.elbowSoft ?? 28
        wristSoft = a.wristSoft ?? 12
        armCell = a.grid ?? 14
        var hands: [String: Hand] = [:]
        for (name, hd) in a.hands ?? [:] {
            let w = P(hd.W[0], hd.W[1]), t = P(hd.T[0], hd.T[1])
            let k = hd.scale ?? 1.0
            hands[name] = Hand(W: w, T: t, box: hd.box, scale: k, len: M.vdist(w, t) * k, angle: M.angleOf(M.vsub(t, w)))
        }
        self.hands = hands
        let cut = (jS, jE, jW, jT)
        arm = PuppetLimb(box: armBox, joints: cut, cell: armCell, elbowSoft: elbowSoft, wristSoft: wristSoft,
                         bones: .fore, hand: hands.isEmpty)
        armU = PuppetLimb(box: armBox, joints: cut, cell: armCell, elbowSoft: elbowSoft, wristSoft: wristSoft,
                          bones: .upper, hand: false)
        if let r0 = a.rest {
            rest = PuppetLimb(box: r0.box, joints: (hS, hE, hW, hT), cell: armCell,
                              elbowSoft: r0.elbowSoft ?? elbowSoft, wristSoft: r0.wristSoft ?? wristSoft,
                              bones: (r0.upper ?? true) ? .whole : .fore)
        } else {
            rest = nil
        }
        patch = a.patch ?? false
        cover = a.cover ?? false
        let r = spec.reach
        leanMax = M.radians(r?.leanMax ?? 8)
        shiftMax = r?.shift ?? 0.0
        protractMax = r?.protract ?? 0.0
        growMax = r?.grow ?? 1.0
        stretchUpper = r?.stretchUpper ?? r?.stretchMax ?? 1.0
        stretchFore = r?.stretchFore ?? r?.stretchMax ?? 1.0
        handNear = r?.handNear.map(M.radians) ?? reachHand
        handFar = r?.handFar.map(M.radians) ?? reachHand
        always = r?.always ?? 0.12
        nodMax = M.radians(r?.nod ?? 3.0)
        let g = r?.grip ?? [0.0, 0.0]
        grip = P(g[0], g[1])
        let fd = r?.fade ?? [0.0, r?.fadeSpan ?? 70.0]
        fadeFrom = fd[0]
        fadeTo = fd[1]
        patchSpan = r?.patchSpan ?? 8.0
        let fi = r?.fist ?? [60.0, 170.0]
        fistFrom = fi[0]
        fistTo = fi[1]
        swingBow = r?.swingBow ?? -0.10
        swingThin = r?.swingThin ?? 1.6
        handLead = r?.handLead ?? 2.2
        fistTurn = (r?.fistTurn).flatMap { $0.count < 2 ? nil : (M.radians($0[0]), M.radians($0[1])) }
        life = r?.life ?? 1.0
        let atFace = hT.y < neck.y + 0.25 * (hip.y - neck.y)
        homeFollows = r?.homeFollows ?? (atFace ? 1.0 : 0.0)
    }

    // -- the body

    /// Where a point of the upper body goes: a turn about the hip, a breath, a slide toward the table.
    func withTorso(_ p: PuppetPoint, _ lean: Double, _ shift: Double, _ breath: Double) -> PuppetPoint {
        let q = M.rotateAbout(p, hip, facing * lean)
        return P(q.x + facing * shift, hip.y + (q.y - hip.y) * (1.0 + breath))
    }

    func bodyVertices(_ lean: Double, _ shift: Double, _ nod: Double, _ breath: Double) -> [Double] {
        var out: [Double] = []
        out.reserveCapacity((rows + 1) * (cols + 1) * 2)
        let bx = box[0], by = box[1]
        let n = withTorso(neck, lean, shift, breath)
        for r in 0...rows {
            let wtRow = wTorso[r], whRow = wHead[r]
            let y = by + Double(r) * cell
            for c in 0...cols {
                let x = bx + Double(c) * cell
                let wt = wtRow[c]
                if wt <= 0 {
                    out.append(x)
                    out.append(y)
                    continue
                }
                var q = withTorso(P(x, y), lean, shift, breath)
                let wh = whRow[c]
                if wh > 0 {
                    let h = M.rotateAbout(q, n, facing * nod)
                    q = P(q.x + (h.x - q.x) * wh, q.y + (h.y - q.y) * wh)
                }
                out.append(x + (q.x - x) * wt)
                out.append(y + (q.y - y) * wt)
            }
        }
        return out
    }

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

    private struct ArmAt {
        let s: PuppetPoint, w: PuppetPoint
        let l1: Double, l2: Double, l3: Double
        let hand: Double, lean: Double, shift: Double
    }

    /// Shoulder, wrist, bone lengths and hand angle for a hand tip at `tip`, when the body gives
    /// the share n (0..1) of all it can: lean, slide, shoulder forward, a bigger arm, a flatter hand.
    /// `life` is a lean of its own, on top: the body watching the game.
    private func armAt(_ tip: PuppetPoint, _ away: Double, _ n: Double, _ breath: Double, _ sway: Double, _ grip: Double,
                       _ life: Double) -> ArmAt {
        let lean = leanMax * n + sway + life
        let shift = shiftMax * n
        let grow = 1.0 + (growMax - 1.0) * n
        let l1 = M.lerp(homeLen.0, reachLen.0, away) * grow
        let l2 = M.lerp(homeLen.1, reachLen.1, away) * grow
        let l3 = M.lerp(homeLen.2, handLen(grip), away) * grow
        let out = handNear + M.wrapAngle(handFar - handNear) * n
        let hand = homeHand + M.wrapAngle(out - homeHand) * away
        var s = withTorso(M.vlerp(hS, rS, M.smooth(away)), lean, shift, breath)
        s = P(s.x + facing * protractMax * n, s.y)
        let w = P(tip.x - l3 * cos(hand), tip.y - l3 * sin(hand))
        return ArmAt(s: s, w: w, l1: l1, l2: l2, l3: l3, hand: hand, lean: lean, shift: shift)
    }

    /// The pose for a hand whose tip is at `tip`. `away` runs from 0 (the hand at home, as painted)
    /// to 1 (out over the board). The body gives as little as lets the arm get there.
    func reach(_ tip0: PuppetPoint, _ away: Double, _ breath: Double = 0.0, _ sway: Double = 0.0, _ grip: Double = 0.0,
               _ life: Double = 0.0) -> PuppetPose {
        let straight = 1.0 - 0.015 * away       // out over the board the elbow never locks; at home it is as painted
        let home = homeTip(life)
        var tip = tip0
        if away < 1.0 && life != 0.0 && homeFollows > 0.0 {     // a hand at the face goes with the face
            tip = P(tip.x + (home.x - hT.x) * (1.0 - away), tip.y + (home.y - hT.y) * (1.0 - away))
        }

        func gap(_ n: Double) -> Double {
            let q = armAt(tip, away, n, breath, sway, grip, life)
            return M.vdist(q.s, q.w) - (q.l1 + q.l2) * straight
        }

        let lo = always * away
        var n: Double
        if gap(lo) <= 0 {
            n = lo
        } else if gap(1.0) > 0 {
            n = 1.0
        } else {
            var a = lo, b = 1.0
            for _ in 0..<14 {
                let m = (a + b) * 0.5
                if gap(m) > 0 {
                    a = m
                } else {
                    b = m
                }
            }
            n = b
        }
        let q = armAt(tip, away, n, breath, sway, grip, life)
        let s = q.s
        var w = q.w, l1 = q.l1, l2 = q.l2
        let l3 = q.l3, hand = q.hand
        var d = M.vdist(s, w)
        var stretch = 1.0
        if d > (l1 + l2) * straight {           // still too far: the sleeve gives a little, then the hand falls short
            let extra = d / straight - (l1 + l2)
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
        let e = (e1.y > e2.y) == (bend > 0) ? e1 : e2
        let t = P(w.x + l3 * cos(hand), w.y + l3 * sin(hand))
        var p = PuppetPose()
        p.lean = q.lean
        p.shift = q.shift
        p.breath = breath
        p.away = away
        p.body = n
        p.stretch = stretch
        p.grip = grip
        p.nod = nodMax * n
        p.joints = (s, e, w, t)
        let grow = 1.0 + (growMax - 1.0) * n
        p.across = M.lerp(acrossHome, scale, away) * grow * (1.0 + 0.3 * (stretch - 1.0))
        p.handK = M.lerp(handHome, scale, away) * grow
        p.home = home
        return p
    }

    /// The pose at the share e of a swing between home (e = 0, as painted) and the hand's tip at
    /// `far`, out over the board (e = 1), made the way an arm does it: the wrist goes over on a low
    /// bow, the elbow follows from it (so it stays on the knee at first and never jumps), and the hand
    /// turns toward the board early.
    func swing(_ far: PuppetPoint, _ e: Double, _ breath: Double = 0.0, _ sway: Double = 0.0, _ grip: Double = 0.0,
               _ life: Double = 0.0) -> PuppetPose {
        let p1 = reach(far, 1.0, breath, sway, grip, life)
        if e >= 1.0 { return p1 }
        let p0 = reach(hT, 0.0, breath, sway, 0.0, life)
        if e <= 0.0 { return p0 }
        let n = p1.body * e
        let lean = M.lerp(p0.lean, p1.lean, e), shift = M.lerp(p0.shift, p1.shift, e)
        var s = withTorso(M.vlerp(hS, rS, M.smooth(e)), lean, shift, breath)
        s = P(s.x + facing * protractMax * n, s.y)
        let w = M.arc(p0.joints.w, p1.joints.w, e, swingBow)
        let b0 = [M.vsub(p0.joints.e, p0.joints.s), M.vsub(p0.joints.w, p0.joints.e), M.vsub(p0.joints.t, p0.joints.w)]
        let b1 = [M.vsub(p1.joints.e, p1.joints.s), M.vsub(p1.joints.w, p1.joints.e), M.vsub(p1.joints.t, p1.joints.w)]
        var l1 = M.lerp(M.vlen(b0[0]), M.vlen(b1[0]), e)
        var l2 = M.lerp(M.vlen(b0[1]), M.vlen(b1[1]), e)
        let l3 = M.lerp(M.vlen(b0[2]), M.vlen(b1[2]), e)
        var d = M.vdist(s, w)
        if d > (l1 + l2) * 0.999 {              // the bow asks for a little more arm than there is: the sleeve gives
            let k = d / ((l1 + l2) * 0.999)
            (l1, l2) = (l1 * k, l2 * k)
        }
        d = max(d, abs(l1 - l2) + 1e-3)
        let a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
        let hgt = sqrt(max(l1 * l1 - a * a, 0.0))
        let ux = (w.x - s.x) / d, uy = (w.y - s.y) / d
        let e1 = P(s.x + a * ux - hgt * uy, s.y + a * uy + hgt * ux)
        let e2 = P(s.x + a * ux + hgt * uy, s.y + a * uy - hgt * ux)
        let el = (e1.y > e2.y) == (bend > 0) ? e1 : e2
        // the hand turns toward the board ahead of the arm, as a hand does that knows where it is going
        let h0 = M.angleOf(b0[2]), h1 = M.angleOf(b1[2])
        let hand = h0 + M.wrapAngle(h1 - h0) * (1.0 - pow(1.0 - e, handLead))
        let t = P(w.x + l3 * cos(hand), w.y + l3 * sin(hand))
        let th = M.smooth(e * swingThin)        // the sleeve and the hand get their own size early in the swing
        var p = PuppetPose()
        p.lean = lean
        p.shift = shift
        p.breath = breath
        p.body = n
        p.grip = grip
        p.away = e
        p.stretch = M.lerp(1.0, p1.stretch, e)
        p.nod = M.lerp(p0.nod, p1.nod, e)
        p.joints = (s, el, w, t)
        p.across = M.lerp(p0.across, p1.across, th)
        p.handK = M.lerp(p0.handK, p1.handK, th)
        p.home = p0.home
        return p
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
    /// Leaning, in radians (pushed aside, or a king laid down).
    var tilt = 0.0
    var gone = false
    /// While a hand carries it off the board.
    var inHand = false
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
        }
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
    enum What { case reach, lower, lift, carry, place, back, tip, letGo, hop, take, home }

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
        /// `place`, a move taken back: the kind the piece stops being (it is the pawn it was again).
        var demote: Character?
        var victim: PuppetPiece?
        var push = 0.0
        var fromWas = false
        var tilt = 0.0
        /// `back`: how high the piece was when the position was put back, and how high its bow is.
        var lift0 = 0.0
        var bow = 0.0
        /// `tip`: how far the king turns, and how far from its middle the edge of its base is.
        var turn = 0.0
        var base = 0.0
        /// `letGo`: where the hand starts from, when that is not over the piece's square.
        var at: PuppetPoint?
        /// `home`: from the middle of a swing (after `resetTo`), how long, and the speed it keeps
        /// for a moment: (x and y in pixels a second, swing a second, the seconds it lasts).
        var e0: Double?
        var dur = 0.0
        var coast: (vx: Double, vy: Double, sv: Double, tau: Double)?
    }

    struct Step {
        let t0: Double
        let t1: Double
        let side: PuppetSide
        let what: What
        let d: StepData
        /// The order the steps were added in: two that start together keep it.
        let order: Int
    }

    /// Where a hand is: its tip, how far out it is, the row it is over, what it holds, how closed
    /// it is, and how far along a swing (nil when it is not swinging).
    struct HandState {
        var tip: PuppetPoint
        var away = 0.0
        var row = 8.0
        var held: PuppetPiece?
        var grip = 0.0
        var swing: Double?
    }

    /// One move the hands were given: when the hand set out, when the piece left its square, when
    /// it stood, when the hand was home, and whether it took a piece.
    struct Move {
        let mover: PuppetSide
        let t0: Double
        let lift: Double
        let land: Double
        let done: Double
        let capture: Bool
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
    /// The small movements of the one who watches (see `lifeAt`). Off: the numbers of the engine before it had them.
    var life = true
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
        func add(_ dur: Double, _ what: What, _ d: StepData) -> Double {
            let start = steps.last?.t1 ?? t0
            steps.append(Step(t0: start, t1: start + dur * k, side: mover, what: what, d: d, order: added))
            added += 1
            return start + dur * k
        }

        let fI = Double(fi), fJ = Double(fj), tI = Double(ti), tJ = Double(tj)
        add(0.50 + 0.20 * far, .reach, data(piece, fI, fJ))
        add(0.14, .lower, data(piece, fI, fJ))
        let tLift = add(0.13, .lift, data(piece, fI, fJ))
        add(0.26 + 0.24 * way, .carry, carry(piece, fI, fJ, tI, tJ))
        var victim: PuppetPiece?
        if let capture {
            let c = ij(capture)
            victim = at[key(c.i, c.j)]
        }
        let push = (victim != nil && capture == to) ? (mover == .player ? 0.42 : -0.42) : 0.0
        var place = data(piece, tI, tJ)
        place.promote = promote
        place.victim = push != 0 ? victim : nil
        place.push = push
        let tLand = add(0.15, .place, place)
        add(0.10, .letGo, data(piece, tI, tJ))
        var last = (tI, tJ)
        var tOff = 0.0
        var tRookLand = 0.0
        if let victim, let capture {
            let c = ij(capture)
            let ci = Double(c.i), cj = Double(c.j)
            // over to the piece that is taken (nudged aside, or for en passant the pawn that was passed)
            add(capture != to ? 0.22 : 0.14, .hop, carry(victim, tI, tJ, ci + push, cj))
            var lower = data(victim, ci + push, cj)
            lower.fromWas = true
            add(0.11, .lower, lower)
            var take = data(victim, ci + push, cj)
            take.tilt = M.radians(16) * (push > 0 ? 1 : (push < 0 ? -1 : 0))
            tOff = add(0.14, .take, take)
            if let s = spot(mover) {            // it is stood beside the board, on the taker's side
                victim.slot = freeSlot(mover)
                let off = M.clamp(M.vdist(footPoint(ci + push, cj), footPoint(s.x, s.y)) / 300.0)
                add(0.30 + 0.24 * off, .carry, carry(victim, ci + push, cj, s.x, s.y))
                add(0.15, .place, data(victim, s.x, s.y))
                add(0.10, .letGo, data(victim, s.x, s.y))
                add(0.52 + 0.2 * far, .home, data(nil, s.x, s.y))
                pile[mover]!.append(victim)
            } else {
                add(0.46 + 0.2 * far, .home, data(victim, ci + push, cj))
            }
            at[key(c.i, c.j)] = nil
        } else {
            if let rook {
                let r = ij(rook.from), s = ij(rook.to)
                let ri = Double(r.i), rj = Double(r.j), si = Double(s.i), sj = Double(s.j)
                rp = at[key(r.i, r.j)]
                add(0.26, .hop, carry(rp, tI, tJ, ri, rj))
                var lower = data(rp, ri, rj)
                lower.fromWas = true            // from where the hop left the hand
                add(0.12, .lower, lower)
                add(0.12, .lift, data(rp, ri, rj))
                add(0.30, .carry, carry(rp, ri, rj, si, sj))
                tRookLand = add(0.14, .place, data(rp, si, sj))
                add(0.10, .letGo, data(rp, si, sj))
                at[key(r.i, r.j)] = nil
                if let rp { at[key(s.i, s.j)] = rp }
                last = (si, sj)
            }
            add(0.52 + 0.2 * far, .home, data(nil, last.0, last.1))
        }
        at[key(fi, fj)] = nil
        if let piece { at[key(ti, tj)] = piece }
        self.steps.append(contentsOf: steps)
        sortSteps()
        let done = steps[steps.count - 1].t1
        busyUntil[mover] = done
        // the move stands once the piece is down, a castled rook too, and a taken piece is off the board
        standsAt[mover] = victim != nil ? tOff : (rook != nil ? max(tLand, tRookLand) : tLand)
        events.append(PuppetEvent(time: tLift, kind: .lifted, mover: mover, from: frm, to: to))
        events.append(PuppetEvent(time: tLand, kind: .landed, mover: mover, from: frm, to: to))
        moves.append(Move(mover: mover, t0: t0, lift: tLift, land: tLand, done: done, capture: victim != nil))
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
        // what goes where, in order: (piece, from, to, the kind it stops being)
        var back: [(p: PuppetPiece, a: PuppetPoint, b: PuppetPoint, demote: Character?)] = []
        if let rook = h.rook, let rp {
            let a = ij(rook.to), b = ij(rook.from)
            back.append((rp, P(Double(a.i), Double(a.j)), P(Double(b.i), Double(b.j)), nil))
        }
        back.append((piece, P(Double(ti), Double(tj)), P(Double(fi), Double(fj)), h.promote))
        if let victim, let capture = h.capture {
            let c = ij(capture)
            back.append((victim, spotAt(mover, victim.slot ?? 0), P(Double(c.i), Double(c.j)), nil))
        }
        let far = M.clamp(M.vdist(footPoint(back[0].a.x, back[0].a.y), fig.hT) / 520.0)
        var steps: [Step] = []

        @discardableResult
        func add(_ dur: Double, _ what: What, _ d: StepData) -> Double {
            let start = steps.last?.t1 ?? t0
            steps.append(Step(t0: start, t1: start + dur * k, side: mover, what: what, d: d, order: added))
            added += 1
            return start + dur * k
        }

        var tLift = t0, tLand = t0, tStand = t0
        for (n, item) in back.enumerated() {
            let p = item.p, a = item.a, b = item.b
            if n == 0 {
                add(0.50 + 0.20 * far, .reach, data(p, a.x, a.y))
                add(0.14, .lower, data(p, a.x, a.y))
            } else {
                let l = back[n - 1].b
                let over = M.clamp(M.vdist(footPoint(l.x, l.y), footPoint(a.x, a.y)) / 300.0)
                add(0.16 + 0.22 * over, .hop, carry(p, l.x, l.y, a.x, a.y))
                var lower = data(p, a.x, a.y)
                lower.fromWas = true
                add(0.12, .lower, lower)
            }
            let lifted = add(0.13, .lift, data(p, a.x, a.y))
            let way = M.clamp(M.vdist(footPoint(a.x, a.y), footPoint(b.x, b.y)) / 300.0)
            add(0.26 + 0.24 * way, .carry, carry(p, a.x, a.y, b.x, b.y))
            var place = data(p, b.x, b.y)
            place.demote = item.demote
            tStand = add(0.15, .place, place)
            add(0.10, .letGo, data(p, b.x, b.y))
            if p === piece {
                tLift = lifted
                tLand = tStand
            }
        }
        let l = back[back.count - 1].b
        add(0.52 + 0.2 * far, .home, data(nil, l.x, l.y))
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
        self.steps.append(contentsOf: steps)
        sortSteps()
        let done = steps[steps.count - 1].t1
        busyUntil[mover] = done
        standsAt[mover] = tStand
        events.append(PuppetEvent(time: tLift, kind: .lifted, mover: mover, from: h.to, to: h.frm, back: true))
        events.append(PuppetEvent(time: tLand, kind: .landed, mover: mover, from: h.to, to: h.frm, back: true))
        moves.append(Move(mover: mover, t0: t0, lift: tLift, land: tLand, done: done, capture: false))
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
    /// is, the row it is over, what it holds; and it moves the pieces that the step moves.
    private func step(_ st: inout HandState, _ side: PuppetSide, _ what: What, _ d: StepData, _ u: Double) {
        let fig = figs[side]!
        let gx = fig.grip.x, gy = fig.grip.y
        let hover = 0.55                        // how high the hand flies over a piece before it comes down
        let p = d.piece
        let hgt = p.map { PuppetScene.height[$0.kind]! } ?? 1.0

        func over(_ i: Double, _ j: Double, _ lift: Double = 0.0, _ h: Double? = nil) -> PuppetPoint {
            let q = grabPoint(h ?? hgt, i, j, lift)
            return P(q.x - gx, q.y - gy)
        }

        var held: PuppetPiece?
        let was = st.tip, grip0 = st.grip       // where the step before left the hand, and how closed it was
        var grip = grip0
        var swing: Double?
        let tip: PuppetPoint
        let away = 1.0
        let row: Double
        switch what {
        case .reach:                            // the arm swings out from home to over the piece
            tip = over(d.i, d.j, hover)
            swing = M.ease(u)
            row = M.lerp(8.0, d.j, M.smooth(u))
            grip = 0.0
        case .lower:
            tip = M.vlerp(d.fromWas ? was : over(d.i, d.j, hover), over(d.i, d.j), M.ease(u))
            row = d.j
            grip = M.lerp(grip0, 1.0, M.smooth(u * 1.15))      // the fingers close as the hand comes down
        case .lift:
            let lift = 0.45 * M.ease(u)
            if let p {
                p.lift = lift
                held = p
            }
            tip = over(d.i, d.j, lift)
            row = d.j
            grip = 1.0
        case .carry:
            let e = M.ease(u)
            let i = M.lerp(d.i0, d.i1, e), j = M.lerp(d.j0, d.j1, e)
            let far = M.clamp(abs(d.i1 - d.i0) / 5.0 + abs(d.j1 - d.j0) / 7.0)
            let lift = 0.45 + (0.30 + 0.45 * far) * sin(Double.pi * e)
            if let p {
                p.i = i
                p.j = j
                p.lift = lift
                held = p
            }
            tip = over(i, j, lift)
            row = j
            grip = 1.0
        case .place:
            let e = M.ease(u)
            let lift = 0.45 * (1 - e)
            var h = hgt
            if let p {
                p.i = d.i
                p.j = d.j
                p.lift = lift
                held = u < 1 ? p : nil
                if let promote = d.promote {
                    h = M.lerp(PuppetScene.height[p.kind0]!, PuppetScene.height[promote]!, M.smooth((u - 0.3) / 0.4))
                    if u >= 0.5 { p.kind = promote }
                }
                if let demote = d.demote {      // a move taken back: the piece is the pawn it was again
                    h = M.lerp(PuppetScene.height[demote]!, PuppetScene.height[p.kind0]!, M.smooth((u - 0.3) / 0.4))
                    if u >= 0.5 { p.kind = p.kind0 }
                }
            }
            if let v = d.victim {               // the piece that is taken is nudged aside as the other comes down
                v.i = d.i + d.push * e
                v.tilt = M.radians(16) * e * (d.push > 0 ? 1 : -1)
            }
            tip = over(d.i, d.j, lift, h)
            row = d.j
            grip = 1.0
        case .back:                             // the position was put back while this piece was in the hand: it is taken to where it belongs
            let e = M.ease(u)
            let i = M.lerp(d.i0, d.i1, e), j = M.lerp(d.j0, d.j1, e)
            let lift = M.lerp(d.lift0, 0.45, e) + d.bow * sin(Double.pi * e)
            if let p {
                p.i = i
                p.j = j
                p.lift = lift
                held = p
            }
            tip = over(i, j, lift)
            row = j
            grip = 1.0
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
            grip = 1.0
        case .letGo:                            // the fingers let go, and the hand rises a little off the piece
            let e = M.ease(u)
            let a0 = d.at ?? over(d.i, d.j, 0.0)
            tip = P(a0.x, a0.y - 0.35 * squarePx(d.i, d.j) * e)
            row = d.j
            grip = 1.0 - M.smooth(u * 1.3)
        case .hop:
            tip = M.arc(was, over(d.i1, d.j1, hover * 0.6), M.ease(u), -0.10)
            row = M.lerp(d.j0, d.j1, M.ease(u))
            grip = M.lerp(grip0, 0.0, M.smooth(u * 2.0))
        case .take:
            let lift = 0.45 * M.ease(u)
            if let p {
                p.i = d.i
                p.lift = lift
                held = p
                p.tilt = d.tilt * (1 - M.ease(u))               // it stands up straight in the hand
            }
            tip = over(d.i, d.j, lift)
            row = d.j
            grip = 1.0
        case .home:                             // the arm swings back from where it was
            var e0 = d.e0 ?? 1.0                // ... also from the middle of a swing (after resetTo)
            var far = was
            if let c = d.coast {                // it keeps the speed it had, and loses it fast
                let run = c.tau * (1.0 - exp(-u * d.dur / c.tau))
                far = P(was.x + c.vx * run, was.y + c.vy * run)
                e0 = M.clamp(e0 + c.sv * run)
            }
            tip = far
            swing = e0 * (1.0 - M.ease(u))
            row = M.lerp(d.j, 8.0, M.smooth(u))
            if let p {                          // a taken piece goes home in the hand and is put away
                held = p
                p.inHand = true
                p.alpha = 1 - M.smooth((u - 0.45) / 0.4)
                p.gone = u >= 1
                grip = 1.0
            } else {
                grip = M.lerp(grip0, 0.0, M.smooth(u * 2.5))
            }
        }
        st.tip = tip
        st.away = away
        st.row = row
        st.held = held
        st.grip = grip
        st.swing = swing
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

    /// The small movements of a player beyond his own reach: he watches the other's hand set a
    /// piece down (a nod toward the board), starts a little when a piece of his is taken, leans in
    /// while it is his move, and hangs his head once his king is down. In radians. Only what has
    /// begun by t counts, so it is the same whether the moves were given ahead of time or as they happen.
    private func lifeRaw(_ side: PuppetSide, _ t: Double) -> (lean: Double, nod: Double) {
        let deg = PuppetScene.lifeDegrees
        var lean = 0.0, nod = 0.0, watch = 0.0
        var land: Double?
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
            if x >= 0.0 && m.land > resetAt && (land == nil || m.land > land!) {
                land = m.land
            }
        }
        nod += M.radians(deg.watchNod) * watch
        if let land {
            var think = M.smooth((t - land - 0.5) / 2.5)
            for m in moves where m.mover == side && land < m.t0 && m.t0 <= t {
                think *= 1.0 - M.smooth((t - m.t0) / 0.4)
            }
            if let over {
                think *= 1.0 - M.smooth((t - over.t) / 0.6)
            }
            lean += M.radians(deg.thinkLean) * think
        }
        if let over, over.loser == side {
            nod += M.radians(deg.lostNod) * M.smooth((t - over.down) / 0.9)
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
            p.glide = PuppetPiece.Glide(how: .appear, i: p.i0, j: p.j0, lift: 0.0, t0: t, t1: t + 0.3, tilt: 0.0, kind: p.kind0, alpha: 0.0)
            return t + 0.3
        }
        let way = hypot(src.i - p.i0, src.j - p.j0)
        if way < 1e-6 && src.lift < 1e-6 && abs(src.tilt) < 1e-6 && src.kind == p.kind0 && src.alpha >= 1.0 {
            return t                            // it stands where it stood
        }
        let dur = 0.30 + 0.12 * M.clamp(way / 4.0)
        p.glide = PuppetPiece.Glide(how: .from, i: src.i, j: src.j, lift: src.lift, t0: t, t1: t + dur, tilt: src.tilt, kind: src.kind, alpha: src.alpha)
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
        let state = run(t)                      // ... and now (the pieces are left as they are at t)
        let wasLife = PuppetSide.allCases.map { lifeWhole($0, t) }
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
            p.glide = PuppetPiece.Glide(how: .vanish, i: q.i, j: q.j, lift: q.lift, t0: t, t1: t + 0.3, tilt: q.tilt, kind: q.kind, alpha: q.alpha)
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
                let way = M.clamp(M.vdist(footPoint(c.ci, c.cj, c.cl), footPoint(c.ti, c.tj, 0.45)) / 300.0)
                let far = M.clamp(M.vdist(footPoint(c.ti, c.tj), fig.hT) / 520.0)
                let t1 = t + 0.20 + 0.26 * way
                let t2 = t1 + 0.15, t3 = t1 + 0.25
                let t4 = t3 + 0.52 + 0.2 * far
                hand0[side] = HandState(tip: st.tip, away: 1.0, row: st.row, held: nil, grip: st.grip, swing: nil)
                var back = carry(c.p, c.ci, c.cj, c.ti, c.tj)
                back.lift0 = c.cl
                back.bow = 0.2 * way
                push(t, t1, side, .back, back)
                push(t1, t2, side, .place, data(c.p, c.ti, c.tj))
                push(t2, t3, side, .letGo, data(c.p, c.ti, c.tj))
                push(t3, t4, side, .home, data(nil, c.ti, c.tj))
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
            hand0[side] = HandState(tip: st.tip, away: 1.0, row: st.row, held: nil, grip: st.grip, swing: st.swing)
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
        resetAt = t
        for (n, side) in PuppetSide.allCases.enumerated() {
            let raw = lifeRaw(side, t)
            lifeCarry[side] = (t, wasLife[n].lean - raw.lean, wasLife[n].nod - raw.nod)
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
    /// file: on the board where the two squares are free (toward the middle, or toward his own
    /// edge), or over the edge of the board when it stands on the last row, its head on the table;
    /// of the ways open to it, the one where the fewest pieces stand in front of it. Where it would
    /// lie hidden behind other pieces, or has no room at all, he first carries it to the nearest
    /// square of the board where it lies in plain view. Nobody does after a draw (`loser` nil). The
    /// king stays down until `setPosition` or `resetTo`. Returns when his hand sets out, when the
    /// king is down and when the hand is home, or nil when nothing is laid down.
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
        let t0 = max(t, busyUntil[loser]!, standsAt[other]! + 0.5)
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

        // where it can lie: on the board toward the middle, on the board toward his own edge, over his
        // own edge, over the far edge; of these, the way it is hidden least, the earlier one first
        let all: [(w: Int, deg: Double, need: Int)] = [(-out, 86.0, 2), (out, 86.0, 2), (out, 97.0, 1), (-out, 97.0, 1)]
        let ways = all.filter { room($0.w) == $0.need }
        var way = out, deg = 86.0
        if !ways.isEmpty {
            var best = 0, least = cover(ways[0].w)
            for k in 1..<ways.count {
                let c = cover(ways[k].w)
                if c < least {
                    best = k
                    least = c
                }
            }
            way = ways[best].w
            deg = ways[best].deg
        }
        // Where it stands it may have no room to lie, or would lie hidden behind other pieces (a king
        // on his last row falls over the edge, behind the pieces his side has taken). Then he picks it
        // up and lays it down on the board where it is in plain view: the nearest square with two free
        // squares beside it along the file and fewer pieces in front, its head toward himself if it can be.
        var li = ki, lj = kj                    // the square it is laid down from
        let hidden = ways.isEmpty ? 99 : cover(way)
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
                deg = 86.0
            }
        }
        let turn = Double(way) * M.radians(deg), base = 0.30
        let kI = Double(ki), kJ = Double(kj), lI = Double(li), lJ = Double(lj)
        let far = M.clamp(M.vdist(footPoint(kI, kJ), fig.hT) / 520.0)
        var steps: [Step] = []

        @discardableResult
        func add(_ dur: Double, _ what: What, _ d: StepData) -> Double {
            let start = steps.last?.t1 ?? t0
            steps.append(Step(t0: start, t1: start + dur, side: loser, what: what, d: d, order: added))
            added += 1
            return start + dur
        }

        add(0.56 + 0.20 * far, .reach, data(king, kI, kJ))
        add(0.18, .lower, data(king, kI, kJ))
        if li != ki || lj != kj {               // carried to where it will lie
            let off = M.clamp(M.vdist(footPoint(kI, kJ), footPoint(lI, lJ)) / 300.0)
            add(0.14, .lift, data(king, kI, kJ))
            add(0.34 + 0.26 * off, .carry, carry(king, kI, kJ, lI, lJ))
            add(0.18, .place, data(king, lI, lJ))
        }
        var tip = data(king, lI, lJ)
        tip.turn = turn
        tip.base = base
        let tDown = add(0.50, .tip, tip)
        let head = tipped(PuppetScene.height["K"]!, lI, lJ, turn, base).head
        var letGo = data(king, lI, lJ)
        letGo.at = P(head.x - fig.grip.x, head.y - fig.grip.y)
        add(0.16, .letGo, letGo)
        let tHome = add(0.60 + 0.20 * far, .home, data(nil, lI, lJ))
        self.steps.append(contentsOf: steps)
        sortSteps()
        busyUntil[loser] = tHome
        over = (t0, loser, tDown)
        events.append(PuppetEvent(time: tDown, kind: .kingDown, mover: loser, from: "", to: ""))
        return (t0, tDown, tHome)
    }

    /// Everything to draw at time t, back to front. With `alive` false nobody breathes, sways or watches.
    func frame(at t: Double, alive: Bool = true) -> [PuppetItem] {
        let state = run(t)

        var items: [PuppetItem] = []
        var poses: [(fig: PuppetFigure, pose: PuppetPose, row: Double, held: PuppetPiece?)] = []
        for (n, side) in PuppetSide.allCases.enumerated() {
            let fig = figs[side]!
            let st = state[n]
            let ph = side == .player ? 0.0 : 1.7
            let breath = alive ? 0.0035 * sin(2 * Double.pi * t / 4.3 + ph) : 0.0
            let sway = alive ? M.radians(0.22) * sin(2 * Double.pi * t / 7.1 + ph * 1.3) : 0.0
            let living = (alive && life) ? lifeAt(side, t, st) : (0.0, 0.0)
            var pose: PuppetPose
            if let swing = st.swing {
                pose = fig.swing(st.tip, swing, breath, sway, st.grip, living.0)
            } else {
                pose = fig.reach(st.tip, st.away, breath, sway, st.grip, living.0)
            }
            if alive {
                pose.nod += M.radians(0.35) * sin(2 * Double.pi * t / 5.3 + ph)
                pose.nod += living.1
            }
            poses.append((fig, pose, st.row, st.held))
        }

        var bodyGrid: [[Double]?] = [nil, nil]

        func body(_ n: Int) {
            let (fig, pose, _, _) = poses[n]
            let name = fig.side.rawValue
            let v = fig.bodyVertices(pose.lean, pose.shift, pose.nod, pose.breath)
            bodyGrid[n] = v
            items.append(.mesh(name: name + "-body", cols: fig.cols, rows: fig.rows, vertices: v, alpha: 1.0))
            if fig.patch {
                let a = 1 - M.smooth(M.vdist(pose.joints.t, pose.home) / fig.patchSpan)
                if a > 0.003 {
                    items.append(.mesh(name: name + "-patch", cols: fig.cols, rows: fig.rows, vertices: v, alpha: a))
                }
            }
        }

        func arm(_ n: Int) {
            let (fig, pose, _, held) = poses[n]
            let name = fig.side.rawValue
            if let held, !held.gone {
                pieceItem(&items, held, fig, pose.joints.t)
            }
            // the reaching arm comes in under the painted one, which then lets go: no see-through moment
            let f = fig.rest != nil ? M.clamp((M.vdist(pose.joints.t, pose.home) - fig.fadeFrom) / (fig.fadeTo - fig.fadeFrom)) : 1.0
            var a = M.smooth(M.clamp(f * 2.0))
            if a > 0.003 {                      // the upper arm, under the hand and the forearm
                items.append(.mesh(name: name + "-armu", cols: fig.armU.cols, rows: fig.armU.rows,
                                   vertices: fig.armU.vertices(pose.joints, pose.across), alpha: a))
                if fig.cover, let grid = bodyGrid[n] {      // the coat lies over the shoulder joint
                    items.append(.mesh(name: name + "-cover", cols: fig.cols, rows: fig.rows, vertices: grid, alpha: a))
                }
            }
            if a > 0.003, !fig.hands.isEmpty {
                // the hand on the wrist: a fist near home, open on the way, pinching when it takes a piece.
                // Each is whole while it has half the say or more, so nothing shows through as they swap.
                let w = pose.joints.w, tp = pose.joints.t
                let travel = M.vdist(tp, pose.home)
                let ang = M.angleOf(M.vsub(tp, w))
                var fist = 0.0
                if fig.hands["fist"] != nil {
                    if let ft = fig.fistTurn {
                        let turn = abs(M.wrapAngle(ang - fig.homeHand))
                        fist = 1.0 - M.clamp((turn - ft.0) / (ft.1 - ft.0))
                    } else {
                        fist = 1.0 - M.clamp((travel - fig.fistFrom) / (fig.fistTo - fig.fistFrom))
                    }
                }
                let share: [(String, Double)] = [("open", (1.0 - fist) * (1.0 - pose.grip)),
                                                 ("pinch", (1.0 - fist) * pose.grip), ("fist", fist)]
                for (hn, part) in share {
                    // a swap is quick, like a cut between two drawings. The one with half the say or more
                    // is whole, so nothing shows through; the other one is on its way in or out
                    guard let hd = fig.hands[hn] else { continue }
                    let ha = M.smooth(M.clamp((part - 0.3) / 0.2)) * a
                    if ha > 0.003 {
                        items.append(.sprite(name: name + "-hand-" + hn, x: w.x, y: w.y, scale: pose.handK * hd.scale,
                                             alpha: ha, turn: ang - hd.angle))
                    }
                }
            }
            if a > 0.003 {
                items.append(.mesh(name: name + "-arm", cols: fig.arm.cols, rows: fig.arm.rows,
                                   vertices: fig.arm.vertices(pose.joints, pose.across), alpha: a))
            }
            a = 1.0 - M.smooth(M.clamp(f * 2.0 - 1.0))
            if let rest = fig.rest, a > 0.003 {
                // the painted hand keeps its own length (a fist is shorter than an open hand)
                let (s, e, w, tp) = pose.joints
                let len = M.vdist(w, tp)
                let hl = len == 0 ? 1.0 : len
                let rel = pose.across / fig.acrossHome
                let k = fig.homeLen.2 * rel / hl
                let t0 = P(w.x + (tp.x - w.x) * k, w.y + (tp.y - w.y) * k)
                items.append(.mesh(name: name + "-rest", cols: rest.cols, rows: rest.rows,
                                   vertices: rest.vertices((s, e, w, t0), rel), alpha: a))
            }
        }

        // a body whose arm is in front of it is drawn first; one whose arm comes from behind it, last
        for n in [1, 0] where poses[n].fig.armLayer == "front" {
            body(n)
        }
        let heldNow = poses.compactMap { $0.held }
        let standing = pieces.filter { p in !p.gone && !heldNow.contains { $0 === p } }
        for p in standing {                     // the soft shadows first, all of them on the board
            shadowItem(&items, p)
        }
        for p in heldNow where !p.gone && !p.inHand {
            shadowItem(&items, p)
        }
        // the hands in the order of the rows they are over (the player's first when both are over one)
        let arms = poses[0].row <= poses[1].row ? [0, 1] : [1, 0]
        var ai = 0
        // pieces from the far row to the near one; `standing` is in id order, which settles a tie
        let order = standing.enumerated().sorted { a, b in
            if a.element.j != b.element.j { return a.element.j < b.element.j }
            if a.element.i != b.element.i { return a.element.i < b.element.i }
            return a.offset < b.offset
        }
        for (_, p) in order {
            while ai < arms.count, poses[arms[ai]].row < p.j - 0.5 {
                arm(arms[ai])
                ai += 1
            }
            pieceItem(&items, p, nil, nil)
        }
        while ai < arms.count {
            arm(arms[ai])
            ai += 1
        }
        for n in [1, 0] where poses[n].fig.armLayer != "front" {
            body(n)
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

    private func pieceItem(_ items: inout [PuppetItem], _ p: PuppetPiece, _ fig: PuppetFigure?, _ tip: PuppetPoint?) {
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
        items.append(.sprite(name: name, x: q.x, y: q.y, scale: s, alpha: p.alpha, turn: p.tilt))
    }

    // -- for the drawer

    /// Every mesh this rig has: where its sprite lies in the painting, and its grid.
    func meshInfo() -> [String: PuppetMeshInfo] {
        var out: [String: PuppetMeshInfo] = [:]
        for side in PuppetSide.allCases {
            let fig = figs[side]!
            let name = side.rawValue
            let body = PuppetMeshInfo(box: (fig.box[0], fig.box[1], fig.box[2], fig.box[3]), cell: fig.cell, cols: fig.cols, rows: fig.rows)
            out[name + "-body"] = body
            if fig.patch { out[name + "-patch"] = body }
            if fig.cover { out[name + "-cover"] = body }
            let b = fig.armBox
            out[name + "-arm"] = PuppetMeshInfo(box: (b[0], b[1], b[2], b[3]), cell: fig.arm.cell, cols: fig.arm.cols, rows: fig.arm.rows)
            out[name + "-armu"] = PuppetMeshInfo(box: (b[0], b[1], b[2], b[3]), cell: fig.armU.cell, cols: fig.armU.cols, rows: fig.armU.rows)
            if let rest = fig.rest {
                let r = rest.box
                out[name + "-rest"] = PuppetMeshInfo(box: (r[0], r[1], r[2], r[3]), cell: rest.cell, cols: rest.cols, rows: rest.rows)
            }
        }
        return out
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
