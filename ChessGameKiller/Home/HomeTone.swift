import SwiftUI
import UIKit

/// The board home's colors, as on the 1A pages: Light (bright and airy, daytime), Middle (soft
/// stone, dusk and rose: calm, neither white nor black) or Dark (deep obsidian and smoked glass,
/// with champagne gold highlights). Dark is the default; Settings and the sheet's You tab change it.
enum HomeToneMode: String, CaseIterable, Identifiable {
    case light, middle, dark

    static let key = "homeTone"
    static let defaultMode: HomeToneMode = .dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "Light"
        case .middle: return "Middle"
        case .dark: return "Dark"
        }
    }

    var blurb: String {
        switch self {
        case .light: return "Bright and airy, like daytime."
        case .middle: return "Soft stone: calm, neither white nor black."
        case .dark: return "Deep obsidian and smoked glass, with gold highlights."
        }
    }

    var scheme: ColorScheme { self == .dark ? .dark : .light }
}

/// The home's colors, taken from the board it stands on: the dark of the room, the stone's
/// warmth, the pieces' metal and the ivory of the white set. Gilded gives obsidian and
/// satin champagne gold, Midnight ink blue and gold, Bordeaux wine; so the page belongs to the board.
/// In Light and Middle the room turns to alabaster or stone, the ink to the dark of the set, and
/// the one solid button goes dark.
struct HomeTone {
    /// The room: the deepest color, behind everything (the palest, in Light).
    let canvas: Color
    /// A clock face's solid fill, for a reader who asks for less transparency.
    let smoke: Color
    /// The pool of light the board stands in.
    let pool: Color
    /// The pieces' metal: the only accent, used sparingly (the side to move, the next rung).
    let metal: Color
    /// The white pieces' ivory: the one solid button (the black set's ink, in Light and Middle).
    let ivory: Color
    let onIvory: Color
    /// Text: warm white in the dark, the set's own dark in Light and Middle.
    var ink: Color = HomeTone.warmWhite
    /// The scheme the home is drawn in, so the glass and the system's parts match.
    var scheme: ColorScheme = .dark
    /// Which appearance mode produced this tone (Light, Middle stone, or Dark).
    var mode: HomeToneMode = .dark

    static let warmWhite = Color(red: 0.965, green: 0.945, blue: 0.91)

    /// Two quieter steps of the ink. The quietest still reads at small sizes on every room.
    var ink2: Color { ink.opacity(0.8) }
    var ink3: Color { ink.opacity(scheme == .dark ? 0.66 : 0.7) }
    var hairline: Color { ink.opacity(0.17) }
    /// Something happening right now, like players waiting online: a soft green, the one
    /// color that isn't the board's, kept to a dot.
    /// On a light page the dot is a step brighter than the emerald ink: at 6 to 8 pt the ink
    /// reads near black.
    var live: Color { scheme == .dark ? StoneInk.emerald.color(dark: true) : HomeTone.liveOnLight }
    static let liveOnLight = Color(hex: 0x258F55)
    /// How dark the shadow under the sheet and the cards falls.
    var shadow: Double { scheme == .dark ? 0.42 : 0.1 }

    static func of(_ look: SculptedLook, mode: HomeToneMode = .dark) -> HomeTone {
        switch mode {
        case .dark: return dark(look)
        case .light: return light(look)
        case .middle: return middle(look)
        }
    }

    private static func dark(_ look: SculptedLook) -> HomeTone {
        switch look.name {
        case "Portoro":
            return HomeTone(canvas: Color(hex: 0x0B0C0F), smoke: Color(hex: 0x15161B), pool: Color(hex: 0x524A3E),
                            metal: Color(hex: 0xE6C17A), ivory: Color(hex: 0xF5F0E6), onIvory: Color(hex: 0x14100A))
        case "Noir":
            return HomeTone(canvas: Color(hex: 0x0B0C0F), smoke: Color(hex: 0x15161A), pool: Color(hex: 0x4E4D4A),
                            metal: Color(hex: 0xD6C298), ivory: Color(hex: 0xF5F0E6), onIvory: Color(hex: 0x14100A))
        case "Bordeaux":
            return HomeTone(canvas: Color(hex: 0x120A0C), smoke: Color(hex: 0x1F1215), pool: Color(hex: 0x6E3F44),
                            metal: Color(hex: 0xE4BA78), ivory: Color(hex: 0xF5F0E6), onIvory: Color(hex: 0x14100A))
        case "Midnight":
            return HomeTone(canvas: Color(hex: 0x090C13), smoke: Color(hex: 0x111724), pool: Color(hex: 0x445376),
                            metal: Color(hex: 0xE4BD78), ivory: Color(hex: 0xF5F0E6), onIvory: Color(hex: 0x14100A))
        case "Sculpted":
            return HomeTone(canvas: Color(hex: 0x0C0D10), smoke: Color(hex: 0x16171C), pool: Color(hex: 0x50535A),
                            metal: Color(hex: 0xCED0D6), ivory: Color(hex: 0xF2F2EF), onIvory: Color(hex: 0x0E1217))
        default:
            // Gilded: architectural dark obsidian, warm volumetric spotlight, and satin champagne gold.
            return HomeTone(canvas: Color(hex: 0x0D0E11), smoke: Color(hex: 0x16171C), pool: Color(hex: 0x5C4B38),
                            metal: Color(hex: 0xE8C27A), ivory: Color(hex: 0xF5F0E6), onIvory: Color(hex: 0x14100A))
        }
    }

    /// Daylight: warm pearl-alabaster (porcelain sky for Midnight, peach for Bordeaux, chalk for Sculpted),
    /// with a white pool for the board and a deeper gold that still reads on it.
    private static func light(_ look: SculptedLook) -> HomeTone {
        switch look.name {
        case "Midnight":
            return lit(canvas: 0xEEF3FA, smoke: 0xE2E9F3, metal: 0xA87A2E, ink: 0x14203D, mode: .light)
        case "Bordeaux":
            return lit(canvas: 0xFAF0EB, smoke: 0xEFE1DA, metal: 0xA8732A, ink: 0x2A1714, mode: .light)
        case "Sculpted":
            return lit(canvas: 0xF3F3F1, smoke: 0xE7E7E4, metal: 0x6E7078, ink: 0x16181C, mode: .light)
        default:
            return lit(canvas: 0xF5F2EC, smoke: 0xEAE4D9, metal: 0xA87A2E, ink: 0x1C1813, mode: .light)
        }
    }

    /// In between: stone (dusk for Midnight, rose stone for Bordeaux, slate for Sculpted),
    /// a softer pool, and the gold a shade deeper again.
    private static func middle(_ look: SculptedLook) -> HomeTone {
        switch look.name {
        case "Midnight":
            return lit(canvas: 0xC9CFDD, smoke: 0xBCC3D3, metal: 0x8A6420, ink: 0x161D33, pool: 0xE3E7F0, mode: .middle)
        case "Bordeaux":
            return lit(canvas: 0xD8C8C2, smoke: 0xCDBBB4, metal: 0x8A5A22, ink: 0x2A1714, pool: 0xECE1DC, mode: .middle)
        case "Sculpted":
            return lit(canvas: 0xCFD0CF, smoke: 0xC3C5C4, metal: 0x5E6068, ink: 0x16181C, pool: 0xE6E7E6, mode: .middle)
        default:
            return lit(canvas: 0xD9D0C2, smoke: 0xCEC4B4, metal: 0x8C6224, ink: 0x22201C, pool: 0xEEE7DB, mode: .middle)
        }
    }

    /// A light room: the set's dark for the ink and the one solid button, the room's own
    /// color on that button.
    private static func lit(canvas: UInt32, smoke: UInt32, metal: UInt32, ink: UInt32,
                            pool: UInt32 = 0xFFFFFF, mode: HomeToneMode) -> HomeTone {
        HomeTone(canvas: Color(hex: canvas), smoke: Color(hex: smoke), pool: Color(hex: pool),
                 metal: Color(hex: metal), ivory: Color(hex: ink), onIvory: Color(hex: canvas),
                 ink: Color(hex: ink), scheme: .light, mode: mode)
    }
}

extension HomeTone {
    /// The jewel's gold, top to foot: the pieces' metal lit toward white where the light
    /// catches it, then deepening into shadow.
    var jewelLight: Color { metal.mixed(with: .white, by: 0.55) }
    var jewelDeep: Color { metal.mixed(with: .black, by: 0.42) }
}

extension Color {
    /// This color taken `amount` of the way toward `other` (0 is this color, 1 is `other`).
    func mixed(with other: UIColor, by amount: CGFloat) -> Color {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        UIColor(self).getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t: CGFloat = min(max(amount, 0), 1)
        let red: CGFloat = r1 + (r2 - r1) * t
        let green: CGFloat = g1 + (g2 - g1) * t
        let blue: CGFloat = b1 + (b2 - b1) * t
        return Color(red: Double(red), green: Double(green), blue: Double(blue), opacity: Double(a1))
    }
}

/// The home's type, all Geist. It follows the reader's text size.
enum HomeType {
    /// A panel's name, like the You panel's.
    static let section = Font.display(.title2, weight: .medium)
}

/// One set of measures for every card, so all their edges and insides line up.
enum HomeMetrics {
    /// A card's corner.
    static let cardRadius: CGFloat = 30
    /// What a card keeps between its edge and what it holds.
    static let inset: CGFloat = 16
    /// A tile's corner: a touch tighter than the board window's, so the window leads.
    static let tileRadius: CGFloat = 26
}

// MARK: - Glass

/// How a pane sits on the page.
enum HomePaneWeight {
    /// Cards with text on them.
    case card
    /// The dock and the pull-down cue, a bar over the page.
    case bar
    /// A face inside a card: a darker well, or a lit one for the side to move.
    case well(lit: Bool)
}

/// The home's glass. Cards and bars are the app's one glass (`glassPane`): Liquid Glass on
/// iOS 26, as on the game screen's bars and dock, and a frosted pane before it. A well inside
/// a card has no glass of its own, since it sits on the card's: it is a darker or lighter
/// tone with a fine edge. Opaque when the reader asks for less transparency.
struct HomePane<S: InsettableShape>: ViewModifier {
    let shape: S
    let tone: HomeTone
    var weight: HomePaneWeight = .card

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewBuilder
    func body(content: Content) -> some View {
        switch weight {
        case .well(let lit):
            content.background { well(lit: lit) }
        case .card, .bar:
            content.glassPane(shape)
        }
    }

    private func well(lit: Bool) -> some View {
        ZStack {
            if reduceTransparency {
                shape.fill(tone.smoke)
                if lit { shape.fill(tone.ink.opacity(0.1)) }
            } else {
                shape.fill(lit ? tone.ink.opacity(0.13) : tone.canvas.opacity(0.42))
                shape.fill(LinearGradient(
                    stops: [
                        .init(color: tone.ink.opacity(0.09), location: 0),
                        .init(color: tone.ink.opacity(0.015), location: 0.45),
                        .init(color: tone.ink.opacity(0.03), location: 1),
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
            }
            shape.strokeBorder(rim, lineWidth: contrast == .increased ? 1 : 0.75)
            // A well keeps a quieter gilding than the card it sits in; a lit one, the full edge.
            PolishedEdge(shape: shape, edge: lit ? .lit : .well, dark: tone.scheme == .dark)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var rim: LinearGradient {
        let strong = contrast == .increased ? 0.42 : 0.16
        return LinearGradient(colors: [tone.ink.opacity(strong), tone.ink.opacity(strong * 0.25), tone.ink.opacity(strong * 0.55)],
                              startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension View {
    /// Sets the view on the home's glass, in `shape`.
    func homePane<S: InsettableShape>(_ shape: S, tone: HomeTone, weight: HomePaneWeight = .card) -> some View {
        modifier(HomePane(shape: shape, tone: tone, weight: weight))
    }
}

// MARK: - Buttons

/// The capsule behind the one solid button: the app's gold (see `PolishedFill`), where it was
/// ivory in the dark and the set's black by day. The thing to do next is gold on every screen,
/// as Home's Play already was (Alex, 2026-11-27: make the designs stick out).
struct HomeIvoryFill: View {
    let tone: HomeTone

    var body: some View {
        PolishedFill(shape: Capsule())
    }
}

/// The one solid button on a card: gold, with dark type.
struct HomeIvoryButtonStyle: ButtonStyle {
    let tone: HomeTone
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? .app(.subheadline, weight: .semibold) : .app(.headline))
            .foregroundStyle(Polish.onMetal)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, compact ? 18 : 22)
            .frame(minHeight: compact ? 40 : 52)
            .background { HomeIvoryFill(tone: tone) }
            // A compact button still answers a finger's height (44 points) around it.
            .padding(.vertical, compact ? 2 : 0)
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

/// The quiet button beside it, or the second action in a card: clear glass with a fine edge.
struct HomeGlassButtonStyle: ButtonStyle {
    let tone: HomeTone
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? .app(.subheadline, weight: .semibold) : .app(.headline, weight: .medium))
            .foregroundStyle(tone.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, compact ? 18 : 20)
            .frame(minHeight: compact ? 40 : 52)
            .background {
                Capsule()
                    .fill(tone.ink.opacity(configuration.isPressed ? 0.14 : 0.08))
                    .overlay { Capsule().strokeBorder(tone.ink.opacity(0.18), lineWidth: 0.75) }
            }
            // A compact button still answers a finger's height (44 points) around it.
            .padding(.vertical, compact ? 2 : 0)
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

/// Rows and icons darken a touch while pressed, and never move.
struct HomeRowPressStyle: ButtonStyle {
    let tone: HomeTone

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(tone.ink.opacity(configuration.isPressed ? 0.07 : 0))
                    .padding(.horizontal, -8)
            }
    }
}

/// The dock's icons sink a touch while pressed.
struct HomePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

// MARK: - Shared pieces

/// A row that opens one thing: a name, a line about it, and a chevron, with a glyph in
/// front only where it says something the words don't.
struct HomeLinkRow: View {
    var glyph: String? = nil
    /// With a glyph: the glyph in gold on this stone's tile (`JewelIcon`), for a panel of doors.
    var stone: HomeAuroraJewel.Stone? = nil
    let title: String
    let detail: String
    let tone: HomeTone
    /// A small gold "?" beside the title that explains the thing (Your army's film, Alex
    /// 2026-12-10). It is its own button, next to the row's, never inside it.
    var help: (() -> Void)? = nil
    var helpLabel = "How it works"
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 26

    var body: some View {
        if let help {
            Button(action: action) {
                HStack(spacing: 14) {
                    rowContent
                    // Reserves horizontal space for the sibling `?` help button so the text never collides.
                    Color.clear.frame(width: 36, height: 44)
                    chevronMark
                }
                .padding(.vertical, 13)
                .frame(minHeight: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(HomePressStyle())
            .overlay(alignment: .trailing) {
                Button(action: help) {
                    Image(systemName: "questionmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color(hex: 0xD9AE5C))
                        .frame(width: 24, height: 24)
                        .overlay(Circle().strokeBorder(Color(hex: 0xD9AE5C).opacity(0.85), lineWidth: 1.2))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(HomePressStyle())
                .padding(.trailing, 14)
                .accessibilityLabel(helpLabel)
            }
        } else {
            row(chevron: true)
        }
    }

    private var chevronMark: some View {
        Image(systemName: "chevron.forward")
            .font(.app(.footnote, weight: .semibold))
            .foregroundStyle(tone.ink3)
    }

    @ViewBuilder
    private var rowContent: some View {
        if let glyph, let stone {
            JewelIcon(symbol: glyph, stone: stone, size: 40)
        } else if let glyph {
            Glyph(name: glyph, size: iconSize)
                .foregroundStyle(tone.ink2)
                .frame(width: iconSize + 6)
        }
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.display(.body, weight: .semibold))
                .foregroundStyle(tone.ink)
            Text(detail)
                .font(.app(.subheadline))
                .foregroundStyle(tone.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(chevron: Bool) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                rowContent
                if chevron {
                    chevronMark
                }
            }
            .padding(.vertical, 13)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeRowPressStyle(tone: tone))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
    }
}

/// A fine line between rows.
struct HomeHairline: View {
    let tone: HomeTone
    var inset: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(tone.hairline)
            .frame(height: 0.5)
            .padding(.leading, inset)
            .accessibilityHidden(true)
    }
}
