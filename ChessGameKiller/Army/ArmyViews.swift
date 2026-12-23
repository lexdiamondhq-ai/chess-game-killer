import ChessKit
import SwiftUI

extension ArmyStore {
    /// The army slot of a piece on the board, when it is one of the player's
    /// pieces in a game that counts (against the computer, from the usual start).
    func slot(of placed: PlacedPiece, in match: MatchController) -> ArmySlot? {
        guard
            match.setup.opponent == .computer,
            placed.piece.color == match.setup.playerColor,
            let start = match.game.ledger?.origin(of: placed.square)
        else { return nil }
        return ArmySlot(start: start, color: placed.piece.color)
    }

    /// The army name of the piece a verdict is about, in a game that counts.
    func pieceName(for review: MoveReview, in match: MatchController) -> String? {
        guard match.setup.opponent == .computer, match.game.ledger != nil else { return nil }
        return name(ofPieceFrom: review.origin, color: match.setup.playerColor)
    }
}

extension ArmyRank {
    static let gold = Color(hex: 0xFFD27A)

    /// The rank's color: the piece's side, in a shade that reads as text, or gold for a Legend.
    func color(for piece: Piece, theme: BoardTheme) -> Color {
        self == .legend ? Self.gold : theme.ink(for: piece.color)
    }

    /// The same, as text on a page around the board: on the home's light page the side's
    /// pale ivory would be lost, so it takes the page's ink and the gold the page's metal.
    func pageColor(for piece: Piece, theme: BoardTheme) -> Color {
        guard let tone = theme.screenTone, tone.scheme != .dark else { return color(for: piece, theme: theme) }
        return self == .legend ? theme.trainingAccent : (piece.color == .white ? tone.ink2 : tone.ink)
    }

    /// The gold of a page around the board: the home's metal on its light page.
    static func pageGold(_ theme: BoardTheme) -> Color {
        guard let tone = theme.screenTone, tone.scheme != .dark else { return gold }
        return theme.trainingAccent
    }
}

// MARK: How a veteran piece looks

/// Draws a piece's rank on it. Nothing glows (Alex picked no glow anywhere): an Elite or
/// Legend piece wears a battle scar off the board, and a Legend's gold shows in its name.
/// On the board a piece stays plain, so nothing marks a piece you play with.
struct VeteranAura: ViewModifier {
    let rank: ArmyRank
    let piece: Piece
    let theme: BoardTheme
    let size: CGFloat
    var onBoard = true

    func body(content: Content) -> some View {
        content
            .overlay {
                if rank >= .elite, !onBoard {
                    ScarMark(size: size, raised: false)
                        .mask { content }
                        .allowsHitTesting(false)
                }
            }
    }
}

/// A healed cut across the piece: one bright slash with three stitches.
/// It is masked to the piece, so it only shows where the piece is.
private struct ScarMark: View {
    let size: CGFloat
    /// 3D pieces rise above their square, so the scar sits higher.
    let raised: Bool

    var body: some View {
        Canvas { context, canvas in
            let s = canvas.width
            let top = raised ? 0.04 : 0.3
            let from = CGPoint(x: s * 0.37, y: s * top)
            let to = CGPoint(x: s * 0.62, y: s * (top + 0.24))
            var cut = Path()
            cut.move(to: from)
            cut.addLine(to: to)

            var stitches = Path()
            let dx = to.x - from.x, dy = to.y - from.y
            let length = (dx * dx + dy * dy).squareRoot()
            guard length > 0 else { return }
            let normal = CGPoint(x: -dy / length * s * 0.05, y: dx / length * s * 0.05)
            for t in [0.25, 0.5, 0.75] {
                let p = CGPoint(x: from.x + dx * t, y: from.y + dy * t)
                stitches.move(to: CGPoint(x: p.x - normal.x, y: p.y - normal.y))
                stitches.addLine(to: CGPoint(x: p.x + normal.x, y: p.y + normal.y))
            }

            let line = max(1, s * 0.03)
            let shade = StrokeStyle(lineWidth: line * 1.8, lineCap: .round)
            let light = StrokeStyle(lineWidth: line, lineCap: .round)
            context.stroke(cut, with: .color(.black.opacity(0.55)), style: shade)
            context.stroke(stitches, with: .color(.black.opacity(0.45)), style: StrokeStyle(lineWidth: line * 1.4, lineCap: .round))
            context.stroke(cut, with: .color(.white.opacity(0.92)), style: light)
            context.stroke(stitches, with: .color(.white.opacity(0.8)), style: StrokeStyle(lineWidth: line * 0.7, lineCap: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: A piece beside its name

/// A piece in a row of words. Only a king fills its picture, so at the row's own height a pawn was
/// twelve points tall and the marks the row is about could not be seen. It is drawn bigger than
/// the room it takes, and its foot keeps level with the words.
private struct ArmyRowPiece: View {
    let piece: Piece
    let rank: ArmyRank
    let theme: BoardTheme
    var heirloom: Heirloom?
    let size: CGFloat
    let room: CGSize

    var body: some View {
        // A flat piece fills its picture already.
        let drawn = theme.spritePieces ? size : room.height
        PieceImage(piece: piece, theme: theme, size: drawn, heirloom: heirloom)
            .modifier(VeteranAura(rank: rank, piece: piece, theme: theme, size: drawn, onBoard: false))
            .offset(y: (room.height - drawn) * 0.3)
            .frame(width: room.width, height: room.height)
    }
}

// MARK: After a game

/// A banner at the top of the game screen when a piece earns a name, a scar or gold.
struct ArmyNewsBanner: View {
    let news: ArmyNews
    let color: Piece.Color
    let theme: BoardTheme
    /// Opens the army. Nil: a row to read, as in the end-of-game summary.
    let open: (() -> Void)?
    /// Asks for a new name, on the summary's row for a piece that has just earned one (Alex's
    /// pick, 2026-11-28: "you can rename it right there"). Nil: no pencil.
    var rename: (() -> Void)? = nil

    var body: some View {
        if let open {
            Button(action: open) { row(opens: true) }
                .buttonStyle(.plain)
                .accessibilityHint("Opens your army")
        } else if let rename {
            // The whole row is the button, so the pencil is easy to hit: the card's glass
            // takes no touch of its own.
            Button(action: rename) {
                row(opens: false, renames: true)
                    .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(news.headline). Rename it")
            .accessibilityHint("Asks for a new name")
        } else {
            row(opens: false)
                .accessibilityElement(children: .combine)
        }
    }

    private func row(opens: Bool, renames: Bool = false) -> some View {
        let piece = Piece(news.slot.kind, color: color, square: .a1)
        // This banner is drawn only on the game screen, which is always dark: the board's colors.
        let tint = news.rank.color(for: piece, theme: theme)
        return HStack(spacing: 12) {
                ArmyRowPiece(piece: piece, rank: news.rank, theme: theme, size: 54,
                             room: CGSize(width: 42, height: 38))
                VStack(alignment: .leading, spacing: 2) {
                    Text(news.label)
                        .font(.app(.caption2, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(tint)
                    Text(news.headline)
                        .font(.app(.subheadline, weight: .semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    if let rule = news.rule ?? (renames ? "Keep it, or tap to rename it." : nil) {
                        Text(rule)
                            .font(.app(.caption))
                            .foregroundStyle(.quiet)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                if opens {
                    Image(systemName: "chevron.right")
                        .font(.app(.footnote, weight: .bold))
                        .foregroundStyle(.secondary)
                } else if renames {
                    // The army page's own pencil.
                    Image(systemName: "pencil.circle.fill")
                        .font(.app(.title3))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .trainingCard(theme, tint: tint, cornerRadius: 18)
    }
}

/// After a game: the piece that did the most, in the coach's end-of-game panel. One quiet card:
/// what it did, the XP it earned and its rank (Alex picked "keep it, tidy it", 2026-12-09).
struct PieceOfTheMatchCard: View {
    let hero: MatchHero
    let color: Piece.Color
    let theme: BoardTheme
    @Environment(ArmyStore.self) private var store

    var body: some View {
        let record = store.record(for: hero.slot)
        let piece = Piece(hero.slot.kind, color: color, square: .a1)
        // This card is drawn only on the game screen, which is always dark: the board's colors.
        let tint = record.rank == .recruit ? ArmyRank.gold : record.rank.color(for: piece, theme: theme)
        HStack(spacing: 12) {
            ArmyRowPiece(piece: piece, rank: max(record.rank, .veteran), theme: theme,
                         heirloom: store.heirloom(for: hero.slot), size: 62, room: CGSize(width: 44, height: 44))
            VStack(alignment: .leading, spacing: 2) {
                Text("PIECE OF THE MATCH")
                    .font(.app(.caption2, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(tint)
                Text(hero.line)
                    .font(.app(.subheadline, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text("+\(hero.xp) XP · \(record.rank.title)")
                    .font(.app(.caption).monospacedDigit())
                    .foregroundStyle(.quiet)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .trainingCard(theme, tint: tint, cornerRadius: 16)
        .accessibilityElement(children: .combine)
    }
}

/// After a game: the army's other news, as one quiet line under its one card. A tap opens the army.
struct ArmyMoreRow: View {
    let count: Int
    let theme: BoardTheme
    /// Opens the army. Nil: a line to read.
    let open: (() -> Void)?

    static func words(_ count: Int) -> String {
        "+ \(count) more in Your army"
    }

    var body: some View {
        Button {
            open?()
        } label: {
            HStack(spacing: 6) {
                Text(Self.words(count))
                    .font(.app(.footnote, weight: .medium))
                Spacer(minLength: 0)
                if open != nil {
                    Image(systemName: "chevron.right")
                        .font(.app(.caption2, weight: .bold))
                }
            }
            .foregroundStyle(.quiet)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(.white.opacity(0.14), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(open == nil)
        .accessibilityHint(open == nil ? "" : "Opens your army")
    }
}

// MARK: The Army screen

/// Your sixteen pieces, each with its own name, rank and record.
struct ArmyView: View {
    let theme: BoardTheme
    /// The side the player usually takes, so the pieces look like theirs.
    let color: Piece.Color
    /// The rival up next, for a quest that only needs a win.
    var nextRival: MatchController.Level = .club
    /// Plays the quest's rival, when the army was opened from Home. Nil (opened over a game):
    /// the quest's words show with no button.
    var play: ((MatchController.Level) -> Void)?
    @Environment(ArmyStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var selected: ArmySlot?
    @State private var confirmingReset = false
    @State private var explaining = false
    /// The piece whose name shows on the plate under the board: the most decorated until one is tapped.
    @State private var focused: ArmySlot?

    private static let backRank: [ArmySlot] = [
        .queensRook, .queensKnight, .queensBishop, .queen, .king, .kingsBishop, .kingsKnight, .kingsRook,
    ]
    private static let pawns: [ArmySlot] = [.aPawn, .bPawn, .cPawn, .dPawn, .ePawn, .fPawn, .gPawn, .hPawn]

    /// How a piece earns experience, one line each.
    private static let xpRules = [
        "1 per game, 3 per win, 2 more if the piece is still standing.",
        "2 per pawn's worth taken, 10 per promotion, 20 per checkmate.",
        "Stronger rivals are worth more, up to 3× against the Ashen King.",
        "Games with Undo, a played hint, talking it through or Analyze earn half.",
        "Quitting a game counts as a loss: Resign, or a new game started over it. Stepping away does not.",
        "Piece of the Match earns 5 more; revenge on a rival that keeps taking a piece earns 15.",
        "On the line: a named piece staked in New Game earns double on a win; on a loss the rival holds it, earning nothing, until you beat that rival.",
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // The bar's room. The bar itself is laid over the page, so its soft shadow falls
                // on the veil too.
                Color.clear.frame(height: Self.barHeight)
                ScrollView {
                    // Each block rises into place in turn, as on the board home's sheet.
                    VStack(spacing: 18) {
                        header
                            .homeRise(0)
                        if let quest = ArmyQuest.of(store, next: nextRival) {
                            questCard(quest)
                                .homeRise(0)
                        }
                        formation
                            .homeRise(1)
                        if !decorated.isEmpty {
                            honorRoll
                                .homeRise(2)
                        }
                        ranksCard
                            .homeRise(3)
                        Text("Games against the computer from the usual starting position count.")
                            .font(.app(.footnote))
                            .foregroundStyle(.quiet)
                            .multilineTextAlignment(.center)
                            .homeRise(4)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
            .overlay { HeaderVeil(header: Self.barHeight) { TrainingBackdrop(theme: theme) } }
            .overlay(alignment: .top) { armyBar.accessibilitySortPriority(1) }
            .background { TrainingBackdrop(theme: theme) }
            // The page draws its own bar, so nothing of the old system bar shows while the
            // knight's veil lifts (Alex, 2026-12-14).
            .toolbar(.hidden, for: .navigationBar)
            .confirmationDialog("Retire the whole army?", isPresented: $confirmingReset, titleVisibility: .visible) {
                Button("Erase every piece's record", role: .destructive) { store.reset() }
            } message: {
                Text("Names, scars and records will be erased. Training isn't affected.")
            }
            .sheet(item: $selected) { slot in
                PieceDetailView(slot: slot, color: color, theme: theme, play: play)
                    .environment(store)
                    .presentationDetents([.medium, .large])
            }
            .fullScreenCover(isPresented: $explaining) {
                ArmyFilmView { explaining = false }
            }
            // The first time the army opens, before any game has shown what it is.
            .task {
                guard ArmyExplainer.shouldShow() else { return }
                try? await Task.sleep(for: .seconds(0.6))
                explaining = true
            }
        }
        .tint(theme.trainingAccent)
        .screenScheme(theme)
    }

    /// The page's own top bar, as in the castle rooms: a round close button, the name in Cinzel,
    /// and a round button for the army's settings, on one glass capsule.
    private var armyBar: some View {
        ZStack {
            Text("YOUR ARMY")
                .font(.custom("Cinzel-Bold", size: 17, relativeTo: .headline))
                .tracking(2.4)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 52)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                Button { dismiss() } label: {
                    barCircle(Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Done")
                Spacer(minLength: 0)
                Menu {
                    Button {
                        explaining = true
                    } label: {
                        Label("How the army works", systemImage: "questionmark.circle")
                    }
                    Button(role: .destructive) {
                        confirmingReset = true
                    } label: {
                        Label("Retire the whole army", systemImage: "arrow.counterclockwise")
                    }
                } label: {
                    barCircle(Image(systemName: "ellipsis").font(.system(size: 15, weight: .bold)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Army settings")
            }
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 6)
        .frame(height: 52)
        .glassPane(Capsule(style: .continuous))
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    /// The bar with its margins, as tall as they add up to above.
    private static let barHeight: CGFloat = 6 + 52 + 4

    private func barCircle(_ glyph: some View) -> some View {
        glyph
            .frame(width: 36, height: 36)
            .background(Circle().fill(Color.primary.opacity(0.07)))
            .overlay { Circle().strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.75) }
            .frame(width: 44, height: 44)
            .contentShape(Circle())
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text("Every piece remembers.")
                .font(.display(.title3, weight: .semibold))
                .multilineTextAlignment(.center)
            Text("Win with them and they earn a name, then a battle scar, then a gold name.")
                .font(.app(.subheadline))
                .foregroundStyle(Color.quietInk)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 4)
    }

    /// The army's job today, in words. Home's slim Your army strip shows only its button (Alex's
    /// pick B, 2026-11-12), so the sentence lives here, and under it the same button, so the
    /// quest can be played from where it is read (inspection, 2026-11-14).
    private func questCard(_ quest: ArmyQuest) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("TODAY'S QUEST")
                    .eyebrow()
                    .foregroundStyle(theme.trainingAccent)
                Text(quest.line(store))
                    .font(.app(.subheadline))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let play {
                let rival: MatchController.Level = quest.rival
                Button {
                    play(rival)
                } label: {
                    Label(quest.button(store), systemImage: "arrow.right")
                        .labelStyle(.titleAndIcon)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(TrainingButtonStyle(theme: theme))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .trainingCard(theme)
    }

    /// The army as it lines up for a game, on a strip of the Noir board: the pawns in front, the
    /// back rank behind, the app's own marble and cut-out pieces in the dark frame with its fine
    /// champagne line (Alex, 2026-12-14: no names in tall boxes; "make it look more like the rest
    /// of the app", picked Noir marble, always Noir). A tapped piece shines gold and its name,
    /// rank and wins show on the gold plate under the board; the plate opens its story.
    private var formation: some View {
        let shown = focused ?? decorated.first ?? .king
        return VStack(spacing: 14) {
            ArmyNoirBoard(rows: [Self.pawns, Self.backRank], color: color, focused: shown) { slot in
                if slot == shown { selected = slot } else { focused = slot }
            }
            nameplate(shown)
            Text("Tap any piece to meet it")
                .font(.custom("CormorantGaramond-MediumItalic", size: 16, relativeTo: .footnote))
                .foregroundStyle(Color.quietInk)
        }
        .padding(16)
        .trainingCard(theme)
        .sensoryFeedback(.selection, trigger: focused)
    }

    /// The tapped piece's gold plate: its name in carved capitals, its rank, place and wins.
    private func nameplate(_ slot: ArmySlot) -> some View {
        let record = store.record(for: slot)
        let piece = Piece(slot.kind, color: color, square: .a1)
        let gold = ArmyRank.pageGold(theme)
        let captor = store.captor(of: slot)
        var line = "\(record.rank.title) · \(slot.title) · \(record.wins == 1 ? "1 win" : "\(record.wins) wins")"
        if let captor { line += " · held by \(captor.rival.name.midSentence)" }
        return Button { selected = slot } label: {
            HStack(spacing: 12) {
                ArmyNoirBoard.cutout(piece, size: 44, heirloom: store.heirloom(for: slot))
                    .modifier(VeteranAura(rank: record.rank, piece: piece, theme: theme, size: 44, onBoard: false))
                VStack(alignment: .leading, spacing: 3) {
                    Text((record.name ?? slot.title).uppercased())
                        .font(.custom(HomeAuroraArmy.nameFont, size: 19, relativeTo: .headline))
                        .tracking(1)
                        .foregroundStyle(gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(line)
                        .font(.app(.footnote))
                        .foregroundStyle(Color.quietInk)
                        .fixedSize(horizontal: false, vertical: true)
                    RankPips(rank: record.rank, color: gold)
                        .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(gold)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .background(LinearGradient(colors: [gold.opacity(0.16), gold.opacity(0.04)],
                                       startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(gold.opacity(0.45), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .animation(.snappy(duration: 0.25), value: slot)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(record.name ?? slot.title), \(line)")
            .accessibilityHint("Opens this piece's story")
            .accessibilityIdentifier("armyNameplate")
        }
        .buttonStyle(.plain)
    }

    /// The pieces with the most experience.
    private var decorated: [ArmySlot] {
        ArmySlot.allCases
            .filter { store.record(for: $0).xp > 0 }
            .sorted { store.record(for: $0).xp > store.record(for: $1).xp }
            .prefix(5)
            .map { $0 }
    }

    private var honorRoll: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Most decorated")
                .font(.display(.title3, weight: .semibold))
            ForEach(decorated) { slot in
                Button { selected = slot } label: { honorRow(slot) }
                    .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .trainingCard(theme)
    }

    private func honorRow(_ slot: ArmySlot) -> some View {
        let record = store.record(for: slot)
        let piece = Piece(slot.kind, color: color, square: .a1)
        let tint = record.rank.pageColor(for: piece, theme: theme)
        return HStack(spacing: 12) {
            ArmyRowPiece(piece: piece, rank: record.rank, theme: theme, heirloom: store.heirloom(for: slot),
                         size: 48, room: CGSize(width: 40, height: 34))
            VStack(alignment: .leading, spacing: 1) {
                Text(record.name ?? slot.title)
                    .font(.display(.subheadline, weight: .semibold))
                Text("\(record.rank.title) · \(slot.title)")
                    .font(.app(.caption))
                    .foregroundStyle(tint)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text(record.wins == 1 ? "1 win" : "\(record.wins) wins")
                    .font(.app(.subheadline, weight: .semibold).monospacedDigit())
                Text("\(record.captures) taken")
                    .font(.app(.caption).monospacedDigit())
                    .foregroundStyle(.quiet)
            }
        }
        .contentShape(Rectangle())
    }

    private var ranksCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ranks")
                .font(.display(.title3, weight: .semibold))
            ForEach(ArmyRank.allCases, id: \.self) { rank in
                let piece = Piece(.knight, color: color, square: .a1)
                HStack(spacing: 12) {
                    PieceImage(piece: piece, theme: theme, size: 30)
                        .modifier(VeteranAura(rank: rank, piece: piece, theme: theme, size: 30, onBoard: false))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(rank.title)
                            .font(.display(.subheadline, weight: .semibold))
                        Text(rank.reward)
                            .font(.app(.caption))
                            .foregroundStyle(.quiet)
                    }
                    Spacer(minLength: 0)
                    Text("\(rank.threshold) XP")
                        .font(.app(.caption, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.quiet)
                }
            }
            DisclosureGroup("How XP works") {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Self.xpRules, id: \.self) { rule in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("·")
                            Text(rule).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .font(.app(.footnote))
                .foregroundStyle(.quiet)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
            }
            .font(.app(.subheadline, weight: .semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .trainingCard(theme)
    }
}

/// Small dots under a piece: one per rank above Recruit.
private struct RankPips: View {
    let rank: ArmyRank
    let color: Color

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1..<ArmyRank.allCases.count, id: \.self) { index in
                Circle()
                    .fill(index <= rank.rawValue ? color : Color.primary.opacity(0.15))
                    .frame(width: 4, height: 4)
            }
        }
    }
}

/// One piece's story: its name, rank, progress and record.
struct PieceDetailView: View {
    let slot: ArmySlot
    let color: Piece.Color
    let theme: BoardTheme
    /// Plays the rival holding this piece, when the army was opened from Home.
    var play: ((MatchController.Level) -> Void)?
    @Environment(ArmyStore.self) private var store
    @State private var renaming = false
    @State private var draftName = ""

    var body: some View {
        let record = store.record(for: slot)
        let piece = Piece(slot.kind, color: color, square: .a1)
        let tint = record.rank.pageColor(for: piece, theme: theme)
        ScrollView {
            VStack(spacing: 18) {
                PieceImage(piece: piece, theme: theme, size: 110, heirloom: store.heirloom(for: slot))
                    .modifier(VeteranAura(rank: record.rank, piece: piece, theme: theme, size: 110, onBoard: false))
                    .padding(.top, 24)
                VStack(spacing: 4) {
                    HStack(spacing: 6) {
                        Text(record.name ?? slot.title)
                            .font(.display(.title2, weight: .semibold))
                        if record.name != nil {
                            Button {
                                draftName = record.name ?? ""
                                renaming = true
                            } label: {
                                if theme.screenTone != nil {
                                    // An espresso pencil on a gold coin, as ink sits on the gold buttons.
                                    Image(systemName: "pencil.circle.fill")
                                        .font(.app(.title3))
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(Polish.onMetal, theme.trainingFill)
                                } else {
                                    Image(systemName: "pencil.circle.fill")
                                        .font(.app(.title3))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .accessibilityLabel("Rename")
                        }
                    }
                    Text("\(record.rank.title) · \(slot.title)")
                        .font(.app(.subheadline, weight: .semibold))
                        .foregroundStyle(tint)
                }
                progress(record, tint: tint)
                if store.captor(of: slot) != nil || !record.trophies.isEmpty || record.escapes > 0 {
                    onTheLine(record, tint: tint)
                }
                if record.nemesis != nil || !record.revenge.isEmpty {
                    rivals(record, tint: tint)
                }
                if !store.heirloom(for: slot).isEmpty {
                    history(record, tint: tint)
                }
                stats(record)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background { TrainingBackdrop(theme: theme) }
        .screenScheme(theme)
        .alert("Rename", isPresented: $renaming) {
            TextField("Name", text: $draftName)
            Button("Save") { store.rename(slot, to: draftName) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Up to 20 characters.")
        }
        .onChange(of: draftName) { _, name in
            // The store keeps 20 characters, so stop the typing there instead of
            // cutting the name on Save.
            if name.count > 20 { draftName = String(name.prefix(20)) }
        }
    }

    @ViewBuilder
    private func progress(_ record: PieceRecord, tint: Color) -> some View {
        if let next = record.rank.next {
            let from = record.rank.threshold
            let fraction = Double(record.xp - from) / Double(next.threshold - from)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(record.xp) XP")
                        .font(.app(.caption, weight: .semibold).monospacedDigit())
                    Spacer()
                    Text("\(next.threshold - record.xp) to \(next.title)")
                        .font(.app(.caption).monospacedDigit())
                        .foregroundStyle(.quiet)
                }
                ProgressView(value: min(1, max(0, fraction)))
                    .tint(theme.screenTone == nil ? tint : theme.trainingFill)
                Text(next.reward)
                    .font(.app(.caption))
                    .foregroundStyle(.quiet)
            }
            .padding(14)
            .trainingCard(theme, tint: record.rank == .legend ? tint : nil, cornerRadius: 16)
        } else {
            Text("\(record.xp) XP. A Legend of your army.")
                .font(.app(.subheadline, weight: .semibold))
                .foregroundStyle(tint)
        }
    }

    /// On the line: the rival holding this piece, and the trophies it has won.
    private func onTheLine(_ record: PieceRecord, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let captor = store.captor(of: slot) {
                HStack(spacing: 10) {
                    RivalSigil(rival: captor.rival, size: 30, glows: theme.glows)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Held by \(captor.rival.name.midSentence)")
                            .font(.app(.subheadline, weight: .semibold))
                        Text("Lost while on the line. It earns nothing until you beat \(captor.rival.name.midSentence) and win it back.")
                            .font(.app(.caption))
                            .foregroundStyle(.quiet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let play {
                    Button {
                        play(captor)
                    } label: {
                        Label("Rescue \(record.name ?? "it")", systemImage: "arrow.right")
                            .labelStyle(.titleAndIcon)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(TrainingButtonStyle(theme: theme))
                }
            }
            if !record.trophies.isEmpty {
                HStack(spacing: 6) {
                    Text("Trophies from")
                        .font(.app(.caption, weight: .semibold))
                        .foregroundStyle(.quiet)
                    ForEach(record.trophies.sorted(), id: \.self) { raw in
                        if let level = MatchController.Level(rawValue: raw) {
                            Label(level.rival.name, systemImage: "crown.fill")
                                .font(.app(.caption, weight: .bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(level.rival.ink(on: theme).opacity(0.2), in: Capsule())
                                .foregroundStyle(level.rival.ink(on: theme))
                        }
                    }
                }
            }
            if record.escapes > 0 {
                Text("Won back \(ArmyNews.times(record.escapes)).")
                    .font(.app(.caption, weight: .semibold))
                    .foregroundStyle(.quiet)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .trainingCard(theme, tint: record.rank == .legend ? tint : nil, cornerRadius: 16)
    }

    /// The Heirloom marks on the piece, and what each one is for.
    private func history(_ record: PieceRecord, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ITS HISTORY, ON THE PIECE")
                .eyebrow()
                .foregroundStyle(theme.trainingAccent)
            ForEach(store.heirloom(for: slot).story(for: record), id: \.self) { line in
                Label {
                    Text(line)
                        .font(.app(.subheadline))
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "seal.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(theme.screenTone == nil ? HeirloomOverlay.gold : theme.trainingFill)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .trainingCard(theme, tint: record.rank == .legend ? tint : nil, cornerRadius: 16)
    }

    /// Which rival keeps taking this piece, and the rivals it has beaten back.
    private func rivals(_ record: PieceRecord, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let nemesis = record.nemesis {
                let rival = nemesis.level.rival
                let avenged = record.revenge.contains(nemesis.level.rawValue)
                HStack(spacing: 10) {
                    RivalSigil(rival: rival, size: 30, glows: theme.glows)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(avenged ? "Old rival: \(rival.name)" : "Nemesis: \(rival.name)")
                            .font(.app(.subheadline, weight: .semibold))
                        Text(avenged
                             ? "Took it \(ArmyNews.times(nemesis.times)). Revenge taken."
                             : "Has taken it \(ArmyNews.times(nemesis.times)). Win against \(rival.name.midSentence) and take something back for revenge.")
                            .font(.app(.caption))
                            .foregroundStyle(.quiet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if !record.revenge.isEmpty {
                HStack(spacing: 6) {
                    Text("Revenge on")
                        .font(.app(.caption, weight: .semibold))
                        .foregroundStyle(.quiet)
                    ForEach(record.revenge.sorted(), id: \.self) { raw in
                        if let level = MatchController.Level(rawValue: raw) {
                            Text(level.rival.name)
                                .font(.app(.caption, weight: .bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(level.rival.ink(on: theme).opacity(0.2), in: Capsule())
                                .foregroundStyle(level.rival.ink(on: theme))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .trainingCard(theme, tint: record.rank == .legend ? tint : nil, cornerRadius: 16)
    }

    private func stats(_ record: PieceRecord) -> some View {
        var items: [(String, Int)] = [
            ("Games", record.games), ("Wins", record.wins), ("Captures", record.captures),
            ("Material taken", record.captureValue), ("Checkmates", record.mates),
            ("Promotions", record.promotions), ("Times fallen", record.falls),
            ("Piece of the Match", record.honors),
        ]
        // Shown once it carries one, as a mark of the daily streak.
        if !record.streakMarks.isEmpty {
            items.append(("Streak marks", record.streakMarks.count))
            items.append(("Best streak mark, days", record.streakMarks.max() ?? 0))
        }
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            ForEach(items, id: \.0) { item in
                VStack(spacing: 2) {
                    Text("\(item.1)")
                        .font(.app(.title3, weight: .bold).monospacedDigit())
                    Text(item.0)
                        .font(.app(.caption))
                        .foregroundStyle(.quiet)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .trainingCard(theme, cornerRadius: 14)
            }
        }
    }
}
