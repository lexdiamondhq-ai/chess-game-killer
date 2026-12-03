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
        /// The first win over this rival kept in Your games, carved under its bust.
        var firstWin: Date? = nil
        var firstWinMoves: Int? = nil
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
        // Only games played in the app against a rival: not friends' games, not imported ones.
        let own = games.filter { $0.level != nil && !$0.isImported }.sorted { $0.date < $1.date }
        let won = own.filter { $0.result == .win }
        rivals = MatchController.Level.allCases.map { level in
            let first = won.first { $0.level == level.rawValue }
            return RivalTrophy(level: level, beaten: ladder.beaten(level.rival),
                               firstWin: first?.date, firstWinMoves: first?.moveCount)
        }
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

/// The Trophy Hall (Alex's pick, 2026-11-14): every rival as a stone bust in a hall you swipe
/// through (Alex's pick B1, 2026-11-30), the best wins, and the records.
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
                Text("Every rival you beat is carved in stone here.")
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
        return VStack(spacing: 10) {
            BustHall(rivals: records.rivals)
            Text(beaten == 0 ? "Beat the Cub to carve your first bust."
                 : beaten == records.rivals.count ? "All five rivals beaten. The hall is full."
                 : "\(beaten) of \(records.rivals.count) rivals beaten · swipe to walk the hall")
                .font(.app(.footnote, weight: .semibold))
                .foregroundStyle(beaten == 0 ? CastleStyle.ink2 : CastleStyle.gold)
                .multilineTextAlignment(.center)
        }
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

/// The rivals as carved stone busts, one at a time in a lit archway, with their names cut into
/// the stand and the day they were first beaten (Alex's pick B1, 2026-11-30). Swipe left or
/// right to walk the hall; the next rival's bust peeks in at each side. A rival not yet beaten
/// is a dark shape waiting in its arch.
struct BustHall: View {
    let rivals: [TrophyHallRecords.RivalTrophy]

    /// The rival in front: the strongest one beaten, or the Cub before any.
    @State private var focus: Int?

    /// How tall the whole hall stands, arch and stone.
    static let height: CGFloat = 372
    /// How much of the next arch shows at each side.
    static let peek: CGFloat = 46
    /// The stone stand under each bust, and the most its carved name may take.
    static let standWidth: CGFloat = 214
    static let nameSize: CGFloat = 19

    private var front: Int {
        rivals.last { $0.beaten }?.id ?? rivals.first?.id ?? 0
    }

    var body: some View {
        VStack(spacing: 12) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(rivals) { entry in
                            arch(entry)
                                .containerRelativeFrame(.horizontal) { width, _ in width - Self.peek * 2 - 20 }
                                .id(entry.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $focus)
                .safeAreaPadding(.horizontal, Self.peek + 10)
                .scrollIndicators(.hidden)
                .frame(height: Self.height)
                .onAppear {
                    guard focus == nil else { return }
                    let target = front
                    focus = target
                    proxy.scrollTo(target, anchor: .center)
                    DispatchQueue.main.async {
                        focus = target
                        proxy.scrollTo(target, anchor: .center)
                    }
                }
            }
            dots
        }
    }

    private var dots: some View {
        HStack(spacing: 7) {
            ForEach(rivals) { entry in
                Capsule()
                    .fill((focus ?? front) == entry.id ? CastleStyle.gold : Color.white.opacity(0.28))
                    .frame(width: (focus ?? front) == entry.id ? 20 : 7, height: 7)
            }
        }
        .animation(.snappy(duration: 0.25), value: focus)
        .accessibilityHidden(true)
    }

    private func arch(_ entry: TrophyHallRecords.RivalTrophy) -> some View {
        let rival = entry.level.rival
        return GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .bottom) {
                // The archway: dark stone, warm light falling from above, a thin gold edge.
                UnevenRoundedRectangle(topLeadingRadius: width / 2, bottomLeadingRadius: 6,
                                       bottomTrailingRadius: 6, topTrailingRadius: width / 2, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.14, green: 0.10, blue: 0.07), Color(red: 0.06, green: 0.045, blue: 0.035)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay {
                        UnevenRoundedRectangle(topLeadingRadius: width / 2, bottomLeadingRadius: 6,
                                               bottomTrailingRadius: 6, topTrailingRadius: width / 2, style: .continuous)
                            .fill(RadialGradient(colors: [Color(red: 1, green: 0.76, blue: 0.43).opacity(entry.beaten ? 0.32 : 0.07), .clear],
                                                 center: UnitPoint(x: 0.5, y: 0.22), startRadius: 0, endRadius: width * 0.75))
                    }
                    .overlay {
                        UnevenRoundedRectangle(topLeadingRadius: width / 2, bottomLeadingRadius: 6,
                                               bottomTrailingRadius: 6, topTrailingRadius: width / 2, style: .continuous)
                            .strokeBorder(CastleStyle.gold.opacity(0.22), lineWidth: 1)
                    }
                VStack(spacing: 0) {
                    Image(rival.bustName)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(height: geo.size.height * 0.62, alignment: .bottom)
                        // Not beaten yet: a dark shape waiting in the arch.
                        .saturation(entry.beaten ? 1 : 0)
                        .brightness(entry.beaten ? 0 : -0.72)
                        .shadow(color: .black.opacity(0.6), radius: 12, y: 10)
                    stand(entry, rival: rival)
                }
                .padding(.bottom, 14)
            }
            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                content
                    .scaleEffect(phase.isIdentity ? 1 : 0.88)
                    .opacity(phase.isIdentity ? 1 : 0.55)
            }
        }
        // VoiceOver and the layout test read a still frame laid over the arch, so the scroll's
        // shrinking of the side arches never makes them look smaller (it did: 348 against 372).
        .accessibilityHidden(true)
        .overlay {
            Rectangle()
                .fill(.clear)
                .allowsHitTesting(false)
                .accessibilityElement()
                .accessibilityIdentifier("trophy-hall.rival")
                .accessibilityLabel(rival.name)
                .accessibilityValue(Self.carving(entry))
        }
    }

    /// What is cut into the stand under the name.
    static func carving(_ entry: TrophyHallRecords.RivalTrophy) -> String {
        guard entry.beaten else { return "Not beaten yet" }
        guard let date = entry.firstWin else { return "Beaten" }
        let day = date.formatted(.dateTime.month(.abbreviated).day())
        guard let moves = entry.firstWinMoves, moves > 0 else { return "Beaten \(day)" }
        return "Beaten \(day) · \(SavedGame.movesLabel(moves))"
    }

    private func stand(_ entry: TrophyHallRecords.RivalTrophy, rival: Rival) -> some View {
        VStack(spacing: 4) {
            Text(rival.shortName)
                .textCase(.uppercase)
                .font(.custom(CastleStyle.titleFont, fixedSize: Self.nameSize))
                .tracking(2.2)
                .foregroundStyle(Color(red: 0.16, green: 0.14, blue: 0.11))
                .shadow(color: .white.opacity(0.35), radius: 0, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(Self.carving(entry))
                .font(.app(.caption2, weight: .semibold))
                .foregroundStyle(Color(red: 0.15, green: 0.13, blue: 0.10))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .padding(.horizontal, 12)
        .frame(width: Self.standWidth, height: 70)
        .background {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.56, green: 0.53, blue: 0.48), Color(red: 0.43, green: 0.40, blue: 0.36),
                                              Color(red: 0.30, green: 0.28, blue: 0.25)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.25)).frame(height: 1.5) }
                .shadow(color: .black.opacity(0.6), radius: 14, y: 12)
        }
        .brightness(entry.beaten ? 0 : -0.3)
    }
}
