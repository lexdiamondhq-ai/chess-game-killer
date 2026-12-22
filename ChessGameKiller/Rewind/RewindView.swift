import ChessKit
import SwiftUI

/// Rewind: a finished game told as a story. The board above, the game's line
/// below it to drag through, and Leo's word on each moment that mattered.
/// At a mistake: walk the better line as ghosts, as deep as the review level
/// goes, follow the other side's best tries or play your own move against
/// Stockfish, then take the move back and find it yourself. With Premium the coach
/// also talks through the whole game once, the board following his words (DeepReview.swift).
struct RewindView: View {
    @AppStorage("haptics") private var hapticsOn = true
    let theme: BoardTheme
    /// The rival of a game in progress that a rematch would cost, so the person is asked first.
    var forfeits: String?
    /// What Back does once no line is open, when it isn't just going back a screen.
    var leave: (() -> Void)?
    /// Play the same rival again, when the screen offers it. Whoever opened the screen closes it.
    var onPlayAgain: ((SavedGame) -> Void)?

    @Environment(GameVault.self) private var vault
    @Environment(TrainingStore.self) private var training: TrainingStore?
    @Environment(\.dismiss) private var dismiss

    @State private var game: SavedGame
    @State private var ply: Int
    /// The better line being walked through, when "Show me" is on.
    @State private var explorer: LineExplorer?
    @State private var autoplay: Task<Void, Never>?
    /// The game's own line playing itself, a move at a time at a better line's pace.
    @State private var replay: Task<Void, Never>?
    /// Where the replay last put the board. Anywhere else, the player has taken the board back.
    @State private var replayPly: Int?
    /// The ply the line plays from; moving anywhere else on the game's line ends it.
    @State private var ghostAnchor: Int?
    @AppStorage(ReviewLevel.storageKey) private var levelID = ReviewLevel.club.rawValue
    @AppStorage("sculpted3D") private var sculpted3D = true
    @AppStorage(BoardTilt.storageKey) private var tilt = BoardTilt.tilted
    /// The card with a moment's headline and its whole explanation in view (three lines, as long as
    /// they come), over its buttons and the row between the moments. It grows with the text size.
    @ScaledMetric(relativeTo: .title2) private var cardRoom: CGFloat = 222
    private let engine: ChessEngine?
    private let opensLine: Bool
    @State private var chance: SecondChance?
    @State private var session: SessionPlan?
    @State private var confirmingRematch = false
    /// Ghost lines and second chances are the full Rewind: free once a day, any game with Premium.
    @State private var offer: PremiumFeature?
    /// The AI notice before the first review that has to be written (one kept with the game sends nothing).
    @State private var aiNotice: AINotice?
    /// The coach's deep review, while it is open.
    @State private var deep: DeepReviewPlayer?
    /// Where the review last put the board. Anywhere else, the player has taken the board back.
    @State private var deepPly: Int?
    /// Whose review is already kept with this game, when one is: hearing it again is free.
    @State private var keptCoach: Coach?
    private let reviews: DeepReviewTransport
    private let reviewStore: DeepReviewStore
    /// Who reads the review aloud. Nil: the coach's own voice.
    private let reviewVoice: TalkSpeaker?
    private let opensReview: Bool

    init(game: SavedGame, theme: BoardTheme, startAt ply: Int? = nil, opensLine: Bool = false,
         engine: ChessEngine? = StockfishEngine.shared, forfeits: String? = nil, leave: (() -> Void)? = nil,
         onPlayAgain: ((SavedGame) -> Void)? = nil, reviews: DeepReviewTransport = DeepReviewAPI.live,
         reviewStore: DeepReviewStore = .live, reviewVoice: TalkSpeaker? = nil, opensReview: Bool = false) {
        self.reviews = reviews
        self.reviewStore = reviewStore
        self.reviewVoice = reviewVoice
        self.opensReview = opensReview
        self.theme = theme
        self.forfeits = forfeits
        self.leave = leave
        self.onPlayAgain = onPlayAgain
        self.engine = engine
        self.opensLine = opensLine
        _game = State(initialValue: game)
        let first = game.toRewrite.first(where: { !game.rewritten.contains($0.ply) }) ?? game.keyMoments.first
        let start = ply ?? first.map { $0.ply - 1 } ?? game.moves.count
        _ply = State(initialValue: max(0, min(game.moves.count, start)))
    }

    private var accent: Color { theme.accent ?? RewindPalette.gold }
    private var moments: [SavedMoment] { game.keyMoments }

    /// The moment the board is on: the position before it was played, or just after.
    private var focused: SavedMoment? {
        moments.first { $0.ply == ply + 1 } ?? moments.first { $0.ply == ply }
    }

    private var level: ReviewLevel { ReviewLevel(rawValue: levelID) ?? .club }

    var body: some View {
        ZStack {
            TrainingBackdrop(theme: theme).ignoresSafeArea()
            GeometryReader { geo in
                let offersReview = DeepReviewRequest.offered(for: game)
                let side = boardSide(in: geo.size, offersReview: offersReview)
                VStack(spacing: 0) {
                    header
                    board(side: side)
                        .padding(.top, 2)
                    Lifeline(game: game, ply: $ply, ghost: ghostBranch, dotFill: theme.screenIsDark ? Color(hex: 0x101114) : .white) { moment in
                        jump(to: moment)
                    }
                    .frame(height: explorer == nil ? 70 : 56)
                    .frame(maxWidth: 640)
                    .padding(.top, stepsBesideSwitch ? 4 : 8)
                    .padding(.horizontal, 8)
                    if stepsShown, !stepsBesideSwitch {
                        stepRow.padding(.top, 2)
                    }
                    if stepsShown, offersReview {
                        DeepReviewRow(theme: theme, coach: keptCoach ?? Coach.current, kept: keptCoach != nil,
                                      open: Premium.shared.opens(.deepReview)) { openDeepReview() }
                            .frame(maxWidth: 640)
                            .padding(.top, 10)
                            .padding(.horizontal, 12)
                    }
                    // The card runs to the bottom, so its buttons always sit in the same place.
                    card
                        .frame(maxWidth: 640, maxHeight: 440)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, 10)
                }
                .frame(width: geo.size.width)
                // The page doesn't scroll, only the card's words do: past this size one line of
                // them was all that fitted. What stands round the words stops growing sooner.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
        }
        .screenScheme(theme)
        .tint(accent)
        .onChange(of: ply) { _, now in
            if now != ghostAnchor { stopGhost() }
            if replay != nil, now != replayPly { stopReplay() }
            // The player moved the board themselves: the coach waits.
            if let deep, now != deepPly { deep.pause() }
        }
        .onChange(of: deepStop) { _, _ in followReview() }
        .onChange(of: deep?.phase) { _, phase in
            if phase == .playing { followReview() }
        }
        // A call or the Home screen: the coach waits rather than talking to nobody.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            deep?.pause()
        }
        .onChange(of: levelID) { _, _ in explorer?.setLevel(level) }
        // A better line or the coach's review takes the board: the game's own replay stops.
        .onChange(of: explorer == nil && deep == nil) { _, free in
            if !free { stopReplay() }
        }
        .onChange(of: vault.game(game.id)) { _, updated in
            if let updated, updated != game {
                game = updated
            }
        }
        .onAppear {
            // Opened on the better line: only when today's full Rewind allows it, without asking.
            if opensLine, explorer == nil, focused != nil, Premium.shared.use(.fullRewind, key: game.id.uuidString) {
                startGhost(autoplays: false)
            }
            keptCoach = reviewStore.review(for: game.id)?.speaker
            if opensReview, deep == nil { openDeepReview() }
        }
        .onDisappear {
            stopGhost()
            stopReplay()
            deep?.close()
        }
        // A tick for each move the person steps to, when haptics are on; none while Leo's
        // review is moving the board by itself.
        .sensoryFeedback(.selection, trigger: ply) { _, _ in hapticsOn && deep == nil }
        .sheet(item: $chance) { chance in
            SecondChanceSheet(chance: chance, theme: theme) { solved in
                if solved {
                    vault.markRewritten(chance.moment.ply, in: game.id)
                    if let fresh = vault.game(game.id) { game = fresh }
                }
            }
        }
        .fullScreenCover(item: $session) { plan in
            if let training {
                SessionView(plan: plan, theme: theme).environment(training)
            }
        }
        .premiumOffer($offer)
        .aiNotice($aiNotice) { _ in openDeepReview() }
    }

    /// Takes today's free full Rewind for this game (this game again today is free).
    private func fullRewind() -> Bool {
        if Premium.shared.use(.fullRewind, key: game.id.uuidString) { return true }
        offer = .fullRewind
        return false
    }

    // MARK: Header

    /// Both ends of the header are this wide, so the title stays centered.
    private static let headerSide: CGFloat = 72

    private var header: some View {
        HStack {
            Button {
                // Out of the review or a line first, then out of Rewind.
                if deep != nil {
                    closeDeepReview()
                } else if explorer != nil {
                    stopGhost()
                } else if let leave {
                    leave()
                } else {
                    dismiss()
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.app(.title3, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .tint(.primary)
            .accessibilityLabel(explorer == nil && deep == nil ? "Back" : "Back to the game")
            .frame(width: Self.headerSide, alignment: .leading)
            Spacer(minLength: 0)
            if let explorer {
                levelMenu(explorer)
            } else {
                VStack(spacing: 2) {
                    Text("Rewind · vs \(game.opponentShown)")
                        .font(.app(.caption2, weight: .semibold))
                        .tracking(1.2)
                        .textCase(.uppercase)
                        .foregroundStyle(.quiet)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(positionTitle)
                        .font(.app(.headline))
                        .contentTransition(.numericText())
                }
            }
            Spacer(minLength: 0)
            ZStack(alignment: .trailing) {
                // A word, not a play symbol: here ▶︎ would read as "play the replay".
                if let onPlayAgain, game.level != nil, explorer == nil, deep == nil {
                    Button("Rematch") {
                        if forfeits == nil { onPlayAgain(game) } else { confirmingRematch = true }
                    }
                    .font(.app(.footnote, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(minHeight: 44)
                    // Its end stands over the board's own edge, not against the side of the phone.
                    .padding(.trailing, 8)
                    .tint(.primary)
                    .accessibilityLabel("Rematch \(game.opponentShown)")
                    .confirmationDialog("Leave your game against \((forfeits ?? game.opponentShown).midSentence)?",
                                        isPresented: $confirmingRematch, titleVisibility: .visible) {
                        Button("Resign and play \(game.opponentShown.midSentence)", role: .destructive) { onPlayAgain(game) }
                        Button("Keep playing", role: .cancel) {}
                    } message: {
                        Text("It counts as a loss.")
                    }
                }
            }
            .frame(width: Self.headerSide, alignment: .trailing)
        }
        .padding(.horizontal, 8)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var positionTitle: String {
        if ply == 0 { return "The start" }
        // The move being decided: before White's sixth move is "Move 6". A game set up from a
        // position counts on from there.
        let before = TrainingChess.pliesBefore(game.positions.first ?? "")
        let last = (before + game.moves.count + 1) / 2
        return "Move \(min(last, (before + ply) / 2 + 1)) of \(last)"
    }

    /// While a line is open the title picks how deep the review goes.
    private func levelMenu(_ explorer: LineExplorer) -> some View {
        Menu {
            Picker("Review level", selection: $levelID) {
                ForEach(ReviewLevel.allCases) { option in
                    Text("\(option.title): \(option.blurb)").tag(option.rawValue)
                }
            }
        } label: {
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    Text("\(level.title) review").tracking(1.2)
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                }
                .font(.app(.caption2, weight: .semibold))
                .textCase(.uppercase)
                .foregroundStyle(.quiet)
                Text(explorer.ownMoveAt == nil ? "What could have been" : "Your line")
                    .font(.app(.headline))
                    .foregroundStyle(.primary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .tint(.primary)
        .accessibilityLabel("Review level, \(level.title)")
    }

    // MARK: Board

    /// As wide as the screen and a little under half its height, but never so big that the card
    /// under it can't say what happened. Seen flat from above, on a look without a 3D board and on
    /// a small phone, a moment's title was squeezed out of sight. The size stays the same while a
    /// line or the coach's review has the board, so nothing jumps.
    private func boardSide(in room: CGSize, offersReview: Bool) -> CGFloat {
        let widest = min(room.width - TrainingBoardView.sideRoom, room.height * 0.46, 620)
        let tall = BoardView.playsIn3D(theme, setting: sculpted3D)
            ? DrillBoard.height3D(side: DrillBoard.width3D(side: widest), framing: tilt.framing)
            : widest + TrainingBoardView.headroom(theme: theme, side: widest, coordinates: true)
        // The header, the line with the step buttons, the coach's row and the air between them.
        let others: CGFloat = 174 + (offersReview ? DeepReviewRow.height + 10 : 0)
        return widest * min(1, max(0.7, (room.height - others - cardRoom) / max(tall, 1)))
    }

    /// The board as everywhere else in the app: the real 3D board, tilted with the pieces standing
    /// or flat from above, edge to edge with the Tilted / Flat switch under it, when the look has one
    /// and 3D pieces are on; otherwise the flat board, with room above it for the tall pieces.
    @ViewBuilder
    private func board(side: CGFloat) -> some View {
        let shown = shownPosition
        if BoardView.playsIn3D(theme, setting: sculpted3D) {
            let width = DrillBoard.width3D(side: side)
            let framing = tilt.framing
            VStack(spacing: 6) {
                SculptedPositionBoard(
                    pieces: (PositionDraft(fen: shown.fen) ?? .standard).pieces,
                    theme: theme,
                    flipped: !game.playerIsWhite,
                    hints: shown.hints,
                    selected: explorer?.selected,
                    marks: stoneMarks(shown),
                    onTap: shown.onTap,
                    framing: framing
                )
                .overlay { promotionPicker }
                .frame(width: width, height: DrillBoard.height3D(side: width, framing: framing))
                HStack(spacing: 0) {
                    if stepsBesideSwitch {
                        // The buttons are drawn smaller than they are tapped: pulled out so the
                        // first one starts where the row does.
                        stepRow.padding(.leading, -5)
                    }
                    Spacer(minLength: 0)
                    BoardViewSwitch(theme: theme)
                }
                .frame(width: side)
            }
        } else {
            PositionBoard(
                draft: PositionDraft(fen: shown.fen) ?? .standard,
                theme: theme,
                flipped: !game.playerIsWhite,
                hints: shown.hints,
                onTap: shown.onTap,
                tints: shown.lit.mapValues { Color(hex: $0.color).opacity($0.opacity) },
                ghosts: shown.ghosts,
                ghostColor: RewindPalette.gold
            )
            .overlay { promotionPicker }
            .animation(.easeInOut(duration: 0.35), value: shown.fen)
            .frame(width: side, height: side)
            .boardHeadroom(theme: theme, side: side)
        }
    }

    /// A pawn of the player's own reaching the last rank: they choose what it becomes.
    /// A tap beside the pieces leaves the pawn where it was.
    @ViewBuilder
    private var promotionPicker: some View {
        if let explorer, let promotion = explorer.promoting {
            GeometryReader { geo in
                PromotionPicker(
                    color: promotion.color, theme: theme,
                    squareSize: min(geo.size.width / 8, geo.size.height / 6),
                    cancel: { withAnimation(.snappy(duration: 0.2)) { explorer.cancelPromotion() } },
                    choose: { kind in
                        stopAutoplay()
                        withAnimation(.snappy(duration: 0.2)) { explorer.promote(to: kind) }
                    }
                )
            }
            .transition(.opacity)
        }
    }

    /// The lit squares as marks on the 3D board's stone, in a steady order; the piece picked up
    /// is the board's own selection.
    private func stoneMarks(_ shown: ShownPosition) -> [SculptedCoachMark] {
        let marks: [SculptedCoachMark] = shown.lit.compactMap { square, light in
            square == explorer?.selected ? nil : SculptedCoachMark(square: square, color: light.color)
        }
        return marks.sorted { $0.square.notation < $1.square.notation }
    }

    /// What the board shows: the game at the ply, its moment's squares lit in the moment's color,
    /// or the better line being walked, with its next move and the other side's best try.
    private struct ShownPosition {
        var fen: String
        var hints: [MoveHint] = []
        /// Squares lit, in 0xRRGGBB, and how strongly on the flat board.
        var lit: [Square: (color: UInt32, opacity: Double)] = [:]
        /// The line's pieces, drawn see-through on the flat board.
        var ghosts: Set<Square> = []
        var onTap: ((Square) -> Void)?
    }

    private var shownPosition: ShownPosition {
        if let explorer {
            var shown = ShownPosition(fen: explorer.fen, ghosts: explorer.ghostSquares)
            if let current = explorer.current, let squares = Notation.squares(of: current.uci) {
                shown.lit[squares.from] = (RewindPalette.goldHex, 0.24)
            }
            // The line's next move, and the other side's best tries beside it.
            if let next = explorer.next, let squares = Notation.squares(of: next.uci) {
                shown.hints.append(MoveHint(rank: 0, from: squares.from, to: squares.to, san: next.san,
                                            uci: next.uci, evaluation: .centipawns(0)))
            }
            if let branch = explorer.branches.first, let first = branch.moves.first, let squares = Notation.squares(of: first) {
                shown.hints.append(MoveHint(rank: 1, from: squares.from, to: squares.to, san: branch.san,
                                            uci: first, evaluation: branch.evaluation))
            }
            if let selected = explorer.selected {
                shown.lit[selected] = (RewindPalette.goldHex, 0.5)
            }
            shown.onTap = { square in
                stopAutoplay()
                explorer.tap(square)
            }
            return shown
        }
        if let part = deep?.part, part.boardPly(in: game) == ply, let shown = reviewPosition(part) {
            return shown
        }
        let fallbackFEN = game.positions.first ?? Board().position.fen
        let index = game.positions.isEmpty ? nil : max(0, min(ply, game.positions.count - 1))
        var shown = ShownPosition(fen: index.map { game.positions[$0] } ?? fallbackFEN)
        if let focused, let squares = Notation.squares(of: focused.uci) {
            let color = RewindPalette.hex(for: focused, rewritten: game.rewritten.contains(focused.ply))
            if focused.ply == ply + 1 {
                // Before the move: where it went from, ringed.
                shown.lit[squares.from] = (color, 0.32)
            } else {
                shown.lit[squares.from] = (color, 0.22)
                shown.lit[squares.to] = (color, 0.38)
            }
        }
        return shown
    }

    /// The board for a part of the deep review. At a mistake: the position before it, the move
    /// played lit in its grade's color and the engine's move drawn. At any other move: the
    /// position after it, the move lit in gold.
    private func reviewPosition(_ part: DeepReviewPart) -> ShownPosition? {
        guard let at = part.ply, at >= 1, at <= game.moves.count, game.positions.count > at else { return nil }
        let moment = game.moments.first { $0.ply == at }
        if part.kind == .mistake, let moment {
            var shown = ShownPosition(fen: game.positions[at - 1])
            let color = RewindPalette.hex(for: moment, rewritten: false)
            if let squares = Notation.squares(of: moment.uci) {
                shown.lit[squares.from] = (color, 0.32)
                shown.lit[squares.to] = (color, 0.2)
            }
            if let best = moment.bestUCI, let squares = Notation.squares(of: best) {
                shown.hints.append(MoveHint(rank: 0, from: squares.from, to: squares.to, san: moment.best ?? "",
                                            uci: best, evaluation: .centipawns(0)))
            }
            return shown
        }
        var shown = ShownPosition(fen: game.positions[at])
        if let uci = moment?.uci ?? playedUCI(at), let squares = Notation.squares(of: uci) {
            shown.lit[squares.from] = (RewindPalette.goldHex, 0.22)
            shown.lit[squares.to] = (RewindPalette.goldHex, 0.38)
        }
        return shown
    }

    /// The move that made a ply, in engine notation, for a move nobody graded (the opponent's).
    private func playedUCI(_ at: Int) -> String? {
        guard at >= 1, at <= game.moves.count, let position = Position(fen: game.positions[at - 1]) else { return nil }
        return GameImportBuilder.uci(forSAN: game.moves[at - 1], on: Board(position: position))
    }

    private var ghostBranch: (ply: Int, value: Double)? {
        guard let explorer, let focused else { return nil }
        // Where the line stands now, or the engine's score before the move until it has looked.
        let mine = focused.byWhite == game.playerIsWhite ? focused.before : -focused.before
        return (focused.ply - 1, explorer.evaluation?.winningChances ?? mine)
    }

    // MARK: The card

    /// Words on top, which scroll when a small screen runs out of room;
    /// the buttons pinned at the bottom.
    private var card: some View {
        let note = focused.map { RewindNote.make(for: $0, in: game, library: training?.library) }
        return VStack(alignment: .leading, spacing: 0) {
            if let deep {
                DeepReviewCard(theme: theme, player: deep) { closeDeepReview() }
            } else if let explorer, let focused, let note {
                ExplorerCard(
                    theme: theme,
                    explorer: explorer,
                    canTryIt: !game.rewritten.contains(focused.ply),
                    isPlaying: autoplay != nil,
                    onTouch: stopAutoplay,
                    onPlay: { startAutoplay() },
                    onTryIt: {
                        stopGhost()
                        takeBack(focused, note: note)
                    }
                )
            } else {
                // All in view wherever it fits; a small phone or large text scrolls it.
                ViewThatFits(in: .vertical) {
                    cardWords(note)
                    ScrollView {
                        cardWords(note).padding(.bottom, 12)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .mask { FadingBottom() }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                if let focused, let note {
                    momentActions(focused, note: note)
                }
                momentNav.padding(.top, 12)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            GlassSurface(shape: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .padding(.horizontal, 12)
        .animation(.snappy(duration: 0.25), value: focused?.ply)
        .animation(.snappy(duration: 0.25), value: explorer == nil)
        .animation(.snappy(duration: 0.25), value: deep == nil)
    }

    @ViewBuilder
    private func cardWords(_ note: RewindNote?) -> some View {
        Group {
            if let focused, let note {
                momentText(focused, note: note)
            } else {
                plainCard
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What happened, said once and in full (Alex's pick A, 2026-12-22): a mark in the moment's
    /// color, one headline with its move at the end of the line, and the whole explanation. A tag
    /// over the headline said the same thing first ("Missed fork", "There was a fork") and the
    /// explanation under them was out of sight.
    private func momentText(_ moment: SavedMoment, note: RewindNote) -> some View {
        let rewritten = game.rewritten.contains(moment.ply)
        let color = RewindPalette.color(for: moment, rewritten: rewritten)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                if rewritten {
                    Image(systemName: "checkmark")
                        .font(.app(.callout, weight: .bold))
                        .foregroundStyle(color)
                } else {
                    Circle().fill(color)
                        .frame(width: 9, height: 9)
                        // Level with the middle of the headline's small letters.
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 1 }
                }
                Text(rewritten ? "You found it." : note.title)
                    .font(.display(.title2, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(moment.numbered)
                    .font(.app(.subheadline, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color.quietInk)
                    .lineLimit(1)
                    .fixedSize()
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            Text(rewritten ? "This moment is rewritten. \(game.leftToRewrite == 0 ? "Every moment in this game is fixed." : "\(game.leftToRewrite) left in this game.")" : note.detail)
                .font(.app(.body))
                .foregroundStyle(Color.primary.opacity(0.74))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        // The mark's color, for whoever doesn't see it: what kind of moment this is.
        .accessibilityValue(rewritten ? "Rewritten" : note.tag)
    }

    @ViewBuilder
    private func momentActions(_ moment: SavedMoment, note: RewindNote) -> some View {
        let rewritten = game.rewritten.contains(moment.ply)
        let canFix = note.isLesson && moment.bestUCI != nil
        let skill = note.skill.flatMap { training?.library?.skill($0) }
        if canFix || skill != nil {
            HStack(spacing: 10) {
                if canFix {
                    CardButton(title: "Show me", symbol: "circle.dashed") {
                        if fullRewind() { startGhost() }
                    }
                    if !rewritten {
                        CardButton(title: "Take it back", symbol: "arrow.counterclockwise", prominent: true,
                                   gilded: theme.screenTone != nil, accent: accent) {
                            if fullRewind() { takeBack(moment, note: note) }
                        }
                    }
                }
                if let skill {
                    CardButton(title: "Practice", symbol: "graduationcap") {
                        session = training?.practicePlan(for: skill)
                    }
                }
            }
            .padding(.top, 10)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }

    private var plainCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ply == 0 ? "The start" : moveName(ply))
                .font(.app(.title3, weight: .semibold))
            // A game with a person is kept without grades, so it isn't called clean.
            Text(!moments.isEmpty
                 ? "Drag along the line to move through the game, or tap a dot to jump to a moment."
                 : game.isPlayersOwn ? "A clean game: nothing here needs rewriting."
                 : "Drag along the line to move through the game.")
                .font(.app(.body))
                .foregroundStyle(.quiet)
                .fixedSize(horizontal: false, vertical: true)
            if let accuracy = game.accuracy {
                Text("Accuracy \(accuracy)%  ·  \(game.result.title)")
                    .font(.app(.subheadline, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.quiet)
                    .padding(.top, 4)
            }
        }
    }

    private func moveName(_ ply: Int) -> String {
        guard ply > 0, ply <= game.moves.count else { return "" }
        let count = TrainingChess.pliesBefore(game.positions.first ?? "") + ply
        let number = (count + 1) / 2
        return count % 2 == 1 ? "\(number). \(game.moves[ply - 1])" : "\(number)... \(game.moves[ply - 1])"
    }

    /// Back and forward through the moments, with where you are among them.
    private var momentNav: some View {
        let previous = moments.last { $0.ply - 1 < ply && $0.ply != ply }
        let next = moments.first { $0.ply - 1 > ply }
        let index = focused.flatMap { f in moments.firstIndex { $0.ply == f.ply } }
        return HStack {
            Button {
                if let previous { jump(to: previous) }
            } label: {
                Label(previous?.numbered ?? "Start", systemImage: "chevron.left")
                    .labelStyle(.titleAndIcon)
            }
            .disabled(previous == nil)
            Spacer()
            Text(moments.isEmpty ? "No moments" : index.map { "\($0 + 1) of \(moments.count) moments" } ?? "\(moments.count) moments")
                .foregroundStyle(.quiet)
            Spacer()
            Button {
                if let next { jump(to: next) }
            } label: {
                HStack(spacing: 4) {
                    Text(next?.numbered ?? "End")
                    Image(systemName: "chevron.right")
                }
            }
            .disabled(next == nil)
        }
        .font(.app(.subheadline, weight: .semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .tint(.primary)
    }

    // MARK: The deep review

    /// Where the part being read wants the board. Nil: it is about no one move.
    private var deepStop: Int? {
        deep?.part?.boardPly(in: game)
    }

    /// Opens the coach's review of this game. One kept with the game is free to hear again;
    /// a new one is Premium's, and counts only once it has arrived.
    private func openDeepReview() {
        stopGhost()
        let key = game.id.uuidString
        if !reviewStore.has(game.id), !Premium.shared.canUse(.deepReview, key: key) {
            offer = .deepReview
            return
        }
        // A new review sends the game to be written: the first one asks before it goes (AINotice).
        if !reviewStore.has(game.id), !AINotice.review.isAgreed() {
            aiNotice = .review
            return
        }
        let player = DeepReviewPlayer(game: game, transport: reviews, store: reviewStore, speaker: reviewVoice) {
            _ = Premium.shared.use(.deepReview, key: key)
        }
        deepPly = nil
        withAnimation(.snappy) { deep = player }
        player.start()
    }

    private func closeDeepReview() {
        deep?.close()
        deepPly = nil
        keptCoach = reviewStore.review(for: game.id)?.speaker
        withAnimation(.snappy) { deep = nil }
    }

    /// Moves the board to the part being read. A part about no one move leaves it where it is.
    private func followReview() {
        guard deep != nil else { return }
        guard let stop = deepStop else {
            deepPly = ply
            return
        }
        deepPly = stop
        if ply != stop { withAnimation(Motion.scene) { ply = stop } }
    }

    // MARK: Actions

    private func jump(to moment: SavedMoment) {
        let clamped = max(0, min(game.moves.count, moment.ply - 1))
        withAnimation(Motion.scene) { ply = clamped }
    }

    // MARK: One move at a time

    /// While a better line or the coach's review has the board, its own buttons move it.
    private var stepsShown: Bool { explorer == nil && deep == nil }

    /// Under the 3D board the step buttons share the row of the 3D | Flat switch. On a row of their
    /// own they took the room of the card's words: on an iPhone 17 Pro a moment showed its tag and
    /// its buttons, and what happened there was out of sight.
    private var stepsBesideSwitch: Bool { stepsShown && BoardView.playsIn3D(theme, setting: sculpted3D) }

    /// Back a move, play, forward a move: in a long game the line is too fine to drag to one
    /// chosen move.
    private var stepRow: some View {
        HStack(spacing: 10) {
            stepButton("chevron.left", label: "Previous move", disabled: ply == 0) {
                stopReplay()
                step(by: -1)
            }
            stepButton(replay == nil ? "play.fill" : "pause.fill", label: replay == nil ? "Play the game" : "Pause",
                       disabled: game.moves.isEmpty) {
                if replay == nil { startReplay() } else { stopReplay() }
            }
            stepButton("chevron.right", label: "Next move", disabled: ply >= game.moves.count) {
                stopReplay()
                step(by: 1)
            }
        }
    }

    private func stepButton(_ symbol: String, label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.app(.caption, weight: .bold))
                .frame(width: 34, height: 34)
                // A gold well with a fine rim, as the round buttons of the Challenge bar wear.
                .background(Circle().fill(theme.trainingAccent.opacity(0.12)))
                .overlay { Circle().strokeBorder(theme.trainingAccent.opacity(0.35), lineWidth: 0.75) }
                .frame(width: 44, height: 38)
                .contentShape(TapRoom(y: 3))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.primary.opacity(disabled ? 0.3 : 0.85))
        .disabled(disabled)
        .accessibilityLabel(label)
    }

    private func step(by change: Int) {
        let next = max(0, min(game.moves.count, ply + change))
        if next != ply { withAnimation(Motion.scene) { ply = next } }
    }

    /// Plays the game from where the board is (from the start, when it is at the end), a move
    /// every 1.4 s as a better line plays. Touching the board, the line or a button stops it.
    private func startReplay() {
        stopReplay()
        if ply >= game.moves.count {
            replayPly = 0
            ply = 0
        } else {
            replayPly = ply
        }
        replay = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.4))
                guard !Task.isCancelled, ply < game.moves.count else { break }
                replayPly = ply + 1
                withAnimation(Motion.scene) { ply += 1 }
            }
            replay = nil
        }
    }

    private func stopReplay() {
        replay?.cancel()
        replay = nil
    }

    /// Opens the better line from the moment on the board, and plays it unless told not to.
    private func startGhost(autoplays: Bool = true) {
        stopGhost()
        guard let focused else { return }
        var line = focused.bestLine
        if line.isEmpty, let best = focused.bestUCI { line = [best] }
        guard !line.isEmpty else { return }
        // The board shows the moment from before it was played.
        ghostAnchor = focused.ply - 1
        if ply != focused.ply - 1 { ply = focused.ply - 1 }
        let made = LineExplorer(root: focused.fenBefore, line: line, player: game.playerColor, level: level, engine: engine)
        guard !made.steps.isEmpty else { return }
        withAnimation(.snappy) { explorer = made }
        made.refresh()
        if autoplays {
            startAutoplay()
        } else if opensLine {
            made.go(to: 1)
        }
    }

    /// Plays the line one move at a time, waiting for the engine where the line runs on.
    private func startAutoplay() {
        stopAutoplay()
        guard let explorer else { return }
        if explorer.atEnd { explorer.go(to: 0) }
        autoplay = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.4))
                guard !Task.isCancelled else { return }
                if explorer.atEnd {
                    if explorer.isThinking, explorer.steps.count < explorer.level.depth { continue }
                    break
                }
                withAnimation(.easeInOut(duration: 0.35)) { explorer.stepForward() }
            }
            autoplay = nil
        }
    }

    private func stopAutoplay() {
        autoplay?.cancel()
        autoplay = nil
    }

    private func stopGhost() {
        stopAutoplay()
        explorer?.cancel()
        ghostAnchor = nil
        if explorer != nil { withAnimation(.snappy) { explorer = nil } }
    }

    private func takeBack(_ moment: SavedMoment, note: RewindNote) {
        guard let best = moment.bestUCI else { return }
        let mistake = GameMistake(
            id: "rewind-\(game.id.uuidString)-\(moment.ply)", fen: moment.fenBefore, best: best,
            played: moment.uci, skill: note.skill ?? "", title: note.title, created: .now, due: .now
        )
        let item = SessionItem(content: .mistake(mistake), role: .review)
        guard let runner = DrillRunner(item: item, library: training?.library, engine: StockfishEngine.shared) else { return }
        chance = SecondChance(moment: moment, runner: runner)
    }
}

/// Taking a move back: the position before it, against the clock of nobody, to find the better one.
struct SecondChance: Identifiable {
    let id = UUID()
    let moment: SavedMoment
    let runner: DrillRunner
}

private struct SecondChanceSheet: View {
    @AppStorage("haptics") private var hapticsOn = true
    let chance: SecondChance
    let theme: BoardTheme
    let onFinish: (Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var reported = false

    private var solved: Bool {
        guard let outcome = chance.runner.outcome else { return false }
        return outcome != .missed
    }

    var body: some View {
        ZStack {
            TrainingBackdrop(theme: theme).ignoresSafeArea()
            GeometryReader { geo in
                let side = min(geo.size.width - TrainingBoardView.sideRoom, geo.size.height * 0.56, 600)
                ScrollView {
                    VStack(spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Second chance")
                                    .font(.app(.caption2, weight: .semibold))
                                    .tracking(1.2)
                                    .textCase(.uppercase)
                                    .foregroundStyle(.quiet)
                                Text(chance.moment.numbered)
                                    .font(.app(.headline))
                            }
                            Spacer()
                            Button(chance.runner.isDone ? "Done" : "Close") { dismiss() }
                                .font(.app(.headline))
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                        DrillView(runner: chance.runner, theme: theme, boardSide: side)
                        if solved {
                            Label("Rewritten", systemImage: "checkmark.seal.fill")
                                .font(.app(.headline))
                                .foregroundStyle(RewindPalette.goldInk(on: theme))
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .frame(width: geo.size.width)
                }
            }
        }
        .screenScheme(theme)
        .tint(theme.trainingAccent)
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: solved)
        .sensoryFeedback(.success, trigger: solved) { _, now in now && hapticsOn }
        .onAppear { chance.runner.begin() }
        .onDisappear { chance.runner.cancel() }
        .onChange(of: chance.runner.outcome) { _, outcome in
            guard let outcome, !reported else { return }
            reported = true
            onFinish(outcome != .missed)
        }
    }
}

// MARK: The line, move by move

/// The better line from a moment: every move tappable, Leo's word on the one on
/// the board, where it leads, and the other side's best tries to follow instead.
private struct ExplorerCard: View {
    let theme: BoardTheme
    let explorer: LineExplorer
    let canTryIt: Bool
    let isPlaying: Bool
    let onTouch: () -> Void
    let onPlay: () -> Void
    let onTryIt: () -> Void

    private var level: ReviewLevel { explorer.level }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            moves
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(explorer.sentence)
                        .font(.app(.headline))
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                    outlook.padding(.top, 4)
                    if !explorer.branches.isEmpty {
                        branches.padding(.top, 14)
                    }
                    if explorer.ownMoveAt == nil {
                        Text("Tap a piece on the board to try a move of your own.")
                            .font(.app(.footnote))
                            .foregroundStyle(.quiet)
                            .padding(.top, 12)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 12)
                .padding(.bottom, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicatorsFlash(trigger: explorer.branches.count)
            .mask { FadingBottom() }
            controls.padding(.top, 4)
        }
    }

    /// Every move of the line; the one on the board is lit.
    private var moves: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    pill("Start", lit: explorer.cursor == 0, own: false) { explorer.go(to: 0) }
                        .id(0)
                    ForEach(explorer.steps) { step in
                        pill(step.numbered, lit: explorer.cursor == step.index + 1,
                             own: explorer.ownMoveAt == step.index) {
                            explorer.go(to: step.index + 1)
                        }
                        .id(step.index + 1)
                    }
                    if explorer.isThinking, explorer.atEnd {
                        ProgressView().controlSize(.small).padding(.horizontal, 8)
                    }
                }
            }
            .onChange(of: explorer.cursor) { _, cursor in
                withAnimation(.snappy) { reader.scrollTo(cursor, anchor: .center) }
            }
        }
    }

    private func pill(_ text: String, lit: Bool, own: Bool, action: @escaping () -> Void) -> some View {
        Button {
            onTouch()
            action()
        } label: {
            HStack(spacing: 4) {
                if own { Image(systemName: "hand.point.up.left.fill").font(.app(.caption2)) }
                Text(text)
            }
            .font(.app(.subheadline, weight: .semibold).monospacedDigit())
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(minHeight: 32)
            .foregroundStyle(lit ? RewindPalette.goldInk(on: theme) : Color.quiet)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(lit ? RewindPalette.goldInk(on: theme).opacity(0.16) : Color.primary.opacity(0.05))
            }
            .contentShape(TapRoom(y: 6))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var outlook: some View {
        if let evaluation = explorer.evaluation {
            HStack(spacing: 6) {
                Text("Here: \(LineNarrator.outlook(evaluation.winningChances))")
                if level.showsNumbers {
                    Text(evaluation.label)
                        .monospacedDigit()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                }
            }
            .font(.app(.subheadline))
            .foregroundStyle(.quiet)
        } else if explorer.isThinking {
            Text("Stockfish is looking…").font(.app(.subheadline)).foregroundStyle(.quiet)
        }
    }

    /// The other side's best tries here (both sides' on Grandmaster), to follow instead.
    private var branches: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(explorer.playerToMove ? "Or you could play" : "If they try instead")
                .font(.app(.caption2, weight: .semibold))
                .tracking(1.2)
                .textCase(.uppercase)
                .foregroundStyle(.quiet)
            ForEach(explorer.branches) { branch in
                Button {
                    onTouch()
                    withAnimation(.snappy) { explorer.follow(branch) }
                } label: {
                    HStack(spacing: 10) {
                        Text(branch.san)
                            .font(.app(.subheadline, weight: .semibold))
                            .frame(minWidth: 54, alignment: .leading)
                        Text(branch.note)
                            .font(.app(.subheadline))
                            .foregroundStyle(.quiet)
                        Spacer(minLength: 4)
                        if level.showsNumbers {
                            Text(branch.evaluation.label)
                                .font(.app(.caption, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.quiet)
                        }
                        Image(systemName: "arrow.turn.down.right")
                            .font(.app(.caption, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            roundButton("chevron.left", label: "Previous move", disabled: explorer.cursor == 0) {
                explorer.stepBack()
            }
            roundButton(isPlaying ? "pause.fill" : "play.fill", label: isPlaying ? "Pause" : "Play the line", disabled: false) {
                if isPlaying { onTouch() } else { onPlay() }
            }
            roundButton("chevron.right", label: "Next move", disabled: explorer.atEnd) {
                explorer.stepForward()
            }
            Spacer(minLength: 4)
            if canTryIt {
                Button(action: onTryIt) {
                    Label("Try it myself", systemImage: "arrow.counterclockwise")
                        .font(.app(.subheadline, weight: .semibold))
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .foregroundStyle(Polish.pillInk(gilded: theme.screenTone != nil))
                        .background { MainPillFill(gilded: theme.screenTone != nil, plain: Color.primary.opacity(0.92)) }
                        // The metal takes no touches, so the whole capsule is named as the target.
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            } else {
                Label("Rewritten", systemImage: "checkmark.seal.fill")
                    .font(.app(.subheadline, weight: .semibold))
                    .foregroundStyle(RewindPalette.goldInk(on: theme))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func roundButton(_ symbol: String, label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            if symbol != "play.fill" && symbol != "pause.fill" { onTouch() }
            withAnimation(.easeInOut(duration: 0.3)) { action() }
        } label: {
            Image(systemName: symbol)
                .font(.app(.footnote, weight: .bold))
                .frame(width: 44, height: 44)
                .background(Circle().fill(theme.trainingAccent.opacity(0.12)))
                .overlay { Circle().strokeBorder(theme.trainingAccent.opacity(0.35), lineWidth: 0.75) }
        }
        .tint(.primary)
        .disabled(disabled)
        .accessibilityLabel(label)
    }
}

// MARK: Small parts

/// Fades the last few points of a scrolling area, so words that run on show they do.
private struct FadingBottom: View {
    var body: some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 12)
        }
    }
}

private struct CardButton: View {
    let title: String
    let symbol: String
    var prominent = false
    /// On a gold look the prominent button is cut from the main button's gold, as on every screen.
    var gilded = false
    var accent: Color = .primary
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme
    /// As tall for every symbol, so the words under them stand on one line.
    @ScaledMetric(relativeTo: .body) private var symbolRoom: CGFloat = 22

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let golden: Bool = prominent && gilded
        let ink: AnyShapeStyle = golden ? AnyShapeStyle(Polish.onMetal)
            : (prominent ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.app(.body, weight: .semibold))
                    .frame(height: symbolRoom)
                Text(title).font(.app(.footnote, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(ink)
            .background {
                if golden {
                    PolishedFill(shape: shape, quiet: true)
                } else {
                    shape.fill(prominent ? AnyShapeStyle(Color.primary.opacity(0.92))
                                         : AnyShapeStyle(Color.primary.opacity(scheme == .dark ? 0.05 : 0.03)))
                }
            }
            .overlay {
                // The quiet button is a well with the page's fine gilded edge, not a grey slab.
                if !prominent { PolishedEdge(shape: shape, edge: .well) }
            }
            // The metal takes no touches, so the whole card is named as the target.
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }
}
