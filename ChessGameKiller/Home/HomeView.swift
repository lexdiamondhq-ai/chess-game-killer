import ChessKit
import SwiftUI

/// Everything the home screen can open. The game screen owns the sheets and covers;
/// the home only asks for them.
struct HomeActions {
    /// Opens the New Game sheet.
    var play: () -> Void = {}
    /// Starts this game straight away.
    var start: (MatchController.Setup) -> Void = { _ in }
    /// Starts this game from a rival's film: `closeFilm` takes the film away, and the board
    /// comes up in its place without the home showing in between.
    var startFromFilm: (MatchController.Setup, _ closeFilm: @escaping () -> Void) -> Void = { _, _ in }
    /// Opens the New Game sheet with this rival picked.
    var playRival: (MatchController.Level) -> Void = { _ in }
    var resume: () -> Void = {}
    var analyze: () -> Void = {}
    /// Opens Analyze on this position, ready to play through.
    var analyzePosition: (String) -> Void = { _ in }
    var train: () -> Void = {}
    /// Opens Learn on its Chess DNA page.
    var chessDNA: () -> Void = {}
    /// Starts today's session with Coach Leo.
    var trainToday: (SessionPlan) -> Void = { _ in }
    var puzzles: () -> Void = {}
    /// Opens Today's Move, the puzzle of the day.
    var dailyMove: () -> Void = {}
    var rewind: () -> Void = {}
    var openGame: (SavedGame, Int?) -> Void = { _, _ in }
    var army: () -> Void = {}
    var settings: () -> Void = {}
    /// The premium screen. Its rows show only once this is set.
    var premium: (() -> Void)? = nil
}

/// The home screen, as tiles that fit on about one screen (Alex's Bento, 2026-10-30).
///
/// Top to bottom: hello with your streak and level; the board window, the real 3D set with
/// the game under way (or the next one) and the way to play right on it; Play a person
/// (Online, or A friend by link); Today's Move and today's session with the coach side by
/// side; the games still going with people, as a strip of small boards; the ladder of rivals;
/// and your games. The glass dock holds the four doors and, in their middle, the gold knight:
/// a tap plays, a hold opens its shortcuts (the five rivals, then Online, a friend, Today's
/// Move, Puzzles, Analyze, the coach and your games). Your pieces, your games and Settings are
/// in the You panel, from the dock or by pulling the page down.
struct HomeView: View {
    let match: MatchController
    let theme: BoardTheme
    let actions: HomeActions

    @Environment(GameVault.self) private var vault
    @Environment(ArmyStore.self) private var army
    @Environment(TrainingStore.self) private var training
    @Environment(PuzzleStore.self) private var puzzles
    /// The daily streak and Today's Move (pictures drawn in tests may leave it out).
    @Environment(DailyStore.self) private var daily: DailyStore?
    /// Challenge a friend, when the app provides it (pictures drawn in tests don't).
    @Environment(ChallengeCenter.self) private var challenges: ChallengeCenter?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.weatherRests) private var outerCovered

    /// Home asked about the daily reminder on this phone. iCloud carries `reminderAsked`, but each
    /// phone has its own permission.
    @AppStorage("dailyReminderAskedHere") private var reminderAskedHere = false
    @State private var askingReminder = false

    /// Once, on an open Home, after Today's Move has been played (Alex, 2026-12-24).
    private var reminderDue: Bool {
        daily?.playedTodaysMove == true && !reminderAskedHere && !outerCovered && cover == nil && !veiled
    }

    @AppStorage("setup.side") private var side: SideChoice = .white
    /// Nil until a rival has been picked: a first game is against Spark.
    @AppStorage("setup.level") private var storedLevel: Int?
    /// Single active full-screen cover owned by Home (replaces 4 sibling `.fullScreenCover`s).
    private enum HomeCover: Identifiable {
        case hall(HallVisit)
        case castle(CastleRoom)
        case famous(ClassicGame)
        case road

        var id: String {
            switch self {
            case .hall(let visit): return "hall.\(visit.id.uuidString)"
            case .castle(let room): return "castle.\(room.id)"
            case .famous(let game): return "famous.\(game.id)"
            case .road: return "road"
            }
        }
    }

    @State private var cover: HomeCover?
    /// The position "Explore in Analyze" carries out of the Game of the Day player.
    @State private var famousExplore: String?
    /// The rival the road's gold button faced: his film plays once the road has gone.
    @State private var roadFaced: MatchController.Level?
    /// A rival picked from RivalsHall while another game is in progress: opens New Game on dismiss.
    @State private var playAfterHall: MatchController.Level?
    @AppStorage("setup.clock") private var timeControl: TimeControl = .unlimited
    @AppStorage("haptics") private var hapticsOn = true
    /// The name friends see, from the last challenge: the home says hello with it.
    @AppStorage(ChallengeName.key) private var playerName = ""

    /// The You panel, and where it came from.
    @State private var you: YouOrigin?
    /// Today's session, worked out once rather than on every redraw. It starts from what the
    /// last Home showed (`HomeRecall`), so coming back from a game the page opens whole.
    @State private var plan: SessionPlan? = HomeRecall.plan
    /// Your finest move of the week for Today, read from your games once rather than on every redraw.
    @State private var finestMove: HomeFinestMove? = HomeRecall.finestMove
    /// Your Chess DNA for the Home card, read from your games once rather than on every redraw.
    @State private var dna: ChessDNA? = HomeRecall.dna
    /// The Rooms shortcuts panel is open.
    @State private var shortcutsOpen = false
    /// The one-time note that the gold knight holds shortcuts.
    @State private var jewelTip = false
    /// Home's appearance: Light, Middle (warm stone), or Dark.
    @AppStorage(HomeToneMode.key) private var toneMode = HomeToneMode.defaultMode
    /// The game is starting or resuming: one start per visit, however many taps land.
    @State private var launched = false
    private let rises: Bool

    enum YouOrigin { case top, bottom }

    /// The home's own coordinate space.
    static let root = "home-root"

    /// `sheet`, `tab`, `rises`, and `onTab` are kept for call-site and snapshot-test compatibility.
    init(match: MatchController, theme: BoardTheme, actions: HomeActions, showsYou: Bool = false,
         showsShortcuts: Bool = false, sheet: HomeSheetDetent = .half, tab: HomeSheetTab = .today,
         rises: Bool = false, onTab: @escaping (HomeSheetTab) -> Void = { _ in }) {
        self.match = match
        self.theme = theme
        self.actions = actions
        self.rises = rises
        _you = State(initialValue: showsYou ? .bottom : nil)
        _shortcutsOpen = State(initialValue: showsShortcuts)
    }

    // MARK: Reading

    private var look: SculptedLook { theme.sculptedLook ?? .gilded }
    private var tone: HomeTone { .of(look, mode: toneMode) }
    /// The pieces on the small boards match the board in the window.
    private var pieceTheme: BoardTheme { theme.sculptedLook == nil ? .named(.gilded) : theme }

    /// The next game is always against a rival (Alex, 2026-11-09: "replace that card with the
    /// next Rival opponent").
    private var upNext: HomeUpNext {
        HomeUpNext.make(match: match, side: side, level: nextLevel,
                        timeControl: timeControl, hasPlayed: !vault.games.isEmpty)
    }

    /// The rival up next: the one you played last, while it's open to you; otherwise the first
    /// rival on the ladder you haven't beaten (Alex, 2026-11-08: each rival waits until the one
    /// before is beaten).
    private var nextLevel: MatchController.Level? {
        let ladder = RivalLadder.live()
        if let stored = storedLevel.flatMap(MatchController.Level.init(rawValue:)) {
            return ladder.isOpen(stored) ? stored : ladder.current
        }
        return vault.games.isEmpty ? nil : ladder.current
    }

    private var piecesLine: String {
        HomeAuroraArmy.note(army) ?? "Every piece remembers its games"
    }

    private var gamesLine: String {
        switch vault.games.count {
        case 0: return "Replay and rewrite your games"
        case 1: return "1 game to replay and rewrite"
        default: return "\(vault.games.count) games to replay and rewrite"
        }
    }

    // MARK: Body

    var body: some View {
        ZStack(alignment: .top) {
            HomeBackdrop(tone: tone)

            stageHome()
                .blur(radius: veiled ? 12 : 0)
                .accessibilityHidden(veiled)
                .allowsHitTesting(!veiled)

            if jewelTip, !shortcutsOpen, you == nil {
                auroraJewelNote
            }

            if shortcutsOpen {
                shortcuts
            }

            if let origin = you {
                youPanel(origin)
            }
        }
        .coordinateSpace(.named(Self.root))
        // The window's own light (status bar, system sheets) is set by the app, which knows when
        // the welcome is up and waits for the fade from a game to finish.
        .environment(\.colorScheme, tone.scheme)
        // Home's cards are gold on every look, so its edges are too (see Polish).
        .environment(\.polishMetal, nil)
        .tint(tone.metal)
        .sensoryFeedback(.impact(weight: .medium), trigger: you != nil) { _, open in open && hapticsOn }
        .sensoryFeedback(.impact(weight: .medium), trigger: shortcutsOpen) { _, open in open && hapticsOn }
        .task {
            await puzzles.load()
            puzzles.prepareUpNext()
        }
        .task { await introduceJewel() }
        .onChange(of: puzzles.upNext == nil) { _, gone in
            // Puzzles took the one ready: pick the next, so Puzzles always opens on one.
            if gone { puzzles.prepareUpNext() }
        }
        .task(id: planKey) {
            // The same plan as the Train page's Today card: Coach Leo's course while there is
            // course left, then real puzzles at the player's level aimed at what their games show.
            plan = await training.planToday(puzzles: puzzles, games: vault.games)
            HomeRecall.plan = plan
        }
        .task(id: notesKey) { await readToday() }
        .onChange(of: cover != nil, initial: true) { _, covered in
            SoundBoss.shared.cover(.homeCover, covered)
        }
        .onDisappear {
            SoundBoss.shared.cover(.homeCover, false)
        }
    }

    /// Changes whenever today's plan would: a session done, a new day, a game saved.
    private var planKey: String {
        "\(training.progress.sessionsDone) \(training.progress.xp) \(training.trainedToday) \(Trainer.dayString(.now)) \(vault.games.count)"
    }

    /// Changes whenever the finest move could: a game saved or graded, a new day.
    private var notesKey: String {
        // The newest game's grades land after it ends: count them too.
        let graded: Int = vault.games.first?.moments.count ?? 0
        // Games against people are read later, a few at a time: each one read counts as well.
        let read: Int = vault.games.filter { $0.graded == true }.count
        return "\(vault.games.count) \(graded) \(read) \(Trainer.dayString(.now))"
    }

    /// Reads the games off the main thread for your Chess DNA.
    private func readToday() async {
        let games: [SavedGame] = vault.games
        let stats = puzzles.themeStats
        let played = puzzles.progress.played
        dna = await Task.detached(priority: .utility) {
            ChessDNA.make(games: games, puzzleStats: stats, puzzlesPlayed: played)
        }.value
        HomeRecall.dna = dna
    }

    /// Every game still going, your move first.
    private func currentGameList(_ upNext: HomeUpNext) -> [HomeCurrentGame] {
        let friends: [FriendGame] = challenges?.store.sorted ?? []
        return HomeCurrentGame.list(upNext, fen: match.game.fen, friends: friends)
    }

    // MARK: The day

    /// Today's Move as a small board, the same puzzle for every player.
    private var dailyPuzzle: HomePuzzle? {
        guard let today = daily?.puzzle() ?? DailyMoves.puzzle(for: .now) else { return nil }
        return HomePuzzle(LichessPuzzle(id: today.id, fen: today.fen, moves: today.moves, rating: today.rating,
                                        themes: today.themes))
    }

    private var dailyState: HomeDailyState {
        guard let daily else { return HomeDailyState() }
        let today = daily.puzzle()
        var state = HomeDailyState()
        state.streak = daily.streak
        state.doneToday = daily.doneToday
        state.restDayUsed = daily.restDayUsed
        state.number = today?.number ?? 0
        state.difficulty = today?.difficulty ?? ""
        state.played = daily.playedTodaysMove
        state.found = daily.playedTodaysMove && daily.state.moveFound
        state.puzzlesToday = daily.puzzlesToday
        if let mark = daily.markToday {
            state.mark = "\(mark.piece) now carries your \(mark.days)-day mark, for good."
        }
        if let next = daily.nextMilestone {
            state.nextMark = next.toGo == 1 ? "Tomorrow a piece earns your \(next.days)-day mark."
                : "\(next.toGo) more days and a piece earns your \(next.days)-day mark."
        }
        state.asksReminder = daily.doneToday && !daily.state.reminderAsked
        return state
    }

    /// The reminder question, answered: asks iOS for permission on a yes.
    private func answerReminder(_ yes: Bool) {
        reminderAskedHere = true
        withAnimation(.snappy(duration: 0.3)) {
            daily?.markReminderAsked()
        }
        guard yes else { return }
        UserDefaults.standard.set(true, forKey: DailyReminders.enabledKey)
        Task { @MainActor in
            _ = await DailyReminders.requestPermission()
            // Plans the reminders now that they may be sent.
            daily?.onChange?()
        }
    }

    // MARK: The window's buttons

    /// Resume the game under way, or start the next one as set up, against the rival named.
    private func primary(_ upNext: HomeUpNext) {
        // A double tap, or the strip's Play during the fold, must not start the game twice.
        guard !launched else { return }
        launched = true
        if upNext.inProgress {
            actions.resume()
            return
        }
        // Remember the rival, so the next visit offers the same one.
        storedLevel = upNext.level.rawValue
        actions.start(upNext.setup(side: side))
    }

    /// New game during a game, or Change before one, which opens the New Game sheet on the
    /// rival the window shows. The sheet asks before a new game ends the one under way.
    private func secondary(_ upNext: HomeUpNext) {
        if upNext.inProgress {
            actions.play()
        } else {
            actions.playRival(upNext.level)
        }
    }

    // MARK: The jewel's shortcuts

    /// Something stands over the page: the You panel or the shortcuts.
    private var veiled: Bool { you != nil || shortcutsOpen }

    private func openShortcuts() {
        jewelTip = false
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.8)) {
            shortcutsOpen = true
        }
    }

    private func closeShortcuts() {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.34, dampingFraction: 0.9)) {
            shortcutsOpen = false
        }
    }

    /// A rival picked from the jewel: the game starts at once, on the side and clock picked
    /// last time. During a game the New Game sheet opens on that rival instead, and asks
    /// before the game under way ends.
    private func playRival(_ level: MatchController.Level) {
        if upNext.inProgress {
            actions.playRival(level)
            return
        }
        storedLevel = level.rawValue
        actions.start(MatchController.Setup(playerColor: side.color, level: level, timeControl: timeControl))
    }

    /// Rooms on the Aurora home: New game, the one door to every game, and the castle's rooms.
    private var shortcutList: [HomeShortcut] {
        let waiting: Int = challenges?.onlineWaiting ?? 0
        return HomeShortcutKind.rooms.map { kind in
            HomeShortcut(kind: kind, live: kind == .online && waiting > 0) { open(kind) }
        }
    }

    /// Where a shortcut goes.
    private func open(_ kind: HomeShortcutKind) {
        switch kind {
        case .online: challenges?.playOnline()
        case .friend: challenges?.compose()
        case .newGame: secondary(upNext)
        // Sovereign & tactical screen transitions (Alex, 2026-12-31).
        case .rivals: KintsugiCurtain.play(.hero, style: .twinRoyalGuard) { cover = .hall(HallVisit(start: nil, intro: false)) }
        case .games: KintsugiCurtain.play(.fast, style: .ribbonKnight, swap: actions.rewind)
        case .trophies, .famous, .dungeon:
            // Castle doors swing shut and open onto the room (Alex picked Castle doors, 2026-12-14).
            if let room = kind.castleRoom { KintsugiCurtain.castleDoors { cover = .castle(room) } }
        }
    }

    /// Rooms panel over the veiled page.
    @ViewBuilder
    private var shortcuts: some View {
        tone.canvas.opacity(0.55)
            .ignoresSafeArea()
            .onTapGesture { closeShortcuts() }
            .transition(.opacity)
            .accessibilityHidden(true)
        HomeShortcutsPanel(tone: tone, next: upNext.level, underWay: upNext.inProgress, shortcuts: shortcutList,
                           playRival: { level in playRival(level) }, close: closeShortcuts, asRooms: true,
                           army: roomsArmy, armyNote: HomeAuroraArmy.shortNote(army))
            .padding(.horizontal, 16)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            // Low, a small even gap above the home line (Alex picked A, 2026-12-30). It sat 96 pt
            // up to clear the bottom bar, but the bar is blurred and untappable while Rooms is open.
            .padding(.bottom, 12)
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            .zIndex(2)
    }

    /// Your army's card in Rooms: a tap opens the army, the gold button plays its quest, each
    /// after the panel closes.
    private var roomsArmy: HomeAuroraArmy {
        HomeAuroraArmy(army: army, color: upNext.playerColor, pieceTheme: pieceTheme, nextRival: upNext.level,
                       palette: HomeAuroraPalette(mode: tone.mode),
                       open: { closeShortcuts(); KintsugiCurtain.play(.fast, style: .ribbonKnight, swap: actions.army) },
                       play: { level in closeShortcuts(); playOtherRival(level) })
    }

    /// The note on the Aurora home, just above its bar and the gold knight in it.
    private var auroraJewelNote: some View {
        HomeJewelTip(tone: tone) {
            withAnimation(.easeOut(duration: 0.25)) { jewelTip = false }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: 440)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 96)
        .transition(.offset(y: 10).combined(with: .opacity))
        .zIndex(1)
    }

    /// CI's pictures open the shortcuts with `-showcaseShortcuts YES`. Otherwise, once a game
    /// has been played, a note says once that the jewel holds them.
    private func introduceJewel() async {
        if UserDefaults.standard.bool(forKey: "showcaseShortcuts") {
            try? await Task.sleep(for: .seconds(1.6))
            openShortcuts()
            return
        }
        // And the You panel with `-showcaseYou YES`.
        if UserDefaults.standard.bool(forKey: "showcaseYou") {
            try? await Task.sleep(for: .seconds(1.6))
            openYou(.bottom)
            return
        }
        guard !Welcome.isUnderTest, !vault.games.isEmpty, TipBook.canShow(.jewelShortcuts) else { return }
        try? await Task.sleep(for: .seconds(2.5))
        guard !Task.isCancelled, !veiled, TipBook.canShow(.jewelShortcuts) else { return }
        TipBook.markSeen(.jewelShortcuts)
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { jewelTip = true }
        try? await Task.sleep(for: .seconds(7))
        withAnimation(.easeOut(duration: 0.3)) { jewelTip = false }
    }

    // MARK: You

    private func openYou(_ origin: YouOrigin) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.84)) {
            you = origin
        }
    }

    /// Friends in the You panel opens Play a friend, where the player's people are.
    private var openFriends: (() -> Void)? {
        guard let challenges else { return nil }
        return { challenges.compose() }
    }

    /// Under Friends in the You panel: the player's username and how many people they have.
    private var friendsLine: String {
        guard let friends = challenges?.friends else { return "" }
        let count = friends.people.count
        guard count > 0 else { return "Add people and challenge them" }
        let people = count == 1 ? "1 friend" : "\(count) friends"
        return friends.you.map { "@\($0.username) · \(people)" } ?? people
    }

    private func closeYou() {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.36, dampingFraction: 0.9)) {
            you = nil
        }
    }

    @ViewBuilder
    private func youPanel(_ origin: YouOrigin) -> some View {
        let fromTop = origin == .top
        Group {
            if fromTop {
                tone.canvas.opacity(0.7)
            } else {
                // A far castle fills the screen behind the panel, zoomed in, darker, as if seen
                // through light frosted glass; only its top half shows (Alex picked A Light
                // frost, 2026-12-14).
                YouCastleWall(mood: YouCastleMood(toneMode))
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { closeYou() }
        .transition(.opacity)
        .accessibilityHidden(true)
        // A soft gold light blooms up behind the panel from where it was asked for (Alex picked
        // Royal Gold, 2026-12-13).
        // Over the castle the bottom stays black, so the gold light only shows when pulled down
        // from the top (Alex, 2026-12-14).
        if fromTop {
            YouBloom(fromTop: fromTop)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.35, anchor: fromTop ? .top : .bottom)))
        }
        HomeYouPanel(tone: tone, piecesLine: piecesLine, gamesLine: gamesLine, actions: actions, fromTop: fromTop, close: closeYou,
                     friends: openFriends, friendsLine: friendsLine, mood: YouCastleMood(toneMode))
            .padding(.horizontal, 16)
            .padding(.top, fromTop ? 6 : 0)
            .padding(.bottom, fromTop ? 0 : 10)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: fromTop ? .top : .bottom)
            // It pops up like Alex's clip (2026-12-13): rises, settles and comes into focus.
            .transition(reduceMotion ? .opacity : .modifier(active: YouRise(shown: false, fromTop: fromTop),
                                                            identity: YouRise(shown: true, fromTop: fromTop)))
            .zIndex(2)
    }
}

// MARK: - The stage home

extension HomeView {
    /// The stage home: the same game, cards and doors as the other homes, laid out on a dark stage.
    func stageHome() -> some View {
        let upNext = self.upNext
        let puzzle: HomePuzzle? = dailyPuzzle
        let info = HomeStageInfo(upNext: upNext, day: dailyState, rating: HomeLadder(games: vault.games).yourRating,
                                 rankNumber: training.rankNumber, plan: plan, trainedToday: training.trainedToday,
                                 masterpiece: HomeMasterpiece.today(), name: playerName,
                                 gameFEN: match.game.fen, todayFEN: puzzle?.fen, todaySolver: puzzle?.solver,
                                 pieceTheme: pieceTheme)
        let stageActions = HomeStageActions(
            play: { playNext(upNext) },
            change: { secondary(upNext) },
            dailyMove: actions.dailyMove,
            // Training opens through The Forge: a hammer strikes a white-hot gold knight and its
            // sparks fill the screen (Alex picked it, every tap, 2027-01-01).
            coach: {
                KintsugiCurtain.forge {
                    if let plan { actions.trainToday(plan) } else { actions.train() }
                }
            },
            learn: { KintsugiCurtain.play(.hero, style: .livingVine, swap: actions.train) },
            analyze: { KintsugiCurtain.play(.fast, style: .ribbonKnight, swap: actions.analyze) },
            analyzePosition: actions.analyzePosition,
            you: { openYou(.bottom) },
            rooms: openShortcuts,
            famousGame: { game in cover = .famous(game) })
        let auroraInfo = HomeAuroraInfo(stage: info, games: currentGameList(upNext), look: look,
                                        pieces: match.game.pieces.map(\.piece), finest: finestMove, dna: dna,
                                        people: challenges?.friends.people ?? [],
                                        army: HomeAuroraRibbon.Army(army: army, color: upNext.playerColor,
                                                                       pieceTheme: pieceTheme))
        let auroraActions = HomeAuroraActions(stage: stageActions, open: { game in
            if let friend = game.friendGame {
                challenges?.play(friend)
            } else {
                actions.resume()
            }
        }, playRival: { level in playOtherRival(level) }, options: { level in actions.playRival(level) }, rivals: { level in
            KintsugiCurtain.play(.hero, style: .twinRoyalGuard) { cover = .hall(HallVisit(start: level, intro: false)) }
        }, chessDNA: { KintsugiCurtain.play(.fast, style: .ribbonKnight, swap: actions.chessDNA) },
           puzzles: { KintsugiCurtain.play(.fast, style: .ribbonKnight, swap: actions.puzzles) }, replay: { id, ply in
            if let game = vault.game(id) { actions.openGame(game, ply) }
        }, army: { KintsugiCurtain.play(.fast, style: .ribbonKnight, swap: actions.army) }, armyQuest: { level in playOtherRival(level) },
           friend: challenges.map { center in { center.compose() } },
           challengeFriend: { person in challenges?.challenge(person) },
           knightMenuOpened: { withAnimation(.easeOut(duration: 0.25)) { jewelTip = false } },
           road: { KintsugiCurtain.play(.hero, style: .twinRoyalGuard) { cover = .road } })
        return HomeAuroraView(tone: tone, info: auroraInfo, actions: auroraActions, rises: rises)
            .environment(\.weatherRests, outerCovered || cover != nil)
            .task(id: reminderDue) {
                guard reminderDue, !Welcome.isUnderTest, DailyReminders.isOn() else { return }
                try? await Task.sleep(for: .seconds(1.2))
                guard !Task.isCancelled, reminderDue, !ScreenCovers.anyUp, await DailyReminders.canAsk() else { return }
                askingReminder = true
            }
            .alert("A reminder tomorrow?", isPresented: $askingReminder) {
                Button("Remind me") { answerReminder(true) }
                Button("Not now", role: .cancel) { answerReminder(false) }
            } message: {
                Text("At most one a day, around when you usually play, and only if the day isn't done yet.")
            }
            .task {
                // Keeps whose move it is in games with people, and how many wait online, up to
                // date while Home is showing. The earlier homes did this from their Play tile;
                // this home has no such tile, so its "Your move" cards went stale (audit, 2026-11-11).
                guard let challenges else { return }
                while !Task.isCancelled {
                    await challenges.refreshGames()
                    await challenges.refreshOnlineCount()
                    try? await Task.sleep(for: .seconds(ChallengeCenter.refreshInterval))
                }
            }
            // A link from outside (a friend's challenge, Today's Move) brings its own screen
            // forward: any Home cover, overlay, or pending post-dismiss handoff steps aside cleanly.
            .onReceive(NotificationCenter.default.publisher(for: ScreenCovers.closeAll)) { _ in
                famousExplore = nil
                roadFaced = nil
                playAfterHall = nil
                cover = nil
                you = nil
                shortcutsOpen = false
                askingReminder = false
            }
            // The army screen's quest button: the same game Home's Your army strip starts.
            .onReceive(NotificationCenter.default.publisher(for: ArmyQuestLink.play)) { note in
                guard let raw = note.object as? Int, let level = MatchController.Level(rawValue: raw) else { return }
                playOtherRival(level)
            }
            .fullScreenCover(item: $cover, onDismiss: {
                if let fen = famousExplore {
                    famousExplore = nil
                    actions.analyzePosition(fen)
                } else if let level = roadFaced {
                    roadFaced = nil
                    playOtherRival(level)
                } else if let level = playAfterHall {
                    playAfterHall = nil
                    playRival(level)
                }
            }) { active in
                homeCoverContent(active, info: info, upNext: upNext)
            }
    }

    @ViewBuilder
    private func homeCoverContent(_ active: HomeCover, info: HomeStageInfo, upNext: HomeUpNext) -> some View {
        switch active {
        case .famous(let game):
            FamousGameTheater(game: game, theme: pieceTheme, explore: { fen in
                famousExplore = fen
                cover = nil
            })
        case .road:
            ThroneRoadView(road: ThroneRoad(ladder: RivalLadder.live()), rating: info.rating, games: vault.games,
                           face: { level in
                               roadFaced = level
                               cover = nil
                           }, close: { cover = nil })
        case .castle(let room):
            CastleRoomScreen(room: room, theme: pieceTheme)
                .environment(vault)
                .environment(puzzles)
                .environment(training)
        case .hall(let visit):
            RivalsHall(start: visit.start, intro: visit.intro, begin: { level in
                // During a game the New Game sheet opens on that rival once the hall has dismissed.
                guard !upNext.inProgress else {
                    playAfterHall = level
                    cover = nil
                    return
                }
                // The film's last frame gives way to the game, never to the home under it.
                storedLevel = level.rawValue
                actions.startFromFilm(MatchController.Setup(playerColor: side.color, level: level, timeControl: timeControl)) {
                    cover = nil
                }
            }, close: { cover = nil })
            // For what a rival remembers, on his own page.
            .environment(vault)
        }
    }

    /// Play on the next game. Every time you face a rival, its welcome film plays first and its
    /// Begin starts the game (Alex, 2026-11-09: "when I hit play on this rival, I should see the
    /// intro video"). A swipe down on the film goes back.
    private func playNext(_ upNext: HomeUpNext) {
        guard !upNext.inProgress else {
            primary(upNext)
            return
        }
        showFilm(upNext.level)
    }

    /// Play on another rival's page of the Up next card: its film first too. During a game the
    /// New Game sheet opens on that rival instead, as before.
    private func playOtherRival(_ level: MatchController.Level) {
        guard !upNext.inProgress else {
            playRival(level)
            return
        }
        showFilm(level)
    }

    private func showFilm(_ level: MatchController.Level) {
        cover = .hall(HallVisit(start: level, intro: true))
    }
}

/// What Home last worked out from the player's games, kept while the app runs. Home is built
/// again each time a game is left, and without this its cards arrived a moment after the page
/// and pushed it down.
enum HomeRecall {
    static var plan: SessionPlan?
    static var finestMove: HomeFinestMove?
    static var dna: ChessDNA?
}

/// One visit to the rivals' hall: the rival it opens on (nil: the one up next) and whether that
/// rival's welcome film plays first.
private struct HallVisit: Identifiable {
    let id = UUID()
    let start: MatchController.Level?
    let intro: Bool
}

/// The room behind the home: its own dark, a pool of warm light where the board window
/// sits, and a breath of the pieces' gold lower down, so the glass tiles have light to catch.
struct HomeBackdrop: View {
    let tone: HomeTone
    /// Home's amethyst and rose light at the top of the page (see `AuroraWash`). Off for Analyze,
    /// which keeps its plain page.
    var wash = true

    var body: some View {
        ZStack {
            tone.canvas
            RadialGradient(colors: [tone.pool.opacity(0.5), tone.canvas.opacity(0)],
                           center: UnitPoint(x: 0.5, y: 0.16), startRadius: 0, endRadius: 440)
            RadialGradient(colors: [tone.metal.opacity(0.08), tone.canvas.opacity(0)],
                           center: UnitPoint(x: 0.92, y: 0.62), startRadius: 0, endRadius: 320)
            if wash {
                AuroraWash(dark: tone.scheme == .dark)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

