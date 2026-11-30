import SwiftUI

/// What the Trophy Hall shows, read from the player's own games and training: the rivals beaten,
/// the best wins and the records. Kept apart from the view so tests can check it.
struct TrophyHallRecords: Equatable {
    struct Win: Equatable, Identifiable {
        let id: UUID
        let opponent: String
        let date: Date
        let accuracy: Int?
        let moves: Int
    }

    struct RivalTrophy: Equatable, Identifiable {
        let level: MatchController.Level
        let beaten: Bool
        var id: Int { level.rawValue }
    }

    /// The five rivals, in ladder order, and whether each is beaten.
    var rivals: [RivalTrophy]
    /// Up to three wins: against the strongest rival first, the cleanest game first after that.
    var bestWins: [Win]
    var wins: Int
    var bestAccuracy: Int?
    /// The most wins in a row.
    var longestRun: Int

    init(games: [SavedGame], ladder: RivalLadder) {
        rivals = MatchController.Level.allCases.map { RivalTrophy(level: $0, beaten: ladder.beaten($0.rival)) }
        // Only games played in the app against a rival: not friends' games, not imported ones.
        let own = games.filter { $0.level != nil && !$0.isImported }.sorted { $0.date < $1.date }
        let won = own.filter { $0.result == .win }
        wins = won.count
        bestAccuracy = won.compactMap(\.accuracy).max()
        var run = 0
        var best = 0
        for game in own where game.result != .unfinished {
            run = game.result == .win ? run + 1 : 0
            best = max(best, run)
        }
        longestRun = best
        bestWins = won
            .sorted { a, b in
                if (a.level ?? 0) != (b.level ?? 0) { return (a.level ?? 0) > (b.level ?? 0) }
                return (a.accuracy ?? 0) > (b.accuracy ?? 0)
            }
            .prefix(3)
            // The rival's name as it is today: a win saved as "The 1600s" hangs here as the Berserker's.
            .map { Win(id: $0.id, opponent: $0.opponentShown, date: $0.date, accuracy: $0.accuracy, moves: $0.moveCount) }
    }
}

/// The Trophy Hall (Alex's pick, 2026-11-14): a shelf with every rival, lit gold once beaten,
/// the best wins, and the records.
struct TrophyHallView: View {
    let theme: BoardTheme
    @Environment(GameVault.self) private var vault: GameVault?
    @Environment(PuzzleStore.self) private var puzzles: PuzzleStore?
    /// The best win being watched again.
    @State private var watching: SavedGame?

    private var records: TrophyHallRecords {
        TrophyHallRecords(games: vault?.games ?? [], ladder: RivalLadder())
    }

    var body: some View {
        let records = records
        ScrollView {
            VStack(spacing: 14) {
                Text("Every rival you beat stands here in gold.")
                    .font(.app(.subheadline, weight: .medium))
                    .foregroundStyle(CastleStyle.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                shelf(records)
                CastleSectionTitle(text: "Best wins")
                bestWins(records)
                CastleSectionTitle(text: "Records")
                recordGrid(records)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        // A best win opens as any game in Your games does (inspection, 2026-11-14: the hall
        // showed the wins but none could be opened).
        .fullScreenCover(item: $watching) { game in
            if let vault {
                RewindView(game: game, theme: theme)
                    .environment(vault)
            }
        }
    }

    // MARK: The rivals' shelf

    private func shelf(_ records: TrophyHallRecords) -> some View {
        let beaten = records.rivals.filter { $0.beaten }.count
        return CastleCard(padding: 14) {
            VStack(spacing: 12) {
                // Every coin the same size on one line, each in an equal fifth of the shelf
                // (Alex, 2026-11-27: the coins grew rival by rival and the names ran together).
                HStack(alignment: .top, spacing: 4) {
                    ForEach(records.rivals) { entry in
                        trophy(entry.level.rival, beaten: entry.beaten)
                    }
                }
                // The shelf itself.
                Capsule()
                    .fill(LinearGradient(colors: [CastleStyle.gold.opacity(0.7), CastleStyle.gold.opacity(0.15)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(height: 2)
                Text(beaten == 0 ? "Beat the Cub to place your first trophy."
                     : beaten == records.rivals.count ? "All five rivals beaten. The hall is full."
                     : "\(beaten) of \(records.rivals.count) rivals beaten")
                    .font(.app(.footnote, weight: .semibold))
                    .foregroundStyle(beaten == 0 ? CastleStyle.ink2 : CastleStyle.gold)
            }
        }
    }

    /// One size for every rival's coin on the shelf.
    static let coinSize: CGFloat = 50

    /// The names under the coins: one word to a line, each kept whole.
    static let nameFont = Font.app(nameStyle, weight: nameWeight)
    static let nameStyle = Font.TextStyle.caption2
    static let nameWeight = Font.Weight.semibold
    /// How far a long word may shrink to stay whole on its line.
    static let nameShrink: CGFloat = 0.6
    /// The biggest reading size the names follow; past it they stay this size.
    static let nameLargestType = DynamicTypeSize.xxxLarge

    /// A name's lines under its coin: one word each.
    static func nameLines(_ name: String) -> [String] {
        name.split(separator: " ").map(String.init)
    }

    /// The name as drawn: a word to a line, and a one-word name gets an empty second line
    /// so it fills both lines and cannot wrap inside the word.
    static func nameText(_ name: String) -> String {
        let lines = nameLines(name)
        return (lines.count == 1 ? lines + ["\u{00A0}"] : lines).joined(separator: "\n")
    }

    /// How wide each name's column is on a phone this wide: the screen less the page's
    /// edges (16 each side), the card's inside (14 each side) and four gaps of 4, in fifths.
    static func nameColumnWidth(screenWidth: CGFloat, rivals: Int = 5) -> CGFloat {
        (screenWidth - 16 * 2 - 14 * 2 - 4 * CGFloat(rivals - 1)) / CGFloat(rivals)
    }

    private func trophy(_ rival: Rival, beaten: Bool) -> some View {
        VStack(spacing: 6) {
            RivalCoin(rival: rival, size: Self.coinSize)
                .saturation(beaten ? 1 : 0)
                .brightness(beaten ? 0 : -0.35)
                .padding(3)
                .overlay {
                    if beaten {
                        Circle()
                            .strokeBorder(CastleStyle.gold, lineWidth: 1.5)
                            .shadow(color: CastleStyle.gold.opacity(0.6), radius: 6)
                    }
                }
            // A name breaks only between words (Ashen / King), never inside one: each word is
            // its own line that shrinks a little rather than spill "Berserke / r" (Alex,
            // 2026-11-29, on a phone with larger text). Every name keeps room for two lines so
            // the coins line up.
            // One Text with a line per word, so its frame is two lines for every name and the
            // coins line up. With both lines taken, a word too long for its line has nowhere to
            // wrap, so it shrinks instead.
            Text(Self.nameText(rival.shortName))
                .font(Self.nameFont)
                .foregroundStyle(beaten ? CastleStyle.ink : CastleStyle.ink2)
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
                .minimumScaleFactor(Self.nameShrink)
                .allowsTightening(true)
                .dynamicTypeSize(...Self.nameLargestType)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("trophy-hall.rival")
        .accessibilityLabel(rival.name)
        .accessibilityValue(beaten ? "Beaten" : "Not beaten yet")
    }

    // MARK: Best wins

    @ViewBuilder
    private func bestWins(_ records: TrophyHallRecords) -> some View {
        if records.bestWins.isEmpty {
            CastleCard {
                Text("Your best wins will hang here.")
                    .font(.app(.subheadline))
                    .foregroundStyle(CastleStyle.ink2)
            }
        } else {
            CastleCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(records.bestWins.enumerated()), id: \.element.id) { index, win in
                        Button {
                            watching = vault?.game(win.id)
                        } label: {
                            winRow(win, place: index)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Watch the game again")
                        if index < records.bestWins.count - 1 {
                            Rectangle().fill(CastleStyle.edge).frame(height: 0.5).padding(.leading, 60)
                        }
                    }
                }
            }
        }
    }

    private func winRow(_ win: TrophyHallRecords.Win, place: Int) -> some View {
        HStack(spacing: 12) {
            Image(systemName: place == 0 ? "trophy.fill" : "medal.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(place == 0 ? CastleStyle.gold : CastleStyle.ink2)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text("Beat \(win.opponent)")
                    .font(.app(.body, weight: .semibold))
                    .foregroundStyle(CastleStyle.ink)
                    .lineLimit(1)
                Text("\(win.date.formatted(.dateTime.month(.abbreviated).day().year())) · \(SavedGame.movesLabel(win.moves))")
                    .font(.app(.caption))
                    .foregroundStyle(CastleStyle.ink2)
            }
            Spacer(minLength: 8)
            if let accuracy = win.accuracy {
                Text("\(accuracy)%")
                    .font(.app(.headline).monospacedDigit())
                    .foregroundStyle(CastleStyle.gold)
                    .accessibilityLabel("\(accuracy) percent accuracy")
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CastleStyle.ink2.opacity(0.7))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: Records

    private struct RecordTile {
        let symbol: String
        let value: String
        let label: String
    }

    private func recordGrid(_ records: TrophyHallRecords) -> some View {
        let endgames = EndgameProgress.shared
        let tiles: [RecordTile] = [
            RecordTile(symbol: "crown.fill", value: "\(records.wins)", label: records.wins == 1 ? "Win" : "Wins"),
            RecordTile(symbol: "flame.fill", value: "\(records.longestRun)", label: "Wins in a row"),
            RecordTile(symbol: "scope", value: records.bestAccuracy.map { "\($0)%" } ?? "–", label: "Best accuracy"),
            // Before the first puzzle the rating is only where everyone starts, not a record.
            RecordTile(symbol: "puzzlepiece.fill",
                       value: (puzzles?.progress.played ?? 0) == 0 ? "–" : "\(puzzles?.progress.highestRating ?? 0)",
                       label: "Best puzzle rating"),
            RecordTile(symbol: "flag.checkered", value: "\(endgames.records.count)", label: "Endgames learned"),
            RecordTile(symbol: "lock.open.fill", value: "\(DungeonCells.escapedCount())", label: "Dungeon escapes"),
        ]
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10),
                                   GridItem(.flexible())], spacing: 10) {
            ForEach(tiles, id: \.label) { tile in
                // Every card the same height: the label always keeps room for two lines, so a
                // one-line label ("Wins") sits in a card as tall as a two-line one (Alex, 2026-11-27).
                CastleCard(padding: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Image(systemName: tile.symbol)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(CastleStyle.gold)
                            // Glyphs are not all one height (a crown is shorter than a flame).
                            .frame(height: 20, alignment: .leading)
                        Text(tile.value)
                            .font(.app(.title3, weight: .bold).monospacedDigit())
                            .foregroundStyle(CastleStyle.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(tile.label)
                            .font(.app(.caption2, weight: .medium))
                            .foregroundStyle(CastleStyle.ink2)
                            .lineLimit(2, reservesSpace: true)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("trophy-hall.record")
            }
        }
    }
}
