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
        // Only games played in the app against a rival, from the start: not friends' games, not
        // imported ones, not practice from a set-up position.
        let own = games.filter { $0.level != nil && !$0.isImported && !$0.isPractice }.sorted { $0.date < $1.date }
        let won = own.filter { $0.result == .win }
        rivals = MatchController.Level.allCases.map { level in
            let first = won.first { $0.level == level.rawValue && $0.countsAsBeatingRival }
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
        // Every row says "Beat …", so a win with the coach's moves doesn't hang here.
        bestWins = won.filter(\.countsAsBeatingRival)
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
    /// The victory scene being watched again.
    @State private var replaying: MatchController.Level?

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
                scenes(records)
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
            Text(beaten == 0 ? "Beat the Apprentice to carve your first bust."
                 : beaten == records.rivals.count ? "All six rivals beaten. The hall is full."
                 : "\(beaten) of \(records.rivals.count) rivals beaten · swipe to walk the hall")
                .font(.app(.footnote, weight: .semibold))
                .foregroundStyle(beaten == 0 ? CastleStyle.ink2 : CastleStyle.gold)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: Victory scenes, to watch again

    /// Each beaten rival's victory scene, played once after the first win and kept here.
    @ViewBuilder
    private func scenes(_ records: TrophyHallRecords) -> some View {
        let beaten = records.rivals.filter(\.beaten).map(\.level)
        if !beaten.isEmpty {
            CastleSectionTitle(text: "Victory scenes")
            CastleCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(beaten.enumerated()), id: \.element) { index, level in
                        Button {
                            replaying = level
                        } label: {
                            sceneRow(level)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Plays the scene after this rival fell")
                        if index < beaten.count - 1 {
                            Rectangle().fill(CastleStyle.edge).frame(height: 0.5).padding(.leading, 60)
                        }
                    }
                }
            }
            .fullScreenCover(item: $replaying) { level in
                VictorySceneView(beaten: level) { replaying = nil }
            }
        }
    }

    private func sceneRow(_ level: MatchController.Level) -> some View {
        HStack(spacing: 12) {
            RivalCoin(rival: level.rival, size: 34)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(VictoryStory.after(level).next.map { "The road to \($0.rival.name.midSentence)" } ?? "The throne")
                    .font(.app(.body, weight: .semibold))
                    .foregroundStyle(CastleStyle.ink)
                    .lineLimit(1)
                Text("After \(level.rival.name.midSentence) fell")
                    .font(.app(.caption))
                    .foregroundStyle(CastleStyle.ink2)
            }
            Spacer(minLength: 8)
            Image(systemName: "play.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(CastleStyle.gold)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: Best wins

    @ViewBuilder
    private func bestWins(_ records: TrophyHallRecords) -> some View {
        if records.bestWins.isEmpty {
            VStack(spacing: 14) {
                HStack(spacing: 0) {
                    ForEach(1...3, id: \.self) { place in
                        EmptyFrame(place: place)
                            .frame(maxWidth: 104)
                            .frame(maxWidth: .infinity)
                    }
                }
                Text("Your three best wins will hang here.")
                    .font(.app(.subheadline, weight: .medium))
                    .foregroundStyle(CastleStyle.ink2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 2)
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
                Text("Beat \(win.opponent.midSentence)")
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
            RecordTile(symbol: "crown", value: "\(records.wins)", label: records.wins == 1 ? "Win" : "Wins"),
            RecordTile(symbol: "flame", value: "\(records.longestRun)", label: "Wins in a row"),
            RecordTile(symbol: "scope", value: records.bestAccuracy.map { "\($0)%" } ?? "–", label: "Best accuracy"),
            // Before the first puzzle the rating is only where everyone starts, not a record.
            RecordTile(symbol: "puzzlepiece",
                       value: (puzzles?.progress.played ?? 0) == 0 ? "–" : "\(puzzles?.progress.highestRating ?? 0)",
                       label: "Best puzzle rating"),
            RecordTile(symbol: "flag.checkered", value: "\(endgames.records.count)", label: "Endgames learned"),
            RecordTile(symbol: "lock.open", value: "\(DungeonCells.escapedCount())", label: "Dungeon escapes"),
        ]
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10),
                                   GridItem(.flexible())], spacing: 10) {
            ForEach(tiles, id: \.label) { tile in
                // Every card the same height: the label always keeps room for two lines, so a
                // one-line label ("Wins") sits in a card as tall as a two-line one (Alex, 2026-11-27).
                CastleCard(padding: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Image(systemName: tile.symbol)
                            .font(.system(size: 16, weight: .light))
                            .foregroundStyle(CastleStyle.gold)
                            // Glyphs are not all one height (a crown is shorter than a flame).
                            .frame(height: 20, alignment: .leading)
                        Text(tile.value)
                            .font(.app(.title3, weight: .semibold).monospacedDigit())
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
        // Three tiles across leave about 83 pt for "Endgames learned": past the first
        // accessibility size a word is wider than its tile and breaks in the middle.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// A gold frame on its string with nothing in it yet but a faint board and its place (I, II or
/// III): where a best win will hang (Alex's pick A, 2026-12-22; it was a grey line in a box).
struct EmptyFrame: View {
    let place: Int

    /// Drawn 100 wide, then scaled to the room it gets.
    private static let drawing = CGSize(width: 100, height: 110)
    private static let gilt = Gradient(stops: [
        .init(color: Color(hex: 0xF6DEA3), location: 0),
        .init(color: Color(hex: 0x9C6B2C), location: 0.45),
        .init(color: Color(hex: 0xE0BC73), location: 1),
    ])

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / Self.drawing.width, y: size.height / Self.drawing.height)
            Self.paint(&context, place: place)
        }
        .aspectRatio(Self.drawing.width / Self.drawing.height, contentMode: .fit)
        .shadow(color: .black.opacity(0.5), radius: 8, y: 6)
        .accessibilityHidden(true)
    }

    private static func paint(_ context: inout GraphicsContext, place: Int) {
        var string = Path()
        string.move(to: CGPoint(x: 23, y: 17))
        string.addLine(to: CGPoint(x: 50, y: 3))
        string.addLine(to: CGPoint(x: 77, y: 17))
        context.stroke(string, with: .color(Color(hex: 0x8A6A35)), lineWidth: 1)
        context.fill(Path(ellipseIn: CGRect(x: 47.6, y: 0.6, width: 4.8, height: 4.8)), with: .color(CastleStyle.gold))

        let frame = CGRect(x: 3, y: 16, width: 94, height: 92)
        context.fill(Path(roundedRect: frame, cornerRadius: 4),
                     with: .linearGradient(gilt, startPoint: frame.origin, endPoint: CGPoint(x: frame.maxX, y: frame.maxY)))
        let inside = frame.insetBy(dx: 5.5, dy: 5.5)
        let cloth = Path(roundedRect: inside, cornerRadius: 2)
        let glow = Gradient(colors: [Color(hex: 0x3A2C1A), Color(hex: 0x14100C)])
        context.fill(cloth, with: .radialGradient(glow, center: CGPoint(x: inside.midX, y: inside.minY + inside.height * 0.2),
                                                  startRadius: 0, endRadius: inside.height * 0.9))
        // A faint board of four by four, waiting for its game.
        for square in 0..<16 where (square % 4 + square / 4).isMultiple(of: 2) {
            let corner = CGPoint(x: 18 + CGFloat(square % 4) * 16, y: 30 + CGFloat(square / 4) * 16)
            context.fill(Path(CGRect(origin: corner, size: CGSize(width: 16, height: 16))),
                         with: .color(CastleStyle.gold.opacity(0.08)))
        }
        // The frame's inner lip.
        context.stroke(cloth, with: .color(.black.opacity(0.6)), lineWidth: 1)
        let numeral = Text(DungeonDoor.roman(place))
            .font(.custom(CastleStyle.titleFont, fixedSize: 25))
            .foregroundColor(CastleStyle.gold.opacity(0.66))
        context.draw(numeral, at: CGPoint(x: inside.midX, y: inside.midY), anchor: .center)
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

    init(rivals: [TrophyHallRecords.RivalTrophy]) {
        self.rivals = rivals
        let initial = rivals.last { $0.beaten }?.id ?? rivals.first?.id ?? 0
        _focus = State(initialValue: initial)
    }

    /// How tall the whole hall stands, arch and stone.
    static let height: CGFloat = 372
    /// How much of the next arch shows at each side.
    static let peek: CGFloat = 36
    /// The stone stand under each bust, and the most its carved name may take.
    static let standWidth: CGFloat = 214
    static let nameSize: CGFloat = 19

    private var front: Int {
        rivals.last { $0.beaten }?.id ?? rivals.first?.id ?? 0
    }

    var body: some View {
        VStack(spacing: 12) {
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(rivals) { entry in
                        arch(entry)
                            .containerRelativeFrame(.horizontal)
                            .id(entry.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $focus)
            .safeAreaPadding(.horizontal, Self.peek + 12)
            .scrollIndicators(.hidden)
            .frame(height: Self.height)
            .onAppear {
                if focus == nil { focus = front }
            }
            .task {
                let target = front
                guard target != rivals.first?.id else { return }
                await Task.yield()
                focus = target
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
            let vitrine = RoundedRectangle(cornerRadius: 28, style: .continuous)
            ZStack(alignment: .bottom) {
                // Volumetric cylindrical Liquid Glass exhibition vitrine with overhead light halo.
                vitrine
                    .fill(LinearGradient(
                        colors: [Color.white.opacity(0.075), Color(hex: 0x0E0F13).opacity(0.86), Color(hex: 0x08090C).opacity(0.95)],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .overlay(alignment: .top) {
                        // Overhead volumetric golden spotlight cone & glowing light halo ring.
                        ZStack(alignment: .top) {
                            LinearGradient(
                                colors: [
                                    CastleStyle.gold.opacity(entry.beaten ? 0.30 : 0.18),
                                    CastleStyle.gold.opacity(entry.beaten ? 0.09 : 0.05),
                                    .clear,
                                ],
                                startPoint: .top, endPoint: .bottom
                            )
                            .frame(height: geo.size.height * 0.65)
                            Ellipse()
                                .strokeBorder(CastleStyle.gold.opacity(entry.beaten ? 0.85 : 0.58), lineWidth: 2.2)
                                .frame(width: width * 0.52, height: 14)
                                .blur(radius: 3)
                                .padding(.top, 16)
                            Ellipse()
                                .strokeBorder(Color(hex: 0xFFF2CC).opacity(entry.beaten ? 0.7 : 0.45), lineWidth: 1)
                                .frame(width: width * 0.50, height: 12)
                                .padding(.top, 17)
                        }
                        .clipShape(vitrine)
                    }
                    // Cylindrical side specular glass reflections on left and right rims.
                    .overlay {
                        HStack(spacing: 0) {
                            LinearGradient(colors: [Color.white.opacity(0.16), .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: 16)
                            Spacer(minLength: 0)
                            LinearGradient(colors: [.clear, Color.white.opacity(0.12)], startPoint: .leading, endPoint: .trailing)
                                .frame(width: 14)
                        }
                        .clipShape(vitrine)
                    }
                    .overlay {
                        vitrine.strokeBorder(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.white.opacity(0.32), location: 0),
                                    .init(color: Color.white.opacity(0.09), location: 0.45),
                                    .init(color: Color.white.opacity(0.22), location: 1),
                                ],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.9
                        )
                    }
                    .shadow(color: Color.black.opacity(0.55), radius: 22, y: 12)

                VStack(spacing: 6) {
                    Spacer(minLength: 18)
                    Image(rival.bustName)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(height: geo.size.height * 0.61, alignment: .bottom)
                        // Unbeaten busts stay sculpted and clearly legible in veiled dark basalt
                        // under the vitrine's overhead spotlight rather than crushed flat black.
                        .saturation(entry.beaten ? 1 : 0.22)
                        .contrast(entry.beaten ? 1.04 : 1.16)
                        .brightness(entry.beaten ? 0.02 : -0.24)
                        .shadow(color: CastleStyle.gold.opacity(entry.beaten ? 0.22 : 0.12), radius: 14, y: -4)
                        .shadow(color: .black.opacity(0.65), radius: 14, y: 10)
                    stand(entry, rival: rival)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                content
                    .scaleEffect(phase.isIdentity ? 1 : 0.88)
                    .opacity(phase.isIdentity ? 1 : 0.55)
                    .blur(radius: phase.isIdentity ? 0 : 2.2)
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
        let plinth = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(spacing: 4) {
            Text(rival.name)
                .textCase(.uppercase)
                .font(.custom(CastleStyle.titleFont, fixedSize: Self.nameSize - 1))
                .tracking(1.8)
                .foregroundStyle(CastleStyle.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(entry.beaten ? Self.carving(entry) : "Unclaimed · Defeat to unveil")
                .font(.app(.caption2, weight: .semibold))
                .foregroundStyle(entry.beaten ? CastleStyle.gold : CastleStyle.gold.opacity(0.84))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity)
        .frame(height: 66)
        .background {
            plinth
                .fill(LinearGradient(
                    colors: [Color.white.opacity(0.11), Color.white.opacity(0.045)],
                    startPoint: .top, endPoint: .bottom
                ))
                .overlay {
                    plinth.strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.24), Color.white.opacity(0.06)],
                                       startPoint: .top, endPoint: .bottom),
                        lineWidth: 0.75
                    )
                }
        }
    }
}
