import SwiftUI

// Three of the prizes a game ends with, as rows of the end-of-game summary (`Prize`): the
// rating, a rival's coin, and a mark earned against him. They are drawn like the army's rows
// beside them (`ArmyNewsBanner`, `PieceOfTheMatchCard`), on the game screen, which is always dark.

/// What the game did to the rating: where it stood, where it stands now, and how far it moved.
/// The new number counts up (or down) from the old one as the row arrives.
struct RatingPrizeRow: View {
    let change: RatingChange
    let theme: BoardTheme
    /// The summary's gold.
    let accent: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The number on screen: it starts at the old rating and counts to the new one.
    @State private var shown: Double

    init(change: RatingChange, theme: BoardTheme, accent: Color) {
        self.change = change
        self.theme = theme
        self.accent = accent
        _shown = State(initialValue: Double(change.before ?? change.now))
    }

    var body: some View {
        // Gold for a rating that rose; one that fell or stood still is told plainly.
        let tint: Color = change.rose ? accent : Color.secondary
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.app(.subheadline, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("RATING")
                    .font(.app(.caption2, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(tint)
                HStack(spacing: 6) {
                    if let before = change.before, before != change.now {
                        Text(before.formatted(.number))
                        Image(systemName: "arrow.right")
                            .font(.app(.caption2, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    CountingRating(value: shown)
                }
                .font(.app(.subheadline, weight: .semibold).monospacedDigit())
                if let note = change.note {
                    Text(note)
                        .font(.app(.caption))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if let moved = change.movedText {
                Text(moved)
                    .font(.app(.headline).monospacedDigit())
                    .foregroundStyle(tint)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .trainingCard(theme, tint: change.rose ? accent : nil, cornerRadius: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(change.spoken)
        .onAppear {
            let target = Double(change.now)
            if reduceMotion || Welcome.isUnderTest {
                shown = target
            } else {
                withAnimation(.easeOut(duration: PrizeGiving.count)) { shown = target }
            }
        }
    }

    /// An arrow the way the rating went, a star for the first one, level bars when it stood still.
    private var symbol: String {
        guard let moved = change.moved else { return change.before == nil ? "star.fill" : "equal" }
        return moved > 0 ? "arrow.up" : "arrow.down"
    }
}

/// The rating as it counts from the old number to the new one, written as Home writes it ("1,352").
private struct CountingRating: View, Animatable {
    var value: Double

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(Int(value.rounded()).formatted(.number))
    }
}

/// A rival's coin won for the Trophy Hall: the first win over him. The coin arrives in the
/// hall's dark, unbeaten metal and turns to gold on the row.
struct CoinPrizeRow: View {
    let coin: RivalCoinWon
    let theme: BoardTheme

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The coin has turned to gold.
    @State private var lit = false

    var body: some View {
        let rival = coin.level.rival
        // The rivals are gold on every board.
        let tint = rival.hue
        let headline = "\(rival.name.possessive) coin is yours"
        HStack(spacing: 12) {
            RivalCoin(rival: rival, size: 38)
                // Unlit, it is the Trophy Hall's coin of a rival not beaten yet (`TrophyHallView`).
                .saturation(lit ? 1 : 0)
                .brightness(lit ? 0 : -0.35)
            VStack(alignment: .leading, spacing: 2) {
                Text("TROPHY HALL")
                    .font(.app(.caption2, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(tint)
                Text(headline)
                    .font(.app(.subheadline, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(coin.note)
                    .font(.app(.caption).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text("New")
                .font(.app(.footnote, weight: .semibold))
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .trainingCard(theme, tint: tint, cornerRadius: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Trophy Hall. \(headline). \(coin.note)")
        .onAppear {
            if reduceMotion || Welcome.isUnderTest {
                lit = true
            } else {
                withAnimation(.easeOut(duration: 0.9).delay(0.25)) { lit = true }
            }
        }
    }
}

/// One of a rival's three marks, just earned (`RivalMark`): its crown, what was done, and how
/// many of his three are earned now.
struct MarkPrizeRow: View {
    let won: RivalMarkWon
    let theme: BoardTheme

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The crown has turned to gold.
    @State private var lit = false

    var body: some View {
        // The rivals are gold on every board.
        let tint = won.level.rival.hue
        HStack(spacing: 12) {
            Image(systemName: "crown.fill")
                .font(.app(.subheadline, weight: .bold))
                .foregroundStyle(lit ? tint : Color.secondary.opacity(0.5))
                .frame(width: 38, height: 38)
                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("MARK EARNED")
                    .font(.app(.caption2, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(tint)
                Text(won.mark.done)
                    .font(.app(.subheadline, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(won.note)
                    .font(.app(.caption).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text("New")
                .font(.app(.footnote, weight: .semibold))
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .trainingCard(theme, tint: tint, cornerRadius: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mark earned. \(won.mark.done). \(won.note)")
        .onAppear {
            if reduceMotion || Welcome.isUnderTest {
                lit = true
            } else {
                withAnimation(.easeOut(duration: 0.9).delay(0.25)) { lit = true }
            }
        }
    }
}
