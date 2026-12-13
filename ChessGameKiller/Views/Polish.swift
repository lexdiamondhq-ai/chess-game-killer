import SwiftUI

// The app's finish, in one place: the gilded edge every card, bar and pane wears. Every screen
// takes its edge from here, so the whole app is polished alike (Alex, 2026-11-26: "polish up
// every single screen, make the colors pop out, highlight the borders"; picked the Rich look).

enum Polish {
    // MARK: Gold

    /// Gold where the light catches it, on a dark room and on a light one.
    static func goldCatch(dark: Bool) -> Color { dark ? Color(hex: 0xFBE6B0) : Color(hex: 0xD9A94E) }
    static func goldBase(dark: Bool) -> Color { dark ? Color(hex: 0xE8C27A) : Color(hex: 0xB7832E) }
    static func goldDeep(dark: Bool) -> Color { dark ? Color(hex: 0xA8793A) : Color(hex: 0x8A5F1E) }

    /// Gold for words and fine drawings: the gold a group's carved label wears, so a link, an
    /// eyebrow and a label on one page are one metal. Deep enough to read on cream (5.2:1).
    static func goldInk(dark: Bool) -> Color { dark ? goldBase(dark: true) : goldDeep(dark: false) }

    /// Gold for a small solid shape that isn't a button: the lit part of a bar, a switch that
    /// is on. The body of the edge's gold, a step lighter than the ink on a light page.
    static func goldFill(dark: Bool) -> Color { goldBase(dark: dark) }

    /// The empty part of a bar or a scale, and a ring nobody chose: the page's own warm ink
    /// worn thin, never a neutral grey.
    static func track(dark: Bool, strong: Bool = false) -> Color {
        dark ? Color(hex: 0xF4EDDF).opacity(strong ? 0.30 : 0.14)
             : Color(hex: 0x3A2A12).opacity(strong ? 0.28 : 0.12)
    }

    /// What a card, a chip or a thumbnail casts on the page: deep obsidian shadow in a dark room,
    /// warm umber on alabaster, where black leaves a grey smudge.
    static func cast(dark: Bool, strength: Double = 1) -> Color {
        dark ? Color.black.opacity(0.42 * strength) : Color(hex: 0x3A2812).opacity(0.09 * strength)
    }

    /// An edge's three tones: where the light catches it, its body, and its shade.
    struct Metal {
        let catchLight: Color
        let base: Color
        let deep: Color
    }

    /// The app's gold, or the same three tones cut from a look's own metal (Sculpted's silver,
    /// Neon's cyan), so an edge never argues with the board it frames.
    static func metal(_ own: Color?, dark: Bool) -> Metal {
        guard let own else {
            return Metal(catchLight: goldCatch(dark: dark), base: goldBase(dark: dark), deep: goldDeep(dark: dark))
        }
        return Metal(catchLight: own.mixed(with: .white, by: dark ? 0.45 : 0.2), base: own,
                     deep: own.mixed(with: .black, by: 0.3))
    }

    /// What an edge is for.
    enum Edge {
        /// A card or a row at rest.
        case card
        /// A pane of the app's glass: a bar, the dock, a glass card.
        case glass
        /// The one thing to look at: your move, the card in front, a selected choice.
        case lit
        /// A small pill or chip.
        case pill
        /// A well or a choice set into a card: quieter than the card around it.
        case well
    }

    /// The edge's strength where the light catches it, in its middle, and at the far corner.
    static func edgeStrength(_ edge: Edge, dark: Bool) -> (catchLight: Double, middle: Double, far: Double) {
        switch edge {
        case .lit:
            let room: Double = dark ? 1 : 1.05
            return (min(1, 0.92 * room), min(1, 0.42 * room), min(1, 0.62 * room))
        case .card, .glass:
            return dark ? (0.24, 0.06, 0.13) : (0.85, 0.08, 0.12)
        case .pill:
            return dark ? (0.20, 0.05, 0.11) : (0.78, 0.07, 0.10)
        case .well:
            return dark ? (0.14, 0.04, 0.08) : (0.55, 0.05, 0.08)
        }
    }

    static func edgeWidth(_ edge: Edge) -> CGFloat {
        switch edge {
        case .lit: return 1.15
        case .card, .glass: return 0.75
        case .pill, .well: return 0.6
        }
    }

    /// A thin line's width brought to whole screen pixels, one at least: three quarters of a
    /// point is two and a quarter pixels on a 3x phone, and the odd quarter drew as a faint
    /// soft line inside every card's rim. Two clean pixels is crisp.
    static func snapped(_ width: CGFloat, scale: CGFloat) -> CGFloat {
        let scale: CGFloat = max(scale, 1)
        return max(1, (width * scale).rounded()) / scale
    }

    /// Resting glass and cards wear a whisper-thin optical specular rim so gold stays precious
    /// for `.lit` highlights, primary buttons, and active progress.
    static func edgeGradient(_ edge: Edge, metal: Metal, dark: Bool) -> LinearGradient {
        let s = edgeStrength(edge, dark: dark)
        if edge == .lit {
            return LinearGradient(
                stops: [
                    .init(color: metal.catchLight.opacity(s.catchLight), location: 0),
                    .init(color: metal.base.opacity(s.middle), location: 0.38),
                    .init(color: metal.deep.opacity(s.middle), location: 0.66),
                    .init(color: metal.base.opacity(s.far), location: 1),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        if dark {
            return LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(s.catchLight), location: 0),
                    .init(color: Color.white.opacity(s.middle), location: 0.42),
                    .init(color: Color.white.opacity(s.middle * 0.6), location: 0.72),
                    .init(color: Color.white.opacity(s.far), location: 1),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        let warmEdge = Color(hex: 0x3A2A12)
        return LinearGradient(
            stops: [
                .init(color: Color.white.opacity(s.catchLight), location: 0),
                .init(color: warmEdge.opacity(s.middle), location: 0.45),
                .init(color: warmEdge.opacity(s.far), location: 1),
            ],
            startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// The glow that spills past a lit edge. Only the thing that needs you glows.
    static func edgeGlow(_ edge: Edge, dark: Bool) -> Double {
        edge == .lit ? (dark ? 0.22 : 0.14) : 0
    }
}

private struct PolishMetalKey: EnvironmentKey {
    static let defaultValue: Color? = nil
}

extension EnvironmentValues {
    /// The metal this screen's edges are cut from; nil for the app's gold.
    var polishMetal: Color? {
        get { self[PolishMetalKey.self] }
        set { self[PolishMetalKey.self] = newValue }
    }
}

extension BoardTheme {
    /// The metal the game screen's edges are cut from: nil for the app's gold, which every warm
    /// look wears; Sculpted's silver; and the lit color of Neon and the rivals' boards.
    var polishMetal: Color? {
        switch id {
        case .sculpted: return trainingAccent
        case .neon, .spark, .drift, .pulse, .vector, .singularity: return accent
        default: return nil
        }
    }

    /// The same for the screens around the board, which wear the home's metal (see
    /// `screenScheme`): gold on every look but Sculpted.
    var screenPolishMetal: Color? { id == .sculpted ? trainingAccent : nil }
}

/// A shape's optical specular or gilded edge (see `Polish`).
struct PolishedEdge<S: InsettableShape>: View {
    let shape: S
    var edge: Polish.Edge = .card
    /// The room's light or dark; the environment's when nil.
    var dark: Bool? = nil

    @Environment(\.colorScheme) private var scheme
    @Environment(\.polishMetal) private var ownMetal
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let isDark: Bool = dark ?? (scheme == .dark)
        let metal: Polish.Metal = Polish.metal(ownMetal, dark: isDark)
        let glow: Double = Polish.edgeGlow(edge, dark: isDark)
        // Whole pixels, so the rim and the bevel inside it are clean lines (see `snapped`).
        let rim: CGFloat = Polish.snapped(Polish.edgeWidth(edge), scale: displayScale)
        let bevel: CGFloat = Polish.snapped(0.5, scale: displayScale)
        let bevelInset: CGFloat = Polish.snapped(0.75, scale: displayScale)
        ZStack {
            if glow > 0 {
                shape.stroke(metal.base.opacity(glow), lineWidth: 2.5)
                    .blur(radius: 7)
            }
            if isDark, edge == .lit || edge == .card {
                // A quiet specular bevel just inside the optical rim.
                shape.inset(by: bevelInset).strokeBorder(Color.white.opacity(0.045), lineWidth: bevel)
            }
            shape.strokeBorder(Polish.edgeGradient(edge, metal: metal, dark: isDark), lineWidth: rim)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Lays the gilded edge over the view, in `shape`.
    func polishedEdge<S: InsettableShape>(_ shape: S, _ edge: Polish.Edge = .card, dark: Bool? = nil) -> some View {
        overlay { PolishedEdge(shape: shape, edge: edge, dark: dark) }
    }
}
