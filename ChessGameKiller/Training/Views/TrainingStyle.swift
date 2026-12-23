import ChessKit
import SwiftUI

// Shared look for the screens around the board (training, puzzles, Today's Move and the
// sheets): the home's own room, glass and buttons, in the Light, Middle or Dark the reader
// picked for the home. On the older home they keep the board theme's style instead:
// paper and soft shadows on light boards, glass and glow on dark ones.

extension HomeTone {
    /// The home's colors for a screen around a board drawn in `theme`, or nil on the older
    /// home, where the screens keep the board's own room.
    static func screen(for theme: BoardTheme, sheet: Bool, mode: HomeToneMode) -> HomeTone? {
        guard sheet else { return nil }
        return .of(theme.sculptedLook ?? .gilded, mode: mode)
    }
}

extension BoardTheme {
    /// The home's colors on the screens around this board (see `HomeTone.screen`), as saved.
    var screenTone: HomeTone? {
        let defaults = UserDefaults.standard
        let mode = defaults.string(forKey: HomeToneMode.key).flatMap(HomeToneMode.init(rawValue:)) ?? .defaultMode
        return HomeTone.screen(for: self, sheet: HomeLayout.usesSheet(defaults), mode: mode)
    }

    /// Whether the page around the board is dark: the home's tone, or the board's own room.
    /// The board itself still goes by `isDark`.
    var screenIsDark: Bool { screenTone.map { $0.scheme == .dark } ?? isDark }

    /// The frame's letters and numbers: the look's own pale ink, or a dark one where the frame's
    /// clear glass sits on a light page and the pale ink would be lost.
    func frameLabel(on scheme: ColorScheme) -> Color {
        isDark && scheme == .light ? Color.black.opacity(0.5) : labelOnDark
    }
}

/// Puts a screen in the home's colors: its light or dark, and the pieces' metal for links and
/// controls. Follows the home's setting as it changes.
private struct ScreenScheme: ViewModifier {
    let theme: BoardTheme
    @AppStorage(HomeLayout.key) private var sheet = HomeLayout.defaultOn
    @AppStorage(HomeToneMode.key) private var mode = HomeToneMode.defaultMode

    @ViewBuilder
    func body(content: Content) -> some View {
        if let tone = HomeTone.screen(for: theme, sheet: sheet, mode: mode) {
            content
                .preferredColorScheme(tone.scheme)
                .tint(theme.trainingAccent)
                .environment(\.polishMetal, theme.screenPolishMetal)
        } else {
            content.preferredColorScheme(theme.isDark ? .dark : nil)
        }
    }
}

extension View {
    /// The screen's light or dark: the home's, or the board's on the older home.
    func screenScheme(_ theme: BoardTheme) -> some View {
        modifier(ScreenScheme(theme: theme))
    }
}

extension TrainingColor {
    /// The color for words, bars, dots and edges on a page: cut from the jewel stones on the
    /// home's pages (see `StoneInk`), so a right answer is emerald and not neon, and reads as
    /// text on cream. A look with its own light (Neon) and the older home keep the bright set.
    func color(on theme: BoardTheme) -> Color {
        guard theme.screenTone != nil, !theme.glows else { return Color(hex: hex(on: theme)) }
        return stone.color(dark: theme.screenIsDark)
    }

    /// The color of a mark drawn on a board (an arrow, a lit square, a numbered badge on a
    /// square): the bright set, which stays clear on wood and stone and matches the 3D board.
    func boardColor(on theme: BoardTheme) -> Color {
        Color(hex: hex(on: theme))
    }

    /// The stone each color is cut from.
    var stone: StoneInk {
        switch self {
        case .red: return .ruby
        case .yellow: return .citrine
        case .green: return .emerald
        case .blue: return .sapphire
        case .violet: return .amethyst
        case .teal: return .jade
        case .orange: return .carnelian
        case .pink: return .rose
        }
    }

    /// The color as 0xRRGGBB: brighter on a dark screen. The 3D board takes it this way, and
    /// so do arrows and marks drawn on a flat board, which must stay bright on wood and stone.
    func hex(on theme: BoardTheme) -> UInt32 {
        if theme.screenIsDark {
            switch self {
            case .red: return 0xFF4D6D
            case .yellow: return 0xF7D046
            case .green: return 0x3DFF9A
            case .blue: return 0x5AA9FF
            case .violet: return 0xB98CFF
            case .teal: return 0x50F0E6
            case .orange: return 0xFF9A3C
            case .pink: return 0xFF5AC8
            }
        }
        switch self {
        case .red: return 0xD93636
        case .yellow: return 0xE9A800
        case .green: return 0x2E9E48
        case .blue: return 0x2F74E0
        case .violet: return 0x7B4AE2
        case .teal: return 0x0E9688
        case .orange: return 0xEE7A12
        case .pink: return 0xDB3F86
        }
    }
}

extension BoardTheme {
    /// The training screens' main color, for words, icons and fine edges: the app's gold ink
    /// on the home's pages (the gold of a carved label, so every gold word on a page is one
    /// metal), Sculpted's silver on its pages, or the board's own accent.
    var trainingAccent: Color {
        guard let tone = screenTone else { return accent ?? .accentColor }
        if wearsOwnMetal(tone) { return tone.metal }
        return Polish.goldInk(dark: tone.scheme == .dark)
    }

    /// The same ink on a page whose light or dark is fixed, whatever the home's tone: the game
    /// against a person stays cream when the app is Dark, and a dark page's bright gold is
    /// lost on cream (1.7:1 where the light page's ink is 5.6:1).
    func accentInk(on scheme: ColorScheme) -> Color {
        guard let tone = screenTone else { return accent ?? .accentColor }
        if wearsOwnMetal(tone) {
            if tone.scheme == scheme { return tone.metal }
            return HomeTone.of(sculptedLook ?? .gilded, mode: scheme == .dark ? .dark : .light).metal
        }
        return Polish.goldInk(dark: scheme == .dark)
    }

    /// The same metal for a small solid shape (the lit part of a bar, a switch that is on):
    /// a step lighter than the ink on a light page, where the ink would read as bronze.
    var trainingFill: Color {
        guard let tone = screenTone else { return accent ?? .accentColor }
        if wearsOwnMetal(tone) { return tone.metal }
        // On the Middle room's stone the lighter gold is lost (2.2:1): the ink's gold there.
        if onStone { return Polish.goldInk(dark: false) }
        return Polish.goldFill(dark: tone.scheme == .dark)
    }

    /// The home's metal as it was before the gold ink: Analyze keeps it, as Alex likes that
    /// screen exactly as it is.
    var homeMetalAccent: Color { screenTone?.metal ?? accent ?? .accentColor }

    /// Sculpted's pages are silver in every light. Every other look's edges, labels and gold
    /// buttons are the app's gold, so its words are too: one metal on a page.
    private func wearsOwnMetal(_ tone: HomeTone) -> Bool { id == .sculpted }

    /// The home's Middle room: a light scheme on a stone page.
    private var onStone: Bool {
        UserDefaults.standard.string(forKey: HomeToneMode.key) == HomeToneMode.middle.rawValue
    }

    /// A hint's tint: the page's gold, since yellow glass turns olive on espresso and lemon
    /// on cream. Neon keeps its yellow.
    var hintTint: Color { glows || screenTone == nil ? TrainingColor.yellow.color(on: self) : trainingAccent }

    /// The streak's words and a promotion's shine: gold on the home's pages, as Home's own
    /// streak is; the bright set elsewhere.
    func festive(_ color: TrainingColor) -> Color {
        glows || screenTone == nil ? color.color(on: self) : trainingAccent
    }

    /// A lit streak flame, which is a small solid shape: the fill's gold on the home's pages,
    /// since the ink's deep gold reads as olive brown at that size on cream. Orange elsewhere.
    var streakFlame: Color {
        glows || screenTone == nil ? TrainingColor.orange.color(on: self) : trainingFill
    }

    func trainingTone(_ tone: LessonPlayer.Tone) -> Color {
        switch tone {
        case .coach: return trainingAccent
        case .success: return TrainingColor.green.color(on: self)
        case .wrong: return TrainingColor.orange.color(on: self)
        case .hint: return TrainingColor.yellow.color(on: self)
        }
    }

    func trainingTone(_ tone: DrillRunner.Tone) -> Color {
        switch tone {
        case .coach: return trainingAccent
        case .success: return TrainingColor.green.color(on: self)
        case .wrong: return TrainingColor.orange.color(on: self)
        case .hint: return TrainingColor.yellow.color(on: self)
        }
    }
}

/// The room behind the training views: the home's, or on the older home the game screen's.
struct TrainingBackdrop: View {
    let theme: BoardTheme
    /// Home's soft light at the top of the page; Analyze passes false and keeps its plain page.
    var wash = true
    @AppStorage(HomeLayout.key) private var sheet = HomeLayout.defaultOn
    @AppStorage(HomeToneMode.key) private var mode = HomeToneMode.defaultMode

    var body: some View {
        if let tone = HomeTone.screen(for: theme, sheet: sheet, mode: mode) {
            HomeBackdrop(tone: tone, wash: wash)
        } else {
            ThemeBackdrop(theme: theme)
        }
    }
}

/// The back of a page's bottom buttons (a `safeAreaInset` bar): the page's own color, solid, with
/// a short fade at its top edge. Without it a scrolled page keeps drawing under the buttons, and
/// with larger text Leo's words ran straight through the quiet button, which is see-through.
/// On the older home, whose backdrop is a picture of light, the bar is the system's material.
private struct TrainingFootBack: ViewModifier {
    let theme: BoardTheme
    @AppStorage(HomeLayout.key) private var sheet = HomeLayout.defaultOn
    @AppStorage(HomeToneMode.key) private var mode = HomeToneMode.defaultMode

    /// How tall the fade above the buttons is. The New game sheet asks for a longer, softer one.
    var fade: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity)
            .background {
                if let tone = HomeTone.screen(for: theme, sheet: sheet, mode: mode) {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [tone.canvas.opacity(0), tone.canvas],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: fade)
                            .allowsHitTesting(false)
                        tone.canvas
                    }
                    .padding(.top, -fade)
                    .ignoresSafeArea(edges: .bottom)
                    .accessibilityHidden(true)
                } else {
                    Rectangle()
                        .fill(.regularMaterial)
                        .ignoresSafeArea(edges: .bottom)
                        .accessibilityHidden(true)
                }
            }
    }
}

extension View {
    /// A solid back for the buttons pinned under a scrolling page; see `TrainingFootBack`.
    func trainingFootBack(_ theme: BoardTheme, fade: CGFloat = 14) -> some View {
        modifier(TrainingFootBack(theme: theme, fade: fade))
    }
}

/// A rounded card: the home's glass, with a fine edge in the tint when there is one. On the
/// older home, the app's shared glass on the dark boards (see GlassPane), paper with a soft
/// shadow on light ones, and Neon keeps its colored edge and halo.
struct TrainingCard: ViewModifier {
    let theme: BoardTheme
    var tint: Color?
    var cornerRadius: CGFloat = 22
    @AppStorage(HomeLayout.key) private var sheet = HomeLayout.defaultOn
    @AppStorage(HomeToneMode.key) private var mode = HomeToneMode.defaultMode

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let edge = tint ?? theme.trainingAccent
        if let tone = HomeTone.screen(for: theme, sheet: sheet, mode: mode) {
            content
                .homePane(shape, tone: tone)
                .overlay {
                    if let tint {
                        // Laid right on the gilded line, and nearly solid, so the two never
                        // mix into a muddy third color.
                        shape.strokeBorder(tint.opacity(tone.scheme == .dark ? 0.8 : 0.9), lineWidth: 1)
                            .allowsHitTesting(false)
                    }
                }
        } else if theme.isDark, !theme.glows {
            content.glassPane(shape, tint: tint)
        } else {
            content.background {
                if theme.isDark {
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay {
                            shape.strokeBorder(
                                LinearGradient(colors: [edge.opacity(0.85), edge.opacity(0.12)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 1
                            )
                        }
                        .shadow(color: edge.opacity(0.28), radius: 14)
                } else {
                    shape
                        .fill(Color(.secondarySystemGroupedBackground))
                        .overlay {
                            if let tint {
                                shape.strokeBorder(tint.opacity(0.35), lineWidth: 1)
                            }
                        }
                        .shadow(color: .black.opacity(0.07), radius: 10, y: 3)
                }
            }
        }
    }
}

extension BoardTheme {
    /// The back of the rows in a plain `List`, so its page has a card like every other: the
    /// cards' cream by day (a breath of white there was no card at all), a faint light in the dark.
    var listRowFill: Color {
        screenIsDark ? Color.white.opacity(0.05) : HomeTone.warmWhite.opacity(0.75)
    }
}

extension View {
    func trainingCard(_ theme: BoardTheme, tint: Color? = nil, cornerRadius: CGFloat = 22) -> some View {
        modifier(TrainingCard(theme: theme, tint: tint, cornerRadius: cornerRadius))
    }
}

/// The one ring a chosen card wears: a single gold line with a breath of light outside it, drawn
/// in as the choice lands. Cards used to wear two lines here, the card's own tinted edge and a
/// second ring over it, which read as a smudged double border.
private struct TrainingChosenRim: ViewModifier {
    let chosen: Bool
    let theme: BoardTheme
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let glow: Color = theme.trainingAccent.opacity(chosen ? (theme.screenIsDark ? 0.3 : 0.16) : 0)
        content
            .overlay {
                shape
                    .strokeBorder(theme.trainingFill, lineWidth: 1.5)
                    .opacity(chosen ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .shadow(color: glow, radius: 9)
            .animation(Motion.change, value: chosen)
    }
}

extension View {
    /// Marks a card as the chosen one of its group. Give the card no tint of its own.
    func trainingChosen(_ chosen: Bool, theme: BoardTheme, cornerRadius: CGFloat = 18) -> some View {
        modifier(TrainingChosenRim(chosen: chosen, theme: theme, cornerRadius: cornerRadius))
    }
}

extension BoardTheme {
    /// Text on a fill of the training accent: dark on a dark page's bright metal, white on a
    /// light page's deeper one. Talk it through is a training room and reads its colors here.
    var onTrainingAccent: Color { screenIsDark ? Color.black.opacity(0.88) : Color.white }
}

/// A small control under the finger (a round icon, a short pill): it sinks and dims, no tick.
struct TrainingTapStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.965 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

/// A training card under the finger: it sinks a touch and dims a hair, then springs back, with a
/// light tick. For whole cards and rows that open something (doors, rows, the vine, a choice).
struct TrainingPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TrainingPressBody(label: configuration.label, pressed: configuration.isPressed)
    }
}

private struct TrainingPressBody<Content: View>: View {
    let label: Content
    let pressed: Bool
    @AppStorage("haptics") private var hapticsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let scale: CGFloat = pressed && !reduceMotion ? 0.972 : 1
        label
            .scaleEffect(scale)
            .opacity(pressed ? 0.88 : 1)
            .animation(Motion.press, value: pressed)
            .sensoryFeedback(.impact(weight: .light), trigger: pressed) { _, down in down && hapticsOn }
    }
}

/// A small pill beside a row ("Practice"): smoked obsidian glass with a fine gold rim and a lit
/// top edge on the dark looks, champagne enamel on the light ones. It sinks under the finger.
struct TrainingPillStyle: ButtonStyle {
    let theme: BoardTheme

    func makeBody(configuration: Configuration) -> some View {
        let dark: Bool = theme.screenIsDark
        let pressed: Bool = configuration.isPressed
        let ink: Color = dark ? Color(hex: 0xF2DCA6) : theme.trainingAccent
        let top: Color = dark ? Color(hex: 0x24211C) : Color(hex: 0xFBF4E4)
        let foot: Color = dark ? Color(hex: 0x131210) : Color(hex: 0xF1E6CF)
        let rim: Color = dark ? Polish.goldBase(dark: true).opacity(0.62) : theme.trainingAccent.opacity(0.5)
        configuration.label
            .font(.app(.caption, weight: .bold))
            .foregroundStyle(ink)
            .lineLimit(1)
            .padding(.horizontal, 13)
            .padding(.vertical, 7)
            .background { Capsule().fill(LinearGradient(colors: [top, foot], startPoint: .top, endPoint: .bottom)) }
            .overlay { Capsule().strokeBorder(rim, lineWidth: 0.9) }
            .overlay(alignment: .top) {
                Capsule()
                    .fill(Color.white.opacity(dark ? 0.16 : 0.5))
                    .frame(height: 0.75)
                    .padding(.horizontal, 10)
                    .padding(.top, 1.2)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(dark ? 0.35 : 0.1), radius: pressed ? 1 : 3, y: pressed ? 0.5 : 1.5)
            .scaleEffect(pressed ? 0.95 : 1)
            .opacity(pressed ? 0.85 : 1)
            .animation(Motion.press, value: pressed)
            .contentShape(Capsule())
    }
}

/// A big rounded button: the app's gold button, or its clear glass one when not prominent
/// (a tint fills it instead, for an answer's color). On the older home, the board's accent:
/// solid on the executive looks, Neon's glowing gradient on Neon.
struct TrainingButtonStyle: ButtonStyle {
    let theme: BoardTheme
    var prominent = true
    var tint: Color?
    /// The gold button while it can't be pressed yet: a quiet gold glass with a readable
    /// label. Fading the whole button instead turns its gold to mud on espresso.
    var dimmed = false
    /// A Hint button. On the Light page its quiet pill is champagne enamel with a gold rim and
    /// a gold label: the gold ink's own wash is a greige there, hard to tell from a plain pill.
    var hint = false

    func makeBody(configuration: Configuration) -> some View {
        TrainingButton(theme: theme, prominent: prominent, tint: tint, dimmed: dimmed, hint: hint,
                       configuration: configuration)
    }
}

/// The gold button's body while it waits: the metal worn thin, with a fine gold rim.
private struct WaitingFill: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.polishMetal) private var ownMetal

    var body: some View {
        let dark: Bool = scheme == .dark
        Capsule()
            // A dimmed gold, not an outline: an outlined pill reads as a second, ready button.
            .fill(Polish.buttonMetal(ownMetal).foot.opacity(dark ? 0.34 : 0.36))
            .overlay { Capsule().strokeBorder(Polish.metal(ownMetal, dark: dark).base.opacity(0.22), lineWidth: 0.75) }
    }
}

private struct TrainingButton: View {
    let theme: BoardTheme
    let prominent: Bool
    let tint: Color?
    var dimmed = false
    var hint = false
    let configuration: ButtonStyleConfiguration
    @AppStorage(HomeLayout.key) private var sheet = HomeLayout.defaultOn
    @AppStorage(HomeToneMode.key) private var mode = HomeToneMode.defaultMode
    @Environment(\.dynamicTypeSize) private var typeSize

    /// How far a label may shrink to stay on its one line. Two buttons share a row on many
    /// pages, and in very big letters "Show me" was cut there.
    private var smallest: CGFloat { typeSize.isAccessibilitySize ? 0.55 : 0.8 }

    var body: some View {
        if let tone = HomeTone.screen(for: theme, sheet: sheet, mode: mode) {
            homeButton(tone)
        } else {
            boardButton.opacity(dimmed ? 0.45 : 1)
        }
    }

    private func homeButton(_ tone: HomeTone) -> some View {
        let waiting: Bool = dimmed && prominent && tint == nil
        let solidInk: Color = tint == nil ? Polish.onMetal : (tone.scheme == .dark ? Color.black : Color.white)
        // A Hint on the Light page: the gold button's own pale metal, worn thin, as its plate.
        // Neon keeps its yellow hint.
        let champagne: Bool = hint && !prominent && mode == .light && !theme.glows
        let enamel: Color = Polish.buttonMetal(theme.screenPolishMetal).top
        let enamelMetal: Polish.Metal = Polish.metal(theme.screenPolishMetal, dark: false)
        let enamelRim: Color = enamelMetal.base
        // The metal's shade is the gold ink itself; on Sculpted it is a silver deep enough to read.
        let quietInk: Color = champagne ? enamelMetal.deep : tone.ink
        return configuration.label
            .font(.app(.headline))
            .lineLimit(1)
            .minimumScaleFactor(smallest)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 12)
            // A quiet button keeps the page's ink: a tint only colors its edge and fill, since a
            // pale tint would be lost as text on a light page. A Hint's gold ink reads there.
            .foregroundStyle(waiting ? tone.ink.opacity(tone.scheme == .dark ? 0.42 : 0.6) : (prominent ? solidInk : quietInk))
            .background {
                if waiting {
                    WaitingFill()
                } else if prominent, let tint {
                    Capsule().fill(tint)
                } else if prominent {
                    HomeIvoryFill(tone: tone)
                } else if champagne {
                    Capsule()
                        .fill(enamel.opacity(configuration.isPressed ? 0.7 : 0.5))
                        .overlay { Capsule().strokeBorder(enamelRim.opacity(0.7), lineWidth: 0.75) }
                } else {
                    Capsule()
                        .fill((tint ?? tone.ink).opacity(configuration.isPressed ? 0.2 : (tint == nil ? 0.08 : 0.16)))
                        .overlay { Capsule().strokeBorder((tint ?? tone.ink).opacity(tint == nil ? 0.18 : 0.5), lineWidth: 0.75) }
                }
            }
            .contentShape(Capsule())
            // A waiting quiet or tinted button has no plate of its own, so it fades.
            .opacity(dimmed && !waiting ? 0.45 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }

    private var boardButton: some View {
        let color = tint ?? theme.trainingAccent
        return configuration.label
            .font(.app(.headline))
            .lineLimit(1)
            .minimumScaleFactor(smallest)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 12)
            .foregroundStyle(prominent ? (theme.isDark ? Color.black : Color.white) : color)
            .background {
                Capsule()
                    .fill(prominent ? AnyShapeStyle(fill(color)) : AnyShapeStyle(color.opacity(theme.isDark ? 0.16 : 0.12)))
                    .shadow(color: prominent && theme.glows ? color.opacity(0.55) : .clear, radius: 12)
            }
            .overlay {
                if !prominent, theme.isDark {
                    Capsule().strokeBorder(color.opacity(0.45), lineWidth: 1)
                }
            }
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }

    private func fill(_ color: Color) -> LinearGradient {
        if theme.glows, tint == nil {
            return LinearGradient(colors: [Color(hex: 0x7CF7FF), Color(hex: 0xB98CFF)],
                                  startPoint: .leading, endPoint: .trailing)
        }
        return LinearGradient(colors: [color, color], startPoint: .leading, endPoint: .trailing)
    }
}

/// The coach's portrait: a piece from the board's own set in a ring, the knight for Leo and the queen for Vera.
struct CoachAvatar: View {
    let theme: BoardTheme
    var size: CGFloat = 44
    /// The ring's color, to react to answers.
    var tint: Color?
    /// Whose portrait: the picked coach unless one is named (the picker shows both).
    var coach: Coach?
    /// On the game screen the ring keeps the board's own accent.
    var boardRing = false

    @Environment(\.colorScheme) private var colorScheme

    /// Leo's ring when he isn't reacting: Neon's glass gradient, or the board's own
    /// accent (gold on Fabergé, amber on Blueprint), the page's metal on a light page.
    private var restingRing: [Color] {
        if theme.id == .neon {
            return [Color(hex: 0x19C6CF), Color(hex: 0x9B4BEA), Color(hex: 0xE04BC4), Color(hex: 0x19C6CF)]
        }
        if theme.screenTone != nil, !boardRing {
            // Solid stops from the edge's gold: a see-through stop lets the dark face show
            // and turns the ring to bronze on a light page.
            let metal = Polish.metal(theme.screenPolishMetal, dark: colorScheme == .dark)
            return [metal.catchLight, metal.deep, metal.catchLight]
        }
        let accent = colorScheme == .dark ? (theme.accent ?? theme.trainingAccent) : theme.trainingAccent
        return [accent, accent.opacity(0.55), accent]
    }

    /// Behind the knight: Neon's night blue, or the board's dark side (midnight, ink).
    private var face: Color {
        theme.id == .neon ? Color(hex: 0x0B0D1E) : theme.blackSide
    }

    var body: some View {
        let ring = tint.map { [$0, $0.opacity(0.6), $0] } ?? restingRing
        ZStack {
            Circle().fill(face)
            // Leo is the knight, Vera the queen.
            PieceImage(piece: Piece((coach ?? Coach.current).piece, color: .white, square: .g1), theme: theme, size: size * 0.78)
            Circle().strokeBorder(AngularGradient(colors: ring, center: .center), lineWidth: max(2, size * 0.06))
        }
        .frame(width: size, height: size)
        .shadow(color: theme.glows ? (tint ?? (theme.id == .neon ? Color(hex: 0x9B4BEA) : theme.trainingAccent)).opacity(0.55) : .black.opacity(0.12),
                radius: theme.glows ? size * 0.18 : 3, y: theme.glows ? 0 : 1)
        .animation(.easeInOut(duration: 0.25), value: tint)
        .accessibilityHidden(true)
    }
}

/// A ring that fills as a skill is mastered.
struct ProgressRing: View {
    let progress: Double
    let color: Color
    var lineWidth: CGFloat = 4

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(.snappy, value: progress)
    }
}

/// A fiber-optic jewel: a small cut stone lit from inside, with a soft halo that breathes and a
/// pin of light on its shoulder. Unlit it is a dim bead on the rail. The Traffic Light's lamps
/// are these wherever the habit is shown (the Lessons card, Think with me, Talk it through).
struct FiberJewel: View {
    let color: Color
    var size: CGFloat = 8.5
    var lit = true
    /// Seconds before this jewel's slow breath begins, so a row of them breathes as a wave.
    /// nil keeps the halo still.
    var breath: Double?

    @State private var breathing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let halo: Double = lit ? (breathing ? 0.5 : 0.26) : 0
        // The halo grows by scale, never by size: the system moves it without a redraw.
        let spread: CGFloat = breathing ? 1.22 : 1
        // The stone's cut: light pooled on its upper shoulder, a deeper foot.
        let cut = RadialGradient(colors: [Color.white.opacity(0.38), Color.white.opacity(0), Color.black.opacity(0.2)],
                                 center: UnitPoint(x: 0.36, y: 0.32), startRadius: 0, endRadius: size * 0.62)
        ZStack {
            Circle()
                .fill(color.opacity(halo))
                .frame(width: size * 1.6, height: size * 1.6)
                .blur(radius: size * 0.3)
                .scaleEffect(spread)
            Circle()
                .fill(color)
                .overlay { Circle().fill(cut) }
                .frame(width: size, height: size)
                .opacity(lit ? 1 : 0.28)
                .saturation(lit ? 1 : 0.6)
            Circle()
                .fill(Color.white.opacity(lit ? 0.78 : 0.2))
                .frame(width: size * 0.28, height: size * 0.28)
                .offset(x: -size * 0.18, y: -size * 0.18)
        }
        .frame(width: size, height: size)
        .scaleEffect(lit ? 1 : 0.86)
        .onAppear(perform: startBreath)
        .accessibilityHidden(true)
    }

    private func startBreath() {
        guard let breath, !reduceMotion, !Welcome.isUnderTest, !breathing else { return }
        withAnimation(.easeInOut(duration: 1.9).repeatForever(autoreverses: true).delay(breath)) {
            breathing = true
        }
    }
}

/// The Traffic Light as a rail of light: three jewels on a fine fiber that wake red, then yellow,
/// then green as the card arrives, a gleam running down the fiber with them, and then breathe in
/// the same order. Still, and fully lit, with Reduce Motion.
struct TrafficLightRail: View {
    let theme: BoardTheme
    var size: CGFloat = 8.5
    var spacing: CGFloat = 24
    /// The bright set, for a card that is always dark.
    var bright = true

    @State private var woke: Int = Welcome.isUnderTest ? 3 : 0
    @State private var gleam: CGFloat = Welcome.isUnderTest ? 1 : 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var colors: [Color] {
        [TrainingColor.red, .yellow, .green].map { bright ? $0.boardColor(on: theme) : $0.color(on: theme) }
    }

    var body: some View {
        let tints: [Color] = colors
        let fiber = LinearGradient(colors: [tints[0].opacity(0.75), tints[1].opacity(0.85), tints[2].opacity(0.8)],
                                   startPoint: .leading, endPoint: .trailing)
        HStack(spacing: spacing) {
            ForEach(0..<3, id: \.self) { index in
                FiberJewel(color: tints[index], size: size, lit: woke > index, breath: 1.2 + Double(index) * 0.42)
            }
        }
        .background {
            Capsule()
                .fill(fiber)
                .frame(height: 1.3)
                .opacity(0.35 + 0.65 * Double(woke) / 3)
                .overlay { gleamMark }
        }
        .task { await wake() }
        .accessibilityHidden(true)
    }

    /// A short bright bead that runs the fiber once, just ahead of the waking jewels.
    private var gleamMark: some View {
        GeometryReader { box in
            let run: CGFloat = box.size.width
            Capsule()
                .fill(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.9), .white.opacity(0)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 18, height: 1.6)
                .offset(x: -9 + run * gleam, y: (box.size.height - 1.6) / 2)
                .opacity(gleam > 0 && gleam < 1 ? 1 : 0)
        }
        .allowsHitTesting(false)
    }

    private func wake() async {
        guard woke < 3 else { return }
        guard !reduceMotion else {
            woke = 3
            return
        }
        try? await Task.sleep(for: .milliseconds(260))
        withAnimation(.easeInOut(duration: 0.85)) { gleam = 1 }
        for index in 1...3 {
            guard !Task.isCancelled else { break }
            withAnimation(Motion.hero) { woke = index }
            try? await Task.sleep(for: .milliseconds(270))
        }
        // Left the screen mid-wake: next time it is simply lit.
        if woke < 3 { woke = 3 }
    }
}

/// The three lights of the habit: red, yellow, green.
struct TrafficLightDots: View {
    let theme: BoardTheme
    var size: CGFloat = 10
    /// Which light to brighten, or nil for all.
    var lit: Int?
    /// On the game screen, which is always dark: the bright set.
    var bright = false

    var body: some View {
        HStack(spacing: size * 0.45) {
            ForEach(Array([TrainingColor.red, .yellow, .green].enumerated()), id: \.offset) { index, light in
                let color = bright ? light.boardColor(on: theme) : light.color(on: theme)
                let on = lit == nil || lit == index
                Circle()
                    .fill(color.opacity(on ? 1 : 0.25))
                    .frame(width: size, height: size)
                    .shadow(color: on && theme.glows ? color : .clear, radius: size * 0.5)
            }
        }
        .accessibilityHidden(true)
    }
}

/// "White to move" with a dot in the side's color, or another short line. Instructions say
/// White and Black, as chess notation does, whatever the look calls its sides. It sits under the board,
/// never over the back rank, and keeps its space while hidden so nothing jumps.
struct TurnBadge: View {
    let theme: BoardTheme
    let side: Piece.Color
    var text: String?
    var showing = true

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(theme.sideColor(side))
                // A pale rim in the dark; on cream the ivory dot needs a deeper one to be seen.
                .overlay(Circle().strokeBorder(theme.screenIsDark ? Color.white.opacity(0.35)
                                                                  : theme.trainingAccent.opacity(0.6),
                                               lineWidth: 1))
                .frame(width: 10, height: 10)
            Text(text ?? "\(side.displayName) to move")
                .font(.app(.caption, weight: .semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .glassPane(Capsule())
        .opacity(showing ? 1 : 0)
        .accessibilityHidden(!showing)
        .animation(.easeInOut(duration: 0.2), value: showing)
        .animation(.easeInOut(duration: 0.2), value: text)
    }
}

/// A small capsule label, like "+10 XP" or "Mixed".
struct TrainingChip: View {
    let text: String
    var symbol: String?
    let color: Color
    /// The symbol's own color, when it is not the words' (a lit flame beside gold ink).
    var symbolColor: Color? = nil

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.app(.caption2, weight: .bold))
                    .foregroundStyle(symbolColor ?? color)
            }
            Text(text).font(.app(.caption, weight: .semibold))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .foregroundStyle(color)
        // One recipe with every other tag: a light wash and a fine rim in the chip's own color.
        .background(Capsule().fill(color.opacity(scheme == .dark ? 0.17 : 0.10)))
        .overlay { Capsule().strokeBorder(color.opacity(0.35), lineWidth: 0.75) }
    }
}

extension Rank {
    /// The piece this rank is named after, for its badge.
    var pieceKind: Piece.Kind {
        switch piece {
        case "knight": return .knight
        case "bishop": return .bishop
        case "rook": return .rook
        case "queen": return .queen
        case "king": return .king
        default: return .pawn
        }
    }
}
