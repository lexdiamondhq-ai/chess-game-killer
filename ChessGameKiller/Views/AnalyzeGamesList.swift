import SwiftUI

/// Analyze › Your games: the games saved for analysis first, kept for good, then every other
/// game, newest first (Alex's pick A, 2026-11-29). Tap one to step through it on the analysis
/// board; tap its star to save it or take it off the saved list.
struct AnalyzeGamesList: View {
    let vault: GameVault
    let theme: BoardTheme
    let onOpen: (SavedGame) -> Void

    private var accent: Color { theme.homeMetalAccent }

    var body: some View {
        let saved = vault.starredGames
        let recent = vault.unstarredGames
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                if saved.isEmpty && recent.isEmpty {
                    Text("Your games show up here once you've played one. Tap ☆ Save at the end of a game, or in ••• while you play, to keep it at the top.")
                        .font(.app(.subheadline))
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                } else {
                    sectionTitle("Saved", symbol: "star.fill")
                    if saved.isEmpty {
                        Text("Tap ☆ Save at the end of a game, or in ••• while you play, and it stays here for good.")
                            .font(.app(.footnote))
                            .foregroundStyle(.secondary)
                            .padding(.bottom, 6)
                    }
                    ForEach(saved) { row($0) }
                    if !recent.isEmpty {
                        sectionTitle("Recent", symbol: nil)
                            .padding(.top, 10)
                        ForEach(recent) { row($0) }
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("Your games")
        .navigationBarTitleDisplayMode(.inline)
        .animation(.snappy, value: vault.starred)
    }

    private func sectionTitle(_ title: String, symbol: String?) -> some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol) }
            Text(title.uppercased())
        }
        .font(.app(.caption, weight: .semibold))
        .tracking(1.4)
        .foregroundStyle(accent)
        .padding(.leading, 4)
        .accessibilityAddTraits(.isHeader)
    }

    private func row(_ game: SavedGame) -> some View {
        let starred = vault.isStarred(game.id)
        return HStack(spacing: 12) {
            Button { onOpen(game) } label: {
                HStack(spacing: 12) {
                    portrait(game)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(game.opponentShown)
                            .font(.app(.subheadline, weight: .semibold))
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                        Text("\(game.result.title) · \(game.movesLabel) · \(game.date.formatted(.relative(presentation: .named)))")
                            .font(.app(.caption))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the game on the analysis board, to step through it")
            Button {
                vault.toggleStar(game.id)
            } label: {
                Image(systemName: starred ? "star.fill" : "star")
                    .font(.app(.body, weight: .semibold))
                    .foregroundStyle(starred ? accent : Color.secondary.opacity(0.5))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: starred)
            .accessibilityLabel(starred ? "Saved for analysis" : "Save for analysis")
        }
        .padding(.leading, 12)
        .padding(.vertical, 4)
        .background(Panel(theme: theme))
    }

    @ViewBuilder
    private func portrait(_ game: SavedGame) -> some View {
        if let rival = Rival.of(saved: game) {
            RivalCoin(rival: rival, size: 34)
        } else {
            Image(systemName: game.isImported ? "globe" : "person.2.fill")
                .font(.app(.footnote))
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.primary.opacity(0.08)))
        }
    }
}
