import Foundation

// Everything there is to draw of one player at one moment, back to front: his body and what lies on it,
// and the arm that reaches (its pictures are in PuppetArm.swift).
//
// Wherever one picture gives way to another here, the new one comes in first, over the old one or under it,
// and only once it is whole the old one goes: at no moment does what is behind them show through.
//
// Like PuppetCore.swift this follows the workshop's Python engine, and is checked against it number by number.

private typealias P = PuppetPoint
private typealias M = PuppetMath

/// Things to draw, back to front. What is too faint to be seen is left out.
private struct Layers {
    static let faint = 0.003

    private(set) var items: [PuppetItem] = []

    /// - Parameter vertices: worked out only if it is drawn.
    mutating func add(_ name: String, _ cols: Int, _ rows: Int, _ vertices: @autoclosure () -> [Double], _ alpha: Double) {
        guard alpha > Self.faint else { return }
        items.append(.mesh(name: name, cols: cols, rows: rows, vertices: vertices(), alpha: alpha))
    }

    mutating func add(_ sprite: String, at p: PuppetPoint, scale: Double, turn: Double, _ alpha: Double) {
        guard alpha > Self.faint else { return }
        items.append(.sprite(name: sprite, x: p.x, y: p.y, scale: scale, alpha: alpha, turn: turn))
    }
}

/// One player as he is at one moment.
struct PuppetPortrait {
    let fig: PuppetFigure
    let pose: PuppetPose
    /// The row of the board that his hand is over, and what it holds.
    let row: Double
    let held: PuppetPiece?
    /// 0 a fist ... 1 a hand, for one whose fist opens by the clock (`PuppetFigure.fistTime`).
    let openness: Double

    private let side: String
    private let body: PuppetStance
    /// His body's grid, and his chin's: that stays where it is when the shoulder behind it comes up.
    private let grid: [Double]
    private let chin: [Double]?
    /// How solid the painting itself lies over his arm.
    private let patched: Double

    init(_ fig: PuppetFigure, _ pose: PuppetPose, row: Double, held: PuppetPiece?, openness: Double) {
        self.fig = fig
        self.pose = pose
        self.row = row
        self.held = held
        self.openness = openness
        side = fig.side.rawValue
        body = PuppetStance(fig, pose)
        grid = fig.bodyVertices(body)
        if fig.chin, pose.push != 0.0 || pose.lift != 0.0 {
            var low = pose
            low.push = 0.0
            low.lift = 0.0
            chin = fig.bodyVertices(PuppetStance(fig, low))
        } else {
            chin = fig.chin ? grid : nil
        }
        var a = fig.patch ? (1.0 - M.smooth(M.vdist(pose.joints.t, pose.home) / fig.patchSpan)) * (1.0 - pose.out) : 0.0
        if !fig.homeParts.contains("arm") {     // (an arm that is cut out of it may stir over it)
            a *= 1.0 - (fig.strip != nil ? M.smooth((pose.stir - 7.0) / 9.0) : M.smooth(pose.stir / 2.5))
        }
        patched = a
    }

    // MARK: His body

    /// How far each place of his body is from where it was painted, now that he breathes, nods and looks about.
    var offSeat: PuppetDrift {
        PuppetDrift(box: [fig.box[0], fig.box[1], Double(fig.cols) * fig.cell, Double(fig.rows) * fig.cell], cols: fig.cols, rows: fig.rows,
                    way: zip(grid, fig.atRest).map { $0 - $1 })
    }

    /// - Parameter face: what he feels, when that shows on his face alone, at the time t. Its eyelids are its own.
    func bodyItems(_ face: PuppetFelt? = nil, at t: Double = 0.0) -> [PuppetItem] {
        var out = Layers()
        out.add(side + "-body", fig.cols, fig.rows, grid, 1.0)
        if let chin { out.add(side + "-chin", fig.cols, fig.rows, chin, 1.0) }
        if fig.knee { out.add(side + "-knee", fig.cols, fig.rows, fig.atRest, 1.0) }
        if let lap = fig.lap { out.add(side + "-lap", lap.limb.cols, lap.limb.rows, fig.lapVertices(lap, body), 1.0) }
        if fig.fringe { out.add(side + "-fringe", fig.cols, fig.rows, grid, 1.0) }
        if let stiff = fig.stiff { out.add(side + "-stiff", stiff.cols, stiff.rows, fig.stiffVertices(stiff, pose, body), 1.0) }
        for (n, (hang, grid, alpha)) in fig.hanging(body).enumerated() { out.add(side + "-hang\(n)", hang.cols, hang.rows, grid, alpha) }
        if fig.acting?.lids == true { out.add(side + "-lids", fig.cols, fig.rows, grid, pose.lids * (1.0 - (face?.shares(at: t).film ?? 0.0))) }
        out.add(side + "-patch", fig.cols, fig.rows, fig.strip.map { painted($0) } ?? grid, patched)
        // (over all that is painted along his outline)
        return out.items + [face?.item(at: t, on: grid, cols: fig.cols)].compactMap { $0 }
    }

    /// His body's own cloth over the shoulder of an arm that has the share w. What lies over the cloth in turn is
    /// no part of the look that changes: that is there all the time. (An arm that comes from behind him needs none:
    /// there all of him is drawn over it.)
    private func cloth(_ w: Double, over out: inout Layers) {
        guard fig.whole.covered, fig.armLayer == "front", w > Layers.faint else { return }
        out.add(side + "-cover", fig.cols, fig.rows, grid, w)
        if fig.whole.coverHome { out.add(side + "-cover-home", fig.cols, fig.rows, grid, patched * w) }
        if let chin { out.add(side + "-chin", fig.cols, fig.rows, chin, 1.0) }
        if fig.stays { out.add(side + "-stays", fig.cols, fig.rows, fig.atRest, 1.0) }
    }

    // MARK: His arm

    func armItems() -> [PuppetItem] {
        var out = Layers()
        // the reaching arm comes in under the painted one, which then lets go
        let away = M.vdist(pose.joints.t, pose.home)
        let f = max(fig.rest == nil ? 1.0 : gone(away), pose.out)
        let a = M.smooth(M.clamp(f * 2.0))
        if a > Layers.faint {
            if fig.turns.isEmpty {
                plain(a, away, &out)
            } else {
                turning(a, &out)
            }
        }
        if let rest = fig.rest { out.add(side + "-rest", rest.cols, rest.rows, asPainted(rest), 1.0 - M.smooth(M.clamp(f * 2.0 - 1.0))) }
        return out.items
    }

    /// How far the arm as painted has given way when its hand is so far from home: for the first half the arm that
    /// moves comes in under it, for the second it goes itself.
    private func gone(_ away: Double) -> Double {
        let fade = fig.fade
        if away < fade.mid { return 0.5 * M.clamp((away - fade.from) / (fade.mid - fade.from)) }
        return 0.5 + 0.5 * M.clamp((away - fade.mid) / (fade.to - fade.mid))
    }

    /// One drawing gives way to the next, which lies over it and has its shape: how solid the one is, how solid the
    /// next. The next takes nearly all the time there is to come in, so that nothing jumps; the one before goes only
    /// once it is covered, so that nothing shows through.
    private static func givesWay(_ m: Double) -> (one: Double, next: Double) {
        (1.0 - M.smooth(M.clamp((m - 0.7) / 0.3)), M.smooth(M.clamp(m / 0.8)))
    }

    /// The grid of the arm that reaches, all of one piece.
    private func reaching() -> [Double] {
        let v = fig.whole.vertices(pose, on: body), joints = pose.joints
        return fig.sleeveTuck?.tucked(v, bone: M.angleOf(M.vsub(joints.e, joints.s)), away: M.vdist(joints.t, pose.home), out: pose.out) ?? v
    }

    /// The grid of his forearm as painted, on the arm that moves.
    private func forearm(_ away: Double) -> [Double] {
        let v = fig.fore.vertices(pose.joints, pose.across)
        return fig.cuffTuck?.tucked(v, bone: fore, away: away, out: pose.out) ?? v
    }

    /// A grid that goes with the arm as painted, where that arm is now. It is as thick as the reaching
    /// arm, and its hand as big as the reaching hand, so that the one can give way to the other.
    private func painted(_ limb: PuppetLimb) -> [Double] {
        // the painted hand keeps its own length (a fist is shorter than an open hand)
        let (s, e, w, tp) = pose.joints
        let len = M.vdist(w, tp), big = pose.handK / fig.handHome
        let k = fig.homeLen.2 * big / (len == 0 ? 1.0 : len)
        return limb.vertices((s, e, w, P(w.x + (tp.x - w.x) * k, w.y + (tp.y - w.y) * k)), pose.across / fig.acrossHome, hand: big, on: body)
    }

    /// The painted arm. As the first picture of the way comes out of it, it goes over into that one: both have one
    /// shape, all the time.
    private func asPainted(_ rest: PuppetLimb) -> [Double] {
        let v = painted(rest)
        guard let melt = fig.restMelt, let first = fig.turns.first else { return v }
        return melt.drift(v, M.clamp(pose.turned / first.at), bone: fore, palm: (palm, rest.wh))
    }

    /// Where his forearm points, and his hand.
    private var fore: Double { M.angleOf(M.vsub(pose.joints.w, pose.joints.e)) }
    private var palm: Double { M.angleOf(M.vsub(pose.joints.t, pose.joints.w)) }

    /// An arm that shows the same side all the way. Near home the folds, the light and the outline of its upper arm
    /// are the painting's; its reaching look comes in under them, which then let go.
    private func plain(_ a: Double, _ away: Double, _ out: inout Layers) {
        let g = max(fig.homeParts.isEmpty ? 1.0 : M.clamp((away - fig.homeFrom) / (fig.homeTo - fig.homeFrom)), pose.out)
        out.add(side + "-reachu", fig.whole.cols, fig.whole.rows, reaching(), a * M.smooth(M.clamp(g * 2.0)))
        if fig.homeParts.contains("armu") {
            out.add(side + "-armu-home", fig.upper.cols, fig.upper.rows, fig.upper.vertices(pose.joints, pose.across),
                    a * (1.0 - M.smooth(M.clamp(g * 2.0 - 1.0))))
        }
        hand(fist: fist(away), a, &out)
        // the lower fur of his cuff lies behind his forearm on the painting: it comes out from there by distances of its own
        let c = fig.cuffHome.map { max(M.clamp((away - $0.0) / ($0.1 - $0.0)), pose.out) } ?? 1.0, v = forearm(away)
        out.add(side + "-arm", fig.fore.cols, fig.fore.rows, v, a * M.smooth(M.clamp(c * 2.0)))
        if fig.cuffHome != nil {
            out.add(side + "-arm-home", fig.fore.cols, fig.fore.rows, v, a * (1.0 - M.smooth(M.clamp(c * 2.0 - 1.0))))
        }
    }

    /// How much of a fist his hand is: near home, and not over the board.
    private func fist(_ away: Double) -> Double {
        guard fig.hands["fist"] != nil else { return 0.0 }
        var open = openness
        if fig.fistTime != nil {
            if let near = fig.fistHome { open = min(open, M.clamp((away - near.0) / (near.1 - near.0))) }
        } else {
            if let ft = fig.fistTurn {
                open = M.clamp((abs(M.wrapAngle(palm - fig.homeHand)) - ft.0) / (ft.1 - ft.0))
            } else {
                open = M.clamp((away - fig.fistFrom) / (fig.fistTo - fig.fistFrom))
            }
        }
        return (1.0 - open) * (1.0 - pose.out)
    }

    /// The hand on the wrist: a fist near home, open on the way, pinching when it takes a piece.
    private func hand(fist: Double, _ a: Double, _ out: inout Layers) {
        let w = pose.joints.w, turn = palm
        let one = fist > 0.0 ? "fist" : "open", two = fist > 0.0 && pose.grip < 0.5 ? "open" : "pinch"
        if let bends = fig.morphs[one + "-" + two], let from = fig.hands[one], let to = fig.hands[two],
           let there = bends.moves[one], let back = bends.moves[two] {
            // the first drawing bends toward the second, the second comes in over it from the same
            // shape: the fingers move, and nothing shows through (how closed the hand is comes in smoothly as it is)
            let m = fist > 0.0 ? M.smooth(1.0 - fist) : pose.grip
            out.add(side + "-hand-" + one, from.cols, from.rows,
                    fig.handVertices(from, w, turn - from.angle, pose.handK * from.scale, there, m, to: to, fore: fore),
                    (1.0 - M.smooth((m - bends.go.from) / bends.go.over)) * a)
            out.add(side + "-hand-" + two, to.cols, to.rows,
                    fig.handVertices(to, w, turn - to.angle, pose.handK * to.scale, back, 1.0 - m, to: from, fore: fore),
                    M.smooth((m - bends.come.from) / bends.come.over) * a)
            return
        }
        for (name, share) in [("open", (1.0 - fist) * (1.0 - pose.grip)), ("pinch", (1.0 - fist) * pose.grip), ("fist", fist)] {
            // a swap is quick, like a cut between two drawings. The one with half the say or more
            // is whole, so nothing shows through; the other one is on its way in or out
            guard let hd = fig.hands[name] else { continue }
            out.add(side + "-hand-" + name, at: w, scale: pose.handK * hd.scale, turn: turn - hd.angle, M.smooth(M.clamp((share - 0.42) / 0.08)) * a)
        }
    }

    // MARK: An arm that turns over

    /// One picture of the way gives way to the next, from the painted arm to the one that reaches. Most are made of
    /// two layers: the upper arm, out of the row of sleeves, and over it the plate with the forearm and the hand.
    private func turning(_ a: Double, _ out: inout Layers) {
        let whole = fig.whole, turned = pose.turned
        // the one he leaves (nil: the painted arm) and the one he comes to (nil: the arm that reaches)
        let i = fig.turns.prefix { $0.at <= turned }.count
        let was = i > 0 ? fig.turns[i - 1] : nil, next = i < fig.turns.count ? fig.turns[i] : nil
        let from = was?.at ?? 0.0, to = next?.at ?? 1.0
        var m = M.clamp((turned - from) / (to - from))
        if next == nil { m = 1.0 - (1.0 - m).squareRoot() }     // (he sets out and arrives slowly there: by the clock that is even)

        // How solid each of them is; for the next one its lower layer and its upper one. What lies above comes in
        // before what lies below, or that would show through it.
        var (leaves, comes) = Self.givesWay(m)
        let under = max(was?.over == true ? leaves : 0.0, next?.over == true ? comes : 0.0)
        var low = comes
        if next == nil {                        // the film's hand gets the shape of the one that reaches, that comes in, the film's lets go
            comes = M.smooth((m - 0.35) / 0.5)
            low = M.smooth((m - 0.5) / 0.4)
            leaves = 1.0 - M.smooth((m - 0.75) / 0.25)
        } else if next?.top != nil {
            low = M.smooth((m - 0.45) / 0.35)
        }
        if was == nil, fig.rest != nil {        // the painted arm hides them both until it lets go: they come in under it, all at once
            comes = 1.0
            low = 1.0
        }

        // the plates on his shoulder, while his fist still lies over them
        if let armour = fig.armour, let limb = armour.limb, a * under > Layers.faint {
            out.add(armour.name, limb.cols, limb.rows, limb.vertices(pose.joints, pose.film, on: body), a * under)
            cloth(a * under, over: &out)
        }

        // Each has the shape of the other as much as that one has the say.
        let leaving = (melt: was?.after, share: next == nil ? M.smooth(m / 0.5) : m), coming = (melt: next?.before, share: 1.0 - m)
        func shaped(_ limb: PuppetLimb, _ way: (melt: PuppetMelt?, share: Double), on body: PuppetStance? = nil) -> [Double] {
            let v = limb.vertices(pose.joints, pose.film, on: body)
            return way.melt.map { $0.drift(v, way.share, bone: fore, palm: (palm, limb.wh)) } ?? v
        }
        /// ... and its fingers are as closed as the hand is.
        func closed(_ turn: PuppetTurn, _ v: [Double]) -> [Double] {
            pose.grip > 0.0 ? turn.closing?.drift(v, pose.grip, bone: palm) ?? v : v
        }

        // the upper arms (or the whole of one that has no layers)
        var bend = PuppetSleeve.bend(pose.joints)
        if let flat = whole.flat, let own = fig.sleeves.last {
            // a forearm that lies flat shows more sleeve before its plate than one that points at us: there only the
            // reaching arm's own upper arm fits, however far the elbow is bent. The row is run through to it
            bend -= max(0.0, bend - own.gate.from) * M.smooth(M.clamp((turned - flat.from) / (flat.to - flat.from)))
        }
        var other = 0.0                         // how much of the sleeve that is there is not the reaching arm's own
        if let was, was.limb == nil, next?.limb == nil {        // both have theirs from the row: it is there once, all the time
            other = sleeve(a, bend, lit: M.lerp(was.lit, next?.lit ?? 1.0, M.smooth(m)), &out)
        } else {
            for (turn, way, w) in [(was, leaving, leaves), (next, coming, low)] {
                guard let turn, a * w > Layers.faint else { continue }
                if let limb = turn.limb, turn.top == nil {
                    out.add(turn.name, limb.cols, limb.rows, closed(turn, shaped(limb, way, on: body)), a * w)
                } else if let limb = turn.limb {
                    out.add(turn.name + "u", limb.cols, limb.rows, shaped(limb, way, on: body), a * w)
                } else {
                    _ = sleeve(a * w, bend, lit: turn.lit, &out)
                }
            }
            if next == nil, a * low > Layers.faint { other = sleeve(a * low, bend, lit: 1.0, &out) }
        }
        cloth(a * max(was.map { $0.over ? 0.0 : leaves } ?? 0.0, next?.over == true ? 0.0 : low), over: &out)

        // and what lies over them
        if let was, let top = was.top { out.add(was.name, top.cols, top.rows, closed(was, shaped(top, leaving)), a * leaves) }
        if let next {
            if let top = next.top { out.add(next.name, top.cols, top.rows, closed(next, shaped(top, coming)), a * comes) }
            return
        }
        if whole.cuff { out.add(side + "-cuff", whole.cols, whole.rows, whole.foreVertices(pose), a * low * other) }
        if a * comes > Layers.faint { hand(fist: 0.0, a * comes, &out) }
        out.add(side + "-reach", whole.cols, whole.rows, whole.foreVertices(pose), a * comes)
    }

    /// The upper arm down to the plate on the forearm, out of the row, for an elbow that is bent so far.
    /// - Returns: how much of it is not the reaching arm's own (that one has the mouth of its sleeve in it).
    private func sleeve(_ w: Double, _ bend: Double, lit: Double, _ out: inout Layers) -> Double {
        let row = fig.sleeves, whole = fig.whole
        var k = row.count - 1
        while k > 0, bend >= row[k].gate.to { k -= 1 }
        let gate = row[k].gate
        let share = Self.givesWay(k > 0 ? M.clamp((bend - gate.from) / (gate.to - gate.from)) : 0.0)

        /// So far on its way into its neighbour's shape as the elbow is bent.
        func melted(_ j: Int, _ v: [Double]) -> [Double] {
            let own = row[j].bend, to = bend > own ? j - 1 : j + 1
            guard row.indices.contains(to), let melt = bend > own ? row[j].more : row[j].less else { return v }
            return melt.drift(v, M.clamp((bend - own) / (row[to].bend - own)), bone: M.angleOf(M.vsub(pose.joints.e, pose.joints.s)))
        }
        for (j, share) in [(k, share.one), (k - 1, share.next)] where w * share > Layers.faint {
            guard let limb = row[j].limb else {
                out.add(row[j].name, whole.cols, whole.rows, melted(j, reaching()), w * share)
                continue
            }
            let v = melted(j, limb.vertices(pose.joints, pose.film, on: body))
            out.add(row[j].name, limb.cols, limb.rows, v, w * share)
            if let light = row[j].light { out.add(light, limb.cols, limb.rows, v, w * share * lit) }
        }
        return k == row.count - 1 ? share.next : 1.0
    }
}

// MARK: - Which pictures he needs

extension PuppetFigure {
    /// Every picture on a grid that a portrait of him can name: where it lies in the painting, and its grid.
    func meshInfo() -> [String: PuppetMeshInfo] {
        var out: [String: PuppetMeshInfo] = [:]
        func add(_ name: String, _ box: [Double], _ cell: Double, _ cols: Int, _ rows: Int) {
            out[name] = PuppetMeshInfo(box: (box[0], box[1], box[2], box[3]), cell: cell, cols: cols, rows: rows)
        }
        func add(_ name: String, _ limb: PuppetLimb) { add(name, limb.box, limb.cell, limb.cols, limb.rows) }
        let name = side.rawValue
        let onBody = [("-body", true), ("-chin", chin), ("-knee", knee), ("-fringe", fringe), ("-stays", stays), ("-patch", patch),
                      ("-lids", acting?.lids == true), ("-cover", whole.covered), ("-cover-home", whole.covered && whole.coverHome)]
        for (part, isThere) in onBody where isThere { add(name + part, box, cell, cols, rows) }
        if let lap { add(name + "-lap", lap.limb) }
        if let stiff { add(name + "-stiff", stiff.box, stiff.cell, stiff.cols, stiff.rows) }
        for (n, hang) in hangs.enumerated() { add(name + "-hang\(n)", hang.box, hang.cell, hang.cols, hang.rows) }
        if let rest { add(name + "-rest", rest) }
        if !morphs.isEmpty {
            for (hand, hd) in hands { add(name + "-hand-" + hand, hd.box, handCell, hd.cols, hd.rows) }
        }
        add(name + "-reachu", whole.box, whole.cell, whole.cols, whole.rows)
        guard !turns.isEmpty else {
            add(name + "-arm", fore)
            if cuffHome != nil { add(name + "-arm-home", fore) }
            if homeParts.contains("armu") { add(name + "-armu-home", upper) }
            return out
        }
        add(name + "-reach", whole.box, whole.cell, whole.cols, whole.rows)
        if whole.cuff { add(name + "-cuff", whole.box, whole.cell, whole.cols, whole.rows) }
        for turn in turns {
            if let limb = turn.limb { add(turn.top == nil ? turn.name : turn.name + "u", limb) }
            if let top = turn.top { add(turn.name, top) }
        }
        for sleeve in sleeves + [armour].compactMap({ $0 }) {
            guard let limb = sleeve.limb else { continue }
            add(sleeve.name, limb)
            if let light = sleeve.light { add(light, limb) }
        }
        return out
    }
}
