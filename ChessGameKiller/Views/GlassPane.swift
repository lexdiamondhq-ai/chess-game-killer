import SwiftUI

// The app's one glass. The board's frame, the top bar, the player lines, the dock and the cards
// all sit on it, so every screen reads as one piece of polished glass over the same lit backdrop.

/// How much the glass frosts what is behind it.
enum GlassWeight {
    /// Nearly clear, for glass over a picture: the board's frame, a card over the board.
    case clear
    /// Frosted, for chrome over the backdrop: bars, player lines, cards with text on them.
    case regular
}

/// Puts the view on the app's glass: Liquid Glass on iOS 26, the same glass the top bar's buttons
/// sit on, and before it a frosted pane with a soft sheen and a bright polished edge, so it reads
/// as glass and never as a grey box.
struct GlassPane<S: InsettableShape>: ViewModifier {
    let shape: S
    /// A faint color in the glass, such as the side to move or a selected card.
    var tint: Color?
    var weight: GlassWeight = .regular

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            // Glass on the view itself, as the system does it, so what sits on it reads well.
            // The gilded edge lies over it, so every pane's border catches the light alike
            // (the frosted pane below draws its own).
            content.glassEffect(GlassSurface<S>.liquidGlass(weight: weight, tint: tint), in: shape)
                .overlay { if weight == .regular { PolishedEdge(shape: shape, edge: .glass) } }
        } else {
            content.background { GlassSurface(shape: shape, tint: tint, weight: weight) }
        }
        #else
        content.background { GlassSurface(shape: shape, tint: tint, weight: weight) }
        #endif
    }
}

/// The glass itself, for use as a background.
struct GlassSurface<S: InsettableShape>: View {
    let shape: S
    var tint: Color?
    var weight: GlassWeight = .regular

    /// Light only on the board home's Light and Middle rooms: the frost brightens there instead.
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        pane
            // Not on the board's clear frame, which has its own fine line where glass meets stone.
            .overlay { if weight == .regular { PolishedEdge(shape: shape, edge: .glass) } }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var pane: some View {
        if reduceTransparency {
            let dark: Bool = scheme != .light
            shape.fill(dark ? Color(hex: 0x16171C) : Color(hex: 0xF7F4EE))
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                // Liquid Glass brings its own light, edge and shadow; nothing is drawn over it.
                Color.clear.glassEffect(Self.liquidGlass(weight: weight, tint: tint), in: shape)
            } else {
                fallback
            }
            #else
            fallback
            #endif
        }
    }

    /// What the frost is washed with: deep smoked obsidian over a dark room, crisp porcelain over a light one.
    private var frost: Color {
        let clear: Bool = weight == .clear
        if scheme == .light { return Color.white.opacity(clear ? 0.14 : 0.62) }
        return Color(hex: 0x0D0E11).opacity(clear ? 0.14 : 0.42)
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    static func liquidGlass(weight: GlassWeight, tint: Color?) -> Glass {
        let glass: Glass = weight == .clear ? .clear : .regular
        guard let tint else { return glass }
        return glass.tint(tint.opacity(0.28))
    }
    #endif

    /// Before iOS 26: a smoked Liquid Glass pane in dark obsidian (or crisp frosted porcelain on
    /// light), with an optical top-leading sheen and a whisper-thin specular catchlight rim.
    private var fallback: some View {
        let dark: Bool = scheme != .light
        return ZStack {
            if weight == .regular {
                // Soft ambient shadow lifts the pane cleanly off obsidian or alabaster.
                shape.fill(Polish.cast(dark: dark))
                    .blur(radius: dark ? 14 : 11)
                    .offset(y: dark ? 6 : 4)
            }
            shape.fill(weight == .clear ? AnyShapeStyle(Material.ultraThinMaterial.opacity(0.6))
                                        : AnyShapeStyle(Material.ultraThinMaterial))
            shape.fill(frost)
            if let tint {
                shape.fill(tint.opacity(dark ? 0.16 : 0.12))
            }
            shape.fill(LinearGradient(
                stops: [
                    .init(color: .white.opacity(weight == .clear ? 0.16 : (dark ? 0.095 : 0.24)), location: 0),
                    .init(color: .white.opacity(dark ? 0.02 : 0.04), location: 0.48),
                    .init(color: .white.opacity(dark ? 0.045 : 0.08), location: 1),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
            // Regular panes wear `PolishedEdge(edge: .glass)` above; clear panes keep their own thin rim.
            if weight == .clear {
                shape.strokeBorder(
                    LinearGradient(colors: [
                        .white.opacity(dark ? 0.22 : 0.85),
                        .white.opacity(dark ? 0.05 : 0.15),
                        .white.opacity(dark ? 0.11 : 0.32),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.75
                )
            }
        }
    }
}

/// Architectural smoked-obsidian hero monolith with an overhead volumetric champagne spotlight
/// and whisper-thin optical specular rim (used for signature hero anchors like Today's Move,
/// The Traffic Light, and Chess DNA).
struct ObsidianHeroSurface<S: InsettableShape>: View {
    let shape: S
    var spotlight: Color = Color(hex: 0xE8C27A)

    var body: some View {
        ZStack {
            shape.fill(LinearGradient(
                colors: [Color(hex: 0x1F1C18), Color(hex: 0x131316), Color(hex: 0x0E0F12)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
            shape.fill(RadialGradient(
                colors: [spotlight.opacity(0.22), spotlight.opacity(0.06), Color.clear],
                center: UnitPoint(x: 0.5, y: -0.08), startRadius: 0, endRadius: 240
            ))
            shape.strokeBorder(LinearGradient(
                stops: [
                    .init(color: Color(hex: 0xFFF3D8).opacity(0.26), location: 0),
                    .init(color: Color.white.opacity(0.09), location: 0.45),
                    .init(color: Color.white.opacity(0.14), location: 1),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ), lineWidth: 0.8)
        }
        .shadow(color: Color.black.opacity(0.42), radius: 18, y: 10)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Sets the view on the app's glass, in `shape`. `tint` colors the glass faintly.
    func glassPane<S: InsettableShape>(_ shape: S, tint: Color? = nil, weight: GlassWeight = .regular) -> some View {
        modifier(GlassPane(shape: shape, tint: tint, weight: weight))
    }

    /// Sets the view inside a volumetric smoked-obsidian hero monolith.
    func obsidianHero<S: InsettableShape>(_ shape: S, spotlight: Color = Color(hex: 0xE8C27A)) -> some View {
        background { ObsidianHeroSurface(shape: shape, spotlight: spotlight) }
    }
}

/// A sheet's title bar with something behind it once the page scrolls under it, so the page's
/// text never runs through the title and its buttons. iOS 26 frosts the edge firmly; before it,
/// the bar takes its usual material.
struct SheetTitleBar: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(.hard, for: .top)
        } else {
            content.toolbarBackground(.thinMaterial, for: .navigationBar)
        }
        #else
        content.toolbarBackground(.thinMaterial, for: .navigationBar)
        #endif
    }
}

/// A row pinned right under a sheet's title, as part of its bar: on iOS 26 one frosted edge
/// covers both, and before it the row takes the bar's material once the page runs under it.
struct SheetBarRow<Row: View>: ViewModifier {
    let runsUnder: Bool
    @ViewBuilder let row: Row

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.safeAreaBar(edge: .top, spacing: 0) { row }
        } else {
            pinned(content)
        }
        #else
        pinned(content)
        #endif
    }

    private func pinned(_ content: Content) -> some View {
        content.safeAreaInset(edge: .top, spacing: 0) {
            row.background {
                Rectangle()
                    .fill(.thinMaterial)
                    .opacity(runsUnder ? 1 : 0)
                    .accessibilityHidden(true)
            }
        }
    }
}

extension View {
    /// See ``SheetTitleBar``. Goes on the sheet's scroll view.
    func sheetTitleBar() -> some View { modifier(SheetTitleBar()) }

    /// See ``SheetBarRow``. Goes on the same scroll view, after `sheetTitleBar`.
    func sheetBarRow<Row: View>(runsUnder: Bool, @ViewBuilder row: () -> Row) -> some View {
        modifier(SheetBarRow(runsUnder: runsUnder, row: row))
    }

    /// The same, with the sheet's title drawn in the display face. On these two sheets the bar
    /// showed the title in the system's plain face, unlike Learn and Your games, so the title
    /// is set here by hand; `navigationTitle` stays for VoiceOver and the back button.
    func sheetTitleBar(_ title: String) -> some View {
        modifier(SheetTitleBar())
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(.display(.headline, weight: .semibold))
                        .lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                }
            }
    }
}
