import SwiftUI

/// Undo and Hints beside 3D / Flat, on your side of a rival's scene, so the scene itself stays open
/// (Alex's pick "In your corner", 2026-12-24). They are the upright dock's two buttons and keep its
/// rules: the Ashen King allows neither (`Level.allowsHelp`), and a game started with hints off has
/// no Hints to peek with.
struct BroadcastHelp: View {
    let match: MatchController
    /// The upright game (`ContentView`) listens to it and tells the match.
    @AppStorage("showBestMoves") private var showBestMoves = false
    @AppStorage("hintsHidden") private var hintsHidden = false

    var body: some View {
        HStack(spacing: 0) {
            BroadcastHelpButton(title: "Undo", symbol: Glyphs.undo) {
                withAnimation(Motion.tap) { match.undo() }
            }
            .disabled(!match.canUndo)
            if !hintsHidden {
                BroadcastHelpButton(title: "Hints", symbol: showBestMoves ? Glyphs.hints : Glyphs.hintsOff,
                                    isOn: showBestMoves) {
                    showBestMoves.toggle()
                }
            }
        }
        .padding(3)
        .frame(height: 32)
        .glassPane(Capsule())
        .fixedSize(horizontal: true, vertical: false)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Help")
    }
}

/// One of the two, cut like a side of the 3D / Flat switch beside it. Lit, Hints wears the gold the
/// hint has on the board.
private struct BroadcastHelpButton: View {
    let title: String
    let symbol: String
    /// Set for a toggle, so VoiceOver can say which way it is.
    var isOn: Bool? = nil
    let action: () -> Void

    @State private var taps = 0
    @AppStorage("haptics") private var hapticsOn = true
    @Environment(\.isEnabled) private var isEnabled

    /// How far a finger may miss it, above and below.
    private static let reach: CGFloat = 8

    var body: some View {
        let lit = isOn == true
        Button {
            taps += 1
            action()
        } label: {
            HStack(spacing: 5) {
                Glyph(name: symbol, size: 15)
                Text(title)
                    .lineLimit(1)
            }
            .font(.app(.footnote, weight: .semibold))
            .foregroundStyle(lit ? HintSpotlight.gold : Color.primary.opacity(0.86))
            .opacity(isEnabled ? 1 : 0.45)
            .padding(.horizontal, 10)
            .frame(maxHeight: .infinity)
            .background {
                Capsule()
                    .fill(HintSpotlight.gold.opacity(0.2))
                    .overlay { Capsule().strokeBorder(HintSpotlight.gold.opacity(0.55), lineWidth: 0.75) }
                    .opacity(lit ? 1 : 0)
            }
            .padding(.vertical, Self.reach)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -Self.reach)
        .animation(Motion.change, value: lit)
        .sensoryFeedback(.impact(weight: .light), trigger: taps) { _, _ in hapticsOn }
        .accessibilityLabel(title)
        .accessibilityValue(isOn.map { $0 ? "On" : "Off" } ?? "")
        .accessibilityAddTraits(isOn == nil ? [] : .isToggle)
        .accessibilityShowsLargeContentViewer()
    }
}

/// The hinted move in words, hanging in the sky under the board: "Knight takes the pawn".
struct BroadcastHintWords: View {
    let match: MatchController

    private var words: String? {
        match.bestHint.map { HintWords.phrase(for: $0, in: match.game) }
    }

    var body: some View {
        ZStack {
            if let words {
                Text(words)
                    .font(.app(size: 14, weight: .semibold))
                    .foregroundStyle(HintSpotlight.gold)
                    // Fire, lightning and rain go by behind the words.
                    .shadow(color: .black.opacity(0.95), radius: 1.5)
                    .shadow(color: .black.opacity(0.85), radius: 4, y: 1)
                    .shadow(color: .black.opacity(0.6), radius: 10)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityLabel("Hint: \(words)")
                    .id(words)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(Motion.change, value: words)
        .allowsHitTesting(false)
    }
}
