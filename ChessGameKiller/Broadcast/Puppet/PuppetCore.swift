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

        enum CodingKeys: String, CodingKey {
            case shift, protract, grow, always, nod, grip, fade, fist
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

    enum CodingKeys: String, CodingKey {
        case canvas, foot, sprites
        case pxPerSquare = "px_per_square"
    }

    /// True when the scene can read it: a size for a square and a foot that is a point.
    var isSound: Bool { pxPerSquare > 0 && foot.count == 2 }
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

/// What the stage is told: a piece leaves its square, a piece stands on its new one.
struct PuppetEvent {
    enum Kind: String { case lifted, landed }

    let time: Double
    let kind: Kind
    let mover: PuppetSide
    let from: String
    let to: String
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

    private struct ArmAt {
        let s: PuppetPoint, w: PuppetPoint
        let l1: Double, l2: Double, l3: Double
        let hand: Double, lean: Double, shift: Double
    }

    /// Shoulder, wrist, bone lengths and hand angle for a hand tip at `tip`, when the body gives
    /// the share n (0..1) of all it can: lean, slide, shoulder forward, a bigger arm, a flatter hand.
    private func armAt(_ tip: PuppetPoint, _ away: Double, _ n: Double, _ breath: Double, _ sway: Double, _ grip: Double) -> ArmAt {
        let lean = leanMax * n + sway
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
    func reach(_ tip: PuppetPoint, _ away: Double, _ breath: Double = 0.0, _ sway: Double = 0.0, _ grip: Double = 0.0) -> PuppetPose {
        let straight = 1.0 - 0.015 * away       // out over the board the elbow never locks; at home it is as painted

        func gap(_ n: Double) -> Double {
            let q = armAt(tip, away, n, breath, sway, grip)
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
        let q = armAt(tip, away, n, breath, sway, grip)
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
        return p
    }

    /// The pose at the share e of a swing between home (e = 0, as painted) and the hand's tip at
    /// `far`, out over the board (e = 1), made the way an arm does it: the wrist goes over on a low
    /// bow, the elbow follows from it (so it stays on the knee at first and never jumps), and the hand
    /// turns toward the board early.
    func swing(_ far: PuppetPoint, _ e: Double, _ breath: Double = 0.0, _ sway: Double = 0.0, _ grip: Double = 0.0) -> PuppetPose {
        let p1 = reach(far, 1.0, breath, sway, grip)
        if e >= 1.0 { return p1 }
        let p0 = reach(hT, 0.0, breath, sway, 0.0)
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
        return p
    }
}

// MARK: - The pieces

/// One piece on the table (or beside it, once taken).
final class PuppetPiece {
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

    init(_ id: Int, _ color: Character, _ kind: Character, _ i: Double, _ j: Double) {
        self.id = id
        self.color = color
        kind0 = kind
        i0 = i
        j0 = j
        self.kind = kind
        self.i = i
        self.j = j
    }

    func reset() {
        kind = kind0
        i = i0
        j = j0
        lift = 0.0
        alpha = 1.0
        tilt = 0.0
        gone = false
        inHand = false
    }
}

// MARK: - The director

final class PuppetScene {
    /// The set's heights, in squares.
    static let height: [Character: Double] = ["K": 1.47, "Q": 1.01, "B": 1.10, "R": 0.82, "P": 0.62, "N": 0.91]
    /// A hand takes a piece this far up its height.
    static let grab = 0.88

    /// What one step of a hand is.
    enum What { case reach, lower, lift, carry, place, letGo, hop, take, home }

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
        var victim: PuppetPiece?
        var push = 0.0
        var fromWas = false
        var tilt = 0.0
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

    let table: PuppetTable
    let playerColor: Character
    /// Sprite pixels for one square.
    let px: Double
    /// [across, up]: the painted pieces are slim and tall.
    let pieceScale: (Double, Double)
    let figs: [PuppetSide: PuppetFigure]
    private(set) var busyUntil: [PuppetSide: Double] = [.player: 0.0, .rival: 0.0]
    /// When the piece each side last moved stands on its square.
    private(set) var standsAt: [PuppetSide: Double] = [.player: 0.0, .rival: 0.0]
    /// (t0, t1, side, what, data), in the order they start.
    private(set) var steps: [Step] = []
    private(set) var pieces: [PuppetPiece] = []
    /// The square each piece will stand on once every hand is done.
    private var at: [Int: PuppetPiece] = [:]
    /// What the stage is told (a piece lifts, a piece lands), in the order the moves were given.
    private(set) var events: [PuppetEvent] = []
    /// Where each side stands the pieces it has taken, beside the board (as square numbers, like a piece's).
    private let spots: [PuppetSide: [PuppetPoint]]
    private var pile: [PuppetSide: [PuppetPiece]] = [.player: [], .rival: []]
    private var added = 0
    private let pieceFoot: PuppetPoint
    private let pieceNames: [String]

    init(rig: PuppetRig, pieces info: PuppetPieces, playerColor: Character, pieceScale: (Double, Double) = (1.15, 1.6)) {
        let table = PuppetTable(rig.table)
        self.table = table
        self.playerColor = playerColor
        px = info.pxPerSquare
        self.pieceScale = pieceScale
        pieceFoot = P(info.foot[0], info.foot[1])
        pieceNames = info.sprites.keys.sorted()
        var figs: [PuppetSide: PuppetFigure] = [:]
        if let spec = rig.figures["player"] { figs[.player] = PuppetFigure(.player, spec, facing: +1) }
        if let spec = rig.figures["rival"] { figs[.rival] = PuppetFigure(.rival, spec, facing: -1) }
        precondition(figs.count == 2, "A rig needs a player and a rival")
        self.figs = figs
        var spots: [PuppetSide: [PuppetPoint]] = [:]
        for side in PuppetSide.allCases {
            let pts = (side == .player ? rig.table.taken?.player : rig.table.taken?.rival) ?? []
            spots[side] = pts.map { xy in
                let q = table.inverse(xy[0], xy[1])
                return P(q.x - 0.5, q.y - 0.5)
            }
        }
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

    /// placement: ["e4": "wP", ...]. The pieces that are missing from a full set stand beside the
    /// board, with the side that took them.
    func setPosition(_ placement: [String: String]) {
        pieces = []
        at = [:]
        pile = [.player: [], .rival: []]
        for sq in placement.keys.sorted() {
            let cp = Array(placement[sq] ?? "")
            // anything that is not a piece on a square is left out (the workshop's engine would stop)
            guard sq.utf8.count == 2, cp.count == 2, cp[0] == "w" || cp[0] == "b", PuppetScene.height[cp[1]] != nil else { continue }
            let (i, j) = ij(sq)
            let p = PuppetPiece(pieces.count, cp[0], cp[1], Double(i), Double(j))
            pieces.append(p)
            at[key(i, j)] = p
        }
        let full: [(Character, Int)] = [("P", 8), ("N", 2), ("B", 2), ("R", 2), ("Q", 1)]
        for color in "wb" {
            let side: PuppetSide = color == playerColor ? .rival : .player     // who took this colour's pieces
            if spots[side]!.isEmpty { continue }
            var have: [Character: Int] = [:]
            for (k, _) in full { have[k] = 0 }
            for value in placement.values {
                let cp = Array(value)
                if cp.count == 2, cp[0] == color, have[cp[1]] != nil { have[cp[1]]! += 1 }
            }
            var extra = 0                                                       // pawns that became pieces
            for (k, n) in full { extra += max(0, have[k]! - n) }
            for (kind, n0) in full {
                let n = n0 - have[kind]! - (kind == "P" ? extra : 0)
                if n <= 0 { continue }
                for _ in 0..<n {
                    let s = spot(side)!
                    let p = PuppetPiece(pieces.count, color, kind, s.x, s.y)
                    pieces.append(p)
                    pile[side]!.append(p)
                }
            }
        }
    }

    /// Where `side` stands the next piece it takes: its spots in turn, and once they are full a
    /// second row of them, a little to the front.
    private func spot(_ side: PuppetSide) -> PuppetPoint? {
        let spots = self.spots[side]!
        if spots.isEmpty { return nil }
        let k = pile[side]!.count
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

    // -- moves

    /// Schedules one move for `mover`, starting no sooner than t. from/to are squares ("e2"),
    /// capture the square of the piece taken (for en passant the pawn's own square), rook = (from,
    /// to) when castling, promote the new kind. Returns when the piece leaves its square, when it
    /// stands on its new one, and when the hand is home again.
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
        let k = 1.0 / (tempo > 0 ? tempo : 1.0)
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

        func data(_ piece: PuppetPiece?, _ i: Double, _ j: Double) -> StepData {
            var d = StepData()
            d.piece = piece
            d.i = i
            d.j = j
            return d
        }

        func carry(_ piece: PuppetPiece?, _ i0: Double, _ j0: Double, _ i1: Double, _ j1: Double) -> StepData {
            var d = StepData()
            d.piece = piece
            d.i0 = i0
            d.j0 = j0
            d.i1 = i1
            d.j1 = j1
            return d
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
                let rp = at[key(r.i, r.j)]
                add(0.26, .hop, carry(rp, tI, tJ, ri, rj))
                add(0.12, .lower, data(rp, ri, rj))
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
        self.steps.sort { $0.t0 != $1.t0 ? $0.t0 < $1.t0 : $0.order < $1.order }
        let done = steps[steps.count - 1].t1
        busyUntil[mover] = done
        // the move stands once the piece is down, a castled rook too, and a taken piece is off the board
        standsAt[mover] = victim != nil ? tOff : (rook != nil ? max(tLand, tRookLand) : tLand)
        events.append(PuppetEvent(time: tLift, kind: .lifted, mover: mover, from: frm, to: to))
        events.append(PuppetEvent(time: tLand, kind: .landed, mover: mover, from: frm, to: to))
        return (tLift, tLand, done)
    }

    /// A move taken back, or any jump to another position. Returns when the table stands.
    ///
    /// STUB until the workshop's newer engine is ported (its `reset_to`: the hands go home from
    /// wherever they are and every piece glides to its place). For now the pieces simply stand in
    /// the new position and both hands are home, at once.
    @discardableResult
    func resetTo(at t: Double, placement: [String: String]) -> Double {
        steps = []
        events = []
        busyUntil = [.player: t, .rival: t]
        standsAt = [.player: t, .rival: t]
        setPosition(placement)
        return t
    }

    /// The game is over: the loser lays his king down (nobody does after a draw). Returns when his
    /// hand sets out, when the king is down and when the hand is home, or nil when nothing is laid down.
    ///
    /// STUB until the workshop's newer engine is ported (its `end`). For now nothing happens on the table.
    @discardableResult
    func end(at t: Double, loser: PuppetSide?) -> (out: Double, down: Double, home: Double)? {
        nil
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
            }
            if let v = d.victim {               // the piece that is taken is nudged aside as the other comes down
                v.i = d.i + d.push * e
                v.tilt = M.radians(16) * e * (d.push > 0 ? 1 : -1)
            }
            tip = over(d.i, d.j, lift, h)
            row = d.j
            grip = 1.0
        case .letGo:                            // the fingers let go, and the hand rises a little off the piece
            let e = M.ease(u)
            let a0 = over(d.i, d.j, 0.0)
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
            tip = was
            swing = 1.0 - M.ease(u)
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

    /// Everything to draw at time t, back to front. With `alive` false nobody breathes or sways.
    func frame(at t: Double, alive: Bool = true) -> [PuppetItem] {
        for p in pieces { p.reset() }
        var state: [HandState] = PuppetSide.allCases.map { HandState(tip: figs[$0]!.hT) }     // player, rival
        for s in steps {
            if t < s.t0 { break }
            let u = s.t1 > s.t0 ? M.clamp((t - s.t0) / (s.t1 - s.t0)) : 1.0
            step(&state[s.side == .player ? 0 : 1], s.side, s.what, s.d, u)
        }

        var items: [PuppetItem] = []
        var poses: [(fig: PuppetFigure, pose: PuppetPose, row: Double, held: PuppetPiece?)] = []
        for (n, side) in PuppetSide.allCases.enumerated() {
            let fig = figs[side]!
            let st = state[n]
            let ph = side == .player ? 0.0 : 1.7
            let breath = alive ? 0.0035 * sin(2 * Double.pi * t / 4.3 + ph) : 0.0
            let sway = alive ? M.radians(0.22) * sin(2 * Double.pi * t / 7.1 + ph * 1.3) : 0.0
            var pose: PuppetPose
            if let swing = st.swing {
                pose = fig.swing(st.tip, swing, breath, sway, st.grip)
            } else {
                pose = fig.reach(st.tip, st.away, breath, sway, st.grip)
            }
            if alive {
                pose.nod += M.radians(0.35) * sin(2 * Double.pi * t / 5.3 + ph)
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
                let a = 1 - M.smooth(M.vdist(pose.joints.t, fig.hT) / fig.patchSpan)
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
            let f = fig.rest != nil ? M.clamp((M.vdist(pose.joints.t, fig.hT) - fig.fadeFrom) / (fig.fadeTo - fig.fadeFrom)) : 1.0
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
                let travel = M.vdist(tp, fig.hT)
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
