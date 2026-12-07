import SwiftUI

/// Your games, a slim shelf of small chips right under Play a friend (Alex, 2026-12-05: "make it
/// easier for me to know and see my next games on the Home Screen"; picked A, Your games shelf).
/// Each chip is one game against a person: its board drawn small, who it's against, and whose
/// move it is. Games waiting on you glow gold and come first. A tap opens the game. The game
/// against the computer is not here: the Next game card under the shelf already holds it.
struct HomeAuroraGamesShelf: View {
    let games: [HomeCurrentGame]
    let palette: HomeAuroraPalette
    let open: (HomeCurrentGame) -> Void

    /// The games the shelf shows: people only, your move first, then their move, then links sent.
    static func shown(_ games: [HomeCurrentGame]) -> [HomeCurrentGame] {
        HomeCurrentGame.sorted(games.filter { $0.kind != .computer })
    }

    /// The heading's note: "2 waiting on you", "1 waiting on you" or "Their move".
    static func note(_ games: [HomeCurrentGame]) -> String? {
        let people = shown(games)
        guard !people.isEmpty else { return nil }
        let yours = people.filter(\.isYourMove).count
        return yours == 0 ? "Their move" : "\(yours) waiting on you"
    }

    var body: some View {
        // The chips sit two to a row inside the page's margins, all the same width, so every
        // one is whole and none slides under the edge of the screen (Alex, 2026-12-07: "These
        // boxes are overlapping": the old sideways strip left chips cut off at both edges).
        // One game alone takes the whole row.
        let shown = Self.shown(games)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top),
                            count: shown.count == 1 ? 1 : 2)
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(shown) { game in
                HomeAuroraGameChip(game: game, palette: palette) { open(game) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 2)
    }
}

/// One game on the shelf: the board small at the left, the name over a little pill that says
/// whose move it is.
struct HomeAuroraGameChip: View {
    let game: HomeCurrentGame
    let palette: HomeAuroraPalette
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        Button(action: action) {
            HStack(spacing: 9) {
                HomeAuroraBoard(fen: game.fen, flipped: game.flipped, lit: game.isYourMove)
                    .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 4) {
                    Text(game.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(game.status.words)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .foregroundStyle(game.isYourMove ? Color(hex: 0x1A1307) : palette.ink2)
                        .padding(.horizontal, 8)
                        .frame(height: 19)
                        .background {
                            if game.isYourMove {
                                Capsule().fill(LinearGradient(colors: [Color(hex: 0xE8C47A), Color(hex: 0xC99A3A)],
                                                              startPoint: .top, endPoint: .bottom))
                            } else {
                                Capsule().fill(palette.ink.opacity(palette.dark ? 0.08 : 0.06))
                            }
                        }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, 8)
            .padding(.trailing, 12)
            .padding(.vertical, 8)
            .auroraCard(shape, palette: palette, lit: game.isYourMove, fill: palette.dark ? 0.8 : 0.9)
            .contentShape(shape)
        }
        .buttonStyle(HomeStagePress())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(game.title), \(game.status.words)")
        .accessibilityHint("Opens the game")
    }
}
