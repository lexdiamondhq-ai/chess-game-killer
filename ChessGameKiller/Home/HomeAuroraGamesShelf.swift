import SwiftUI

/// The Unified Friends Atelier at the top of Home while any game with a person is going:
/// merges "Play a friend" (`Invite`) and "Your games" into one Smoked Liquid Glass card with
/// borderless match rows, hairline dividers, and a 3-row overflow toggle so 4+ games never
/// push Next game off the screen.
struct HomeAuroraGamesShelf: View {
    let games: [HomeCurrentGame]
    var people: [FriendPerson] = []
    let palette: HomeAuroraPalette
    let open: (HomeCurrentGame) -> Void
    var invite: (() -> Void)? = nil

    @State private var expanded = false

    static let collapsedLimit = 3

    /// The games shown in the Atelier: people only, your move first, then their move, then links sent.
    static func shown(_ games: [HomeCurrentGame]) -> [HomeCurrentGame] {
        HomeCurrentGame.sorted(games.filter { $0.kind != .computer })
    }

    /// Summary note: "2 waiting on you", "1 waiting on you", or "Their move".
    static func note(_ games: [HomeCurrentGame]) -> String? {
        let people = shown(games)
        guard !people.isEmpty else { return nil }
        let yours = people.filter(\.isYourMove).count
        return yours == 0 ? "Their move" : "\(yours) waiting on you"
    }

    /// The visible slice of active matches (top 3 until expanded).
    static func visible(_ games: [HomeCurrentGame], expanded: Bool) -> [HomeCurrentGame] {
        let all = shown(games)
        return expanded ? all : Array(all.prefix(collapsedLimit))
    }

    /// How many additional active matches sit behind "Show N more".
    static func hiddenCount(_ games: [HomeCurrentGame]) -> Int {
        max(0, shown(games).count - collapsedLimit)
    }

    /// Subtitle under "Your games": e.g. "2 active matches", "Your move", or "1 waiting on you · 2 active".
    static func subtitle(_ games: [HomeCurrentGame]) -> String {
        let people = shown(games)
        let yours = people.filter(\.isYourMove).count
        guard yours > 0 else {
            return people.count == 1 ? "1 active match" : "\(people.count) active matches"
        }
        if people.count == 1 { return "Your move" }
        return "\(yours) waiting on you · \(people.count) active"
    }

    /// Clean opponent display name ("vs Chris" -> "Chris", keeping "Open challenge" intact).
    static func displayName(for game: HomeCurrentGame) -> String {
        if game.title.hasPrefix("vs ") {
            return String(game.title.dropFirst(3))
        }
        return game.title
    }

    /// Concise scannable row metadata with move / link status surfaced first.
    static func rowMeta(for game: HomeCurrentGame) -> String {
        var parts = game.detail.components(separatedBy: " · ")
        if parts.first == "Friend" {
            parts.removeFirst()
            if parts.count >= 2 {
                let statusPart = parts.removeLast()
                parts.insert(statusPart, at: 0)
            }
            return parts.joined(separator: " · ")
        }
        if parts.first == "Online", parts.count >= 3 {
            let statusPart = parts.removeLast()
            if parts.count >= 3 {
                // "Online · 1342 · 3+2 · Move 3" -> "Online · 1342 · Move 3"
                return "\(parts[0]) · \(parts[1]) · \(statusPart)"
            }
            // "Online · 3+2 · Move 1" -> "Online · Move 1 · 3+2"
            return "\(parts[0]) · \(statusPart) · \(parts[1])"
        }
        return game.detail
    }

    var body: some View {
        let visibleGames = Self.visible(games, expanded: expanded)
        let hidden = Self.hiddenCount(games)
        let hasYourMove = visibleGames.contains(where: \.isYourMove)
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        VStack(spacing: 0) {
            header
            headerDivider
            rows(visibleGames)
            if hidden > 0 {
                overflowFooter(hidden: hidden)
            }
        }
        .clipShape(shape)
        .auroraCard(shape, palette: palette, lit: hasYourMove, fill: palette.dark ? 0.82 : 0.92)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Your games")
                    .font(.system(size: 20, weight: .semibold, design: .serif))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                Text(Self.subtitle(games))
                    .font(.system(size: 12))
                    .foregroundStyle(palette.ink2)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if let invite {
                inviteButton(action: invite)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private func inviteButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Glyph(name: Glyphs.challenge, size: 13)
                Text("Invite")
                    .font(.system(size: 13, weight: .semibold))
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(palette.goldInk)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(palette.gold.opacity(palette.dark ? 0.08 : 0.10)))
            .overlay(Capsule().strokeBorder(palette.gold.opacity(0.82), lineWidth: 1.2))
            .contentShape(Capsule())
        }
        .buttonStyle(HomeStagePress())
        .layoutPriority(1)
        .accessibilityLabel("Play a friend, \(HomeAuroraFriendRow.detail(people))")
        .accessibilityHint("Opens Play a friend")
    }

    private var headerDivider: some View {
        LinearGradient(
            colors: [.clear, palette.gold.opacity(palette.dark ? 0.28 : 0.30), .clear],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(height: 0.75)
    }

    private func rows(_ visibleGames: [HomeCurrentGame]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(visibleGames.enumerated()), id: \.element.id) { index, game in
                if index > 0 {
                    rowDivider
                }
                HomeAuroraAtelierRow(game: game, palette: palette) {
                    open(game)
                }
            }
        }
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(palette.ink.opacity(palette.dark ? 0.07 : 0.06))
            .frame(height: 0.5)
            .padding(.leading, 68)
            .padding(.trailing, 16)
    }

    private func overflowFooter(hidden: Int) -> some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(palette.ink.opacity(palette.dark ? 0.08 : 0.07))
                .frame(height: 0.5)
            Button {
                withAnimation(.snappy(duration: 0.25)) {
                    expanded.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Text(expanded ? "Show less" : "Show \(hidden) more")
                        .font(.system(size: 12.5, weight: .semibold))
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(expanded ? palette.ink2 : palette.goldInk)
                .frame(maxWidth: .infinity, minHeight: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(HomeStagePress())
        }
    }
}

/// One borderless match row inside the Unified Friends Atelier card.
struct HomeAuroraAtelierRow: View {
    let game: HomeCurrentGame
    let palette: HomeAuroraPalette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                HomeAuroraBoard(fen: game.fen, flipped: game.flipped, lit: game.isYourMove)
                    .frame(width: 42, height: 42)
                    .shadow(color: game.isYourMove ? palette.gold.opacity(0.32) : .clear, radius: 6, y: 1)

                VStack(alignment: .leading, spacing: 2) {
                    Text(HomeAuroraGamesShelf.displayName(for: game))
                        .font(.system(size: 17, weight: .semibold, design: .serif))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(HomeAuroraGamesShelf.rowMeta(for: game))
                        .font(.system(size: 12))
                        .foregroundStyle(palette.ink2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 8)
                statusView
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background {
                if game.isYourMove {
                    LinearGradient(
                        colors: [palette.gold.opacity(palette.dark ? 0.09 : 0.07), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeStagePress())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(game.title), \(game.status.words)")
        .accessibilityHint("Opens the game")
    }

    @ViewBuilder
    private var statusView: some View {
        if game.isYourMove {
            HStack(spacing: 6) {
                Circle()
                    .fill(palette.gold)
                    .frame(width: 7, height: 7)
                    .shadow(color: palette.gold.opacity(0.7), radius: 4)
                Text(game.status.words)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.goldInk)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.goldInk.opacity(0.7))
            }
            .layoutPriority(1)
        } else {
            HStack(spacing: 5) {
                Text(game.status.words)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.ink2)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.ink3)
            }
            .layoutPriority(1)
        }
    }
}
