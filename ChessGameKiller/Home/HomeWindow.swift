import ChessKit
import SwiftUI

/// Someone at the table: the next rival waits across the board as its own glowing light, high
/// over the far squares, drifting while it waits.
struct HomeRivalPresence: View {
    let rival: Rival
    let leaning: Bool
    let scroll: HomeScroll

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drifting = false
    @State private var shown = false

    /// Across the window, a little right of the middle: clear of the tag on the left and the
    /// button on the right.
    static let across: CGFloat = 0.615

    /// The orb's width in a window this size.
    static func orb(in size: CGSize) -> CGFloat {
        min(max(size.width * 0.16, 48), 62)
    }

    /// Where the orb floats: in the window's top, a little right of the middle. As the page
    /// scrolls (`turned` 0 to 1) the board turns under it and the orb slides the other way a little.
    static func center(in size: CGSize, turned: CGFloat = 0) -> CGPoint {
        let x: CGFloat = size.width * across - turned * 14
        let y: CGFloat = max(size.height * 0.2, orb(in: size) / 2 + 10)
        return CGPoint(x: x, y: y)
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let orb: CGFloat = Self.orb(in: size)
            let turned: CGFloat = min(max(scroll.y / max(size.height, 1), 0), 1)
            let spot: CGPoint = Self.center(in: size, turned: turned)
            let x: CGFloat = spot.x
            let y: CGFloat = spot.y
            let grown: CGFloat = shown ? 1 : 0.86
            let lean: CGFloat = leaning ? 1.1 : 1
            let glow: Double = shown ? (drifting ? 1 : 0.78) : 0
            ZStack {
                halo(orb)
                    .opacity(glow)
                    .position(x: x, y: y)
                Image(rival.glowName)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: orb, height: orb)
                    .scaleEffect(grown * lean)
                    .offset(y: drifting ? -3 : 2)
                    .opacity(shown ? 1 : 0)
                    .position(x: x, y: y)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear(perform: appear)
        .onChange(of: rival.level) { _, _ in
            shown = false
            appear()
        }
        .animation(.spring(response: 0.7, dampingFraction: 0.75), value: leaning)
    }

    private func appear() {
        withAnimation(.easeOut(duration: 1.1).delay(0.35)) { shown = true }
        guard !reduceMotion, !drifting else { return }
        withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) { drifting = true }
    }

    /// The light around the orb, brightest at its heart.
    private func halo(_ orb: CGFloat) -> some View {
        Ellipse()
            .fill(RadialGradient(colors: [rival.light.opacity(0.5), rival.light.opacity(0.16), rival.light.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: orb * 1.55))
            .frame(width: orb * 3.4, height: orb * 2.5)
            .blendMode(.plusLighter)
    }
}

/// Camera and presence math shared by `HomeStageBoard` and camera tests.
struct HomeWindowBoard: View, Animatable {
    let stage: SculptedStage
    let look: SculptedLook
    let pieces: [Piece]
    let black: Bool
    let scroll: HomeScroll
    let size: CGSize
    let travel: CGFloat
    let light: UIColor
    let leaning: Bool
    var arrival: CGFloat

    var animatableData: CGFloat {
        get { arrival }
        set { arrival = newValue }
    }

    var body: some View {
        let scrolled: CGFloat = min(max(scroll.y / max(travel, 1), 0), 1)
        HomeHeroBoard(stage: stage, look: look, pieces: pieces,
                      camera: Self.camera(size: size, scrolled: scrolled, arrival: arrival, black: black),
                      presence: Self.presence(light, arrival: arrival, leaning: leaning))
            .frame(width: size.width, height: size.height)
    }

    /// The rival's light comes up as the camera settles in, as if it had been waiting for you,
    /// and is a touch brighter while a game waits on your move. Rounded, so a frame of the
    /// glide in only relights the board when the light has visibly changed.
    static func presence(_ light: UIColor, arrival: CGFloat, leaning: Bool) -> SculptedPresence {
        let settled = Float(1 - min(max(arrival, 0), 1))
        let strength = (0.2 + 0.8 * settled) * (leaning ? 1.15 : 1)
        return .window(light, strength: (strength * 50).rounded() / 50)
    }

    /// Where the look point sits in the window at rest: a little above the middle, so the
    /// pieces stand in the window's top and its foot is left for the words.
    static let restAnchor: Float = 0.12
    /// The share of the home's full walk the camera takes as the window scrolls away.
    static let turn: Float = 0.45
    /// How high and far back the camera starts before it settles.
    static let rise: Float = 0.7

    /// The home's hero camera, seen through the window. The lens spans the window's width,
    /// as it spans the screen's on the game, so the pieces keep the size players know.
    static func camera(size: CGSize, scrolled: CGFloat, arrival: CGFloat, black: Bool) -> SculptedCamera {
        let aspect = Float(size.width / max(size.height, 1))
        let progress = Float(min(max(scrolled, 0), 1)) * turn
        let anchor = restAnchor * (1 - Float(min(max(scrolled, 0), 1)))
        return HomeHeroCamera.camera(aspect: aspect, anchor: anchor, progress: progress,
                                     pull: Float(min(max(arrival, 0), 1)) * rise, black: black)
    }
}
