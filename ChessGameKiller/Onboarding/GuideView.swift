import SwiftUI

/// Settings › How it works: every hidden gesture and every rule that costs something, in
/// plain words, on one page. Brand names come second, after what the thing does.
struct GuideView: View {
    let theme: BoardTheme
    /// Closes Settings and opens the welcome again.
    let replayWelcome: () -> Void
    @State private var tipsReset = false
    @State private var watchingIntro = false

    private var accent: Color { theme.trainingAccent }

    /// The hidden gestures, by what they do. (Gesture, then what it's called in the app.)
    static let gestures: [(symbol: String, title: String, text: String)] = [
        ("circle.circle", "Tap the orb for the coach",
         "The round button in the middle of the dock opens the coach: grades, the best moves, undo and Analyze. After a game it shows how you played and what comes next."),
        ("hand.tap", "Tap the gold knight to play",
         "On the home screen, a tap on the gold knight grows gold vines out to Quick play, Today's Move, Puzzles and A friend. The button beside it, Analyze, scans a board."),
        ("rectangle.landscape.rotate", "Turn sideways against any rival",
         "In a game against any rival, from the Apprentice and the Cub to the Ashen King, turn your phone on its side to sit across the board from him. Turn it upright again for everything else."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                group("Gestures") {
                    ForEach(Self.gestures, id: \.title) { item in
                        GuideRow(symbol: item.symbol, title: item.title, text: item.text, accent: accent)
                    }
                }
                group("Rules that cost something") {
                    ForEach(HouseRule.allCases) { rule in
                        HouseRuleRow(rule: rule, accent: accent)
                    }
                }
                actionsGroup
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .tint(accent)
        .background { TrainingBackdrop(theme: theme).ignoresSafeArea() }
        .fullScreenCover(isPresented: $watchingIntro) {
            IntroFilmView { watchingIntro = false }
        }
        .navigationTitle("How it works")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var actionsGroup: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(spacing: 0) {
            actionRow(
                title: tipsReset ? "Tips will show again" : "Show tips again",
                symbol: tipsReset ? "checkmark" : "lightbulb",
                disabled: tipsReset
            ) {
                TipBook.resetAll()
                withAnimation(Motion.change) { tipsReset = true }
            }
            Divider().opacity(0.14).padding(.leading, 40)
            actionRow(title: "Replay the welcome", symbol: "sparkles", disabled: false) {
                replayWelcome()
            }
            if IntroFilm.url != nil {
                Divider().opacity(0.14).padding(.leading, 40)
                actionRow(title: "Watch the intro", symbol: "film", disabled: false) {
                    watchingIntro = true
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassSurface(shape: shape) }
    }

    private func actionRow(title: String, symbol: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(disabled ? .secondary : accent)
                    .frame(width: 26)
                Text(title)
                    .font(.app(.body, weight: .semibold))
                    .foregroundStyle(disabled ? .secondary : .primary)
                Spacer(minLength: 0)
                if !disabled {
                    Image(systemName: "chevron.forward")
                        .font(.app(.footnote, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeStagePress())
        .disabled(disabled)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionLabel(text: title)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPane(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct GuideRow: View {
    let symbol: String
    let title: String
    let text: String
    let accent: Color

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.display(.headline, weight: .semibold))
                Text(text)
                    .font(.app(.subheadline))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
