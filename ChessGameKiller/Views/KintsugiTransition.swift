import SwiftUI
import UIKit

// Between screens on the big jumps (Alex picked his own Obsidian and Kintsugi Knight, with gold
// eyes, 2026-12-13): a black stone knight with gold seams rises over an obsidian veil, its seams
// light up, a hairline gold ring opens like an iris and the next screen shows through it.
// Choreography from Alex's TRANSITION_SPEC.md ("Kintsugi Iris Vault"). The tabs, the You panel
// and Play keep their own moves: Play already has the rival's film.

/// Plays the knight between two screens. It runs in a window of its own above everything, so it
/// covers full-screen covers and sheets as they open, which are set up at the veil's darkest
/// moment without their own slide.
@MainActor
enum KintsugiCurtain {
    private static var window: UIWindow?

    /// The knight is on the screen.
    static var isUp: Bool { window != nil }

    /// Covers the screen with the knight and calls `swap` once the veil is at its darkest, so
    /// the new screen is already there as the veil lifts. While the knight is up a second jump
    /// just happens, without a second knight.
    static func play(_ mode: KintsugiTransitionOverlay.Mode, swap: @escaping () -> Void) {
        present(swap: swap) { midpoint, complete in
            KintsugiTransitionOverlay(mode: mode, onMidpoint: midpoint, onComplete: complete)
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

/// The knight's move itself. `onMidpoint` comes at 45% (the veil at its darkest), `onComplete`
/// when it has faded away.
struct KintsugiTransitionOverlay: View {
    enum Mode {
        /// 0.46 s: a door on Home to its screen (Analyze, Your games, the army).
        case fast
        /// 0.72 s: into a room of the castle, the rivals' hall or the road to the throne.
        case hero

        var duration: TimeInterval { self == .fast ? 0.46 : 0.72 }
    }

    let mode: Mode
    var onMidpoint: () -> Void
    var onComplete: () -> Void
    /// For pictures: hold the move at this point (0...1) instead of playing it.
    var stillAt: Double? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("haptics") private var hapticsOn = true

    @State private var startedAt: Date?
    @State private var swapped = false
    @State private var ringPulsed = false
    @State private var completed = false

    private static let obsidian = Color(red: 0.051, green: 0.055, blue: 0.067) // #0D0E11
    private static let champagne = Color(red: 0.914, green: 0.812, blue: 0.561) // #E9CF8F
    private static let gold = Color(red: 0.831, green: 0.686, blue: 0.216) // #D4AF37

    /// With Reduce Motion on: a short plain fade with the knight still.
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
        if !ringPulsed, p >= 0.18 {
            ringPulsed = true
            if hapticsOn, !reduceMotion {
                UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.65)
            }
        }
        if !swapped, p >= 0.45 {
            swapped = true
            onMidpoint()
        }
        if !completed, p >= 1 {
            completed = true
            onComplete()
        }
    }

    private func stage(progress p: Double) -> some View {
        let veil: Double = p < 0.25 ? smooth(p / 0.25) * 0.94
            : p < 0.62 ? 0.94
            : (1 - smooth((p - 0.62) / 0.38)) * 0.94
        let shown: Double = p < 0.18 ? smooth(p / 0.18)
            : p < 0.68 ? 1
            : 1 - smooth((p - 0.68) / 0.32)
        let size: CGFloat = mode == .hero ? 240 : 196
        return ZStack {
            Self.obsidian.opacity(veil)
            if reduceMotion {
                knight(size: size).opacity(shown)
            } else {
                animatedKnight(progress: p, size: size).opacity(shown)
            }
        }
    }

    private func knight(size: CGFloat) -> some View {
        Image("ObsidianKintsugiKnight")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
    }

    private func animatedKnight(progress p: Double, size: CGFloat) -> some View {
        let enter = smooth(min(p / 0.35, 1))
        let exit = smooth(max((p - 0.68) / 0.32, 0))
        let scale = 0.88 + 0.12 * enter + 0.06 * exit
        let yaw = -11.0 * (1 - enter) + 6.0 * exit
        let sheen = smooth(min(max((p - 0.14) / 0.56, 0), 1))
        let ring = smooth(min(max((p - 0.18) / 0.64, 0), 1))
        return ZStack {
            iris(size: size, grow: ring, exit: exit)
            knight(size: size)
            veins(size: size, sheen: sheen, exit: exit)
        }
        .frame(width: size, height: size)
        .scaleEffect(scale)
        .offset(y: -12 * exit)
        .rotation3DEffect(.degrees(yaw), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
    }

    /// The hairline gold ring under the knight's collar, opening out like an iris.
    private func iris(size: CGFloat, grow: Double, exit: Double) -> some View {
        Ellipse()
            .strokeBorder(
                LinearGradient(colors: [Self.champagne.opacity(0.85), Self.gold.opacity(0.45), Self.champagne.opacity(0.85)],
                               startPoint: .leading, endPoint: .trailing),
                lineWidth: max(0.8, 1.6 - 0.7 * grow)
            )
            .frame(width: size * (0.44 + 2.8 * grow), height: size * (0.095 + 0.62 * grow))
            .position(x: size * 0.482, y: size * 0.942)
            .opacity((1 - exit) * (1 - 0.55 * grow))
    }

    /// The gold seams, collar and eyes, with a warm light running through them.
    private func veins(size: CGFloat, sheen: Double, exit: Double) -> some View {
        Image("ObsidianKintsugiKnightVeins")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .overlay {
                LinearGradient(stops: [
                    .init(color: .clear, location: max(0, sheen * 1.4 - 0.45)),
                    .init(color: Self.champagne.opacity(0.95), location: min(1, max(0, sheen * 1.4 - 0.15))),
                    .init(color: .clear, location: min(1, sheen * 1.4 + 0.15)),
                ], startPoint: .bottomLeading, endPoint: .topTrailing)
                .blendMode(.sourceAtop)
            }
            .compositingGroup()
            .blendMode(.plusLighter)
            .opacity(0.92 * (1 - exit * 0.4))
    }

    private func smooth(_ x: Double) -> Double {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }
}

#Preview("Kintsugi knight") {
    ZStack {
        Color.gray
        KintsugiTransitionOverlay(mode: .hero, onMidpoint: {}, onComplete: {})
    }
}
