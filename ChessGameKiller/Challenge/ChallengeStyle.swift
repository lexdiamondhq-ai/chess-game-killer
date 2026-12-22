import ChessKit
import SwiftUI

// The look of Challenge a friend: glass bars and cards with hairline edges, plain SF Pro
// (rounded only on Neon), and the theme's one accent.

/// The app's one glass (see GlassPane): Liquid Glass on iOS 26, a frosted pane before it,
/// light or dark with the page.
struct ChallengeGlass<S: InsettableShape>: ViewModifier {
    let shape: S

    func body(content: Content) -> some View {
        content.glassPane(shape)
    }
}

extension View {
    func challengeGlass<S: InsettableShape>(_ shape: S) -> some View {
        modifier(ChallengeGlass(shape: shape))
    }
}

extension BoardTheme {
    /// The accent: the home's metal, or the look's own (the system's when a look has none).
    var challengeAccent: Color { trainingAccent }
    /// The accent on the game against a person. Its page stays cream on every look but Neon
    /// (see `ChallengeGameView.boardScheme`), so its gold words wear the light page's ink even
    /// when the home is Dark. Neon's page follows the app, as its accent does.
    var friendGameAccent: Color { glows ? challengeAccent : accentInk(on: .light) }
    /// Text on a fill of the accent: dark on a dark page's bright metal, white on a light page's deeper one.
    var onChallengeAccent: Color { screenIsDark ? Color.black.opacity(0.88) : Color.white }
    /// Rounded type on Neon, plain SF Pro on every other look.
    var challengeDesign: Font.Design { glows ? .rounded : .default }

    func challengeFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .app(size: size, weight: weight)
    }
}

/// The red of a clock in its last seconds, used for what is urgent and nothing else.
enum ChallengeColors {
    static let urgent = Color(hex: 0xFF4D6D)
    /// Words and icons that warn ("Cancel challenge", an error line): the ruby of the jewel
    /// tiles, deep on cream and lit on espresso. `urgent` stays for the clock's face.
    static let danger: Color = StoneInk.ruby.color
}

/// Sinks a touch while pressed.
struct ChallengePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.965 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

/// A full-width capsule: filled with the accent, or glass.
struct ChallengeButtonStyle: ButtonStyle {
    enum Kind {
        case primary, glass, destructive
    }

    let kind: Kind
    let theme: BoardTheme
    var height: CGFloat = 52

    func makeBody(configuration: Configuration) -> some View {
        ChallengeButtonBody(configuration: configuration, kind: kind, theme: theme, height: height)
    }
}

private struct ChallengeButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: ChallengeButtonStyle.Kind
    let theme: BoardTheme
    let height: CGFloat

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape = Capsule(style: .continuous)
        configuration.label
            .font(theme.challengeFont(height < 48 ? 15 : 17, .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(foreground)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: height)
            .background {
                if kind == .primary, theme.screenTone != nil {
                    // A small pill in a list (Play, beside a waiting player) keeps the gold
                    // without the glow, so the page's one big button still leads.
                    PolishedFill(shape: Capsule(), quiet: height < 48)
                } else if kind == .primary {
                    shape.fill(theme.challengeAccent)
                        .overlay { shape.strokeBorder(Color.white.opacity(0.25), lineWidth: 0.75) }
                } else {
                    Color.clear.challengeGlass(shape)
                }
            }
            .contentShape(shape)
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(isEnabled ? (configuration.isPressed ? 0.88 : 1) : 0.45)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }

    private var foreground: Color {
        switch kind {
        case .primary: return theme.screenTone == nil ? Color.black.opacity(0.88) : Polish.onMetal
        case .glass: return Color.primary
        case .destructive: return ChallengeColors.danger
        }
    }
}

/// A round glass button for a bar: Close, the menu.
struct ChallengeBarButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ChallengeBarIcon(symbol: symbol)
        }
        .buttonStyle(ChallengePressStyle())
        .accessibilityLabel(label)
    }
}

/// The icon of a bar button, also used as a menu's label.
struct ChallengeBarIcon: View {
    let symbol: String

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(dark ? Color(hex: 0xF4EFE6) : Color(hex: 0x3A3127))
            .frame(width: 38, height: 38)
            .background(
                Circle().fill(dark ? Color.white.opacity(0.09) : Color(hex: 0xFAF8F4).opacity(0.86))
            )
            .overlay {
                Circle().strokeBorder(
                    dark ? Color.white.opacity(0.18) : Color(hex: 0x3A2A12).opacity(0.12),
                    lineWidth: 0.75
                )
            }
            .shadow(color: Color.black.opacity(dark ? 0.25 : 0.06), radius: 6, y: 2)
            .contentShape(TapRoom(x: 4, y: 4))
    }
}

/// The slim glass bar across the top: Close, a title, and one more button.
struct ChallengeTopBar<Trailing: View>: View {
    let title: String
    var detail: String? = nil
    let theme: BoardTheme
    let close: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        ZStack {
            VStack(spacing: 1) {
                Text(title)
                    .font(.display(size: 16, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let detail {
                    Text(detail)
                        .font(theme.challengeFont(11, .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 48)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                ChallengeBarButton(symbol: "xmark", label: "Close", action: close)
                Spacer(minLength: 0)
                trailing
                    .frame(width: 36, height: 36)
            }
        }
        .padding(6)
        .frame(height: 48)
        .challengeGlass(Capsule(style: .continuous))
        .animation(.snappy(duration: 0.25), value: detail)
    }
}

/// The page's own back again, over what scrolls up under the clock and battery: a card or a line
/// of words ran sharp behind them. Solid behind the clock and gone where the top bar begins, so a
/// page at rest looks the same with it. Goes over the scroll view, under its top bar.
struct ChallengeClockVeil: View {
    let theme: BoardTheme
    /// What the page pins under the clock: `ChallengeTopBar` and its margins.
    var bar: CGFloat = 56

    var body: some View {
        GeometryReader { geo in
            let clock: CGFloat = max(geo.safeAreaInsets.top - bar, 0)
            TrainingBackdrop(theme: theme)
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(stops: [.init(color: .black, location: 0),
                                               .init(color: .black, location: 0.8),
                                               .init(color: .clear, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: clock + 8)
                        Color.clear
                    }
                    .ignoresSafeArea()
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A person's initial in a circle, with a dot that lights while they have the game open.
struct ChallengeAvatar: View {
    let name: String?
    let theme: BoardTheme
    var size: CGFloat = 38
    /// Nil hides the dot.
    var online: Bool? = nil
    /// A gold crest: the initial in Cinzel on a dark coin with a gold rim, as on the game screen
    /// (Alex's pick B Rich, 2026-11-27). Neon keeps the plain circle.
    var crest = false
    /// A portrait (a Vault picture, or your own photo on your own side) drawn in place of the initial.
    var portrait: Image? = nil

    var body: some View {
        let accent = theme.challengeAccent
        let gilded = crest && !theme.glows
        Text(portrait == nil ? initial : "")
            .font(gilded ? Font.custom("Cinzel-Bold", size: size * 0.44) : Font.app(size: size * 0.42, weight: .semibold))
            .foregroundStyle(gilded ? Polish.goldBase(dark: true) : Color.primary)
            .frame(width: size, height: size)
            .background {
                if let portrait {
                    portrait
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(width: size, height: size)
                        .clipShape(Circle())
                }
            }
            .background {
                if gilded {
                    Circle().fill(RadialGradient(colors: [Color(hex: 0x3A2A18), Color(hex: 0x120C06)],
                                                 center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.7))
                        .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                } else {
                    Circle().fill(LinearGradient(colors: [accent.opacity(0.34), accent.opacity(0.1)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
            .overlay {
                if gilded {
                    Circle().strokeBorder(LinearGradient(colors: [Polish.goldCatch(dark: false), Polish.goldBase(dark: false), Polish.goldDeep(dark: false)],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
                } else {
                    Circle().strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.75)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if let online {
                    Circle()
                        .fill(online ? theme.trainingFill : Color(white: 0.5))
                        .frame(width: size * 0.27, height: size * 0.27)
                        // The ring is cut from the page: dark on espresso, white on cream.
                        .overlay {
                            Circle().strokeBorder(theme.screenIsDark ? Color.black.opacity(0.55) : Color.white.opacity(0.92),
                                                  lineWidth: 1.5)
                        }
                        .offset(x: 1, y: 1)
                        .animation(.snappy, value: online)
                }
            }
            .accessibilityHidden(true)
    }

    private var initial: String {
        guard let first = name?.trimmingCharacters(in: .whitespacesAndNewlines).first else { return "?" }
        return String(first).uppercased()
    }
}

/// What a friend game promises, said before every challenge is made or taken.
struct FairPlayCard: View {
    let theme: BoardTheme

    static let text = "Friend games are fair: no hints or analysis. Your friend is told if you take a screenshot."

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            TrainIcon(symbol: "checkmark.shield.fill", theme: theme, size: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text("Fair play")
                    .font(theme.challengeFont(15, .semibold))
                Text(Self.text)
                    .font(theme.challengeFont(13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .challengeGlass(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// A section's name: carved gold capitals and a fine rule (`SectionLabel`).
struct ChallengeSectionTitle: View {
    let title: String

    var body: some View {
        SectionLabel(text: title)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One choice in a row of choices, filled with the accent when chosen.
struct ChallengeChip: View {
    let title: String
    let isOn: Bool
    let theme: BoardTheme
    /// The title's size.
    var size: CGFloat = 15
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if title == "∞" {
                    // The symbol is centered and weighs what the digits beside it weigh.
                    Image(systemName: "infinity")
                        .font(.system(size: 17, weight: .bold))
                } else {
                    Text(title)
                        .font(theme.challengeFont(size, .semibold).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background {
                let shape = Capsule(style: .continuous)
                if isOn, theme.screenTone != nil {
                    // The chosen one is cut from the main button's gold, without its glow.
                    PolishedFill(shape: shape, quiet: true)
                } else if isOn {
                    shape.fill(theme.challengeAccent)
                } else {
                    Color.clear.challengeGlass(shape)
                }
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(ChallengePressStyle())
        .animation(.snappy(duration: 0.2), value: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var ink: Color {
        guard isOn else { return .primary }
        return theme.screenTone == nil ? theme.onChallengeAccent : Polish.onMetal
    }
}

/// The player's name, as friends will see it.
struct ChallengeNameField: View {
    @Binding var name: String
    let theme: BoardTheme
    var prompt = "Your name"

    var body: some View {
        TextField("Your name", text: $name, prompt: Text(prompt))
            .textContentType(.nickname)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .font(theme.challengeFont(17, .medium))
            .padding(.horizontal, 16)
            .frame(height: 50)
            .challengeGlass(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .onChange(of: name) { _, new in
                if new.count > ChallengeName.maxLength { name = String(new.prefix(ChallengeName.maxLength)) }
            }
    }
}

/// A short message floating at the top: a screenshot taken, a friend back, a draw declined.
struct ChallengeToastView: View {
    let toast: OnlineGame.Toast
    let theme: BoardTheme

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: toast.symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.challengeAccent)
            Text(toast.text)
                .font(theme.challengeFont(14, .medium))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .challengeGlass(Capsule(style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// The White, Black and Random choice, each a king in its card.
struct ChallengeSidePicker: View {
    @Binding var side: SideChoice
    let theme: BoardTheme

    var body: some View {
        HStack(spacing: 10) {
            ForEach(SideChoice.allCases) { choice in
                card(choice)
            }
        }
    }

    private func card(_ choice: SideChoice) -> some View {
        let isOn = side == choice
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button {
            withAnimation(.snappy(duration: 0.22)) { side = choice }
        } label: {
            VStack(spacing: 6) {
                art(choice)
                    .frame(height: 40)
                Text(name(choice))
                    .font(theme.challengeFont(13, .semibold))
                    .foregroundStyle(isOn ? Color.primary : Color.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 86)
            .background {
                Color.clear.challengeGlass(shape)
                if isOn {
                    shape.fill(theme.challengeAccent.opacity(0.12))
                    shape.strokeBorder(theme.challengeAccent, lineWidth: 1.5)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(ChallengePressStyle())
        .accessibilityLabel("Play \(name(choice))")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    @ViewBuilder
    private func art(_ choice: SideChoice) -> some View {
        switch choice {
        case .white:
            PieceImage(piece: Piece(.king, color: .white, square: .e1), theme: theme, size: 38)
        case .black:
            PieceImage(piece: Piece(.king, color: .black, square: .e8), theme: theme, size: 38)
        case .random:
            ZStack {
                PieceImage(piece: Piece(.king, color: .black, square: .e8), theme: theme, size: 30)
                    .offset(x: 7, y: -3)
                PieceImage(piece: Piece(.king, color: .white, square: .e1), theme: theme, size: 30)
                    .offset(x: -7, y: 3)
            }
        }
    }

    private func name(_ choice: SideChoice) -> String {
        switch choice {
        case .white: return "White"
        case .black: return "Black"
        case .random: return "Random"
        }
    }
}
