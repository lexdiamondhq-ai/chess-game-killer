import SwiftUI
import UIKit

// Screen-to-screen transitions built for Beauty of Chess (Alex, 2026-12-31):
// - Twin Royal Guard: sculpted champagne-gold King & smoked-crystal Queen meet in a warm royal
//   glow and part like sovereign guards (Rivals Hall, Throne Road).
// - Ribbon Knight Glide: sculpted gold ribbon Knight sweeps diagonally on a luminous champagne
//   silk arc (Analyze, Your games, Army, Puzzles, Chess DNA).
// - Living Vine Veil: mirrored hammered-gold botanical vines glide inward to a radiant center
//   blossom and part directly onto Learn's Living Chessboard Corridor.
// Trophy Hall, Famous Games and Dungeon keep Castle Doors; Play keeps the rival's film.

/// Plays a transition curtain between two screens in a window above everything, covering
/// full-screen covers and sheets as they swap cleanly at the veil's darkest midpoint.
@MainActor
enum KintsugiCurtain {
    private static var window: UIWindow?

    /// A transition curtain is currently up.
    static var isUp: Bool { window != nil }

    /// Covers the screen with the chosen transition style and calls `swap` once the veil is at
    /// its darkest midpoint, so the new screen is already in place as the curtain opens.
    static func play(_ mode: KintsugiTransitionOverlay.Mode,
                     style: KintsugiTransitionOverlay.Style? = nil,
                     swap: @escaping () -> Void) {
        let resolved = style ?? mode.defaultStyle
        present(swap: swap) { midpoint, complete in
            KintsugiTransitionOverlay(mode: mode, style: resolved, onMidpoint: midpoint, onComplete: complete)
        }
    }

    /// Into a room of the castle (Trophy Hall, Famous Games, the Dungeon): two tall wooden doors
    /// with gold trim close over the screen, then swing open onto the room (Alex picked Castle
    /// doors, 2026-12-14).
    static func castleDoors(swap: @escaping () -> Void) {
        present(swap: swap) { midpoint, complete in
            CastleDoorsOverlay(onMidpoint: midpoint, onComplete: complete)
        }
    }

    /// Into Training (Alex picked The Forge, 2027-01-01): a short film of a hammer striking a
    /// white-hot gold knight on an anvil; its sparks fill the screen and fade onto the lesson.
    static func forge(swap: @escaping () -> Void) {
        guard ForgeFilmOverlay.plays else {
            swap()
            return
        }
        present(swap: swap) { midpoint, complete in
            ForgeFilmOverlay(onMidpoint: midpoint, onComplete: complete)
        }
    }

    private static func present<Overlay: View>(swap: @escaping () -> Void,
                                               overlay make: (@escaping () -> Void, @escaping () -> Void) -> Overlay) {
        guard window == nil, let scene = activeScene else {
            swap()
            return
        }
        let curtain = UIWindow(windowScene: scene)
        curtain.windowLevel = .alert + 1
        curtain.backgroundColor = .clear
        let overlay = make({
            // A finger lands on the new screen from here on.
            curtain.isUserInteractionEnabled = false
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { swap() }
        }, {
            curtain.isHidden = true
            window = nil
        })
        let host = UIHostingController(rootView: overlay)
        host.view.backgroundColor = .clear
        curtain.rootViewController = host
        curtain.isHidden = false
        window = curtain
    }

    private static var activeScene: UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }
}

/// The three signature Beauty of Chess screen transitions.
/// `onMidpoint` fires at 46% (the veil at its peak), `onComplete` when the curtain clears.
struct KintsugiTransitionOverlay: View {
    enum Mode {
        /// 0.50 s: brisk tactical jump (Analyze, Your games, Army, Puzzles, Chess DNA).
        case fast
        /// 0.72 s: grand sovereign or corridor jump (Learn, Rivals Hall, Throne Road).
        case hero

        var duration: TimeInterval { self == .fast ? 0.50 : 0.72 }

        var defaultStyle: Style {
            self == .fast ? .ribbonKnight : .twinRoyalGuard
        }
    }

    enum Style: String, CaseIterable, Identifiable {
        case twinRoyalGuard
        case ribbonKnight
        case livingVine

        var id: String { rawValue }
    }

    let mode: Mode
    let style: Style
    var onMidpoint: () -> Void
    var onComplete: () -> Void
    /// For pictures: hold the transition at this point (0...1) instead of playing it.
    var stillAt: Double? = nil

    init(mode: Mode,
         style: Style? = nil,
         onMidpoint: @escaping () -> Void,
         onComplete: @escaping () -> Void,
         stillAt: Double? = nil) {
        self.mode = mode
        self.style = style ?? mode.defaultStyle
        self.onMidpoint = onMidpoint
        self.onComplete = onComplete
        self.stillAt = stillAt
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("haptics") private var hapticsOn = true

    @State private var startedAt: Date?
    @State private var swapped = false
    @State private var hapticFired = false
    @State private var completed = false

    private static let obsidian = Color(red: 0.051, green: 0.055, blue: 0.067) // #0D0E11
    private static let champagne = Color(red: 0.925, green: 0.824, blue: 0.569) // #ECD291
    private static let ivoryGold = Color(red: 1.000, green: 0.957, blue: 0.827) // #FFF4D3
    private static let gold = Color(red: 0.831, green: 0.686, blue: 0.216) // #D4AF37

    /// With Reduce Motion on: a calm 0.24 s still fade.
    private var duration: TimeInterval { reduceMotion ? 0.24 : mode.duration }

    var body: some View {
        TimelineView(.animation(paused: completed)) { context in
            stage(progress: progress(at: context.date))
                .onChange(of: context.date) { _, now in
                    advance(progress: progress(at: now))
                }
        }
        .ignoresSafeArea()
        .allowsHitTesting(!completed)
        .accessibilityHidden(true)
        .onAppear { startedAt = .now }
    }

    private func progress(at date: Date) -> Double {
        if let stillAt { return stillAt }
        guard let startedAt else { return 0 }
        return min(max(date.timeIntervalSince(startedAt) / duration, 0), 1)
    }

    private func advance(progress p: Double) {
        guard stillAt == nil else { return }
        if !hapticFired, p >= 0.44 {
            hapticFired = true
            if hapticsOn, !reduceMotion {
                UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6)
            }
        }
        if !swapped, p >= 0.46 {
            swapped = true
            onMidpoint()
        }
        if !completed, p >= 1 {
            completed = true
            onComplete()
        }
    }

    @ViewBuilder
    private func stage(progress p: Double) -> some View {
        switch style {
        case .twinRoyalGuard:
            twinRoyalGuardStage(progress: p)
        case .ribbonKnight:
            ribbonKnightStage(progress: p)
        case .livingVine:
            livingVineStage(progress: p)
        }
    }

    // MARK: - 1. Twin Royal Guard (Gold King + Smoked-Crystal Queen)

    private func twinRoyalGuardStage(progress p: Double) -> some View {
        let veil: Double = p < 0.22 ? smooth(p / 0.22) * 0.94
            : p < 0.62 ? 0.94
            : (1 - smooth((p - 0.62) / 0.38)) * 0.94

        let isClosing = p < 0.46
        let pieceOpacity: Double
        let sepFactor: Double
        if reduceMotion {
            sepFactor = 0
            pieceOpacity = p < 0.22 ? smooth(p / 0.22) : (p < 0.68 ? 1 : 1 - smooth((p - 0.68) / 0.32))
        } else if isClosing {
            let u = easeInOutCubic(p / 0.46)
            sepFactor = 1 - u
            pieceOpacity = smooth(p / 0.16)
        } else {
            let u = easeInOutCubic((p - 0.46) / 0.54)
            sepFactor = u
            pieceOpacity = 1 - smooth(max(0, (p - 0.66) / 0.34))
        }

        let meet = exp(-pow((p - 0.46) / 0.15, 2))
        let scale = 0.94 + 0.07 * meet

        return GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let pieceHeight = min(h * 0.34, w * 0.70, 278)
            let closeSep = pieceHeight * 0.24
            let edgeSep = isClosing ? w * 0.56 : w * 0.60
            let sep = closeSep + (edgeSep - closeSep) * sepFactor
            let haloSize = min(w * 0.80, 310)
            let pedestalBase = min(w * 0.58, 224)
            let pedestalSpread = min(w * 0.24, 92)

            ZStack {
                Self.obsidian.opacity(veil)

                // Warm royal champagne light pool blooming between the King and Queen at midpoint.
                Circle()
                    .fill(RadialGradient(
                        colors: [Self.ivoryGold.opacity(0.45 * meet), Self.champagne.opacity(0.24 * meet + 0.10 * pieceOpacity), .clear],
                        center: .center, startRadius: 6, endRadius: haloSize * 0.5
                    ))
                    .frame(width: haloSize, height: haloSize)
                    .blendMode(.plusLighter)

                // Hairline gold pedestal ellipse beneath the royal pair.
                Ellipse()
                    .strokeBorder(
                        LinearGradient(
                            colors: [.clear, Self.champagne.opacity(0.72), Self.ivoryGold.opacity(0.92), Self.champagne.opacity(0.72), .clear],
                            startPoint: .leading, endPoint: .trailing
                        ),
                        lineWidth: 1.1
                    )
                    .frame(width: pedestalBase + pedestalSpread * (1 - meet), height: max(14, pieceHeight * 0.10))
                    .offset(y: pieceHeight * 0.47)
                    .opacity(pieceOpacity * 0.85)

                Image("TransitionGoldKing")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(height: pieceHeight)
                    .scaleEffect(scale)
                    .offset(x: -sep, y: 0)
                    .opacity(pieceOpacity)
                    .shadow(color: Self.champagne.opacity(0.22 * meet), radius: 22)

                Image("TransitionCrystalQueen")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(height: pieceHeight * 0.95)
                    .scaleEffect(scale)
                    .offset(x: sep, y: pieceHeight * 0.025)
                    .opacity(pieceOpacity)
                    .shadow(color: Self.champagne.opacity(0.22 * meet), radius: 22)
            }
            .frame(width: w, height: h)
        }
    }

    // MARK: - 2. Ribbon Knight Glide (Sculpted Gold Ribbon Knight on Champagne Silk Arc)

    private func ribbonKnightStage(progress p: Double) -> some View {
        let e = reduceMotion ? 0.5 : easeInOutCubic(p)
        let bell = sin(p * .pi)
        let veil = (p < 0.22 ? smooth(p / 0.22) : (p < 0.62 ? 1.0 : 1.0 - smooth((p - 0.62) / 0.38))) * 0.88
        let pieceOpacity: Double = p < 0.14 ? smooth(p / 0.14)
            : p < 0.82 ? 1.0
            : 1.0 - smooth((p - 0.82) / 0.18)

        return GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let knightHeight = min(h * 0.34, w * 0.66, 272)
            let haloSize = min(w * 0.64, 240)

            let startPt = CGPoint(x: -w * 0.24, y: h * 0.66)
            let endPt = CGPoint(x: w * 1.24, y: h * 0.34)
            let ctrlPt = CGPoint(x: w * 0.50, y: h * 0.28)
            let pos = quadBezier(t: e, p0: startPt, p1: ctrlPt, p2: endPt)

            ZStack {
                // Silky obsidian sweep veil following the gliding Knight.
                Self.obsidian.opacity(veil)

                if !reduceMotion {
                    // Luminous dual-layer champagne silk ribbon trailing behind the Knight.
                    let trailStart = max(0, e - 0.42)
                    SilkArcShape(p0: startPt, p1: ctrlPt, p2: endPt)
                        .trim(from: trailStart, to: e)
                        .stroke(
                            LinearGradient(
                                colors: [.clear, Self.champagne.opacity(0.42 * bell), Self.ivoryGold.opacity(0.85 * bell)],
                                startPoint: .bottomLeading, endPoint: .topTrailing
                            ),
                            style: StrokeStyle(lineWidth: 14, lineCap: .round)
                        )
                        .blur(radius: 5)
                        .blendMode(.plusLighter)

                    SilkArcShape(p0: startPt, p1: ctrlPt, p2: endPt)
                        .trim(from: max(0, e - 0.34), to: e)
                        .stroke(
                            LinearGradient(
                                colors: [.clear, Self.champagne.opacity(0.75 * bell), Self.ivoryGold.opacity(0.95 * bell)],
                                startPoint: .bottomLeading, endPoint: .topTrailing
                            ),
                            style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                        )
                        .blendMode(.plusLighter)
                }

                // Warm golden halo riding behind the sculpted Ribbon Knight.
                Circle()
                    .fill(RadialGradient(
                        colors: [Self.ivoryGold.opacity(0.35 * pieceOpacity), Self.champagne.opacity(0.18 * pieceOpacity), .clear],
                        center: .center, startRadius: 8, endRadius: haloSize * 0.5
                    ))
                    .frame(width: haloSize, height: haloSize)
                    .position(x: pos.x, y: pos.y)
                    .blendMode(.plusLighter)

                Image("TransitionRibbonKnight")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(height: knightHeight)
                    .scaleEffect(0.96 + 0.08 * bell)
                    .rotationEffect(.degrees(reduceMotion ? 0 : (-12.0 + 20.0 * e)))
                    .position(x: pos.x, y: pos.y)
                    .opacity(pieceOpacity)
                    .shadow(color: Self.champagne.opacity(0.26 * bell), radius: 18)
            }
            .frame(width: w, height: h)
        }
    }

    // MARK: - 3. Living Vine Veil (Mirrored Hammered-Gold Botanical Vines + Center Blossom)

    private func livingVineStage(progress p: Double) -> some View {
        let isClosing = p < 0.46
        let close: Double
        if reduceMotion {
            close = p < 0.22 ? smooth(p / 0.22) : (p < 0.68 ? 1 : 1 - smooth((p - 0.68) / 0.32))
        } else if isClosing {
            close = easeInOutCubic(p / 0.46)
        } else {
            close = 1 - easeInOutCubic((p - 0.46) / 0.54)
        }

        let kiss = exp(-pow((p - 0.46) / 0.11, 2))
        let vineOpacity = 0.22 + 0.78 * close

        return GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let half = w * 0.5
            let reach = half * close + 16 * close
            let panelW = min(half, reach)
            let spineW = max(24, min(w * 0.145, 56))
            let tendrilW = min(w * 0.48, 195)
            let blossomSize = min(w * 0.60, 230)

            ZStack {
                // Mirrored smoked-obsidian curtains sweeping inward from left & right edges.
                HStack(spacing: 0) {
                    Self.obsidian.opacity(0.94)
                        .frame(width: max(0, panelW))
                        .overlay(alignment: .trailing) {
                            LinearGradient(colors: [.clear, Self.champagne.opacity(0.22 * close)],
                                           startPoint: .leading, endPoint: .trailing)
                                .frame(width: 22)
                        }
                    Spacer(minLength: 0)
                    Self.obsidian.opacity(0.94)
                        .frame(width: max(0, panelW))
                        .overlay(alignment: .leading) {
                            LinearGradient(colors: [Self.champagne.opacity(0.22 * close), .clear],
                                           startPoint: .leading, endPoint: .trailing)
                                .frame(width: 22)
                        }
                }
                .frame(width: w, height: h)

                // Left & right sculpted hammered-gold vine spines gliding inward & parting.
                vineSpineColumn(width: spineW, height: h)
                    .position(x: reach - spineW * 0.25, y: h * 0.5)
                    .opacity(vineOpacity)

                vineSpineColumn(width: spineW, height: h)
                    .scaleEffect(x: -1, y: 1)
                    .position(x: w - reach + spineW * 0.25, y: h * 0.5)
                    .opacity(vineOpacity)

                // Three tiers of mirrored branching tendrils intertwining toward center.
                ForEach(0..<3, id: \.self) { tier in
                    let ty = h * (0.25 + Double(tier) * 0.25)
                    let imgName = tier == 1 ? "LearnVineTendril2" : "LearnVineTendril1"
                    Image(imgName)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: tendrilW, height: 54)
                        .position(x: reach - spineW * 0.5, y: ty)
                        .opacity(vineOpacity * 0.95)

                    Image(imgName)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: tendrilW, height: 54)
                        .scaleEffect(x: -1, y: 1)
                        .position(x: w - reach + spineW * 0.5, y: ty)
                        .opacity(vineOpacity * 0.95)
                }

                // Radiant golden 6-petal blossom blooming at center when the two vines meet.
                if kiss > 0.03 {
                    ZStack {
                        Circle()
                            .fill(RadialGradient(
                                colors: [Self.ivoryGold.opacity(0.85 * kiss), Self.champagne.opacity(0.35 * kiss), .clear],
                                center: .center, startRadius: 4, endRadius: blossomSize * 0.5
                            ))
                            .frame(width: blossomSize, height: blossomSize)
                            .blendMode(.plusLighter)

                        ForEach(0..<6, id: \.self) { idx in
                            let angle = Double(idx) * (.pi / 3.0) + p * 1.1
                            let dist = min(w * 0.06, 22.0) * kiss
                            let petalSize = min(w * 0.05, 18.0) * kiss
                            Circle()
                                .strokeBorder(Self.ivoryGold.opacity(0.85 * kiss), lineWidth: 1.5)
                                .frame(width: petalSize, height: petalSize)
                                .offset(x: cos(angle) * dist, y: sin(angle) * dist)
                        }
                    }
                    .position(x: w * 0.5, y: h * 0.5)
                }
            }
            .frame(width: w, height: h)
        }
    }

    private func vineSpineColumn(width: CGFloat, height: CGFloat) -> some View {
        VStack(spacing: -26) {
            Image("LearnVineSpine")
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: width)
            Image("LearnVineSpine")
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: width)
                .scaleEffect(y: -1)
        }
        .frame(width: width, height: height)
        .clipped()
    }

    // MARK: - Curves

    private func smooth(_ x: Double) -> Double {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }

    private func easeInOutCubic(_ x: Double) -> Double {
        let t = min(max(x, 0), 1)
        return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }

    private func quadBezier(t: Double, p0: CGPoint, p1: CGPoint, p2: CGPoint) -> CGPoint {
        let u = 1 - t
        let x = u * u * p0.x + 2 * u * t * p1.x + t * t * p2.x
        let y = u * u * p0.y + 2 * u * t * p1.y + t * t * p2.y
        return CGPoint(x: x, y: y)
    }
}

private struct SilkArcShape: Shape {
    let p0: CGPoint
    let p1: CGPoint
    let p2: CGPoint

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: p0)
        path.addQuadCurve(to: p2, control: p1)
        return path
    }
}

#Preview("Twin Royal Guard") {
    ZStack {
        Color.gray
        KintsugiTransitionOverlay(mode: .hero, style: .twinRoyalGuard, onMidpoint: {}, onComplete: {}, stillAt: 0.46)
    }
}

#Preview("Ribbon Knight Glide") {
    ZStack {
        Color.gray
        KintsugiTransitionOverlay(mode: .fast, style: .ribbonKnight, onMidpoint: {}, onComplete: {}, stillAt: 0.46)
    }
}

#Preview("Living Vine Veil") {
    ZStack {
        Color.gray
        KintsugiTransitionOverlay(mode: .hero, style: .livingVine, onMidpoint: {}, onComplete: {}, stillAt: 0.46)
    }
}
