import ChessKit
import SwiftUI

/// Which side the player wants against the computer.
enum SideChoice: String, CaseIterable, Identifiable {
    case white, black, random

    var id: Self { self }

    var color: Piece.Color {
        switch self {
        case .white: return .white
        case .black: return .black
        case .random: return Bool.random() ? .white : .black
        }
    }
}

/// Picks the rival, the side, the clock and hints, then starts the game.
///
/// Side, clock and hints live in one card. A row shows its
/// current choice; tapping it unfolds the options in place, and picking one
/// folds it back up. Nothing is kept until the game starts: Cancel, or closing
/// the sheet, leaves every choice as it was.
struct NewGameSheet: View {
    /// The rows of the match card.
    private enum MatchRow {
        case side, clock, stake
    }

    let theme: BoardTheme
    /// The rival of a game in progress that starting a new one would cost, so the person is asked first.
    let forfeits: String?
    let start: (MatchController.Setup) -> Void
    /// Opens Challenge a friend instead. Nil hides the row.
    var challenge: (() -> Void)? = nil
    /// Opens Play online instead. Nil hides that row.
    var online: (() -> Void)? = nil
    /// Players waiting online now, for the Play online row.
    var onlineWaiting: Int? = nil

    @AppStorage("setup.side") private var side: SideChoice = .white
    @AppStorage("setup.level") private var level: MatchController.Level = .club
    @AppStorage("setup.clock") private var timeControl: TimeControl = .unlimited
    @AppStorage("showBestMoves") private var showBestMoves = false
    /// Hints switched off here: the game screen leaves out the Hints button too, so there is
    /// nothing to peek at (Alex, 2026-11-12). Turning hints back on anywhere clears it.
    @AppStorage("hintsHidden") private var hintsHidden = false

    @AppStorage("haptics") private var hapticsOn = true

    /// The choices on the sheet, kept only when the game starts.
    @State private var draftSide: SideChoice
    @State private var draftLevel: MatchController.Level
    @State private var draftClock: TimeControl
    @State private var draftHints: Bool
    /// The piece the player means to put on the line. Never remembered: every stake is chosen afresh.
    @State private var draftStake: ArmySlot?
    /// The army, for On the line. Absent in tests that draw the sheet without one.
    @Environment(ArmyStore.self) private var army: ArmyStore?
    @State private var scrolledLevel: MatchController.Level?
    @State private var carouselReady = false
    @State private var openRow: MatchRow?
    @State private var confirmingForfeit = false
    /// The chosen rival's own page is open over the sheet.
    @State private var showingRivalPage = false
    /// His page's Play was pressed: the game starts once the page has closed.
    @State private var playAfterPage = false
    /// The saved games, for what the rival remembers. Absent in tests that draw the sheet alone.
    @Environment(GameVault.self) private var vault: GameVault?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Which rivals are open: each waits until the one before it is beaten (Alex, 2026-11-08).
    private let defaults: UserDefaults
    private var ladder: RivalLadder { RivalLadder.live(defaults) }

    /// `stakesOpen` and `stake` are for pictures: On the line unfolded, with a piece already picked.
    init(theme: BoardTheme, forfeits: String? = nil, defaults: UserDefaults = .standard,
         stakesOpen: Bool = false, stake: ArmySlot? = nil,
         start: @escaping (MatchController.Setup) -> Void, challenge: (() -> Void)? = nil,
         online: (() -> Void)? = nil, onlineWaiting: Int? = nil) {
        _openRow = State(initialValue: stakesOpen ? .stake : nil)
        _draftStake = State(initialValue: stake)
        self.theme = theme
        self.forfeits = forfeits
        self.start = start
        self.challenge = challenge
        self.online = online
        self.onlineWaiting = onlineWaiting
        self.defaults = defaults
        let ladder = RivalLadder.live(defaults)
        let saved = (defaults.object(forKey: "setup.level") as? Int).flatMap { MatchController.Level(rawValue: $0) }
        let level = saved.map { ladder.isOpen($0) ? $0 : ladder.current } ?? ladder.current
        _draftSide = State(initialValue: defaults.string(forKey: "setup.side").flatMap { SideChoice(rawValue: $0) } ?? .white)
        _draftLevel = State(initialValue: level)
        _draftClock = State(initialValue: defaults.string(forKey: "setup.clock").flatMap { TimeControl(rawValue: $0) } ?? .unlimited)
        _draftHints = State(initialValue: defaults.object(forKey: "showBestMoves") as? Bool ?? false)
        _scrolledLevel = State(initialValue: level)
    }

    /// The choices from last time, for when the sheet is closed without starting.
    static func savedSetup(_ defaults: UserDefaults = .standard) -> MatchController.Setup {
        let side = defaults.string(forKey: "setup.side").flatMap { SideChoice(rawValue: $0) } ?? .white
        let ladder = RivalLadder(defaults: defaults)
        let saved = (defaults.object(forKey: "setup.level") as? Int).flatMap { MatchController.Level(rawValue: $0) }
        let level = saved.map { ladder.isOpen($0) ? $0 : ladder.current } ?? ladder.current
        let clock = defaults.string(forKey: "setup.clock").flatMap { TimeControl(rawValue: $0) } ?? TimeControl.unlimited
        return MatchController.Setup(playerColor: side.color, level: level, timeControl: clock)
    }

    private var accent: Color { theme.trainingAccent }

    /// Who the game would be against.
    private var draftRival: Rival { draftLevel.rival }

    /// Keeps the choices for next time, then starts the game.
    private func play() {
        side = draftSide
        level = draftLevel
        timeControl = draftClock
        showBestMoves = draftHints
        hintsHidden = !draftHints
        start(MatchController.Setup(playerColor: draftSide.color, level: draftLevel, timeControl: draftClock,
                                    stake: stake))
    }

    private func pickCrowd(_ level: MatchController.Level) {
        withAnimation(.snappy) {
            scrolledLevel = level
            draftLevel = level
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let challenge {
                        ChallengeEntryRow(theme: theme, action: challenge, online: online, waiting: onlineWaiting)
                    }

                    section("Rivals") {
                        rivalCarousel
                        dots
                        rivalPageRow
                    }

                    section("The match") {
                        matchCard
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 40)
                .animation(.spring(response: 0.42, dampingFraction: 0.86), value: openRow)
            }
            .sensoryFeedback(.selection, trigger: openRow) { _, _ in hapticsOn }
            .sensoryFeedback(.selection, trigger: draftLevel) { _, _ in hapticsOn }
            // The rows fade into the sheet just above the button, so no word is cut in half by it.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button {
                    if forfeits == nil { play() } else { confirmingForfeit = true }
                } label: {
                    Label(playTitle, systemImage: lockedBy == nil ? "play.fill" : "lock.fill")
                        .padding(.vertical, 2)
                }
                .disabled(lockedBy != nil)
                .buttonStyle(TrainingButtonStyle(theme: theme))
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
                .shadow(color: theme.glows ? accent.opacity(0.6) : .clear, radius: 14)
                .animation(.snappy, value: draftLevel)
                .padding(.top, 6)
                .trainingFootBack(theme, fade: 34)
                .confirmationDialog("Leave your game against \(forfeits?.midSentence ?? "your rival")?",
                                    isPresented: $confirmingForfeit, titleVisibility: .visible) {
                    Button("Resign and play \(draftRival.name.lowercasedFirstWord)", role: .destructive) { play() }
                    Button("Keep playing", role: .cancel) {}
                } message: {
                    Text("It counts as a loss.")
                }
            }
            .navigationTitle("New game")
            .navigationBarTitleDisplayMode(.inline)
            .sheetTitleBar("New game")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground {
            TrainingBackdrop(theme: theme)
        }
        .tint(accent)
        .screenScheme(theme)
        .sheet(isPresented: $showingRivalPage, onDismiss: playIfAsked) {
            RivalPage(level: draftLevel, games: vault?.games ?? [], ladder: ladder,
                      play: lockedBy != nil ? nil : {
                          playAfterPage = true
                          showingRivalPage = false
                      })
        }
    }

    /// His page's Play is this sheet's own: the same choices, and the same question first when
    /// a game in progress would be lost. It waits for the page to close, so nothing opens or
    /// closes over a page that is still on its way out.
    private func playIfAsked() {
        guard playAfterPage else { return }
        playAfterPage = false
        if forfeits == nil { play() } else { confirmingForfeit = true }
    }

    /// The door to the chosen rival's own page: how he plays, what he remembers, and the
    /// three marks to earn against him, shown here as crowns.
    private var rivalPageRow: some View {
        Button {
            showingRivalPage = true
        } label: {
            HStack(spacing: 10) {
                Text("How \(draftRival.name.lowercasedFirstWord) plays")
                    .font(.app(.subheadline, weight: .semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(0.8)
                    .contentTransition(.opacity)
                Spacer(minLength: 8)
                RivalMarkCrowns(earned: RivalMarks.earned(draftLevel, ladder: ladder), size: 13,
                                gold: draftRival.ink(on: theme))
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.secondary.opacity(0.7))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 50)
            .background {
                let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                shape
                    .fill(theme.screenIsDark ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)))
                    .overlay { PolishedEdge(shape: shape, edge: .card, dark: theme.screenIsDark) }
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
        .animation(.snappy, value: draftLevel)
        .accessibilityIdentifier("rival-page-row")
        .accessibilityLabel("How \(draftRival.name.lowercasedFirstWord) plays")
        .accessibilityHint("Opens his page: how he plays, what he remembers, and his three marks")
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: title)
            content()
        }
    }

    // MARK: The match card

    private var matchCard: some View {
        VStack(spacing: 0) {
            MatchRowButton(label: "Play as", value: sideName(draftSide), detail: nil, isOpen: openRow == .side,
                           theme: theme, icon: { sideIcon }) {
                toggle(.side)
            }
            if openRow == .side {
                HStack(spacing: 8) {
                    ForEach(SideChoice.allCases) { choice in
                        sideCard(choice)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 4)
                .padding(.bottom, 12)
                .transition(unfold)
            }
            rowDivider

            MatchRowButton(label: "Clock", value: draftClock.name, detail: draftClock.kind, isOpen: openRow == .clock,
                           theme: theme, icon: { Glyph(name: Glyphs.play, size: 22) }) {
                toggle(.clock)
            }
            if openRow == .clock {
                optionList {
                    ForEach(TimeControl.allCases) { control in
                        OptionRow(title: control.name, detail: control.detail, isOn: draftClock == control, theme: theme) {
                            choose { draftClock = control }
                        }
                    }
                }
            }
            rowDivider

            if draftLevel.allowsHelp {
                HintsRow(isOn: $draftHints, theme: theme)
            } else {
                NoHelpRow(theme: theme)
            }

            if army != nil {
                rowDivider
                MatchRowButton(label: "On the line", value: stakeValue, detail: nil, isOpen: openRow == .stake,
                               theme: theme, icon: { stakeIcon }) {
                    toggle(.stake)
                }
                if openRow == .stake {
                    stakePicker
                        .transition(unfold)
                }
            }
        }
        // The rows are clipped to the card; the card's own body is not, so on a light page it
        // can cast the soft warm shadow that lifts it (a clip around both cut that shadow off).
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .background {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            shape
                .fill(theme.screenIsDark ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)))
                .overlay { PolishedEdge(shape: shape, edge: .card, dark: theme.screenIsDark) }
                .shadow(color: theme.screenIsDark ? Color.clear : Polish.cast(dark: false), radius: 16, y: 6)
        }
    }

    /// The king of the chosen side, for the Play as row.
    @ViewBuilder
    private var sideIcon: some View {
        switch draftSide {
        case .white:
            PieceImage(piece: Piece(.king, color: .white, square: .e1), theme: theme, size: 24)
        case .black:
            PieceImage(piece: Piece(.king, color: .black, square: .e8), theme: theme, size: 24)
        case .random:
            ZStack {
                PieceImage(piece: Piece(.king, color: .black, square: .e8), theme: theme, size: 19)
                    .offset(x: 5, y: -2)
                PieceImage(piece: Piece(.king, color: .white, square: .e1), theme: theme, size: 19)
                    .offset(x: -5, y: 2)
            }
        }
    }

    private var rowDivider: some View {
        // A hairline that stops short of the gilded edge, as Home's rows do.
        Rectangle()
            .fill(Color.primary.opacity(0.14))
            .frame(height: 0.5)
            .padding(.leading, 58)
            .padding(.trailing, 14)
    }

    private var unfold: AnyTransition {
        .opacity.combined(with: .move(edge: .top))
    }

    private func optionList<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 2) { content() }
            .padding(.horizontal, 10)
            .padding(.top, 4)
            .padding(.bottom, 10)
            .transition(unfold)
    }

    private func toggle(_ row: MatchRow) {
        openRow = openRow == row ? nil : row
    }

    /// Applies a choice, then folds the row back up a beat later so the check is seen.
    private func choose(_ change: @escaping () -> Void) {
        let opened = openRow
        withAnimation(Motion.change) { change() }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            if openRow == opened { openRow = nil }
        }
    }

    // MARK: On the line

    /// Hints will be on in this game. Never against the Ashen King, who allows none.
    private var hintsCount: Bool { draftHints && draftLevel.allowsHelp }

    /// The stake that will count: the one picked, if it is still allowed with these choices.
    private var stake: ArmySlot? {
        guard let army, let draftStake, !hintsCount,
              army.canStake(draftStake, against: draftLevel) else { return nil }
        return draftStake
    }

    /// The piece the chosen rival is holding, if any: the next game against it is a rescue.
    private var prisoner: ArmySlot? { army?.prisoner(of: draftLevel) }

    /// The colour the army's pieces are drawn in here: the side picked, White for Random.
    private var armyColor: Piece.Color { draftSide == .black ? .black : .white }

    /// Who to beat first, when the rival in front is still locked.
    private var lockedBy: Rival? {
        ladder.isOpen(draftLevel) ? nil : MatchController.Level(rawValue: draftLevel.rawValue - 1)?.rival
    }

    private var playTitle: String {
        if let lockedBy { return RivalLadder.lockWords(draftLevel, beat: lockedBy.name.lowercasedFirstWord) }
        if let army, let stake { return "Play for \(army.displayName(of: stake))" }
        if let army, let prisoner { return "Rescue \(army.displayName(of: prisoner))" }
        return "Play \(draftRival.name.lowercasedFirstWord)"
    }

    private var stakeValue: String {
        if let army, let stake { return army.displayName(of: stake) }
        if let army, let prisoner { return "Rescue \(army.displayName(of: prisoner))" }
        return "Nothing"
    }

    @ViewBuilder
    private var stakeIcon: some View {
        if let slot = stake ?? prisoner {
            PieceImage(piece: Piece(slot.kind, color: armyColor, square: .a1), theme: theme, size: 24)
        } else {
            Glyph(name: Glyphs.army, size: 22)
        }
    }

    /// Why nothing can go on the line right now, if that's the case.
    private var stakeBlocked: String? {
        guard let army else { return nil }
        let rival = draftLevel.rival.name
        if let prisoner {
            return "\(rival) \(rival.agreeing("is", "are")) holding \(army.displayName(of: prisoner, capitalized: false)). Win this game to get it back. Nothing else can go on the line against \(rival.midSentence) until then."
        }
        if army.stakeable.isEmpty {
            return "Pieces earn a name at Veteran (25 XP). Named pieces can go on the line."
        }
        if hintsCount {
            return "Turn hints off to put a piece on the line."
        }
        return nil
    }

    private var stakePicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let reason = stakeBlocked {
                Text(reason)
                    .font(.app(.footnote))
                    .foregroundStyle(.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let army {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        stakeCard(nil, army: army)
                        ForEach(army.stakeable) { slot in
                            stakeCard(slot, army: army)
                        }
                    }
                    .padding(.vertical, 2)
                }
                Text("Win: double XP and a trophy from \(draftLevel.rival.name.midSentence). Lose: \(draftLevel.rival.name) \(draftLevel.rival.name.agreeing("keeps", "keep")) the piece until you beat \(draftLevel.rival.name.midSentence) again.")
                    .font(.app(.footnote))
                    .foregroundStyle(.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 12)
    }

    private func stakeCard(_ slot: ArmySlot?, army: ArmyStore) -> some View {
        let isSelected = stake == slot
        let record = slot.map { army.record(for: $0) }
        let name = slot.map { army.displayName(of: $0) } ?? "Nothing"
        return Button {
            choose { draftStake = slot }
        } label: {
            VStack(spacing: 4) {
                Group {
                    if let slot, let record {
                        let piece = Piece(slot.kind, color: armyColor, square: .a1)
                        PieceImage(piece: piece, theme: theme, size: 40)
                            .modifier(VeteranAura(rank: record.rank, piece: piece, theme: theme, size: 40, onBoard: false))
                    } else {
                        Image(systemName: "minus")
                            .font(.display(.title3, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(height: 42)
                // The whole name, never cut (Alex, 2026-12-10): two lines for "Queen's Bishop".
                Text(name)
                    .font(.app(.caption, weight: .bold))
                    .foregroundStyle(isSelected ? accent : Color.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                Text(record.map { "\($0.rank.title) · \($0.xp) XP" } ?? "Just play")
                    .font(.app(.caption2))
                    .foregroundStyle(.quiet)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 4)
            .frame(width: 96)
            .frame(minHeight: 96)
            .background(card(selected: isSelected, color: accent, glow: theme.glows ? accent : nil))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(slot == nil ? "Nothing on the line" : "Put \(name) on the line")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: Rivals

    private var rivalCarousel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            // One card fills the width between the margins and the next waits off the edge (Alex
            // picked A, 2026-11-30): the half card that peeked in from the side is gone. The
            // container's length is already inside the 20 pt margins.
            LazyHStack(spacing: 24) {
                ForEach(Rival.all) { rival in
                    RivalCard(rival: rival, isSelected: draftLevel == rival.level, theme: theme,
                          holding: army?.prisoner(of: rival.level).map { army?.displayName(of: $0) ?? "" },
                          lockedBy: ladder.isOpen(rival.level) ? nil
                              : MatchController.Level(rawValue: rival.level.rawValue - 1)?.rival,
                          marks: RivalMarks.earned(rival.level, ladder: ladder),
                          record: RivalRecord.of(rival.level, in: vault?.games ?? []))
                        .containerRelativeFrame(.horizontal) { length, _ in length }
                        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.94)
                                .opacity(phase.isIdentity ? 1 : 0.6)
                        }
                        .id(rival.level)
                        .onTapGesture { pickCrowd(rival.level) }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { pickCrowd(rival.level) }
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, 8)
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $scrolledLevel)
        .scrollClipDisabled()
        .safeAreaPadding(.horizontal, 20)
        .padding(.horizontal, -20)
        .task {
            let target = draftLevel
            scrolledLevel = target
            await Task.yield()
            scrolledLevel = target
            carouselReady = true
        }
        .onChange(of: scrolledLevel) { _, scrolled in
            guard carouselReady else { return }
            if let scrolled, scrolled != draftLevel {
                withAnimation(.snappy) {
                    draftLevel = scrolled
                }
            }
        }
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(Rival.all) { rival in
                let isOn = rival.level == draftLevel
                Capsule()
                    .fill(isOn ? rival.ink(on: theme) : rival.ink(on: theme).opacity(0.25))
                    .frame(width: isOn ? 18 : 6, height: 6)
                    .shadow(color: isOn && theme.glows ? rival.hue.opacity(0.8) : .clear, radius: 6)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: draftLevel)
        .accessibilityHidden(true)
    }

    // MARK: Side

    private func sideCard(_ choice: SideChoice) -> some View {
        let isSelected = draftSide == choice
        let color: Color
        let glow: Color?
        switch choice {
        case .white:
            color = theme.whiteSide
            glow = theme.whiteGlow
        case .black:
            color = theme.blackSide
            glow = theme.blackGlow
        case .random:
            color = accent
            glow = theme.glows ? accent : nil
        }
        return Button {
            choose { draftSide = choice }
        } label: {
            VStack(spacing: 4) {
                sideArt(choice)
                    .frame(height: 46)
                Text(sideName(choice))
                    .font(.app(.caption, weight: .bold))
                    .foregroundStyle(isSelected ? color : Color.quiet)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 84)
            .background(card(selected: isSelected, color: color, glow: glow))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play as \(sideName(choice))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func sideArt(_ choice: SideChoice) -> some View {
        switch choice {
        case .white:
            PieceImage(piece: Piece(.king, color: .white, square: .e1), theme: theme, size: 44)
        case .black:
            PieceImage(piece: Piece(.king, color: .black, square: .e8), theme: theme, size: 44)
        case .random:
            ZStack {
                PieceImage(piece: Piece(.king, color: .black, square: .e8), theme: theme, size: 34)
                    .offset(x: 8, y: -4)
                PieceImage(piece: Piece(.king, color: .white, square: .e1), theme: theme, size: 34)
                    .offset(x: -8, y: 4)
            }
        }
    }

    /// White and Black, as in any chess game. Neon keeps its own colours' names.
    private func sideName(_ choice: SideChoice) -> String {
        switch choice {
        case .white: return theme.glows ? theme.whiteName : "White"
        case .black: return theme.glows ? theme.blackName : "Black"
        case .random: return "Random"
        }
    }

    private func card(selected: Bool, color: Color, glow: Color?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return shape
            .fill(selected ? color.opacity(0.1) : Color.primary.opacity(theme.screenIsDark ? 0.05 : 0.03))
            .overlay {
                if selected {
                    shape.strokeBorder(color, lineWidth: 1.5)
                } else {
                    PolishedEdge(shape: shape, edge: .well, dark: theme.screenIsDark)
                }
            }
            .shadow(color: selected ? (glow ?? color).opacity(theme.glows ? 0.45 : 0.25) : .clear, radius: 12)
    }
}

/// One rival in the carousel: his face, name, rating, a line about his style, and strength bars.
private struct RivalCard: View {
    let rival: Rival
    let isSelected: Bool
    let theme: BoardTheme
    /// The name of the player's piece this rival is holding (On the line), if any.
    var holding: String? = nil
    /// The rival to beat first, while this one is locked.
    var lockedBy: Rival? = nil
    /// Your crowns against him.
    var marks: Set<RivalMark> = []
    /// Your record against him, nil before a first game.
    var record: RivalRecord? = nil

    private var holdingNote: String {
        holding.map { " Holding your \($0)." } ?? ""
    }

    private var lockNote: String {
        lockedBy == nil ? "" : " Locked. \(lockWords)."
    }

    /// "Beat the hunter or reach 1600": what opens the rival in front.
    private var lockWords: String {
        lockedBy.map { RivalLadder.lockWords(after: $0, beat: $0.name.lowercasedFirstWord) } ?? ""
    }

    @ViewBuilder
    private var bottomLine: some View {
        if lockedBy != nil {
            // Two lines: "Beat the Berserker or reach 2000" is wider than the card's column on
            // most phones, and one line cut off the rating that opens him.
            Label(lockWords, systemImage: "lock.fill")
                .font(.app(.caption, weight: .bold))
                .foregroundStyle(.quiet)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        } else if let holding {
            Label("Holding \(holding)", systemImage: "lock.fill")
                .font(.app(.caption, weight: .bold))
                .foregroundStyle(rival.ink(on: theme))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        } else {
            // The red bars say "Danger" beside them, unless a long record needs the room.
            ViewThatFits(in: .horizontal) {
                standing(dangerNamed: true)
                standing(dangerNamed: false)
            }
        }
    }

    /// Your three crowns against him, your record, and how dangerous he is.
    private func standing(dangerNamed: Bool) -> some View {
        HStack(spacing: 10) {
            RivalMarkCrowns(earned: marks, size: 13, dim: rival.ink(on: theme).opacity(0.28),
                            gold: rival.ink(on: theme))
            Text(record?.words ?? "No games yet")
                .font(.app(.caption, weight: .semibold).monospacedDigit())
                .foregroundStyle(.quiet)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(rival.ink(on: theme).opacity(0.1)))
            Spacer(minLength: 0)
            RivalDangerMeter(rival: rival, dark: theme.screenIsDark, label: dangerNamed)
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        // A living card (Alex picked A "living gates" with C's danger meter and record, 2026-11-30;
        // no good or bad tags): the rival's face from his film with his weather moving behind
        // him, his rank medal, name, level and Elo across the whole width (never cut), his taunt
        // in his own letters, then your crowns and record and how dangerous he is. Every card has the
        // same lines in the same places.
        VStack(alignment: .leading, spacing: 0) {
            RivalFaceBand(film: RivalFilm.of(rival.level), height: 150, weather: lockedBy == nil, moves: isSelected)
                .saturation(lockedBy == nil ? 1 : 0)
                .opacity(lockedBy == nil ? 1 : 0.55)
                // The picture melts into the card, so the name below sits on calm ground.
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.55),
                                             .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay {
                    if lockedBy != nil {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.5), radius: 4)
                    }
                }
            HStack(alignment: .bottom, spacing: 12) {
                RivalRankMedal(numeral: RivalFilm.of(rival.level).numeral, elo: rival.elo)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rival.name)
                        .font(.display(.title2, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    (Text(rival.level.name).foregroundStyle(rival.ink(on: theme)) + Text(" · Elo \(rival.elo)"))
                        .font(.app(.subheadline, weight: .semibold))
                        .foregroundStyle(.quiet)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.bottom, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, -30)
            VStack(alignment: .leading, spacing: 0) {
                RivalTauntLine(level: rival.level, dark: theme.screenIsDark, size: 17)
                    .frame(minHeight: 44, alignment: .topLeading)
                bottomLine
                    .frame(height: 32, alignment: .leading)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 12)
        }
        .background {
            shape
                .fill(theme.screenIsDark ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)))
        }
        .clipShape(shape)
        .overlay {
            if isSelected {
                // The rival's pale hue is made for a dark page; on a light one the
                // chosen card takes the page's gold, so it never looks fainter than the rest.
                shape.strokeBorder(rival.ink(on: theme), lineWidth: 1.5)
            } else {
                PolishedEdge(shape: shape, edge: .card, dark: theme.screenIsDark)
            }
        }
        .shadow(color: isSelected ? rival.ink(on: theme).opacity(theme.glows ? 0.4 : 0.25) : .clear, radius: 16)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .animation(.snappy, value: isSelected)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(rival.name), \(rival.level.name), \(rival.spokenElo). \(rival.blurb) \(record?.spoken ?? "No games yet").\(holdingNote)\(lockNote)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// One row of the match card: an icon, what it sets, and the current choice.
private struct MatchRowButton<Icon: View>: View {
    let label: String
    let value: String
    let detail: String?
    let isOpen: Bool
    let theme: BoardTheme
    @ViewBuilder let icon: () -> Icon
    let action: () -> Void

    private var accent: Color { theme.trainingAccent }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                GlyphTile(theme: theme, content: icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(label.uppercased())
                        .font(.app(.caption2, weight: .semibold))
                        .foregroundStyle(.quiet)
                        .tracking(1.2)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(value)
                            .font(.app(.callout, weight: .bold))
                            .foregroundStyle(.primary)
                            .contentTransition(.numericText())
                        if let detail {
                            Text(detail)
                                .font(.app(.footnote))
                                .foregroundStyle(.quiet)
                                .contentTransition(.opacity)
                        }
                    }
                    .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(isOpen ? accent : Color.secondary.opacity(0.7))
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
            }
            .padding(.leading, 12)
            .padding(.trailing, 14)
            // In big letters the two lines keep the same air from the row's edges as the Hints row's.
            .padding(.vertical, 9)
            .frame(minHeight: 60)
            .background(isOpen ? Color.primary.opacity(theme.screenIsDark ? 0.04 : 0.03) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label): \(value)")
        .accessibilityHint(isOpen ? "Closes the choices" : "Shows the choices")
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }
}

/// Hints on or off, as a switch right on the row: no unfolding, one tap.
/// In place of the Hints switch against the Ashen King: his one rule (Alex, 2026-12-10).
private struct NoHelpRow: View {
    let theme: BoardTheme

    var body: some View {
        HStack(spacing: 12) {
            GlyphTile(theme: theme) { Glyph(name: Glyphs.hintsOff, size: 22) }
            VStack(alignment: .leading, spacing: 2) {
                Text("HINTS")
                    .font(.app(.caption2, weight: .semibold))
                    .foregroundStyle(.quiet)
                    .tracking(1.2)
                Text("The King allows no takebacks.")
                    .font(.app(.callout, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text("No Undo, no hints and no engine lines in this game.")
                    .font(.app(.caption))
                    .foregroundStyle(.quiet)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 12)
        .padding(.trailing, 14)
        .padding(.vertical, 9)
        .frame(minHeight: 60)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("new-game-no-help")
    }
}

private struct HintsRow: View {
    @Binding var isOn: Bool
    let theme: BoardTheme
    @AppStorage("haptics") private var hapticsOn = true

    private var accent: Color { theme.trainingAccent }

    var body: some View {
        HStack(spacing: 12) {
            GlyphTile(theme: theme) { Glyph(name: isOn ? Glyphs.hints : Glyphs.hintsOff, size: 22) }
            VStack(alignment: .leading, spacing: 2) {
                Text("HINTS")
                    .font(.app(.caption2, weight: .semibold))
                    .foregroundStyle(.quiet)
                    .tracking(1.2)
                Text(isOn ? "\(Coach.current.name) shows your best move" : "Off. No hints or picks from \(Coach.current.name).")
                    .font(.app(.callout, weight: .bold))
                    .foregroundStyle(.primary)
                    // Two lines: the off line is wider than its room on the narrower phones.
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .contentTransition(.opacity)
            }
            Spacer(minLength: 0)
            Toggle("Hints", isOn: $isOn.animation(.snappy))
                .labelsHidden()
                .tint(theme.trainingFill)
        }
        .padding(.leading, 12)
        .padding(.trailing, 14)
        // The line on a second row keeps its air from the row's edges.
        .padding(.vertical, 9)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.snappy) { isOn.toggle() } }
        .sensoryFeedback(.selection, trigger: isOn) { _, _ in hapticsOn }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Hints")
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { isOn.toggle() }
    }
}

/// One choice inside an unfolded row, with a line about it and a check when chosen.
private struct OptionRow: View {
    let title: String
    let detail: String
    let isOn: Bool
    let theme: BoardTheme
    let action: () -> Void

    private var accent: Color { theme.trainingAccent }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.app(.subheadline, weight: .semibold))
                        .foregroundStyle(isOn ? Color.primary : Color.primary.opacity(0.85))
                    Text(detail)
                        .font(.app(.caption2))
                        .foregroundStyle(.quiet)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                ZStack {
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1.5)
                        .opacity(isOn ? 0 : 1)
                    Circle()
                        .fill(accent)
                        .shadow(color: theme.glows ? accent.opacity(0.6) : .clear, radius: 6)
                        .overlay {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(theme.screenIsDark ? Color.black : Color.white)
                        }
                        .scaleEffect(isOn ? 1 : 0.4)
                        .opacity(isOn ? 1 : 0)
                }
                .frame(width: 22, height: 22)
            }
            .padding(.leading, 12)
            .padding(.trailing, 10)
            .padding(.vertical, 6)
            .frame(minHeight: 50)
            .background {
                let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                shape
                    .fill(isOn ? accent.opacity(0.1) : .clear)
                    .overlay { shape.strokeBorder(isOn ? accent.opacity(0.35) : .clear, lineWidth: 1) }
                    .shadow(color: isOn && theme.glows ? accent.opacity(0.12) : .clear, radius: 10)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.25), value: isOn)
        .accessibilityLabel("\(title). \(detail)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

#Preview("Neon") {
    NewGameSheet(theme: .neon) { _ in }
}

#Preview("Fabergé") {
    NewGameSheet(theme: .faberge) { _ in }
}
