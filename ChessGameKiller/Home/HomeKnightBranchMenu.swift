import SwiftUI

/// What the gold Play knight offers (a tap since 2026-11-24, Analyze has its own button) (Alex, 2026-11-14): four round gold
/// doors that grow out toward the middle of the screen on living gold vines, each leaving the
/// knight's orb from its own spot (Alex, 2026-11-15). Rooms has its own tab, so it is not repeated.
/// Training took Quick play's place (Alex, 2026-12-13: "Maybe today's training. It can just say
/// training"): it opens today's session with the coach, which used to be a tile on Home.
enum HomeKnightDoor: String, CaseIterable, Identifiable {
    case training, todaysMove, puzzles, friend

    var id: String { rawValue }

    var title: String {
        switch self {
        case .training: return "Training"
        case .todaysMove: return "Today's Move"
        case .puzzles: return "Puzzles"
        case .friend: return "A friend"
        }
    }

    /// The doors shown: A friend only when the app can reach other players.
    static func list(online: Bool) -> [HomeKnightDoor] {
        online ? allCases : allCases.filter { $0 != .friend }
    }

    /// Where each door sits, in points from the knight's center, on a 402-point-wide screen.
    /// They fan from low on the left up to just over the knight, like the paw-print trails.
    var spot: CGSize {
        switch self {
        case .training: return CGSize(width: -254, height: -82)
        case .todaysMove: return CGSize(width: -208, height: -199)
        case .puzzles: return CGSize(width: -118, height: -279)
        case .friend: return CGSize(width: -10, height: -309)
        }
    }
}

/// The ironwork menu itself, laid over the whole Home screen. `knight` is the gold knight's center
/// in this view's space.
struct HomeKnightBranchMenu: View {
    let knight: CGPoint
    let doors: [HomeKnightDoor]
    /// Doors with something waiting today (Today's Move not yet played) wear a small glowing
    /// dot on their coin (Alex picked B, 2026-12-14, when For today left Home).
    var waiting: Set<HomeKnightDoor> = []
    let pick: (HomeKnightDoor) -> Void
    let close: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("haptics") private var hapticsOn = true
    @State private var grown = false
    @State private var closing = false
    @State private var budded = 0
    /// When the menu opened, in the timeline's clock.
    @State private var openedAt = Date.timeIntervalSinceReferenceDate

    /// The wind in the vines.
    static let sway: VineSway = .wiggle

    private struct VineDoor: Identifiable {
        let index: Int
        let door: HomeKnightDoor
        let end: CGPoint
        let vine: LivingVine
        let scale: CGFloat
        var id: HomeKnightDoor { door }
    }

    private func layoutVines(width: CGFloat) -> [VineDoor] {
        let scale = min(1, width / 402)
        return doors.enumerated().map { index, door in
            let rawX = knight.x + door.spot.width * scale
            let clampedX = min(max(rawX, 54), max(54, width - 54))
            let end = CGPoint(x: clampedX, y: knight.y + door.spot.height * scale)
            let vine = LivingVine(index: index, knight: knight, to: end, scale: scale)
            return VineDoor(index: index, door: door, end: end, vine: vine, scale: scale)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let entries = layoutVines(width: geo.size.width)
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || !grown || closing || scenePhase != .active)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                ZStack(alignment: .topLeading) {
                    // The room dims and the knight glows, as in the picture Alex picked.
                    Color(hex: 0x080502).opacity(grown ? 0.72 : 0)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture(perform: dismiss)
                        .animation(reduceMotion ? .easeOut(duration: 0.14) : .easeOut(duration: 0.24), value: grown)
                    Circle()
                        .fill(RadialGradient(colors: [Polish.goldBase(dark: true).opacity(grown ? 0.22 : 0), Polish.goldBase(dark: true).opacity(0)],
                                             center: .center, startRadius: 0, endRadius: 140))
                        .frame(width: 280, height: 280)
                        .position(knight)
                        .allowsHitTesting(false)
                        .animation(Motion.change, value: grown)
                    ForEach(entries) { entry in
                        let openDelay = reduceMotion ? 0 : Double(entry.index) * 0.06
                        let closeDelay = reduceMotion ? 0 : Double(entries.count - 1 - entry.index) * 0.03
                        let vineAnim: Animation = closing
                            ? (reduceMotion ? .easeOut(duration: 0.14) : Motion.retract.delay(closeDelay))
                            : (reduceMotion ? .easeOut(duration: 0.15) : .easeOut(duration: 0.48).delay(openDelay))
                        let doorAnim: Animation = closing
                            ? (reduceMotion ? .easeOut(duration: 0.12) : .easeIn(duration: 0.15))
                            : (reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.36, dampingFraction: 0.7).delay(openDelay + 0.28))
                        // Still while growing, closing, or with Reduce Motion on.
                        // The wind rises over a second once the vines have grown, so nothing jumps.
                        let windy = !reduceMotion && grown && !closing
                        let strength = CGFloat(min(max((t - openedAt - 0.45) / 1.2, 0), 1))
                        let shift = windy ? entry.vine.tipShift(Self.sway, at: t, strength: strength) : .zero

                        LivingVineView(vine: windy ? entry.vine.swaying(Self.sway, at: t, strength: strength) : entry.vine,
                                       progress: grown ? 1 : 0)
                            .animation(vineAnim, value: grown)
                            .allowsHitTesting(false)
                        doorButton(entry.door)
                            .scaleEffect(grown ? 1 : 0.2, anchor: .center)
                            .opacity(grown ? 1 : 0)
                            .animation(doorAnim, value: grown)
                            .position(x: entry.end.x + shift.width, y: entry.end.y + shift.height)
                    }
                    // The knight stays lit above the dimmed room, morphing into an engraved Close coin.
                    knightCoin
                        .position(knight)
                        .onTapGesture(perform: dismiss)
                }
            }
        }
        .onAppear {
            grown = true
            budded += 1
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: budded) { (_: Int, _: Int) -> Bool in hapticsOn }
        .accessibilityElement(children: .contain)
        // VoiceOver stays on the menu's doors while it is open, as on the Rooms and You panels.
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, dismiss)
    }

    private func dismiss() {
        guard !closing else { return }
        closing = true
        grown = false
        let waitMs = reduceMotion ? 130 : 250
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(waitMs))
            close()
        }
    }

    private var knightCoin: some View {
        VStack(spacing: 1) {
            ZStack {
                AnalyzeKnightGlyph()
                    .frame(width: 23, height: 28)
                    .opacity(grown ? 0 : 1)
                    .rotationEffect(.degrees(grown ? 60 : 0))
                    .scaleEffect(grown ? 0.55 : 1)
                Image(systemName: "xmark")
                    .font(.system(size: 19, weight: .bold))
                    .opacity(grown ? 1 : 0)
                    .rotationEffect(.degrees(grown ? 0 : -60))
                    .scaleEffect(grown ? 1 : 0.55)
            }
            .frame(height: 28)
            Text(grown ? "Close" : "Play")
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(Color(hex: 0x2A1C08))
        .frame(width: HomeAuroraTabBar.coin, height: HomeAuroraTabBar.coin)
        .background {
            Circle().fill(RadialGradient(stops: [.init(color: Color(hex: 0xFFF1CC), location: 0),
                                                 .init(color: Color(hex: 0xE8C27A), location: 0.45),
                                                 .init(color: Color(hex: 0xA66F25), location: 1)],
                                         center: UnitPoint(x: 0.32, y: 0.26), startRadius: 0, endRadius: 37))
        }
        .overlay(Circle().strokeBorder(Color(hex: 0xF6DC93).opacity(0.8), lineWidth: 1.5).padding(-3))
        .shadow(color: Polish.goldBase(dark: true).opacity(0.45), radius: 16)
        .contentShape(Circle())
        .animation(Motion.change, value: grown)
        .accessibilityLabel("Close")
        .accessibilityAddTraits(.isButton)
    }

    private func doorButton(_ door: HomeKnightDoor) -> some View {
        Button { pick(door) } label: {
            VStack(spacing: 6) {
                icon(door)
                    .foregroundStyle(Polish.goldBase(dark: true))
                    .frame(width: 54, height: 54)
                    .background {
                        Circle().fill(RadialGradient(colors: [Color(hex: 0x3A2A16), Color(hex: 0x140D06)],
                                                     center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 40))
                    }
                    .overlay(Circle().strokeBorder(Polish.goldBase(dark: true), lineWidth: 1.7))
                    .overlay(Circle().inset(by: 4).strokeBorder(Polish.goldBase(dark: true).opacity(0.25), lineWidth: 0.7))
                    .shadow(color: .black.opacity(0.5), radius: 6, y: 3)
                    .overlay(alignment: .topTrailing) {
                        if waiting.contains(door) {
                            HomeKnightDoorDot(still: reduceMotion)
                                .offset(x: 1, y: -1)
                        }
                    }
                Text(door.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xF3E7CC))
                    .shadow(color: .black.opacity(0.9), radius: 3)
                    .fixedSize()
                    // A soft pool of dark, where the gold branch runs on behind the words.
                    .background {
                        Capsule().fill(.black.opacity(0.6))
                            .padding(.horizontal, -8)
                            .padding(.vertical, -3)
                            .blur(radius: 5)
                    }
            }
            // The label hangs under the coin; the coin is what sits on the branch's end.
            .padding(.top, 26)
        }
        .buttonStyle(HomeStagePress())
        .accessibilityLabel(door.title)
        .accessibilityValue(waiting.contains(door) ? "Not played yet" : "")
    }

    @ViewBuilder
    private func icon(_ door: HomeKnightDoor) -> some View {
        switch door {
        case .training: Glyph(name: Glyphs.fineLaurel, size: 30)
        case .todaysMove: Glyph(name: Glyphs.today, size: 26)
        case .puzzles: Glyph(name: Glyphs.puzzles, size: 26)
        case .friend: Glyph(name: Glyphs.challenge, size: 26)
        }
    }
}

/// How the vines move in the wind while the menu is open (Alex, 2026-12-13).
enum VineSway: Equatable {
    case belly, wiggle, wiggleDrift
}

/// One living vine: it leaves the orb's rim at its own angle, heading outward, then bends to its
/// door. Thick at the root and thin at the tip, gently wavy, with leaves on short stalks and two
/// coiled tendrils (Alex picked "Living vines", 2026-11-15).
struct LivingVine: Equatable {
    /// Where on the orb's rim each vine starts, in degrees (0 is right, 90 is down): spread from
    /// due left round to straight up, so no two leave from the same place.
    static let startAngles: [Double] = [172, 207, 240, 272]
    static let samples = 120

    let points: [CGPoint]
    let scale: CGFloat
    /// Which vine this is, so each one moves on its own beat in the wind.
    let index: Int
    /// Square to the line from root to tip: the way the wind bends this vine.
    let normal: CGVector

    private init(points: [CGPoint], scale: CGFloat, index: Int, normal: CGVector) {
        self.points = points
        self.scale = scale
        self.index = index
        self.normal = normal
    }

    init(index: Int, knight: CGPoint, to door: CGPoint, scale: CGFloat, orbRadius: CGFloat = 32) {
        self.scale = scale
        self.index = index
        let degrees: Double = Self.startAngles[min(max(index, 0), Self.startAngles.count - 1)]
        let angle = CGFloat(degrees * Double.pi / 180)
        let rim: CGFloat = orbRadius * 0.95
        let start = CGPoint(x: knight.x + cos(angle) * rim, y: knight.y + sin(angle) * rim)
        let toDoor = atan2(door.y - start.y, door.x - start.x)
        // It stops just inside the door's coin, which sits on top of it.
        let end = CGPoint(x: door.x - cos(toDoor) * 22 * scale, y: door.y - sin(toDoor) * 22 * scale)
        let dx = end.x - start.x, dy = end.y - start.y
        let length = max(hypot(dx, dy), 1)
        let nx = -dy / length, ny = dx / length
        normal = CGVector(dx: nx, dy: ny)
        let c1 = CGPoint(x: start.x + cos(angle) * length * 0.35, y: start.y + sin(angle) * length * 0.35)
        let c2 = CGPoint(x: start.x + dx * 0.7, y: start.y + dy * 0.7)
        let wave: CGFloat = 5.3 * scale
        let phase: Double = Double(index) * 1.3
        var sampled: [CGPoint] = []
        for k in 0...Self.samples {
            let u: CGFloat = CGFloat(k) / CGFloat(Self.samples)
            let v: CGFloat = 1 - u
            let a: CGFloat = v * v * v
            let b: CGFloat = 3 * v * v * u
            let c: CGFloat = 3 * v * u * u
            let d: CGFloat = u * u * u
            let x: CGFloat = a * start.x + b * c1.x + c * c2.x + d * end.x
            let y: CGFloat = a * start.y + b * c1.y + c * c2.y + d * end.y
            let ud = Double(u)
            let sway: Double = sin(ud * Double.pi * 2.4 + phase) * sin(ud * Double.pi)
            let w: CGFloat = wave * CGFloat(sway)
            sampled.append(CGPoint(x: x + nx * w, y: y + ny * w))
        }
        points = sampled
    }

    /// The light wind (Alex, 2026-12-13: "a light wind going back-and-forth", then "more
    /// wiggling sway in the middle of the vine"). How far the vine bends, square to itself, at
    /// `u` (0 at the root, 1 at the tip) at time `t`. The root never moves, and neither does the
    /// coin on the tip unless `drift` is on.
    static func wind(_ sway: VineSway, u: Double, t: Double, index: Int) -> Double {
        let i = Double(index)
        let middle = pow(max(sin(Double.pi * u), 0), 1.5)
        switch sway {
        case .belly:
            // The middle bows out and back, slowly.
            return 9 * sin(Double.pi * u) * sin(2 * Double.pi * t / 5 + i * 0.9)
        case .wiggle, .wiggleDrift:
            // A soft S-shaped wiggle runs up the middle, like a ribbon in the wind.
            let ribbon = 6.5 * middle * sin(2 * Double.pi * (1.1 * u - t / 3.2) + i * 1.3)
            guard sway == .wiggleDrift else { return ribbon }
            return ribbon + 3 * u * sin(2 * Double.pi * t / 6.4 + i)
        }
    }

    /// This vine bent by the wind at time `t`.
    /// `strength` from 0 to 1 lets the wind rise gently once the vines have grown.
    func swaying(_ sway: VineSway, at t: Double, strength: CGFloat = 1) -> LivingVine {
        let last = Double(max(points.count - 1, 1))
        let bent: [CGPoint] = points.enumerated().map { k, p in
            let d = CGFloat(Self.wind(sway, u: Double(k) / last, t: t, index: index)) * scale * strength
            return CGPoint(x: p.x + normal.dx * d, y: p.y + normal.dy * d)
        }
        return LivingVine(points: bent, scale: scale, index: index, normal: normal)
    }

    /// How far the coin on the tip moves with the wind at time `t` (nothing, unless it drifts).
    func tipShift(_ sway: VineSway, at t: Double, strength: CGFloat = 1) -> CGSize {
        let d = CGFloat(Self.wind(sway, u: 1, t: t, index: index)) * scale * strength
        return CGSize(width: normal.dx * d, height: normal.dy * d)
    }

    func tangent(_ k: Int) -> CGVector {
        let a = points[max(0, k - 1)], b = points[min(points.count - 1, k + 1)]
        let length = max(hypot(b.x - a.x, b.y - a.y), 0.0001)
        return CGVector(dx: (b.x - a.x) / length, dy: (b.y - a.y) / length)
    }

    /// Leaves: where along the vine (a sample), which side, and how long.
    var leaves: [(k: Int, side: CGFloat, size: CGFloat)] {
        [(k: 22, side: -1, size: 12.7 * scale), (k: 46, side: 1, size: 12.7 * scale),
         (k: 70, side: -1, size: 10 * scale), (k: 94, side: 1, size: 10 * scale)]
    }

    /// Tendrils: where they leave the vine, which way they coil, and how big.
    var tendrils: [(k: Int, side: CGFloat, radius: CGFloat)] {
        [(k: 34, side: 1, radius: 3 * scale), (k: 82, side: -1, radius: 2.3 * scale)]
    }

    /// How grown a leaf or tendril at sample `k` is, with a gentle organic unfurl overshoot.
    func bloom(_ k: Int, progress: CGFloat) -> CGFloat {
        let u = CGFloat(k) / CGFloat(Self.samples)
        let t = min(max((progress - u) * 5.2, 0), 1)
        guard t > 0 else { return 0 }
        guard t < 1 else { return 1 }
        return 1 - pow(1 - t, 3) + sin(t * .pi) * 0.14
    }

    /// The tapered stem, as far as it has grown.
    func stem(progress: CGFloat) -> Path {
        let last = Int((CGFloat(Self.samples) * min(max(progress, 0), 1)).rounded(.down))
        guard last >= 1 else { return Path() }
        var left: [CGPoint] = [], right: [CGPoint] = []
        let w0 = 6.3 * scale, w1 = 1.3 * scale
        for k in 0...last {
            let t = tangent(k), u = CGFloat(k) / CGFloat(Self.samples)
            let taper: CGFloat = pow(u, 0.8)
            let half: CGFloat = (w0 + (w1 - w0) * taper) / 2
            let p = points[k]
            left.append(CGPoint(x: p.x - t.dy * half, y: p.y + t.dx * half))
            right.append(CGPoint(x: p.x + t.dy * half, y: p.y - t.dx * half))
        }
        var path = Path()
        path.addLines(left + right.reversed())
        path.closeSubpath()
        return path
    }

    private func leafBase(_ k: Int, side: CGFloat) -> (stalkEnd: CGPoint, angle: CGFloat) {
        let p = points[k], t = tangent(k)
        let nx = -t.dy * side, ny = t.dx * side
        let end = CGPoint(x: p.x + nx * 3.3 * scale, y: p.y + ny * 3.3 * scale)
        let ay: CGFloat = ny * 0.8 + t.dy * 0.6
        let ax: CGFloat = nx * 0.8 + t.dx * 0.6
        return (end, atan2(ay, ax))
    }

    /// The leaves' blades, pointed at the tip.
    func leafBlades(progress: CGFloat) -> Path {
        var path = Path()
        for leaf in leaves {
            let grow = bloom(leaf.k, progress: progress)
            guard grow > 0 else { continue }
            let s = leaf.size * grow
            let (base, angle) = leafBase(leaf.k, side: leaf.side)
            var blade = Path()
            blade.move(to: .zero)
            blade.addCurve(to: CGPoint(x: s, y: 0), control1: CGPoint(x: s * 0.25, y: -s * 0.45), control2: CGPoint(x: s * 0.75, y: -s * 0.42))
            blade.addCurve(to: .zero, control1: CGPoint(x: s * 0.75, y: s * 0.38), control2: CGPoint(x: s * 0.25, y: s * 0.42))
            blade.closeSubpath()
            path.addPath(blade, transform: CGAffineTransform(translationX: base.x, y: base.y).rotated(by: angle))
        }
        return path
    }

    /// The leaves' stalks, midribs and two side veins.
    func leafVeins(progress: CGFloat) -> Path {
        var path = Path()
        for leaf in leaves {
            let grow = bloom(leaf.k, progress: progress)
            guard grow > 0 else { continue }
            let s = leaf.size * grow
            let (base, angle) = leafBase(leaf.k, side: leaf.side)
            path.move(to: points[leaf.k])
            path.addLine(to: base)
            var veins = Path()
            veins.move(to: CGPoint(x: s * 0.05, y: 0)); veins.addLine(to: CGPoint(x: s * 0.9, y: 0))
            veins.move(to: CGPoint(x: s * 0.4, y: 0)); veins.addLine(to: CGPoint(x: s * 0.58, y: -s * 0.2))
            veins.move(to: CGPoint(x: s * 0.55, y: 0)); veins.addLine(to: CGPoint(x: s * 0.72, y: s * 0.17))
            path.addPath(veins, transform: CGAffineTransform(translationX: base.x, y: base.y).rotated(by: angle))
        }
        return path
    }

    /// The tendrils, each a coil that winds in on itself.
    func tendrilCoils(progress: CGFloat) -> Path {
        var path = Path()
        for tendril in tendrils {
            let grow = bloom(tendril.k, progress: progress)
            guard grow > 0 else { continue }
            let p = points[tendril.k], t = tangent(tendril.k), r = tendril.radius, side = tendril.side
            let nx = -t.dy * side, ny = t.dx * side
            let cx: CGFloat = p.x + nx * r * 1.6 + t.dx * r * 0.6
            let cy: CGFloat = p.y + ny * r * 1.6 + t.dy * r * 0.6
            let center = CGPoint(x: cx, y: cy)
            let a0 = atan2(p.y - center.y, p.x - center.x)
            let reach = hypot(p.x - center.x, p.y - center.y)
            path.move(to: p)
            let steps = Int(50 * grow)
            guard steps > 0 else { continue }
            for i in 1...steps {
                let f = CGFloat(i) / 50
                let a: CGFloat = a0 + side * f * CGFloat.pi * 3.2
                let rr = reach * (1 - f * 0.85)
                path.addLine(to: CGPoint(x: center.x + cos(a) * rr, y: center.y + sin(a) * rr))
            }
        }
        return path
    }
}

/// Draws one vine grown to `progress`, so it can grow out of the orb in an animation.
struct LivingVineView: View, Animatable {
    let vine: LivingVine
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private static let ink = Color(hex: 0x2A1C08)

    var body: some View {
        let s = vine.scale
        Canvas { gc, _ in
            let stem = vine.stem(progress: progress)
            let tendrils = vine.tendrilCoils(progress: progress)
            let veins = vine.leafVeins(progress: progress)
            let blades = vine.leafBlades(progress: progress)
            let round = StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round)
            gc.stroke(tendrils, with: .color(Self.ink.opacity(0.55)), style: round.with(width: 1.7 * s))
            gc.stroke(tendrils, with: .color(Color(hex: 0xE2B963)), style: round.with(width: 0.8 * s))
            gc.stroke(stem, with: .color(Self.ink), style: round.with(width: 1.4 * s))
            gc.fill(stem, with: .linearGradient(Gradient(colors: [Color(hex: 0xF6DC93), Color(hex: 0xC99436), Color(hex: 0xF0CF7A)]),
                                                 startPoint: vine.points.first ?? .zero, endPoint: vine.points.last ?? .zero))
            gc.stroke(blades, with: .color(Self.ink), style: round.with(width: 1.1 * s))
            gc.fill(blades, with: .color(Color(hex: 0xE2B963)))
            gc.stroke(veins, with: .color(Color(hex: 0x6B4A18)), style: round.with(width: 0.6 * s))
        }
    }
}

private extension StrokeStyle {
    func with(width: CGFloat) -> StrokeStyle {
        var copy = self
        copy.lineWidth = width
        return copy
    }
}

/// The small glowing dot on a vine door with something waiting today: a warm ivory-gold pearl that
/// breathes slowly, ringed in the night so it reads on the gold rim of the coin.
struct HomeKnightDoorDot: View {
    let still: Bool
    @State private var lit = false

    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [Color(hex: 0xFFF8DC), Color(hex: 0xF0CF80)],
                                 center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 8))
            .frame(width: 13, height: 13)
            .overlay(Circle().strokeBorder(Color(hex: 0x140D06), lineWidth: 2))
            .shadow(color: Color(hex: 0xF0CF80).opacity(lit ? 0.95 : 0.55), radius: lit ? 7 : 4)
            .scaleEffect(lit ? 1.06 : 0.94)
            .onAppear {
                guard !still else { lit = true; return }
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { lit = true }
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}
