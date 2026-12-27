import Foundation

// A player's arm: the pictures it is made of, and how they go with his bones.
//
// Every picture lies on a grid. Each corner of the grid goes with the upper arm, the forearm or the
// hand, softly from one to the next, and what he wears on that shoulder goes with his body besides
// (`PuppetLimb`, `PuppetWholeArm`).
//
// An arm that comes away from a chin turns over on its way out, and no cut-out that only bends can
// show that. So a kit may have a row of pictures of it, one for every bit of the way (`PuppetTurn`),
// and the arm goes the way a real one went (`PuppetWay`). A sleeve folds quite differently round a
// bent elbow and a straight one, so there is a second row, of upper arms alone, by how far the elbow
// is bent (`PuppetSleeve`). No picture lies quite as the next one does: each takes on the shape of
// its neighbour, bit by bit, while the neighbour comes in over it (`PuppetMelt`).
//
// Like PuppetCore.swift this follows the workshop's Python engine, and is checked against it number
// by number. `PuppetPortrait` draws with it.

private typealias P = PuppetPoint
private typealias M = PuppetMath

/// Shoulder, elbow, wrist, the hand's tip.
typealias PuppetJoints = (s: PuppetPoint, e: PuppetPoint, w: PuppetPoint, t: PuppetPoint)

// MARK: - Bones

/// Takes the bone a-b of the cut-out to a2-b2: a turn, a stretch along the bone, and `across` it.
struct PuppetBone {
    private let from: PuppetPoint, to: PuppetPoint
    private let c: Double, s: Double, c2: Double, s2: Double
    /// How long it is in the cut-out and now, and how much of its length that is.
    private let len: Double, len2: Double, k: Double
    private let across: Double

    init(_ a: PuppetPoint, _ b: PuppetPoint, _ a2: PuppetPoint, _ b2: PuppetPoint, _ across: Double) {
        let d = M.vsub(b, a), d2 = M.vsub(b2, a2)
        let long = M.vlen(d), long2 = M.vlen(d2)
        let ang = M.angleOf(d), ang2 = M.angleOf(d2)
        from = a
        to = a2
        len = long == 0 ? 1.0 : long
        len2 = long2 == 0 ? 1.0 : long2
        k = len2 / len
        c = cos(-ang)
        s = sin(-ang)
        c2 = cos(ang2)
        s2 = sin(ang2)
        self.across = across
    }

    func apply(_ p: PuppetPoint) -> PuppetPoint {
        let q = seen(p)
        return put(q.along * k, q.aside * across)
    }

    /// The same for a forearm with a plate on it. One that points at us looks short, but its skin more
    /// so than the plate, whose rim is `rim` px from the wrist: that keeps the share `slides` of what
    /// the rest loses, and slides over the crook of the elbow.
    func apply(_ p: PuppetPoint, rim: Double, slides: Double) -> PuppetPoint {
        guard rim > 0, k < across else { return apply(p) }
        let q = seen(p)
        let hard = k + slides * (across - k), skin = (len2 - rim * hard) / (len - rim)
        let far = len - q.along                 // so far from the wrist
        let now = far <= rim ? far * hard : far <= len ? rim * hard + (far - rim) * skin : len2 + (far - len) * k
        return put(len2 - now, q.aside * across)
    }

    /// Where a point of the cut-out is, counted from the bone's beginning: along it, and aside.
    private func seen(_ p: PuppetPoint) -> (along: Double, aside: Double) {
        let x = p.x - from.x, y = p.y - from.y
        return (x * c - y * s, x * s + y * c)
    }

    private func put(_ along: Double, _ aside: Double) -> PuppetPoint {
        P(to.x + along * c2 - aside * s2, to.y + along * s2 + aside * c2)
    }
}

/// How a corner goes with his body: by which share, and with what of the body.
private struct Worn {
    let share: Double
    let hold: PuppetHold

    /// - Parameter shares: one for each corner of a grid. Nil for the corners that the arm has to itself.
    static func all(_ shares: [Double], _ at: [PuppetPoint], _ hold: (PuppetPoint) -> PuppetHold) -> [Worn?] {
        zip(shares, at).map { share, p in share > 0.0 ? Worn(share: share, hold: hold(p)) : nil }
    }
}

// MARK: - Limbs

/// A cut-out arm on a grid. Every corner goes with the bone it is nearest to (upper arm, forearm,
/// hand) and blends between two bones at their joint.
struct PuppetLimb {
    /// Which bones it has: a whole arm that bends softly at the elbow, a stiff upper arm, or a forearm
    /// (with a hand that bends softly at the wrist).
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
    private var wf: [Double]
    /// How much of each corner goes with the hand.
    private(set) var wh: [Double]
    private var worn: [Worn?] = []
    private var rim = 0.0
    private var slides = 0.0

    /// `own`: the corners' weights when the rig brings them (forearm, hand), instead of what the joints say.
    init(box: [Double], joints: PuppetJoints, cell: Double, elbowSoft: Double, wristSoft: Double, bones: Bones = .whole,
         hand: Bool = true, own: (wf: [Double], wh: [Double])? = nil) {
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
        self.wf = own?.wf ?? wf
        self.wh = own?.wh ?? wh
    }

    /// One of the rig's own pictures.
    /// - Parameter slides: how much of its length a plate on the forearm keeps (`PuppetBone.apply`).
    init(_ cut: PuppetRig.Cut, bones: Bones = .whole, hand: Bool = true, slides: Double = 0.0) {
        self.init(box: cut.box, joints: cut.joints.points, cell: cut.grid, elbowSoft: cut.elbowSoft ?? PuppetFigure.elbowSoft,
                  wristSoft: cut.wristSoft ?? PuppetFigure.wristSoft, bones: bones, hand: hand)
        rim = cut.rim ?? 0.0
        self.slides = slides
        if let held = cut.held {
            // something stiff in the hand (a quill) goes with the hand alone, however near to the sleeve
            // or the shoulder it comes
            wf = zip(wf, held).map { $0 + (1.0 - $0) * $1 }
            wh = zip(wh, held).map { $0 + (1.0 - $0) * $1 }
        }
    }

    /// The picture also has what he wears on that shoulder (its plates, the cloth they lie on).
    /// - Parameters:
    ///   - shares: how much of each corner goes with the body; the rest goes with the arm.
    ///   - hold: with what of the body a point goes.
    func wearing(_ shares: [Double]?, _ hold: (PuppetPoint) -> PuppetHold) -> PuppetLimb {
        guard let shares else { return self }
        var limb = self
        limb.worn = Worn.all(shares, at, hold)
        return limb
    }

    /// The grid for these joints: [x0, y0, x1, y1, ...].
    /// - Parameters:
    ///   - hand: how broad the hand is, when it is not as the arm.
    ///   - body: the body that carries what is worn.
    func vertices(_ joints: PuppetJoints, _ across: Double = 1.0, hand: Double? = nil, on body: PuppetStance? = nil) -> [Double] {
        let b1 = PuppetBone(S, E, joints.s, joints.e, across)
        let b2 = PuppetBone(E, W, joints.e, joints.w, across)
        let b3 = PuppetBone(W, T, joints.w, joints.t, hand ?? across)
        return M.grid(at.count) { k in
            let p = at[k], f = wf[k], h = wh[k]
            var q = f < 1 ? b1.apply(p) : P(0, 0)
            if f > 0 {
                var fore = b2.apply(p, rim: rim, slides: slides)
                if h > 0 { fore = M.vlerp(fore, b3.apply(p), h) }
                q = M.vlerp(q, fore, f)
            }
            if let body, !worn.isEmpty, let w = worn[k] {
                q = M.turnTo(joints.s, q, body.place(w.hold), w.share)
            }
            return q
        }
    }
}

/// The arm that reaches, all of one piece: shoulder, upper arm and forearm as one picture has them, on
/// one grid. Every corner goes with the body (so that nothing comes apart at the shoulder), with the
/// upper arm or with the forearm, and softly from the one to the next, round the joint between them.
struct PuppetWholeArm {
    let box: [Double]
    let cell: Double
    let cols: Int
    let rows: Int
    private let S: PuppetPoint, E: PuppetPoint, W: PuppetPoint
    private let at: [PuppetPoint]
    private let withFore: [Double]
    private let worn: [Worn?]
    /// The body's own cloth lies over its shoulder ...
    let covered: Bool
    /// ... which looks otherwise at rest: that goes as the painting over his arm goes.
    let coverHome: Bool
    /// What one sees inside its cuff is a picture of its own, for when the upper arm comes from another one.
    let cuff: Bool
    /// A plate on the forearm keeps so much of its length when that looks shorter (`PuppetBone.apply`).
    private let slides: Double
    /// Between these shares of the way out its upper arm becomes its own, however far the elbow is bent.
    let flat: (from: Double, to: Double)?
    /// As thick as this at home, beside the painted arm, and itself once it is out.
    private let slim: Double

    init(_ spec: PuppetRig.Whole, _ hold: (PuppetPoint) -> PuppetHold) {
        box = spec.box
        cell = spec.grid
        let joints = spec.joints.points
        (S, E, W) = (joints.s, joints.e, joints.w)
        cols = Int((box[2] / cell).rounded(.up))
        rows = Int((box[3] / cell).rounded(.up))
        var at: [PuppetPoint] = []
        for r in 0...rows {
            for c in 0...cols { at.append(P(box[0] + Double(c) * cell, box[1] + Double(r) * cell)) }
        }
        self.at = at
        withFore = spec.withFore
        let off = spec.off ?? [0.0, 0.0]        // from the picture it was cut from to the painting
        worn = Worn.all(spec.withBody, at.map { P($0.x + off[0], $0.y + off[1]) }, hold)
        covered = spec.covered ?? false
        coverHome = spec.coverHome ?? false
        cuff = spec.cuff ?? false
        slides = spec.slides ?? 0.0
        flat = spec.flat.map { ($0[0], $0[1]) }
        slim = spec.slim ?? 1.0
    }

    /// The grid of all of it: [x0, y0, x1, y1, ...].
    func vertices(_ pose: PuppetPose, on body: PuppetStance) -> [Double] {
        let joints = pose.joints, across = pose.across * width(pose)
        let b1 = PuppetBone(S, E, joints.s, joints.e, across), b2 = PuppetBone(E, W, joints.e, joints.w, across)
        return M.grid(at.count) { k in
            let p = at[k], f = withFore[k]
            var q = f >= 1.0 ? b2.apply(p) : b1.apply(p)
            if f > 0.0, f < 1.0 { q = M.turnTo(joints.e, q, b2.apply(p), f) }
            if let w = worn[k] { q = M.turnTo(joints.s, q, body.place(w.hold), w.share) }
            return q
        }
    }

    /// The same grid for the forearm's own layer: that lies over the crook of the elbow and does not bend.
    func foreVertices(_ pose: PuppetPose) -> [Double] {
        let w = pose.joints.w, across = pose.across * width(pose)
        var e = pose.joints.e
        let k = M.vdist(e, w) / M.vdist(E, W)
        if slides > 0.0, k < pose.across { e = M.vlerp(w, e, 1.0 + slides * (pose.across - k) / k) }
        let bone = PuppetBone(E, W, e, w, across)
        return M.grid(at.count) { bone.apply(at[$0]) }
    }

    /// How thick it is beside the painted look of the arm: that one is as thick as the painting has it.
    private func width(_ pose: PuppetPose) -> Double {
        M.lerp(slim, 1.0, M.smooth(pose.away * 1.6))
    }
}

// MARK: - An arm that turns over

/// How a picture goes over into its neighbour: how far each of its corners has gone when it lies as
/// that one does, measured when its bone and its hand pointed where `bone` and `hand` say.
struct PuppetMelt {
    private let way: [Double]
    private let bone: Double
    private let hand: Double?

    init(_ spec: PuppetRig.Melt) {
        way = spec.d
        bone = M.radians(spec.dir)
        hand = spec.hand.map(M.radians)
    }

    /// The corners of a grid, each gone the share u of its way.
    /// - Parameters:
    ///   - now: where the bone points now. The way turns with it.
    ///   - palm: where the hand points now, and how much of it each corner goes with: by as much its way turns with the hand.
    func drift(_ v: [Double], _ u: Double, bone now: Double, palm: (points: Double, share: [Double])? = nil) -> [Double] {
        guard v.count == way.count else { return v }
        let c = cos(now - bone) * u, s = sin(now - bone) * u
        var dc = 0.0, ds = 0.0
        if let palm, let hand {
            dc = cos(palm.points - hand) * u - c
            ds = sin(palm.points - hand) * u - s
        }
        let share = hand == nil ? nil : palm?.share
        return M.grid(v.count / 2) { k in
            let x = way[2 * k], y = way[2 * k + 1], h = share?[k] ?? 0.0
            let a = c + dc * h, b = s + ds * h
            return P(v[2 * k] + a * x - b * y, v[2 * k + 1] + b * x + a * y)
        }
    }
}

/// A part of an arm that is tucked in while his hand is near home (a sleeve under the fur on his shoulder, the
/// rim of a cuff behind his forearm), and comes out from there as the hand goes.
struct PuppetTuck {
    private let way: PuppetMelt
    private let from: Double, to: Double

    init(_ spec: PuppetRig.Tuck.Part) {
        way = PuppetMelt(spec.way)
        (from, to) = (spec.span[0], spec.span[1])
    }

    /// - Parameters:
    ///   - v: the corners of its grid as they lie on the arm.
    ///   - bone: where its bone points.
    ///   - away: how far the hand is from home.
    ///   - out: 1 while the hand is at work over the board, however near to its home that is.
    func tucked(_ v: [Double], bone: Double, away: Double, out: Double) -> [Double] {
        let u = 1.0 - max(M.smooth(M.clamp((away - from) / (to - from))), out)
        return u > 0.0 ? way.drift(v, u, bone: bone) : v
    }
}

/// The way a real arm went from its rest out over the board: where elbow, wrist and fingertip were at
/// each share of it. Where that way ends is not where he reaches now: what is missing comes in along
/// the way, for all three alike, so that the elbow goes in one sweep to every square.
struct PuppetWay {
    /// Elbow, wrist, tip: across and down.
    private let tracks: [(x: PuppetTrack, y: PuppetTrack)]
    private let begins: [PuppetPoint], ends: [PuppetPoint]
    /// How much of what is missing has come in by then.
    private let pace: PuppetTrack

    /// - Parameter keys: [share of the way, elbow x, y, wrist x, y, tip x, y, pace], at least two of them.
    init(_ keys: [[Double]]) {
        func track(_ n: Int) -> PuppetTrack { PuppetTrack(keys.map { [$0[0], $0[n]] }) }
        tracks = [1, 3, 5].map { (track($0), track($0 + 1)) }
        begins = [1, 3, 5].map { P(keys[0][$0], keys[0][$0 + 1]) }
        ends = [1, 3, 5].map { P(keys[keys.count - 1][$0], keys[keys.count - 1][$0 + 1]) }
        pace = track(7)
    }

    /// Elbow, wrist and tip at the share e of the way from the pose at home to the pose over the board.
    func at(_ e: Double, from home: PuppetJoints, to far: PuppetJoints) -> (e: PuppetPoint, w: PuppetPoint, t: PuppetPoint) {
        let b = pace.at(e), g = 1.0 - M.smooth(e)
        func joint(_ k: Int, _ home: PuppetPoint, _ far: PuppetPoint) -> PuppetPoint {
            let miss = M.vsub(far, ends[k]), moved = M.vsub(home, begins[k])        // (he breathes and moves at home)
            return P(tracks[k].x.at(e) + moved.x * g + miss.x * b, tracks[k].y.at(e) + moved.y * g + miss.y * b)
        }
        return (joint(0, home.e, far.e), joint(1, home.w, far.w), joint(2, home.t, far.t))
    }
}

/// One picture of an arm that turns over on its way out, for one bit of that way.
struct PuppetTurn {
    /// Its picture's name.
    let name: String
    /// The share of the way at which the arm is this picture and no other.
    let at: Double
    /// All of the arm. Nil when its upper arm comes from the row of sleeves (`PuppetSleeve`).
    let limb: PuppetLimb?
    /// Its plate, its forearm and its hand as a layer of their own: stiff, over the crook of the elbow.
    let top: PuppetLimb?
    /// The fist still lies over the plates on his shoulder: those are a picture of their own under it.
    let over: Bool
    /// How much of the light the arm comes into on its way is on it.
    let lit: Double
    let before: PuppetMelt?
    let after: PuppetMelt?
    /// How its fingers close. (Only the last picture of the way is ever seen with a hand that takes something.)
    let closing: PuppetMelt?

    init(_ spec: PuppetRig.Turn, slides: Double, _ hold: (PuppetPoint) -> PuppetHold) {
        name = spec.pic
        at = spec.at
        let layers = spec.layers ?? false
        limb = layers && spec.folds != nil ? nil : PuppetLimb(spec.cut, slides: slides).wearing(spec.cut.withBody, hold)
        top = layers ? PuppetLimb(spec.cut, bones: .fore, slides: slides) : nil
        over = spec.over ?? false
        lit = spec.lit ?? 1.0
        before = spec.melt?.more.map { PuppetMelt($0) }
        after = spec.melt?.less.map { PuppetMelt($0) }
        closing = spec.melt?.grip.map { PuppetMelt($0) }
    }
}

/// An upper arm down to the plate on the forearm, with the elbow bent so far: one of a row, from the
/// most bent to the least. The last of the row is the reaching arm's own.
struct PuppetSleeve {
    /// Its picture's name.
    let name: String
    /// The same picture in the light the arm comes into, laid over it.
    let light: String?
    /// Nil for the reaching arm's own (`PuppetWholeArm`).
    let limb: PuppetLimb?
    /// How far the elbow is bent when it is itself. Bent more, it goes over into the one before it, bent less, into
    /// the one after it.
    let bend: Double
    /// Between these bends it gives way to the one before it, which is bent more. The first gives way to none.
    let gate: (from: Double, to: Double)
    let more: PuppetMelt?
    let less: PuppetMelt?

    init(_ spec: PuppetRig.Sleeve, slides: Double, _ hold: (PuppetPoint) -> PuppetHold) {
        name = spec.pic
        light = spec.lit
        limb = PuppetLimb(spec.cut, slides: slides).wearing(spec.cut.withBody, hold)
        bend = spec.own.map(M.radians) ?? Self.bend(spec.cut.joints.points)
        gate = Self.gate(spec.folds)
        more = spec.melt?.more.map { PuppetMelt($0) }
        less = spec.melt?.less.map { PuppetMelt($0) }
    }

    init(_ whole: PuppetRig.Whole, name: String) {
        self.name = name
        light = nil
        limb = nil
        bend = whole.own.map(M.radians) ?? Self.bend(whole.joints.points)
        gate = Self.gate(whole.folds)
        more = whole.melt?.more.map { PuppetMelt($0) }
        less = nil
    }

    /// How far an elbow is bent: 0 for a straight arm.
    static func bend(_ j: PuppetJoints) -> Double {
        abs(M.wrapAngle(M.angleOf(M.vsub(j.w, j.e)) - M.angleOf(M.vsub(j.e, j.s))))
    }

    private static func gate(_ folds: [Double]?) -> (from: Double, to: Double) {
        folds.map { (M.radians($0[0]), M.radians($0[1])) } ?? (.infinity, .infinity)
    }
}
