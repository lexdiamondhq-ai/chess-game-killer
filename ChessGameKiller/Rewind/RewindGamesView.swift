import ChessKit
import SwiftUI

/// Your games: every game you've played, newest first, each with its line and
/// how many moments are left to rewrite. Tap one to rewind it.
struct RewindGamesView: View {
    let theme: BoardTheme
    /// The game picked on the home screen, if this list was opened for it.
    let opening: UUID?
    /// Where that game opens (Home's finest move opens at the move). Nil: its first moment.
    let openingPly: Int?
    /// The rival of a game in progress that a rematch would cost, so the person is asked first.
    let forfeits: String?
    var onPlayAgain: ((SavedGame) -> Void)?

    @Environment(GameVault.self) private var vault
    @Environment(\.dismiss) private var dismiss
    @State private var path: [UUID]

    /// `opening` is a game to show straight away, as when one is picked on the home screen.
    init(theme: BoardTheme, opening: UUID? = nil, openingPly: Int? = nil, forfeits: String? = nil,
         onPlayAgain: ((SavedGame) -> Void)? = nil) {
        self.theme = theme
        self.opening = opening
        self.openingPly = openingPly
        self.forfeits = forfeits
        self.onPlayAgain = onPlayAgain
        _path = State(initialValue: opening.map { [$0] } ?? [])
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(spacing: 12) {
                    if vault.games.isEmpty {
                        empty
                            .homeRise(0)
                    } else {
                        week
                            .homeRise(0)
                        ForEach(vault.games) { game in
                            NavigationLink(value: game.id) {
                                GameCard(game: game, theme: theme)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    withAnimation { vault.delete(game.id) }
                                } label: {
                                    Label("Delete game", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .background { TrainingBackdrop(theme: theme).ignoresSafeArea() }
            .navigationTitle("Your games")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .navigationDestination(for: UUID.self) { id in
                if let game = vault.game(id) {
                    // A game opened from the home screen goes straight back there.
                    RewindView(game: game, theme: theme, startAt: id == opening ? openingPly : nil, forfeits: forfeits,
                               leave: id == opening ? { dismiss() } : nil) { game in
                        dismiss()
                        onPlayAgain?(game)
                    }
                    .toolbar(.hidden, for: .navigationBar)
                }
            }
        }
        .screenScheme(theme)
        .tint(theme.accent ?? RewindPalette.gold)
    }

    private var empty: some View {
        VStack(spacing: 10) {
            // The same jade stone "Your games" wears in the You panel.
            JewelIcon(symbol: Glyphs.games, stone: .jade, size: 64)
                .padding(.bottom, 6)
            Text("No games yet")
                .font(.display(.title3, weight: .semibold))
            Text("Finish a game and it lands here. Rewind it to see the moments that mattered, then go back and fix them.")
                .font(.app(.body))
                .foregroundStyle(Color.quietInk)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 120)
        .padding(.horizontal, 24)
    }

    private var week: some View {
        let fixed = vault.rewrittenThisWeek()
        let left = vault.leftThisWeek()
        let next = vault.games.first { $0.leftToRewrite > 0 }
        return VStack(alignment: .leading, spacing: 8) {
            Text("This week")
                .eyebrow()
                .textCase(.uppercase)
                .foregroundStyle(RewindPalette.goldInk(on: theme))
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 22) {
                    stat(fixed, "rewritten")
                    stat(left, "to rewrite")
                    Spacer(minLength: 0)
                    if let next { nextButton(next) }
                }
                // With big letters one under the other: side by side they broke in the middle
                // of a word.
                VStack(alignment: .leading, spacing: 6) {
                    stat(fixed, "rewritten")
                    stat(left, "to rewrite")
                    if let next { nextButton(next) }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            // Pale gold over dark glass turns khaki: in the dark the gold stays in the edge and the label.
            GlassSurface(shape: RoundedRectangle(cornerRadius: 22, style: .continuous),
                         tint: theme.screenIsDark ? nil : RewindPalette.gold)
        }
        .padding(.top, 8)
    }

    /// Opens the newest game that still has a moment to rewrite.
    private func nextButton(_ next: SavedGame) -> some View {
        Button {
            path.append(next.id)
        } label: {
            HStack(spacing: 4) {
                Text("Next")
                Image(systemName: "chevron.right")
            }
            .font(.app(.subheadline, weight: .semibold))
        }
        .tint(.primary)
    }

    private func stat(_ value: Int, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text("\(value)").font(.app(.title, weight: .semibold).monospacedDigit())
            Text(label).font(.app(.subheadline)).foregroundStyle(.quiet)
        }
    }
}

/// One game in the list: the final position, who it was against, and its line.
private struct GameCard: View {
    let game: SavedGame
    let theme: BoardTheme
    @Environment(\.dynamicTypeSize) private var typeSize

    private var rival: Rival? { Rival.of(saved: game) }

    private var resultColor: Color {
        switch game.result {
        case .win: return RewindPalette.goldInk(on: theme)
        case .loss: return RewindPalette.coral
        case .draw, .unfinished: return .quiet
        }
    }

    var body: some View {
        // With very big letters the board goes over the words: beside it a name was cut to "Th…".
        let big: Bool = typeSize.isAccessibilitySize
        let side: CGFloat = big ? 150 : 104
        let lines: Int = big ? 2 : 1
        let layout = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        layout {
            CutoutStillBoard(fen: game.finalFEN, theme: theme, flipped: !game.playerIsWhite)
                .frame(width: side, height: side)
                .frame(maxWidth: big ? .infinity : nil)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 10) {
                    portrait
                    // The result sits beside the name, so the moves and the date get the whole line.
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(game.opponentShown)
                                .font(.display(.headline, weight: .semibold))
                                .lineLimit(lines)
                            Spacer(minLength: 4)
                            Text(game.result.title.uppercased())
                                .font(.app(.caption2, weight: .bold))
                                .tracking(1.2)
                                .padding(.trailing, -1.2)
                                .foregroundStyle(resultColor)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(resultColor.opacity(theme.screenIsDark ? 0.17 : 0.10)))
                                .overlay { Capsule().strokeBorder(resultColor.opacity(0.35), lineWidth: 0.75) }
                                .fixedSize()
                        }
                        Text("\(game.movesLabel) · \(game.date.formatted(.relative(presentation: .named)))")
                            .font(.app(.caption))
                            .foregroundStyle(.quiet)
                            .lineLimit(lines)
                            .minimumScaleFactor(0.85)
                    }
                }
                LifelineSpark(game: game, color: resultColor)
                    .frame(height: 30)
                HStack(spacing: 6) {
                    Circle().fill(footColor).frame(width: 7, height: 7)
                    Text(footText)
                        .font(.app(.caption, weight: .semibold))
                        .foregroundStyle(.quiet)
                    Spacer()
                    HStack(spacing: 2) {
                        Text("Rewind")
                        Image(systemName: "chevron.right")
                    }
                    .font(.app(.caption, weight: .semibold))
                    // The words beside it wrap first, so this one never breaks in two.
                    .fixedSize()
                }
            }
        }
        .padding(14)
        .background {
            GlassSurface(shape: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var portrait: some View {
        if let rival {
            RivalCoin(rival: rival, size: 32)
        } else {
            Image(systemName: game.isImported ? "globe" : "person.2.fill")
                .font(.app(.footnote))
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.primary.opacity(0.08)))
        }
    }

    private var footText: String {
        let left = game.leftToRewrite
        if game.toRewrite.isEmpty {
            if let mate = game.playerMoments.last(where: { $0.moveGrade == .checkmate }) { return "Checkmate · \(mate.numbered)" }
            // A game with a person is kept without grades, so it isn't called clean.
            return game.isPlayersOwn ? "A clean game" : "Ready to replay"
        }
        if left == 0 { return "All rewritten" }
        return left == 1 ? "1 moment to rewrite" : "\(left) moments to rewrite"
    }

    private var footColor: Color {
        game.toRewrite.isEmpty || game.leftToRewrite == 0 ? RewindPalette.goldInk(on: theme) : RewindPalette.amber
    }
}
