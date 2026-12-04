import ChessKit
import SwiftUI

/// The first run, four short pages over the chosen board's light: what the app is, how much
/// chess you've played, which board you like, and the three rules that cost something.
/// The last page starts the first game. Under a minute, and Skip is always there.
struct WelcomeFlow: View {
    /// False while a game is under way (the tour opened again from Settings): the last page
    /// then just closes, since starting a game would cost the one in progress.
    var canStartGame = true
    /// Called once, after the choices are saved: true to start the first game now.
    let finish: (_ play: Bool, _ choice: WelcomeChoice) -> Void

    @State private var page: Int
    @State private var choice: WelcomeChoice
    /// The saved choice a replay (Settings › How it works) started from; nil the first time.
    private let replaying: WelcomeChoice?
    @AppStorage("sculpted3D") private var sculpted3D = true
    @AppStorage(HomeLayout.key) private var sheet = HomeLayout.defaultOn
    @AppStorage(HomeToneMode.key) private var toneMode = HomeToneMode.defaultMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let pages = 4
    /// The way the last page turn went, so the pages slide the right way.
    @State private var forward = true

    init(canStartGame: Bool = true, page: Int = 0,
         finish: @escaping (_ play: Bool, _ choice: WelcomeChoice) -> Void) {
        self.canStartGame = canStartGame
        self.finish = finish
        _page = State(initialValue: min(max(page, 0), Self.pages - 1))
        let replaying = Welcome.isReplay() ? WelcomeChoice.saved() : nil
        self.replaying = replaying
        _choice = State(initialValue: replaying ?? WelcomeChoice())
    }

    private var theme: BoardTheme { .named(choice.look) }
    /// Gold for words, glyphs and fine edges: the page's ink on the home's pages.
    private var accent: Color { tone != nil ? theme.trainingAccent : (theme.accent ?? .accentColor) }
    /// The same metal for a small solid shape, a step lighter than the ink on a light page.
    private var accentFill: Color { tone != nil ? theme.trainingFill : (theme.accent ?? .accentColor) }
    /// The home's colors around the chosen board, as on every screen around a board.
    private var tone: HomeTone? { HomeTone.screen(for: theme, sheet: sheet, mode: toneMode) }
    private var rival: Rival { choice.experience.level.rival }

    var body: some View {
        ZStack {
            TrainingBackdrop(theme: theme)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.4), value: choice.look)
            VStack(spacing: 0) {
                topBar
                GeometryReader { geo in
                    ScrollView {
                        VStack(spacing: 0) {
                            Spacer(minLength: 12)
                            current
                                .id(page)
                                .transition(pageTransition)
                            Spacer(minLength: 12)
                        }
                        .frame(maxWidth: .infinity, minHeight: geo.size.height)
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                }
                dots
                    .padding(.top, 8)
                    .padding(.bottom, 18)
                buttons
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .frame(maxWidth: 520)
        }
        .environment(\.colorScheme, tone?.scheme ?? .dark)
        .tint(accent)
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.88), value: page)
    }

    /// Pages come in from the side you are heading to: Back slides the way you came.
    private var pageTransition: AnyTransition {
        let ahead: Edge = forward ? .trailing : .leading
        let behind: Edge = forward ? .leading : .trailing
        return reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: ahead).combined(with: .opacity),
                                                     removal: .move(edge: behind).combined(with: .opacity))
    }

    // MARK: Chrome

    private var topBar: some View {
        HStack {
            if page > 0 {
                Button {
                    forward = false
                    page -= 1
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.app(.body, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Back")
            }
            Spacer()
            if page < Self.pages - 1 {
                Button("Skip") { done(play: false) }
                    .font(.app(.body, weight: .semibold))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .foregroundStyle(.secondary)
        .frame(height: 44)
    }

    private var dots: some View {
        HStack(spacing: 7) {
            ForEach(0..<Self.pages, id: \.self) { index in
                Capsule()
                    .fill(index == page ? accentFill : Color.primary.opacity(0.22))
                    .frame(width: index == page ? 18 : 6, height: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(page + 1) of \(Self.pages)")
    }

    @ViewBuilder
    private var buttons: some View {
        let last = page == Self.pages - 1
        VStack(spacing: 6) {
            Button {
                if last {
                    done(play: canStartGame)
                } else {
                    forward = true
                    page += 1
                }
            } label: {
                Text(primaryTitle)
                    .font(.app(.headline))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .modifier(WelcomePrimaryButton(tone: tone, accent: accent))
            // With the intro film still to come, both buttons would lead to the same place.
            if last, canStartGame, !filmComesNext {
                Button("Look around first") { done(play: false) }
                    .font(.app(.subheadline, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            }
        }
    }

    private var primaryTitle: String {
        guard page == Self.pages - 1 else { return "Continue" }
        // The first time, Road to the Throne plays next and ends on the home, not in a game.
        if filmComesNext { return "Begin" }
        return canStartGame ? "Play \(rival.name.lowercasedFirstWord)" : "Done"
    }

    /// The intro film follows this welcome (once, the first time).
    private var filmComesNext: Bool { IntroFilm.shouldShow() }

    private func done(play: Bool) {
        // A replay keeps the player's own settings, and saves only what they changed here.
        if let replaying { choice.apply(replaying: replaying) } else { choice.apply() }
        Welcome.markSeen()
        finish(play, choice)
    }

    // MARK: Pages

    @ViewBuilder
    private var current: some View {
        switch page {
        case 0: hello
        case 1: experience
        case 2: look
        default: rules
        }
    }

    private func heading(_ title: String, _ subtitle: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.display(.largeTitle, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle {
                Text(subtitle)
                    .font(.app(.body))
                    .foregroundStyle(Color.quietInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var hello: some View {
        VStack(alignment: .leading, spacing: 28) {
            // The king is drawn narrow in its box: pulled left so it hangs on the page's column.
            Glyph(name: Glyphs.king, size: 44)
                .foregroundStyle(accent)
                .padding(.leading, -10)
            heading("Chess, with a coach beside you")
            VStack(alignment: .leading, spacing: 18) {
                // Each wears the stone its door wears inside the app: New game, Lessons, Your army.
                WelcomeRow(glyph: Glyphs.play, stone: .emerald, title: "Play",
                           text: "Five computer rivals, from first moves to grandmaster.")
                WelcomeRow(glyph: Glyphs.coach, stone: .sapphire, title: "Learn",
                           text: "\(Coach.current.title) grades every move and shows you a better one.")
                WelcomeRow(glyph: Glyphs.army, stone: .ruby, title: "Grow",
                           text: "Your pieces remember every game, earn experience and get names.")
            }
        }
    }

    private var experience: some View {
        VStack(alignment: .leading, spacing: 22) {
            heading("How much chess have you played?", "This picks your first rival. You can change it before any game.")
            VStack(spacing: 10) {
                ForEach(Experience.allCases) { level in
                    ExperienceCard(level: level, isSelected: choice.experience == level, accent: accent) {
                        withAnimation(.snappy) { choice.experience = level }
                    }
                }
            }
        }
    }

    private var look: some View {
        VStack(alignment: .leading, spacing: 22) {
            heading("Pick your board", "More looks wait in Settings.")
            BoardPreview(theme: theme, showBest: false, size: 230,
                         threeD: sculpted3D && SculptedAssets.shared.isLoaded)
                .frame(maxWidth: .infinity)
                .animation(.easeInOut(duration: 0.3), value: choice.look)
            HStack(spacing: 10) {
                ForEach(Welcome.looks, id: \.self) { id in
                    LookChip(look: .named(id), isSelected: choice.look == id, accent: accent) {
                        withAnimation(.easeInOut(duration: 0.3)) { choice.look = id }
                    }
                }
            }
        }
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 22) {
            heading("Three things to know", "Before they cost you anything.")
            VStack(alignment: .leading, spacing: 18) {
                ForEach(HouseRule.onWelcome) { rule in
                    HouseRuleRow(rule: rule, accent: accent)
                }
            }
            Text("All of this is in Settings under How it works.")
                .font(.app(.footnote))
                .foregroundStyle(.secondary)
        }
    }
}

/// The page's one solid button: the home's ivory button, or the look's accent on the older home.
private struct WelcomePrimaryButton: ViewModifier {
    let tone: HomeTone?
    let accent: Color

    @ViewBuilder
    func body(content: Content) -> some View {
        if let tone {
            content
                .buttonStyle(WelcomeIvoryStyle(tone: tone))
        } else {
            content
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .tint(accent)
                .foregroundStyle(Color.black)
        }
    }
}

private struct WelcomeIvoryStyle: ButtonStyle {
    let tone: HomeTone

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Polish.onMetal)
            .padding(.vertical, 6)
            .frame(minHeight: 50)
            .background { HomeIvoryFill(tone: tone) }
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

/// A jewel, a word in the display face and one line.
private struct WelcomeRow: View {
    let glyph: String
    let stone: HomeAuroraJewel.Stone
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            JewelIcon(symbol: glyph, stone: stone, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.display(.title3, weight: .semibold))
                Text(text)
                    .font(.app(.subheadline))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One answer to "how much have you played", on glass, with the first rival it leads to.
private struct ExperienceCard: View {
    let level: Experience
    let isSelected: Bool
    let accent: Color
    let select: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: select) {
            HStack(spacing: 12) {
                RivalPortrait(rival: level.level.rival, size: 40, glows: false)
                VStack(alignment: .leading, spacing: 2) {
                    Text(level.title)
                        .font(.app(.body, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(level.detail)
                        .font(.app(.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isSelected ? accent : Color.primary.opacity(0.3))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassPane(shape, tint: isSelected ? accent.opacity(0.18) : nil)
            .overlay { shape.strokeBorder(isSelected ? accent : .clear, lineWidth: 1.5) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A look's name on glass, under the preview.
private struct LookChip: View {
    let look: BoardTheme
    let isSelected: Bool
    let accent: Color
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            Text(look.name)
                .font(.app(.subheadline, weight: .semibold))
                .foregroundStyle(isSelected ? accent : Color.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .glassPane(Capsule(), tint: isSelected ? accent.opacity(0.18) : nil)
                .overlay { Capsule().strokeBorder(isSelected ? accent.opacity(0.7) : .clear, lineWidth: 1) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(look.name) board")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A rule: its icon, a short title and the one-line why.
struct HouseRuleRow: View {
    let rule: HouseRule
    let accent: Color

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: rule.symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(rule.title)
                    .font(.display(.headline, weight: .semibold))
                Text(rule.text)
                    .font(.app(.subheadline))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
