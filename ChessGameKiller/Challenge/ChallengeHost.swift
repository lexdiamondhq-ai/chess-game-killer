import SwiftUI

/// Shows Challenge a friend over the whole app: opens challenge links (from Messages, Mail or
/// Safari) and covers the screen with the composer, an invite or a game while one is up.
/// Applied once, at the app's root, inside the environment that holds the `ChallengeCenter`.
struct ChallengeHost: ViewModifier {
    @Environment(ChallengeCenter.self) private var center: ChallengeCenter?
    @Environment(AppRouter.self) private var router: AppRouter?
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("boardTheme") private var themeID: BoardTheme.ID = .gilded
    @State private var shown = false
    @State private var presentTask: Task<Void, Never>?

    private var blockedByOnboarding: Bool {
        router?.isBlockingExternalLinks == true
    }

    func body(content: Content) -> some View {
        content
            // A challenge a friend sent by username, over the app until it's opened or let go; and a
            // word about a game under way ("Maria moved"), which leaves by itself.
            .overlay(alignment: .top) {
                if !blockedByOnboarding, let center, !center.isPresenting {
                    VStack(spacing: 8) {
                        if let note = center.friends.inbox.first {
                            FriendInviteBanner(note: note, theme: BoardTheme.named(themeID)) {
                                center.friends.dismiss(note)
                                center.open(code: note.code)
                            } close: {
                                center.friends.dismiss(note)
                            }
                            .transition(.move(edge: .top).combined(with: .opacity))
                            .id(note.id)
                        }
                        GameAlertBannerSlot(theme: BoardTheme.named(themeID))
                    }
                    .padding(.top, 6)
                }
            }
            .animation(.spring(duration: 0.45, bounce: 0.2), value: center?.friends.inbox.first?.id)
            .animation(.spring(duration: 0.45, bounce: 0.2), value: center?.gameAlert?.id)
            // Looks for challenges sent by username while the app is open: now, then every 30 seconds.
            .task(id: scenePhase) {
                guard scenePhase == .active, let center, !center.holdsStill else { return }
                while !Task.isCancelled {
                    await center.friends.checkInbox(force: true)
                    try? await Task.sleep(for: .seconds(30))
                }
            }
            // A tapped phone alert opens its game (PhoneAlerts), even when it launched the app.
            .onReceive(NotificationCenter.default.publisher(for: PhoneAlertLink.notification)) { _ in
                if let code = PhoneAlertLink.take() { center?.open(code: code) }
            }
            .task {
                if let code = PhoneAlertLink.take() { center?.open(code: code) }
            }
            // A phone alert came in with the app open: its banner shows here, and the list catches up at once.
            .onReceive(NotificationCenter.default.publisher(for: PhoneAlertLink.arrivedNotification)) { arrived in
                guard let info = arrived.userInfo, let code = info[PhoneAlertLink.ArrivedKey.code] as? String else { return }
                let kind = info[PhoneAlertLink.ArrivedKey.kind] as? String
                let title = info[PhoneAlertLink.ArrivedKey.title] as? String ?? ""
                let body = info[PhoneAlertLink.ArrivedKey.body] as? String ?? ""
                Task {
                    await center?.alertArrived(kind: kind, code: code, title: title, body: body)
                }
            }
            .onOpenURL { url in
                // The Today's Move widget opens the game screen's daily puzzle, and the game on the
                // Lock Screen opens that game; every other link is a challenge.
                if DailyLink.matches(url) {
                    DailyLink.open()
                } else if LiveGameLink.matches(url) {
                    LiveGameLink.open()
                } else {
                    center?.open(url)
                }
            }
            // Universal links, once the server serves the association file.
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                if let url = activity.webpageURL { center?.open(url) }
            }
            .onChange(of: center?.isPresenting == true, initial: true) { _, presenting in
                present(presenting)
            }
            .onChange(of: blockedByOnboarding) { _, blocked in
                if !blocked, center?.isPresenting == true {
                    present(true)
                }
            }
            .fullScreenCover(isPresented: $shown, onDismiss: {
                // Closed some other way than its own buttons: the screens go too.
                if center?.isPresenting == true { center?.dismiss() }
                // If `dismiss()` promoted a `heldCode` synchronously, re-present cleanly instead of wedging.
                if center?.isPresenting == true { present(true) }
            }) {
                if let center {
                    ChallengeScreens()
                        .environment(center)
                }
            }
    }

    /// Covers the screen once onboarding and whatever was opening or closing has finished.
    private func present(_ presenting: Bool) {
        presentTask?.cancel()
        presentTask = nil
        guard presenting else {
            shown = false
            return
        }
        guard !blockedByOnboarding else { return }
        guard !shown else { return }
        presentTask = Task { @MainActor in
            // Something that can't be closed from here (a question, a share sheet) may stay up for
            // as long as the player likes: the friend's screen waits for it and never gives up.
            repeat {
                await ScreenCovers.settled()
                guard !Task.isCancelled else { return }
                guard !blockedByOnboarding, center?.isPresenting == true else {
                    presentTask = nil
                    return
                }
            } while ScreenCovers.anyUp || ChallengePresenter.isTransitioning
            presentTask = nil
            shown = true
        }
    }
}

extension View {
    /// Challenge a friend's links and screens, for the app's root view.
    func challengeHost() -> some View {
        modifier(ChallengeHost())
    }
}

/// The screens of Challenge a friend, in the home's colors like the other screens around a board.
struct ChallengeScreens: View {
    @Environment(ChallengeCenter.self) private var center
    @AppStorage("boardTheme") private var themeID: BoardTheme.ID = .gilded
    @AppStorage(ChallengeCenter.rulesAgreedKey) private var rulesAgreed = false
    /// The screen last shown: it stays drawn while the cover slides away, so closing never shows an empty page.
    @State private var last: ChallengeCenter.Screen?

    var body: some View {
        let theme = BoardTheme.named(themeID)
        let shown = center.screen ?? last
        ZStack {
            TrainingBackdrop(theme: theme)
            if rulesAgreed {
                screen(shown, theme)
                    .id(shown?.key)
                    .transition(.opacity)
            } else {
                OnlineRulesView(theme: theme) { rulesAgreed = true } decline: { center.dismiss() }
                    .transition(.opacity)
            }
        }
        // A word about another of the player's games, while one of these screens covers the app.
        .overlay(alignment: .top) {
            GameAlertBannerSlot(theme: theme)
                .padding(.top, 6)
        }
        .animation(.spring(duration: 0.45, bounce: 0.2), value: center.gameAlert?.id)
        .animation(.easeInOut(duration: 0.3), value: shown?.key)
        .tint(theme.challengeAccent)
        .screenScheme(theme)
        .onChange(of: center.screen?.key, initial: true) {
            if let screen = center.screen { last = screen }
        }
    }

    @ViewBuilder
    private func screen(_ shown: ChallengeCenter.Screen?, _ theme: BoardTheme) -> some View {
        switch shown {
        case .composer(let composer)?:
            ChallengeComposerView(composer: composer, theme: theme)
        case .invite(let invite)?:
            ChallengeJoinView(invite: invite, theme: theme)
        case .game(let game)?:
            ChallengeGameView(game: game, theme: theme)
        case .online(let lobby)?:
            OnlineLobbyView(lobby: lobby, theme: theme)
        case nil:
            Color.clear
        }
    }
}

/// Shown once before anything that meets other people: the rules in plain words, and a yes to them.
struct OnlineRulesView: View {
    let theme: BoardTheme
    let agree: () -> Void
    let decline: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Before you play people")
                    .font(.display(size: 30, weight: .medium))
                    .foregroundStyle(Color.primary)
                Text("Hateful, sexual, threatening or bullying names and messages are not tolerated. Players who send them are removed.")
                Text("You can report or block anyone, from the game's menu and from the chat. We read every report.")
                Text("You must be 13 or older to play online.")
                Button("Read the terms of use") { openURL(PremiumStyle.terms) }
                    .buttonStyle(.plain)
                    .font(theme.challengeFont(16, .semibold))
                    .foregroundStyle(theme.challengeAccent)
            }
            .font(theme.challengeFont(16))
            .foregroundStyle(Color.quietInk)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, 72)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                Button("Agree to the terms and play", action: agree)
                    .buttonStyle(ChallengeButtonStyle(kind: .primary, theme: theme))
                Button("Not now", action: decline)
                    .buttonStyle(ChallengeButtonStyle(kind: .glass, theme: theme, height: 46))
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .frame(maxWidth: 560)
            .trainingFootBack(theme)
        }
    }
}
