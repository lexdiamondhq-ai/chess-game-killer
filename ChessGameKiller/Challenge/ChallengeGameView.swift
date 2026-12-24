import ChessKit
import SwiftUI
import UIKit

/// A friend game, in the locked-in honed-travertine & porcelain editorial finish: serene warm stone
/// backdrop, borderless serif top bar, elevated porcelain player bars above and below the 3D walnut
/// board, clean move strip with Last Move replay and Tilted/Flat switch, and a slender floating
/// frosted-porcelain dock (Draw, Resign, Chat, Flip). Before the friend joins it is the lobby,
/// waiting with the code; once over, the end card with Rematch.
/// No hints, no coach, no analysis and no undo: a fair game.
struct ChallengeGameView: View {
    let game: OnlineGame
    let theme: BoardTheme

    @Environment(ChallengeCenter.self) private var center
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("sculpted3D") private var sculpted3D = true
    @AppStorage(BoardTilt.storageKey) private var tilt = BoardTilt.tilted
    @AppStorage("haptics") private var hapticsOn = true
    @State private var confirming: Confirmation?
    @State private var copied = false
    /// The chat sheet is open over the game.
    @State private var chatting = false
    /// "Try again" on a game that would not open is fetching it now.
    @State private var retrying = false
    /// How far VoiceOver has been told the game: the moves on the board, and its ending.
    @State private var spokenPly = 0
    @State private var spokenOver = false

    enum Confirmation: Identifiable {
        case resign, abort, leave, cancelChallenge, reportName, reportCheating, reportChat, block

        var id: Self { self }
    }

    private static let spacing: CGFloat = 10
    private static let plateHeight: CGFloat = 58
    private static let ribbonHeight: CGFloat = 34
    /// As on the game screen: the board stops growing here, and so does the column around it.
    private static let maxBoardSide: CGFloat = 680

    /// Keep the locked-in warm honed-travertine light presentation on all non-Neon boards even
    /// when the app's chrome defaults to Dark Obsidian.
    private var boardScheme: ColorScheme { theme.glows ? colorScheme : .light }

    // The body is split in two, with the haptic conditions as functions, so the
    // compiler can type-check it in reasonable time.
    var body: some View {
        screen
            .preferredColorScheme(theme.glows ? nil : .light)
            .environment(\.colorScheme, boardScheme)
            .confirmationDialog(confirmTitle, isPresented: confirmingBinding, titleVisibility: .visible,
                                presenting: confirming) { item in
                confirmActions(item)
            } message: { item in
                Text(confirmMessage(item))
            }
            .sensoryFeedback(.warning, trigger: game.toast?.id, condition: warningBuzz)
            .sensoryFeedback(.success, trigger: game.phase, condition: joinedBuzz)
            .sensoryFeedback(.impact(weight: .medium), trigger: game.drawOfferedToMe, condition: drawOfferBuzz)
            .animation(.snappy(duration: 0.35), value: game.phase)
            .onAppear { game.refreshIdleTimer() }
            .sheet(isPresented: $chatting) {
                FriendChatSheet(game: game, theme: theme)
            }
            .onChange(of: chatting) { _, open in game.chatOpen = open }
            .onChange(of: BoardView.playsIn3D(boardTheme, setting: sculpted3D), initial: true) { _, threeD in
                game.timeSounds(threeD: threeD)
            }
    }

    private var screen: some View {
        Group {
            if game.phase == .loading {
                loading
            } else {
                GeometryReader { geo in
                    layout(in: geo.size)
                }
                .padding(.horizontal, 14)
            }
        }
        .overlay(alignment: .top) {
            notices
        }
        .overlay(alignment: .bottom) {
            fairPlayNotice
        }
        .safeAreaInset(edge: .top, spacing: 6) {
            topBar
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            foot
        }
        .background {
            FriendMarble(theme: theme)
        }
        .onChange(of: game.match.game.plyCount) { _, _ in announceToVoiceOver() }
        .onChange(of: game.phase) { _, _ in announceToVoiceOver() }
    }

    /// VoiceOver hears the other player's move as it lands, and how the game ended: "Maria played
    /// knight to f3", "Maria resigned. You win". Against a rival `ContentView` says the same. A move
    /// and an ending that arrive together are one announcement, so neither cuts the other off.
    private func announceToVoiceOver() {
        let model = game.match.game
        let ply = model.plyCount
        var move: String?
        if ply > spokenPly, game.phase != .loading, game.phase != .waiting,
           let played = model.lastPlayed, played.color == game.opponentSeat.color {
            move = OpponentMoveWords.move(by: game.opponentName, san: played.san, mover: played.mover, taken: played.taken)
        }
        spokenPly = ply
        var result: String?
        if game.phase == .over {
            if !spokenOver { result = game.resultHeadline }
            spokenOver = true
        } else {
            // A rematch on the same screen starts a new game to tell.
            spokenOver = false
        }
        guard let words = OpponentMoveWords.announcement(move: move, result: result) else { return }
        Spoken.now(words)
    }

    /// A warning buzz with a notice that matters, such as a screenshot.
    private func warningBuzz(_ old: Int?, _ new: Int?) -> Bool {
        guard hapticsOn, let toast = game.toast else { return false }
        return toast.isWarning
    }

    /// A tap on the wrist when the other side offers a draw.
    private func drawOfferBuzz(_ old: Bool, _ new: Bool) -> Bool {
        hapticsOn && new
    }

    /// A success buzz the moment the friend joins.
    private func joinedBuzz(_ old: OnlineGame.Phase, _ new: OnlineGame.Phase) -> Bool {
        guard hapticsOn else { return false }
        return old == .waiting && new == .playing
    }

    // MARK: Layout

    /// The board a friend game plays on: the player's look when it has a 3D board, else Gilded, so
    /// Playing a Friend always shows the 3D walnut board and its 3D | 2D switch (Alex's mockup,
    /// 2026-12-05; a flat-only look such as Classic hid both). Settings keeps the player's look.
    static func board(for theme: BoardTheme) -> BoardTheme {
        theme.sculptedLook == nil ? .named(.gilded) : theme
    }

    private var boardTheme: BoardTheme { Self.board(for: theme) }

    /// Which side sits at the top of the board: Black from White's side, and the other way round.
    private var topSeat: FriendSeat { game.match.isBoardFlipped ? .white : .black }

    private func layout(in size: CGSize) -> some View {
        let aspect = BoardView.aspect(boardTheme, setting: sculpted3D, framing: tilt.framing)
        let tallest = BoardView.tallestAspect(boardTheme, setting: sculpted3D, framing: tilt.framing)
        let fixed = Self.plateHeight * 2 + Self.ribbonHeight + Self.spacing * 4
        let spare = max(0, size.height - fixed)
        let width = max(0, min(size.width, spare * aspect, Self.maxBoardSide))
        // Let a 3D walnut board use its full tall framing cleanly so the board is the centerpiece
        // without leaving a dead marble gap above the floating dock.
        let naturalHeight = width / max(aspect, 0.01)
        let maxTallHeight = width / max(tallest, 0.01)
        let boardHeight = min(maxTallHeight, max(naturalHeight, min(spare - 16, maxTallHeight)))
        let left = max(0, spare - boardHeight)
        return VStack(spacing: Self.spacing) {
            Color.clear.frame(height: left * 0.28)
            FriendPlate(game: game, seat: topSeat, theme: theme)
                .frame(height: Self.plateHeight)
            BoardView(match: game.match, theme: boardTheme, framing: tilt.framing,
                      walnutSlab: !theme.glows, frameLabel: theme.frameLabel(on: boardScheme))
                .frame(width: width, height: boardHeight)
            bottomPlate
                .frame(height: Self.plateHeight)
            // While you wait, the card with your code stands here and there are no moves yet: the
            // row's corners stuck out behind the card.
            moveStrip
                .frame(height: Self.ribbonHeight)
                .opacity(game.phase == .waiting ? 0 : 1)
                .allowsHitTesting(game.phase != .waiting)
                .accessibilityHidden(game.phase == .waiting)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: Self.maxBoardSide)
        .frame(maxWidth: .infinity)
        .animation(.snappy(duration: 0.45), value: topSeat)
    }

    /// Move ribbon and the 3D / 2D view switch on clean porcelain capsules. (The Last move replay
    /// button was taken off on Alex's ask, 2026-12-05: their move still replays when you open the game.)
    private var moveStrip: some View {
        HStack(spacing: 8) {
            MoveRibbon(moves: game.ribbon, theme: theme, isOver: game.phase == .over)
                .padding(.horizontal, 14)
                .frame(maxHeight: .infinity)
                .background { FriendPorcelainSurface(shape: Capsule()) }
            BoardViewSwitch(theme: boardTheme, gilded: false, short: true)
        }
    }

    private var bottomPlate: some View {
        FriendPlate(game: game, seat: topSeat.opposite, theme: theme)
            // Confirm moves: while a move waits, the gold Play bar stands in the plate's place.
            .opacity(game.held == nil ? 1 : 0)
            .accessibilityHidden(game.held != nil)
            .overlay {
                if let held = game.held, game.phase == .playing {
                    // Your clock still runs while the move waits, so it stays in sight beside
                    // the bar (Alex's pick 7A, screen review 2026-11-19).
                    HStack(spacing: 10) {
                        PlayMoveBar(san: held.san, spoken: words(of: held), theme: theme,
                                    play: { game.playHeld() }, takeBack: { game.takeBackHeld() })
                        if game.clock != nil {
                            FriendClockBox(game: game, seat: game.seat, theme: theme)
                                .fixedSize()
                        }
                    }
                    .padding(.horizontal, 4)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .animation(.snappy(duration: 0.25), value: game.held)
    }

    /// The waiting move in words, as the other player's moves are said. It already stands on the board.
    private func words(of held: OnlineGame.PendingMove) -> String {
        guard let played = game.match.game.lastPlayed, played.uci == held.uci else { return held.san }
        return HintWords.phrase(for: played)
    }

    private var loading: some View {
        VStack(spacing: 16) {
            if let problem = game.loadProblem {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(theme.friendGameAccent)
                    .frame(width: 64, height: 64)
                    .challengeGlass(Circle())
                Text(problem)
                    .font(theme.challengeFont(16, .medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    guard !retrying else { return }
                    retrying = true
                    Task {
                        await game.refresh()
                        retrying = false
                    }
                } label: {
                    if retrying {
                        ProgressView()
                    } else {
                        Text("Try again")
                    }
                }
                .buttonStyle(ChallengeButtonStyle(kind: .glass, theme: theme, height: 46))
                .frame(maxWidth: 220)
                .disabled(retrying)
            } else {
                // Most games open in a blink: the loader shows only when one doesn't.
                Group {
                    KnightWait(size: 44)
                    Text("Opening the game…")
                        .font(theme.challengeFont(15))
                        .foregroundStyle(.quiet)
                }
                .modifier(LateFadeIn())
            }
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: The bar across the top

    private var topBar: some View {
        let headline = game.phase == .waiting ? "Play a friend" : "vs \(game.opponentName)"
        return FriendTopBar(headline: headline, pace: game.paceLabel, title: game.title, detail: connectionDetail, close: close) {
            // The invite links only while the friend hasn't come, and no Flip: it is in the dock,
            // as in a rival game (Alex's pick 11A, screen review 2026-11-19).
            if game.phase == .waiting || game.canReport || canSave {
                Menu {
                    // Saves the game for Analyze › Your games, during it or after (Alex, 2026-11-29).
                    if canSave, let vault = center.vault {
                        let saved = vault.isStarred(game.record.id)
                        Button {
                            vault.toggleStar(game.record.id)
                        } label: {
                            Label(saved ? "Saved for analysis" : "Save for analysis",
                                  systemImage: saved ? "star.fill" : "star")
                        }
                    }
                    if game.phase == .waiting {
                        Button {
                            UIPasteboard.general.string = ChallengeLink.inviteURL(for: game.code).absoluteString
                        } label: {
                            Label("Copy link", systemImage: "link")
                        }
                        Button {
                            ChallengeSharing.shared.share(invite) { _ in }
                        } label: {
                            Label("Share link", systemImage: "square.and.arrow.up")
                        }
                    }
                    if game.canReport {
                        Section("Report \(game.opponentName)") {
                            Button {
                                confirming = .reportName
                            } label: {
                                Label(game.reported.contains(.reportName) ? "Name reported" : "Offensive name",
                                      systemImage: "person.crop.circle.badge.exclamationmark")
                            }
                            .disabled(game.reported.contains(.reportName))
                            Button {
                                confirming = .reportCheating
                            } label: {
                                Label(game.reported.contains(.reportCheating) ? "Cheating reported" : "Cheating",
                                      systemImage: "exclamationmark.shield")
                            }
                            .disabled(game.reported.contains(.reportCheating))
                            Button {
                                confirming = .reportChat
                            } label: {
                                Label(game.reported.contains(.reportChat) ? "Chat reported" : "Offensive chat",
                                      systemImage: "exclamationmark.bubble")
                            }
                            .disabled(game.reported.contains(.reportChat))
                        }
                        // Block (App Store guideline 1.2): their chat is hidden and they can't reach this player again.
                        Section {
                            if game.blockedOpponent {
                                Button {
                                    Task { await game.unblockOpponent() }
                                } label: {
                                    Label("Unblock \(game.opponentName)", systemImage: "hand.raised.slash")
                                }
                            } else {
                                Button(role: .destructive) {
                                    confirming = .block
                                } label: {
                                    Label("Block \(game.opponentName)", systemImage: "hand.raised")
                                }
                            }
                        }
                    }
                } label: {
                    ChallengeBarIcon(symbol: "ellipsis")
                }
                .accessibilityLabel("More")
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    private var connectionDetail: String? {
        switch game.connection {
        case .offline: return "Reconnecting…"
        case .elsewhere: return "Open somewhere else"
        case .connecting, .live: return nil
        }
    }

    private var invite: ChallengeInviteContent {
        ChallengeInviteContent(game: game.record, name: center.playerName)
    }

    // MARK: Banners and toasts

    private var notices: some View {
        VStack(spacing: 8) {
            if game.connection == .elsewhere {
                HStack(spacing: 10) {
                    Image(systemName: "rectangle.on.rectangle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.friendGameAccent)
                    Text("This game is open somewhere else.")
                        .font(theme.challengeFont(14, .medium))
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button("Play here") {
                        game.playHere()
                    }
                    .font(theme.challengeFont(14, .semibold))
                    .foregroundStyle(theme.friendGameAccent)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background { FriendPorcelainSurface(shape: Capsule(style: .continuous)) }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            if let toast = game.toast {
                ChallengeToastView(toast: toast, theme: theme)
                    .id(toast.id)
                    .onTapGesture { game.dismissToast() }
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .frame(maxWidth: 560)
        .animation(.spring(response: 0.4, dampingFraction: 0.86), value: game.toast?.id)
        .animation(.spring(response: 0.4, dampingFraction: 0.86), value: game.connection)
    }

    /// How long the fair-play rules stay up when the player neither moves nor taps them: time to
    /// read three sentences, one of them a rule the player is held to.
    static let fairPlaySeconds: Double = 8

    /// The fair-play rules, at the start of a game. They stand under the board, over the move
    /// strip (still empty then), so the other side's name and clock stay in sight. They go at the
    /// player's first move, at a tap, or after `fairPlaySeconds`, fading out.
    private var fairPlayNotice: some View {
        Group {
            if game.showsFairPlay {
                banner(symbol: "checkmark.shield.fill", text: fairPlayLine, urgent: false) {
                    game.dismissFairPlay()
                }
                .transition(.opacity)
                .task {
                    // VoiceOver reads at its own pace: there the rules wait for a tap or the first move.
                    guard !UIAccessibility.isVoiceOverRunning else { return }
                    try? await Task.sleep(for: .seconds(Self.fairPlaySeconds))
                    guard !Task.isCancelled else { return }
                    game.dismissFairPlay()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .frame(maxWidth: 560)
        .animation(.easeInOut(duration: 0.6), value: game.showsFairPlay)
    }

    /// The fair-play rules, on the first screen of a game.
    private var fairPlayLine: String {
        var line = "Fair play: no hints or analysis."
        if game.isTimed {
            line += " If you leave, your clock keeps running."
        } else if let days = game.days {
            line += " You have \(DailyDays.label(days)) for each move: close the app between moves."
        }
        // Paired online: the server calls the game off if a first move doesn't come (play/PROTOCOL.md, firstMoveBy).
        if game.state?.firstMoveBy != nil {
            line += game.days == nil ? " Each side has a minute for its first move." : " Each side has a day for its first move."
        }
        return line + " \(game.opponentName) is told if you take a screenshot."
    }

    private func banner(symbol: String, text: String, urgent: Bool, dismiss: @escaping () -> Void) -> some View {
        Button(action: dismiss) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(urgent ? ChallengeColors.danger : theme.friendGameAccent)
                Text(text)
                    .font(theme.challengeFont(14, .medium))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background { FriendPorcelainSurface(shape: Capsule(style: .continuous)) }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(ChallengePressStyle())
        .accessibilityHint("Dismisses this message")
    }

    // MARK: The foot

    /// The dock keeps its footprint in every phase so the board never jumps; when a draw offer,
    /// lobby, or end card rises over the bottom, the dock hides cleanly underneath so labels
    /// never peek through.
    private var foot: some View {
        let showDock = game.phase == .playing && !game.drawOfferedToMe
        return dock
            .opacity(showDock ? 1 : 0)
            .allowsHitTesting(showDock)
            .accessibilityHidden(!showDock)
            // Room for the end card's second row, so it never stands over the moves or your plate.
            .padding(.top, canReview || (game.phase == .over && canSave) ? Self.reviewRow : 0)
            .overlay(alignment: .bottom) {
                Group {
                    if game.phase == .waiting {
                        lobbyCard
                    } else if game.phase == .over {
                        endCard
                    } else if game.drawOfferedToMe {
                        drawBanner
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            .animation(.spring(response: 0.42, dampingFraction: 0.86), value: game.drawOfferedToMe)
            .animation(.spring(response: 0.42, dampingFraction: 0.86), value: game.phase)
    }

    /// Slender floating frosted-porcelain bottom dock with delicate thin-stroke icons.
    private var dock: some View {
        HStack(spacing: 4) {
            FriendDockButton(title: drawTitle, symbol: "equal", isOn: game.drawOfferedByMe, theme: theme) {
                Task {
                    if game.drawOfferedToMe { await game.acceptDraw() } else { await game.offerDraw() }
                }
            }
            .disabled(game.drawOfferedByMe || game.sending != nil)
            FriendDockButton(title: game.endsAnyTime ? "End" : game.canAbort ? "Abort" : "Resign", symbol: "flag", theme: theme) {
                confirming = game.canAbort ? .abort : .resign
            }
            .disabled(game.sending != nil)
            if game.canChat {
                FriendDockButton(title: "Chat", symbol: "bubble.left", isOn: chatting,
                                 dot: game.unreadChat > 0, theme: theme) {
                    chatting = true
                }
                .accessibilityValue(game.unreadChat > 0 ? "\(game.unreadChat) new" : "")
            }
            FriendDockButton(title: "Flip", symbol: "arrow.2.squarepath", theme: theme) {
                withAnimation(.snappy) { game.match.flipBoard() }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background { FriendPorcelainSurface(shape: Capsule(style: .continuous)) }
        .frame(maxWidth: Self.maxBoardSide)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private var drawTitle: String {
        if game.drawOfferedByMe { return "Offered" }
        if game.drawOfferedToMe { return "Accept draw" }
        return "Draw"
    }

    private var drawBanner: some View {
        HStack(spacing: 12) {
            ChallengeAvatar(name: game.opponentName, theme: theme, size: 32)
            Text("\(game.opponentName) offers a draw")
                .font(theme.challengeFont(15, .semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 6)
            Button("Decline") {
                Task { await game.declineDraw() }
            }
            .buttonStyle(ChallengeButtonStyle(kind: .glass, theme: theme, height: 38))
            .fixedSize()
            Button("Accept") {
                Task { await game.acceptDraw() }
            }
            .buttonStyle(ChallengeButtonStyle(kind: .primary, theme: theme, height: 38))
            .fixedSize()
        }
        .disabled(game.sending != nil)
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.vertical, 12)
        .background { FriendPorcelainSurface(shape: RoundedRectangle(cornerRadius: 26, style: .continuous)) }
        .frame(maxWidth: 520)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var lobbyCard: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                WaitingDot(color: theme.friendGameAccent)
                Text("Waiting for your friend to join")
                    .font(theme.challengeFont(15, .semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 4) {
                Text(ChallengeLink.spaced(game.code))
                    .font(.system(size: 34, weight: .semibold, design: .monospaced))
                    .tracking(3)
                    .textSelection(.enabled)
                    .accessibilityLabel("Code \(game.code.map(String.init).joined(separator: " "))")
                Text(lobbyDetail)
                    .font(theme.challengeFont(13))
                    .foregroundStyle(.quiet)
            }
            HStack(spacing: 10) {
                Menu {
                    Button {
                        ChallengeSharing.shared.text(invite) { _ in }
                    } label: {
                        Label("Text", systemImage: "message")
                    }
                    Button {
                        ChallengeSharing.shared.mail(invite) { _ in }
                    } label: {
                        Label("Email", systemImage: "envelope")
                    }
                    Button {
                        ChallengeSharing.shared.share(invite) { _ in }
                    } label: {
                        Label("More…", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        ChallengeSharing.copy(invite)
                        withAnimation(.snappy) { copied = true }
                        Task { @MainActor in
                            try? await Task.sleep(for: .seconds(2))
                            withAnimation(.snappy) { copied = false }
                        }
                    } label: {
                        Label("Copy link", systemImage: "link")
                    }
                } label: {
                    Label(copied ? "Copied" : "Send again", systemImage: copied ? "checkmark" : "paperplane.fill")
                }
                .menuStyle(.button)
                .buttonStyle(ChallengeButtonStyle(kind: .primary, theme: theme, height: 46))
                Button {
                    confirming = .cancelChallenge
                } label: {
                    Text("Cancel challenge")
                }
                .buttonStyle(ChallengeButtonStyle(kind: .destructive, theme: theme, height: 46))
                .disabled(game.sending != nil)
            }
        }
        .padding(18)
        .challengeGlass(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .frame(maxWidth: 520)
        // As wide as the plates: on a small phone the card stands over yours and covers it cleanly.
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .sensoryFeedback(.success, trigger: copied) { _, new in hapticsOn && new }
    }

    /// "10+0 · You play White".
    private var lobbyDetail: String {
        "\(game.paceLabel) · You play \(game.seat.name)"
    }

    /// The result beside Rematch, in one row about the dock's height, so it takes the dock's place
    /// without covering the board or your plate. The close button in the top bar leaves.
    private var endCard: some View {
        // Worked out first, so the view below stays quick to type-check.
        let offered = rematchOffered
        let lineWeight: Font.Weight = offered ? .semibold : .regular
        let lineColor: Color = offered ? theme.friendGameAccent : .quiet
        return VStack(spacing: 8) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(game.resultHeadline ?? "Game over")
                        .font(theme.challengeFont(17, .bold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Text(endLine)
                        .font(theme.challengeFont(13, lineWeight))
                        .foregroundStyle(lineColor)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                endButton
                    .frame(width: 148)
            }
            .padding(.leading, 12)
            // A game that was really played can be looked back on, as a rival game can (Alex,
            // 2026-11-11, audit pick O1).
            if canReview || canSave {
                HStack(spacing: 8) {
                    if canReview {
                        Button {
                            center.review(game)
                        } label: {
                            Label("Review game", systemImage: "backward.circle")
                        }
                        .buttonStyle(ChallengeButtonStyle(kind: .glass, theme: theme, height: Self.reviewHeight))
                    }
                    if canSave { saveButton }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .challengeGlass(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .frame(maxWidth: 520)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .animation(.snappy(duration: 0.25), value: game.rematchStage)
    }

    /// The game was really played, with moves to look back on: not one aborted or never taken.
    private var canReview: Bool {
        guard game.phase == .over, let state = game.state, let result = state.result else { return false }
        return result.reason.wasPlayed && !state.moves.isEmpty
    }

    /// The game has moves, so it can be saved for Analyze › Your games.
    private var canSave: Bool {
        center.vault != nil && !(game.state?.moves.isEmpty ?? true)
    }

    /// ☆ Save beside Review game: keeps the game in Analyze › Your games for good.
    private var saveButton: some View {
        let saved = center.vault?.isStarred(game.record.id) == true
        return Button {
            withAnimation(.snappy) { center.vault?.toggleStar(game.record.id) }
        } label: {
            Label(saved ? "Saved" : "Save", systemImage: saved ? "star.fill" : "star")
        }
        .buttonStyle(ChallengeButtonStyle(kind: .glass, theme: theme, height: Self.reviewHeight))
        .frame(maxWidth: canReview ? 132 : .infinity)
        .sensoryFeedback(.selection, trigger: saved)
        .accessibilityLabel(saved ? "Saved for analysis" : "Save for analysis")
        .accessibilityIdentifier("saveForAnalysis")
    }

    private static let reviewHeight: CGFloat = 40
    /// How much taller Review game makes the end card than the dock it stands in for.
    private static let reviewRow: CGFloat = reviewHeight + 8

    /// The friend asked for a rematch and is waiting on you.
    private var rematchOffered: Bool { canRematch && game.rematchStage == .offered }

    /// Under the result: where the rematch stands, or how the game ended.
    private var endLine: String {
        guard canRematch else { return game.resultDetail }
        switch game.rematchStage {
        case .offered: return "\(game.opponentName) wants a rematch"
        case .asked where opponentLeft: return "\(game.opponentName) has left."
        case .asked: return "Rematch asked. Waiting for \(game.opponentName)."
        case .starting: return "Starting the rematch…"
        case .ready: return "The rematch is ready"
        case .none: return game.resultDetail
        }
    }

    /// Rematch when both players were there, else Done.
    @ViewBuilder
    private var endButton: some View {
        if canRematch {
            rematch
        } else {
            Button("Done") {
                center.dismiss()
            }
            .buttonStyle(ChallengeButtonStyle(kind: .glass, theme: theme))
        }
    }

    /// A rematch needs both players: not for a challenge nobody took.
    private var canRematch: Bool {
        guard let state = game.state else { return false }
        return state.white.seated && state.black.seated
    }

    /// The game is over and the other player has closed it: a rematch asked of them now would
    /// wait for good. (They can still ask for one themselves, which shows as an offer.)
    private var opponentLeft: Bool {
        guard game.phase == .over, canRematch, !game.isOnline(game.opponentSeat) else { return false }
        return game.rematchStage == .none || game.rematchStage == .asked
    }

    /// Paired in the lobby, where another opponent is one tap away. A friend's game keeps
    /// Rematch: the friend finds the ask when they next open the game.
    private var isLobbyGame: Bool { game.state?.online ?? false }

    /// The rematch half of the end card's row.
    @ViewBuilder
    private var rematch: some View {
        if opponentLeft, isLobbyGame {
            Button {
                center.playOnline()
            } label: {
                Label("New opponent", systemImage: "bolt.fill")
            }
            .buttonStyle(ChallengeButtonStyle(kind: .primary, theme: theme))
        } else if opponentLeft, game.rematchStage == .asked {
            Button("Done") {
                center.dismiss()
            }
            .buttonStyle(ChallengeButtonStyle(kind: .glass, theme: theme))
        } else {
            rematchStageButton
        }
    }

    @ViewBuilder
    private var rematchStageButton: some View {
        switch game.rematchStage {
        case .none:
            rematchButton("Rematch")
        case .offered:
            rematchButton("Accept")
        case .ready:
            rematchButton("Open")
        case .asked:
            rematchProgress("Waiting")
        case .starting:
            rematchProgress("Starting")
        }
    }

    private func rematchButton(_ title: String) -> some View {
        Button {
            Task { await game.askForRematch() }
        } label: {
            Label(title, systemImage: "arrow.triangle.2.circlepath")
        }
        .buttonStyle(ChallengeButtonStyle(kind: .primary, theme: theme))
        .disabled(game.sending != nil)
    }

    private func rematchProgress(_ title: String) -> some View {
        HStack(spacing: 8) {
            KnightWait(size: 18)
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .font(theme.challengeFont(15, .semibold))
        .foregroundStyle(.quiet)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 52)
        .challengeGlass(Capsule(style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: Leaving, resigning, cancelling

    private func close() {
        // Closing a timed game under way is leaving it: the clock runs on.
        if game.phase == .playing, game.isTimed {
            confirming = .leave
        } else {
            center.dismiss()
        }
    }

    private var confirmingBinding: Binding<Bool> {
        Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } })
    }

    private var confirmTitle: String {
        switch confirming {
        case .resign?: return "Resign this game?"
        case .abort?: return game.endsAnyTime ? "End this game?" : "Abort this game?"
        case .leave?: return "Leave the game?"
        case .cancelChallenge?: return "Cancel this challenge?"
        case .reportName?: return "Report \(game.opponentName)'s name?"
        case .reportCheating?: return "Report \(game.opponentName) for cheating?"
        case .reportChat?: return "Report \(game.opponentName)'s chat?"
        case .block?: return "Block \(game.opponentName)?"
        case nil: return ""
        }
    }

    private func confirmMessage(_ item: Confirmation) -> String {
        switch item {
        case .resign: return "\(game.opponentName) wins."
        case .abort:
            return game.endsAnyTime
                ? "This game has no clock, so it ends with no result. Nobody wins or loses."
                : "Neither of you has moved yet, so nobody wins or loses."
        case .leave:
            return "Your clock keeps running while you're away."
        case .cancelChallenge: return "The link stops working, and your friend can't join."
        case .reportName: return "Their name is hidden from now on, and we'll take a look."
        case .reportCheating: return "We'll take a look at this game."
        case .reportChat: return "The recent messages in this game are sent to us to read."
        case .block:
            return "Their messages are hidden. They can't challenge you, find you, or be matched with you online. You can unblock them from this menu."
        }
    }

    @ViewBuilder
    private func confirmActions(_ item: Confirmation) -> some View {
        switch item {
        case .resign:
            Button("Resign", role: .destructive) { Task { await game.resign() } }
            Button("Keep playing", role: .cancel) {}
        case .abort:
            // The dock and the question call it "End" in an online game with no clock.
            Button(game.endsAnyTime ? "End game" : "Abort", role: .destructive) { Task { await game.abort() } }
            Button("Keep playing", role: .cancel) {}
        case .leave:
            Button("Leave", role: .destructive) { center.dismiss() }
            Button("Keep playing", role: .cancel) {}
        case .cancelChallenge:
            Button("Cancel challenge", role: .destructive) { Task { await game.cancelChallenge() } }
            Button("Keep it open", role: .cancel) {}
        case .reportName:
            Button("Report name", role: .destructive) { Task { await game.reportOpponent(.reportName) } }
            Button("Cancel", role: .cancel) {}
        case .reportCheating:
            Button("Report cheating", role: .destructive) { Task { await game.reportOpponent(.reportCheating) } }
            Button("Cancel", role: .cancel) {}
        case .reportChat:
            Button("Report chat", role: .destructive) { Task { await game.reportOpponent(.reportChat) } }
            Button("Cancel", role: .cancel) {}
        case .block:
            Button("Block", role: .destructive) {
                chatting = false
                Task { await game.blockOpponent() }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

// MARK: - Confirm moves

/// The gold bar under the board while the player's move waits: ✕ takes it back, ✓ (or the
/// words) plays it. The board itself takes a move back too, with a tap anywhere on it.
struct PlayMoveBar: View {
    let san: String
    /// The move in words ("Knight to f3"), for VoiceOver.
    var spoken: String?
    let theme: BoardTheme
    let play: () -> Void
    let takeBack: () -> Void

    @AppStorage("haptics") private var hapticsOn = true
    @AccessibilityFocusState private var onPlay: Bool

    private static let ink = Color(red: 0.10, green: 0.08, blue: 0.04)

    var body: some View {
        HStack(spacing: 0) {
            round("xmark", label: "Take back", action: cancel)
            Button(action: confirm) {
                Text("Play \(san)")
                    .font(theme.challengeFont(17, .semibold))
                    .foregroundStyle(Self.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play \(spoken ?? san)")
            .accessibilityValue("Not sent yet")
            .accessibilityInputLabels(["Play", "Play \(san)"])
            .accessibilityFocused($onPlay)
            // The words beside it are the same button: one element, not two.
            round("checkmark", label: "Play \(san)", action: confirm)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            Capsule(style: .continuous)
                .fill(theme.trainingFill.gradient)
                .shadow(color: theme.trainingFill.opacity(0.35), radius: 10, y: 2)
        }
        .padding(.vertical, 2)
        .task(id: san) {
            // VoiceOver is still on the square: it goes to the bar once the bar is there.
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            onPlay = true
        }
    }

    private func round(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Self.ink)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Self.ink.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func cancel() {
        if hapticsOn { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        withAnimation(.snappy(duration: 0.22)) { takeBack() }
    }

    private func confirm() {
        if hapticsOn { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() }
        withAnimation(.snappy(duration: 0.22)) { play() }
    }
}

// MARK: - The players' lines

/// One player's line above or below the board on a crisp elevated porcelain bar: monogram coin,
/// name, warm gold active turn pill, legible captured pieces, and obsidian/stone clock.
struct FriendPlate: View {
    let game: OnlineGame
    let seat: FriendSeat
    let theme: BoardTheme
    @ObservedObject private var portraits = PortraitStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var delayingCheck = false

    private var isMe: Bool { seat == game.seat }
    private var color: Piece.Color { seat.color }
    private var accent: Color { theme.friendGameAccent }
    private var showsCheck: Bool { inCheck && !delayingCheck }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        HStack(spacing: 12) {
            avatar
                .overlay {
                    if isActive {
                        Circle()
                            .strokeBorder(Polish.goldCatch(dark: false), lineWidth: 1.4)
                            .padding(-2.5)
                            .shadow(color: Polish.goldBase(dark: false).opacity(0.45), radius: 5)
                            .transition(.opacity)
                    }
                }
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .center, spacing: 7) {
                    Text(name)
                        .font(theme.challengeFont(16.5, .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if isActive, isMe {
                        Circle()
                            .fill(Color(hex: 0xD8AE5C))
                            .frame(width: 7, height: 7)
                            .accessibilityHidden(true)
                    }
                    if let rating {
                        Text(rating)
                            .font(theme.challengeFont(13, .medium).monospacedDigit())
                            .foregroundStyle(.quiet)
                            .accessibilityLabel("rated \(rating)")
                    }
                }
                HStack(spacing: 8) {
                    status
                    FriendCaptures(game: game, theme: theme, by: color)
                }
            }
            Spacer(minLength: 6)
            if game.clock != nil, game.phase != .waiting || isMe {
                FriendClockBox(game: game, seat: seat, theme: theme)
            } else if game.days != nil, game.phase == .playing, game.state?.turn == seat {
                FriendDaysBox(game: game, seat: seat, theme: theme)
            }
        }
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity)
        .background {
            if theme.glows {
                GlassSurface(shape: shape)
            } else {
                FriendPorcelainSurface(shape: shape, lit: isActive)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let bubble = game.bubbles[seat] {
                FriendBubbleLabel(text: bubble.text, emoji: bubble.reaction?.emoji, theme: theme)
                    .id(bubble.id)
                    .offset(x: -14, y: -18)
                    .transition(.scale(scale: 0.6, anchor: .bottomTrailing).combined(with: .opacity))
                    .accessibilityLabel("\(name): \(bubble.text)")
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: game.bubbles[seat])
        .animation(.snappy(duration: 0.3), value: isActive)
        .animation(.snappy(duration: 0.3), value: showsCheck)
        .onChange(of: inCheck) { old, now in
            if !now || reduceMotion || Welcome.isUnderTest {
                delayingCheck = false
            } else if !old {
                delayingCheck = true
            }
        }
        .task(id: delayingCheck) {
            guard delayingCheck else { return }
            try? await Task.sleep(for: .seconds(0.28))
            guard !Task.isCancelled else { return }
            delayingCheck = false
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var avatar: some View {
        if isMe {
            ChallengeAvatar(name: game.myName.isEmpty ? "You" : game.myName, theme: theme, size: 40, crest: true,
                            portrait: portraits.image)
        } else if game.phase == .waiting {
            ChallengeAvatar(name: nil, theme: theme, size: 40, crest: true)
        } else {
            // The dot stays after the game, so it shows whether a rematch can be answered.
            ChallengeAvatar(name: game.opponentName, theme: theme, size: 40, online: game.isOnline(seat), crest: true,
                            portrait: VaultPortrait(server: game.state?[seat].portrait)?.image)
        }
    }

    /// The rating in a game paired online: "1250", or "1200?" while it is still settling. Once
    /// the game is over and counted it is the new one, as on the result's line: with the old
    /// one here, the screen gave you two ratings at once.
    private var rating: String? {
        guard let side = game.state?.ratings?[seat] else { return nil }
        guard game.phase == .over, let after = side.after else { return side.label }
        return "\(after)\(side.provisional ? "?" : "")"
    }

    private var name: String {
        if isMe { return "You" }
        return game.phase == .waiting ? "Your friend" : game.opponentName
    }

    /// The side to move, in a game under way.
    private var isActive: Bool {
        game.phase == .playing && game.state?.turn == seat && !(isMe && game.pending != nil)
    }

    private var inCheck: Bool {
        guard game.phase == .playing, let king = game.match.game.checkedKing else { return false }
        return game.match.game.piece(at: king)?.color == color
    }

    @ViewBuilder
    private var status: some View {
        if game.phase == .waiting {
            Text(isMe ? "You play \(seat.name)" : "Not here yet")
                .font(theme.challengeFont(12.5))
                .foregroundStyle(.quiet)
        } else {
            HStack(spacing: 6) {
                if showsCheck {
                    CheckTag(color: theme.check)
                        .transition(.scale.combined(with: .opacity))
                }
                if isActive && !showsCheck {
                    Text(statusText)
                        .font(theme.challengeFont(12, .semibold))
                        .foregroundStyle(Polish.onMetal)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background {
                            Capsule(style: .continuous)
                                .fill(LinearGradient(colors: [Color(hex: 0xECD08E), Color(hex: 0xCEA152)],
                                                     startPoint: .top, endPoint: .bottom))
                        }
                        .layoutPriority(1)
                        .transition(.opacity)
                } else {
                    Text(statusText)
                        .font(theme.challengeFont(12.5, .medium))
                        .foregroundStyle(!isMe && game.phase == .playing && !game.isOnline(seat)
                                         ? Color(hex: 0xA8473D) : Color.quiet)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .layoutPriority(1)
                }
            }
        }
    }

    private var statusText: String {
        if game.phase == .over, let result = game.state?.result {
            guard result.reason.wasPlayed else { return seat.name }
            if result.winner == seat { return "Winner" }
            return result.winner == nil ? "Draw" : "Lost"
        }
        if isMe, game.phase == .playing, game.isSendingSlowly { return "Sending your move…" }
        if inCheck { return isMe ? "Your king is in check" : "King in check" }
        if isActive { return isMe ? "Your move" : "To move" }
        if !isMe, game.phase == .playing, !game.isOnline(seat) { return "Offline" }
        return seat.name
    }
}

/// The pieces a side has taken, sized clearly beside the player's status with the material lead.
private struct FriendCaptures: View {
    let game: OnlineGame
    let theme: BoardTheme
    let by: Piece.Color

    private static let size: CGFloat = 19
    /// A 3D piece: how large it is drawn, and the room it takes along the line.
    private static let drawn: CGFloat = 25
    private static let width: CGFloat = 12

    /// How far each piece of a kind stands over the one before it.
    private var overlap: CGFloat { theme.spritePieces ? 5 : Self.size * 0.5 }

    var body: some View {
        let taken = game.captured(by: by)
        let lead = game.materialLead(for: by)
        ViewThatFits(in: .horizontal) {
            strip(taken, lead: lead, stacked: true)
            strip(taken, lead: lead, stacked: false)
            EmptyView()
        }
        .animation(.snappy(duration: 0.3), value: taken)
        .accessibilityHidden(true)
    }

    private func strip(_ taken: [CapturedCount], lead: Int, stacked: Bool) -> some View {
        HStack(spacing: stacked ? 4 : 3) {
            ForEach(taken) { entry in
                if stacked {
                    HStack(spacing: -overlap) {
                        ForEach(0..<entry.count, id: \.self) { _ in
                            image(of: entry.kind)
                        }
                    }
                } else {
                    HStack(spacing: 1) {
                        image(of: entry.kind)
                        if entry.count > 1 {
                            Text("\(entry.count)")
                                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.quiet)
                        }
                    }
                }
            }
            if lead > 0 {
                Text("+\(lead)")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.quiet)
            }
        }
    }

    /// A 3D piece's picture is mostly air: fitted whole, a pawn stood six points tall on the plate.
    /// `PieceImage` fits the piece itself, so it stands about twice as tall in the same line.
    @ViewBuilder
    private func image(of kind: Piece.Kind) -> some View {
        let piece = Piece(kind, color: by.opposite, square: .a1)
        if theme.spritePieces {
            PieceImage(piece: piece, theme: theme, size: Self.drawn)
                .frame(width: Self.width, height: Self.size)
                .shadow(color: by.opposite == .white ? Color.black.opacity(0.32) : .clear, radius: 0.8, y: 0.5)
        } else {
            Image(theme.imageName(for: piece))
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: Self.size, height: Self.size)
                .shadow(color: (!theme.glows && by.opposite == .white) ? Color.black.opacity(0.32) : .clear,
                        radius: 0.8, y: 0.5)
        }
    }
}

/// A side's time, read from the server: quiet stone when paused, deep obsidian while running,
/// ruby in the last ten seconds.
struct FriendClockBox: View {
    let game: OnlineGame
    let seat: FriendSeat
    let theme: BoardTheme

    @AppStorage("haptics") private var hapticsOn = true
    /// Counts the times the person's own clock crossed into its last ten seconds, for the buzz.
    @State private var lowWarnings = 0

    var body: some View {
        let running = game.isClockRunning(for: seat)
        TimelineView(.periodic(from: .now, by: running ? 0.1 : 60)) { _ in
            let left = game.timeLeft(for: seat) ?? 0
            let urgent = running && left < 10_000
            let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
            // As wide as its widest reading, so the last ten seconds don't change the box.
            ZStack {
                Text("0:00.0").hidden()
                Text(FriendClockMath.label(left))
            }
                // One soft tick and a buzz as the person's own time runs into its last ten seconds.
                .onChange(of: left < 10_000) { _, low in
                    guard low, running, seat == game.seat else { return }
                    SoundPlayer.shared.play(.select)
                    lowWarnings += 1
                }
                .font(.system(size: 20, weight: .semibold).monospacedDigit())
                .foregroundStyle(running ? (urgent ? Color.black.opacity(0.88) : runningInk) : Color(hex: 0x7A736A))
                .lineLimit(1)
                .padding(.horizontal, 13)
                .padding(.vertical, 6)
                .background {
                    if running {
                        shape.fill(urgent ? ChallengeColors.urgent : runningFace)
                    } else {
                        shape.fill(Color(hex: 0xE6E1D9).opacity(0.85))
                            .overlay(shape.strokeBorder(Color(hex: 0x3A2A12).opacity(0.08), lineWidth: 0.6))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(seat.name) has \(FriendClockMath.label(left)) left")
        }
        .animation(.snappy(duration: 0.25), value: running)
        .sensoryFeedback(.impact(weight: .medium), trigger: lowWarnings) { _, _ in hapticsOn }
    }

    private var runningFace: Color { theme.glows ? Color.white.opacity(0.92) : Color(hex: 0x16171C) }
    private var runningInk: Color { theme.glows ? Color.black.opacity(0.88) : Color(hex: 0xF7F4EE) }
}

/// A daily game: the time the side to move has left, "1d 4h", in the same quiet box as a clock.
struct FriendDaysBox: View {
    let game: OnlineGame
    let seat: FriendSeat
    let theme: BoardTheme

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            let left = game.daysLeft() ?? 0
            let urgent = left < 3_600_000
            let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            HStack(spacing: 5) {
                Image(systemName: "hourglass")
                    .font(.system(size: 13, weight: .semibold))
                Text(DailyDays.left(left))
                    .font(.system(size: 17, weight: .medium).monospacedDigit())
            }
            .foregroundStyle(urgent ? ChallengeColors.danger : theme.friendGameAccent)
            .lineLimit(1)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background {
                shape.fill(Color.primary.opacity(0.04))
                    .overlay(shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(seat.name) has \(DailyDays.left(left)) left to move")
        }
    }
}

/// A soft dot that breathes while the lobby waits.
private struct WaitingDot: View {
    let color: Color
    @State private var breathing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .background {
                Circle()
                    .fill(color.opacity(0.35))
                    .scaleEffect(breathing ? 2.6 : 1)
                    .opacity(breathing ? 0 : 1)
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { breathing = true }
            }
            .accessibilityHidden(true)
    }
}

/// Crisp frosted warm-porcelain elevation surface for Playing a Friend bars, banners, and dock.
private struct FriendPorcelainSurface<S: InsettableShape>: View {
    let shape: S
    var lit = false

    var body: some View {
        ZStack {
            shape.fill(Color(hex: 0xFAF8F4).opacity(0.92))
            shape.fill(LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.72), location: 0),
                    .init(color: Color.white.opacity(0.08), location: 0.55),
                    .init(color: Color(hex: 0xD8CEBE).opacity(0.16), location: 1),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
            shape.strokeBorder(
                LinearGradient(
                    colors: lit
                        ? [Color(hex: 0xE6C27A).opacity(0.65), Color(hex: 0x3A2A12).opacity(0.09)]
                        : [Color.white.opacity(0.92), Color(hex: 0x3A2A12).opacity(0.11)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                lineWidth: lit ? 0.9 : 0.75
            )
        }
        .shadow(color: Color(hex: 0x3A2812).opacity(0.08), radius: 12, y: 5)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The serene warm honed-travertine backdrop under Playing a Friend: soft stone texture without
/// harsh dark veins competing against text, keeping the 3D walnut chessboard the centerpiece.
private struct FriendMarble: View {
    let theme: BoardTheme

    var body: some View {
        if !theme.glows {
            ZStack {
                Color(hex: 0xE2D4BF)
                Image("home-marble")
                    .resizable()
                    .scaledToFill()
                    .opacity(0.5)
                    .blendMode(.multiply)
                RadialGradient(
                    colors: [Color(hex: 0xF6EEE1).opacity(0.38), Color(hex: 0xCDBBA0).opacity(0.3)],
                    center: .center, startRadius: 40, endRadius: 520
                )
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// A slender thin-stroke dock control inside Playing a Friend's floating frosted-porcelain dock.
private struct FriendDockButton: View {
    let title: String
    let symbol: String
    var isOn: Bool? = nil
    /// A small red dot on the icon: unread chat message waiting.
    var dot = false
    let theme: BoardTheme
    let action: () -> Void

    @State private var taps = 0
    @AppStorage("haptics") private var hapticsOn = true
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        if theme.glows {
            DockButton(title: title, symbol: symbol, isOn: isOn, theme: theme, action: action)
                .overlay(alignment: .top) { if dot { FriendDot().offset(x: 14, y: 2) } }
        } else {
            Button {
                taps += 1
                action()
            } label: {
                let lit = isOn == true
                VStack(spacing: 4) {
                    Image(systemName: symbol)
                        .font(.system(size: 19, weight: .light))
                        .frame(height: 22)
                        .overlay(alignment: .topTrailing) {
                            if dot { FriendDot().offset(x: 6, y: -3) }
                        }
                    Text(title)
                        .font(theme.challengeFont(11.5, .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(lit ? Polish.goldInk(dark: false) : Color(hex: 0x26211B))
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(Rectangle())
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: dot)
                .opacity(isEnabled ? 1 : 0.42)
            }
            .buttonStyle(ChallengePressStyle())
            .sensoryFeedback(.impact(weight: .light), trigger: taps) { _, _ in hapticsOn }
            .accessibilityLabel(title)
            .accessibilityValue(isOn.map { $0 ? "On" : "Off" } ?? "")
            .accessibilityAddTraits(isOn == nil ? [] : .isToggle)
            .accessibilityShowsLargeContentViewer()
        }
    }
}

/// A bubble over a player's line: a new chat message (or a quick reaction with its emoji) on a
/// white chip with a gold rim.
private struct FriendBubbleLabel: View {
    let text: String
    var emoji: String? = nil
    let theme: BoardTheme

    var body: some View {
        HStack(spacing: 5) {
            if let emoji {
                Text(emoji)
                    .font(.system(size: 14))
            }
            Text(text)
                .font(theme.challengeFont(13, .semibold))
                .foregroundStyle(Color(hex: 0x2A2116))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
        // Hugs short words; a long message wraps at 230 points.
        .frame(maxWidth: 230, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Polish.goldBase(dark: false).opacity(0.85), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
    }
}

/// The small red dot for something new.
private struct FriendDot: View {
    var body: some View {
        Circle()
            .fill(Color(hex: 0xD2412F))
            .frame(width: 10, height: 10)
            .overlay { Circle().strokeBorder(Color.white, lineWidth: 1.5) }
            .transition(.scale.combined(with: .opacity))
            .accessibilityHidden(true)
    }
}

/// Chat with the friend: the messages so far (yours on the right in gold, theirs on the left in
/// white), and a box to write in. Opened from the Chat coin in the dock.
struct FriendChatSheet: View {
    let game: OnlineGame
    let theme: BoardTheme

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var draft = ""
    @State private var sending = false
    @State private var asking: ChallengeAction?
    @FocusState private var writing: Bool

    private var canSend: Bool {
        !sending && game.canChat && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            messages
            if let toast = game.toast {
                ChallengeToastView(toast: toast, theme: theme)
                    .id(toast.id)
                    .padding(.horizontal, 16)
                    .transition(.opacity)
            }
            inputRow
        }
        // Cream like the game under it, and its words go by that page: the title and the box's
        // hint are ink on cream even where the sheet is shown inside a dark room.
        .environment(\.colorScheme, theme.glows ? colorScheme : .light)
        .preferredColorScheme(theme.glows ? nil : .light)
        .background { FriendMarble(theme: theme).ignoresSafeArea() }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .confirmationDialog(asking == .block ? "Block \(game.opponentName)?" : "Report \(game.opponentName)'s chat?",
                            isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }),
                            titleVisibility: .visible, presenting: asking) { action in
            if action == .block {
                Button("Block", role: .destructive) {
                    dismiss()
                    Task { await game.blockOpponent() }
                }
            } else {
                Button("Report chat", role: .destructive) { Task { await game.reportOpponent(.reportChat) } }
            }
            Button("Cancel", role: .cancel) {}
        } message: { action in
            Text(action == .block
                 ? "Their messages are hidden. They can't challenge you, find you, or be matched with you online."
                 : "The recent messages in this game are sent to us to read.")
        }
    }

    private var header: some View {
        HStack {
            Text("Chat with \(game.opponentName)")
                .font(.display(size: 18, weight: .semibold))
                .lineLimit(1)
            Spacer()
            if game.canReport {
                Menu {
                    Button {
                        asking = .reportChat
                    } label: {
                        Label(game.reported.contains(.reportChat) ? "Chat reported" : "Report this chat",
                              systemImage: "exclamationmark.bubble")
                    }
                    .disabled(game.reported.contains(.reportChat))
                    Button(role: .destructive) {
                        asking = .block
                    } label: {
                        Label("Block \(game.opponentName)", systemImage: "hand.raised")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Polish.goldDeep(dark: theme.glows))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Report or block")
            }
            Button("Done") { dismiss() }
                .font(theme.challengeFont(15, .semibold))
                .foregroundStyle(Polish.goldDeep(dark: theme.glows))
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 10)
    }

    private var messages: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 8) {
                    if game.chatLines.isEmpty {
                        Text("Say hi to \(game.opponentName). Only the two of you see these.")
                            .font(theme.challengeFont(14))
                            .foregroundStyle(.quiet)
                            .multilineTextAlignment(.center)
                            .padding(.top, 30)
                            .padding(.horizontal, 30)
                    }
                    ForEach(Array(game.chatLines.enumerated()), id: \.offset) { index, line in
                        FriendChatRow(text: line.text, mine: line.seat == game.seat, theme: theme)
                            .id(index)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .onAppear {
                if !game.chatLines.isEmpty {
                    reader.scrollTo(game.chatLines.count - 1, anchor: .bottom)
                }
            }
            .onChange(of: game.chatLines.last?.at) { _, _ in
                if !game.chatLines.isEmpty {
                    withAnimation(.snappy) { reader.scrollTo(game.chatLines.count - 1, anchor: .bottom) }
                }
                game.markChatRead()
            }
        }
    }

    private var inputRow: some View {
        HStack(spacing: 10) {
            TextField("Say something nice", text: $draft, axis: .vertical)
                .font(theme.challengeFont(15))
                .lineLimit(1...4)
                .focused($writing)
                .submitLabel(.send)
                .onSubmit(send)
                .onChange(of: draft) { _, new in
                    if new.count > OnlineGame.chatLimit { draft = String(new.prefix(OnlineGame.chatLimit)) }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(theme.glows ? 0.1 : 0.9)))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color(hex: 0x3A2A12).opacity(theme.glows ? 0.25 : 0.14), lineWidth: 0.75)
                }
            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color(hex: 0x2A1C08))
                    .frame(width: 40, height: 40)
                    .background {
                        Circle().fill(LinearGradient(colors: [Polish.buttonMetal(nil).top, Polish.buttonMetal(nil).foot],
                                                     startPoint: .top, endPoint: .bottom))
                    }
                    .overlay { Circle().strokeBorder(Polish.goldDeep(dark: false).opacity(0.6), lineWidth: 0.75) }
                    .opacity(canSend ? 1 : 0.45)
            }
            .buttonStyle(ChallengePressStyle())
            .disabled(!canSend)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func send() {
        guard canSend else { return }
        let words = draft
        sending = true
        Task {
            if await game.sendChat(words) { draft = "" }
            sending = false
            writing = true
        }
    }
}

/// One chat message: yours on the right in gold, your friend's on the left in white.
private struct FriendChatRow: View {
    let text: String
    let mine: Bool
    let theme: BoardTheme

    var body: some View {
        HStack {
            if mine { Spacer(minLength: 50) }
            Text(text)
                .font(theme.challengeFont(15))
                .foregroundStyle(Color(hex: mine ? 0x2A1C08 : 0x2A2116))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                    if mine {
                        shape.fill(LinearGradient(colors: [Color(hex: 0xF1D592), Color(hex: 0xD2A452)],
                                                  startPoint: .top, endPoint: .bottom))
                    } else {
                        shape.fill(Color.white)
                    }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Polish.goldBase(dark: false).opacity(mine ? 0.9 : 0.6), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
                .accessibilityLabel(mine ? "You: \(text)" : text)
            if !mine { Spacer(minLength: 50) }
        }
    }
}
