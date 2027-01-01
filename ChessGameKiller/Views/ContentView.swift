import ChessKit
import SwiftUI
import UIKit

/// The game screen, the same on every look: the opponent above a board that runs edge to edge
/// and you below it, each on a line of glass, the moves under yours, and a floating glass dock
/// with a labeled row of controls around the coach orb. Neon keeps its colors and glows.
/// When the orb unfolds, the players fold into one line and the board makes room.
struct ContentView: View {
    @Environment(AppRouter.self) private var sharedRouter: AppRouter?
    @State private var localRouter = AppRouter()
    private var router: AppRouter { sharedRouter ?? localRouter }
    /// Tracks the sheet/cover being dismissed so `onDismiss` runs the right post-dismiss hook.
    @State private var lastSheet: AppRouter.Sheet?
    @State private var lastCover: AppRouter.Cover?
    /// The rival whose victory scene the game just finished earned, until it plays.
    @State private var victoryDue: MatchController.Level?
    private let openNewGameOnAppear: Bool
    @State private var openedInitialSheet = false

    @State private var match = MatchController.live()
    @State private var confirmingResign = false
    @State private var confirmingDraw = false
    /// The intro film plays once after finishing the first-run welcome, then lands on Home.
    @State private var showingIntroFilm = false
    /// The analyzer, kept while the app runs: closing Analyze and opening it again finds the same board.
    @State private var analyzer = ScanSession(reader: CloudBoardReader.live, engine: StockfishEngine.shared,
                                              sounds: SoundPlayer.shared)
    @State private var coachExpanded = false
    /// Where the moves under the board end and where the dock's row begins, on the screen:
    /// a summary that has grown up over the moves hides them (`ribbonHidden`).
    @State private var ribbonFoot: CGFloat = 0
    @State private var dockTop: CGFloat = .infinity
    @AppStorage("boardTheme") private var themeID: BoardTheme.ID = .gilded
    @AppStorage("showBestMoves") private var showBestMoves = false
    /// Hints switched off in the New Game box: the Hints button stays off the dock too.
    @AppStorage("hintsHidden") private var hintsHidden = false
    @AppStorage("showSecondBest") private var showSecondBest = true
    @AppStorage("coachVerdicts") private var showVerdicts = true
    @AppStorage("haptics") private var hapticsOn = true
    @State private var training: TrainingStore
    /// The daily streak and Today's Move, for the whole app.
    @State private var daily: DailyStore
    @State private var coach = GameCoach()
    @State private var puzzles = PuzzleStore.live()
    /// The player's army; the tap tests and CI's pictures can bring a new one (`-showcaseArmy fresh`).
    @State private var army = Showcase.army() ?? ArmyStore.live()
    @State private var armyNews: ArmyNews?
    /// Black behind a rival's film as it gives way to its game: the film's last frame cuts to
    /// this and the board fades up from it, so the home (or the game before) never shows between.
    @State private var filmCurtain = false
    /// Army news waiting for its turn as the banner, and the task that shows them in order.
    @State private var newsQueue: [ArmyNews] = []
    @State private var newsTurn: Task<Void, Never>?
    /// The player's own games; the tap tests and CI's pictures bring a sample player (`-showcaseDNA YES`).
    @State private var vault = Showcase.vault() ?? GameVault.live()
    /// Grades the games played against people, quietly, after they end. Made the first time it is wanted.
    @State private var quietGrader: QuietGrader?
    /// The home screen covers the game until a game is started or resumed.
    @State private var showingHome: Bool
    /// Where the home's tiles and the screens they open meet, so a screen grows out of its tile.
    @Namespace private var homeZoom
    /// The Home tile that was just tapped, so the screen it opens grows out of it.
    @State private var zoomFrom: HomeZoomID?
    @AppStorage(HomeScreen.key) private var homeScreenOn = HomeScreen.defaultOn
    /// The board style (Alex's pick, 1A): the home's board and sheet, and the same sheet across
    /// the foot of the game. Settings > Board and sheet turns it off.
    @AppStorage(HomeLayout.key) private var boardSheet = HomeLayout.defaultOn
    /// The board home's room: Light, Middle or Dark.
    @AppStorage(HomeToneMode.key) private var homeTone = HomeToneMode.defaultMode
    /// The stage home is always dark.
    @AppStorage(HomeStageLayout.key) private var stageHome = HomeStageLayout.defaultOn
    /// Back from a game, the home's sheet rises out of the game's.
    @State private var homeRises = false
    /// The board home's tab, kept here so a redraw of the home (a new look) stays on it.
    @State private var homeTab: HomeSheetTab = .today
    /// The home has finished fading in, so the window takes its light. Until then the game
    /// fading out keeps the dark it was drawn for.
    @State private var homeLit: Bool
    @Environment(\.scenePhase) private var scenePhase
    /// Challenge a friend, when the app provides it (tests that draw this screen don't).
    @Environment(ChallengeCenter.self) private var challenges: ChallengeCenter?
    @AppStorage("sculpted3D") private var sculpted3D = true
    /// Tilted or flat 3D board (Settings, Board view).
    @AppStorage(BoardTilt.storageKey) private var tilt = BoardTilt.tilted
    @AppStorage(BoardTheme.coordinatesKey) private var showsCoordinates = true
    /// The move the player pressed Play on in Talk it through, made once the talk has slid away.
    @State private var talkMove: PendingTalkMove?
    /// The first-run welcome, over everything until the player starts or skips.
    @State private var showingWelcome: Bool
    @AppStorage(Welcome.key) private var welcomeSeen = false

    /// The app opens on the home screen when it is on, otherwise on the New Game sheet;
    /// tests and screenshots that picture the game screen skip both, and may open the coach.
    init(startsWithNewGame: Bool = true, startsAtHome: Bool? = nil,
         match: MatchController? = nil, coachOpen: Bool = false) {
        // The tap tests bring a sample player's saved mistakes (`-showcaseMistakes YES`).
        let trainingStore = Showcase.training() ?? TrainingStore.live()
        _training = State(initialValue: trainingStore)
        // The training streak carries over into the daily one the first time.
        // The tap tests bring a day whose Move is played (`-showcaseMovePlayed YES`).
        _daily = State(initialValue: Showcase.daily() ?? DailyStore.live(trainingStreak: trainingStore.progress.streak))
        if let match { _match = State(initialValue: match) }
        let home = startsAtHome ?? (startsWithNewGame && HomeScreen.isOn())
        let welcome = startsWithNewGame && !Welcome.isUnderTest && Welcome.shouldShow()
        _showingHome = State(initialValue: home)
        _homeLit = State(initialValue: home)
        _showingWelcome = State(initialValue: welcome)
        // A game picked up from before the app was closed is on the board: nothing asks for a new one.
        openNewGameOnAppear = startsWithNewGame && !home && !welcome && match?.isUnderway != true
        _coachExpanded = State(initialValue: coachOpen)
    }

    private var coverBinding: Binding<AppRouter.Cover?> {
        Binding(get: { router.cover }, set: { router.cover = $0 })
    }

    private var sheetBinding: Binding<AppRouter.Sheet?> {
        Binding(get: { router.sheet }, set: { router.sheet = $0 })
    }

    /// The look picked in Settings, for the game and everything else.
    private var theme: BoardTheme { .named(themeID) }

    /// The same look, for training, puzzles, lessons and the other screens away from the game.
    private var chosenTheme: BoardTheme { .named(themeID) }
    /// The orb is unfolded, so nothing else fits beside it.
    private var coachIsWide: Bool { coachExpanded }
    /// The board is out of sight: the app is in the background, or another screen covers the game.
    /// The clock and the rival wait while it is.
    private var boardHidden: Bool { scenePhase != .active || boardCovered }
    /// Another screen is over the game, or in its place.
    private var boardCovered: Bool {
        showingHome || router.isPresenting
            || coach.presentedLesson != nil || coach.presentedSession != nil
            || challenges?.isPresenting == true || talkMove != nil
            || showingWelcome || showingIntroFilm || filmCurtain || router.launchFilmActive
    }
    /// A rival's game is on screen with nothing over it: turned sideways, the phone shows his
    /// scene, the King's hall, the Cub's forest and the rest (`BroadcastView`). Every other
    /// screen stays upright.
    private var hallOpen: Bool {
        BroadcastHall(match.setup.level) != nil && match.hasStarted && !boardCovered && BroadcastStage.staysOpen(while: scenePhase)
    }
    /// Seconds from a game ending until its summary opens: once the ending has been seen on
    /// the board (the losing king is down, a draw's lights have settled), and one beat more.
    /// A checkmate holds the board for its torchlight finale and opens the summary as it ends.
    private var summaryWait: TimeInterval {
        match.torchFinale == nil ? match.endingDelay + 0.7 : match.endingDelay + match.finaleLength + 0.15
    }

    /// Starting a game now would cost the one in progress: the rival it is against, so the
    /// screens that start games can ask first.
    private var forfeits: String? {
        match.newGameForfeits ? match.opponentName : nil
    }
    /// Who "Play from here" plays: the rival and clock of the game under way, or of the last one picked.
    private var fromHereSetup: MatchController.Setup {
        match.hasStarted ? match.setup : NewGameSheet.savedSetup()
    }
    /// While a game is under way, looking at the engine's lines for it earns the army half, like
    /// Undo. Playing one of them is help, like a hint (`analyzer.onShown`).
    private var analyzeGame: (() -> Void)? {
        guard match.isUnderway else { return nil }
        return { [match] in match.markAssisted() }
    }

    /// The players' lines, the moves and the dock keep this far from the screen's edges.
    private static let inset: CGFloat = 16
    /// Between a player's line and the board, and between your line and the moves.
    private static let gap: CGFloat = 6
    /// The least room kept above and below the players and the board.
    private static let edgeRoom: CGFloat = 6
    /// Height a growing 3D board leaves free for the gaps around the plates.
    private static let boardAir: CGFloat = 36
    /// The most a gap grows on a tall screen.
    private static let maxExtraGap: CGFloat = 14
    /// The dock: the orb and a little air around it.
    private static let dockHeight: CGFloat = CoachOrb.orbSize + 12
    /// On iPad the dock stays about a phone's width.
    private static let dockMaxWidth: CGFloat = 560
    /// The players' lines stay at least a phone's width when a short screen makes the board
    /// narrower; on iPad they match the board.
    private static let phoneWidth: CGFloat = 440
    /// How much of the screen the unfolded coach may take, so the board stays usable under it.
    private static let coachShare: CGFloat = 0.45
    private static let resultShare: CGFloat = 0.53
    /// What a game in play needs above the open coach: the title bar, the players' strip, the
    /// moves and the gaps, and a board about 250 pt across. On a short phone (an iPhone SE) the
    /// coach gives up height for it, and its details scroll; its share left the board 208 pt.
    private static let boardRoomOverCoach: CGFloat = 398
    /// The open coach is never asked to be shorter than this.
    private static let coachFloor: CGFloat = 200

    /// How tall the unfolded coach stands on a screen this tall: its share, less on a short
    /// phone during a game so the board stays playable. Taller phones are as they were.
    static func coachHeight(screen height: CGFloat, isOver: Bool) -> CGFloat {
        // A finished game gives the result a little more room: the board has had its say.
        guard !isOver else { return height * resultShare }
        return min(height * coachShare, max(coachFloor, height - boardRoomOverCoach))
    }
    /// A finished game's summary may stand this tall when its prizes need the room (the rating,
    /// a piece's new name, a rival's coin: Alex's pick, 2026-11-28). What it grows past
    /// `resultShare` stands over the foot of the board, which keeps its size; a summary with
    /// little to hand over is as tall as it always was. Past this, its rows scroll.
    private static let prizesShare: CGFloat = 0.72

    // The rows grow with the reader's text size, up to a point, and the board makes room.
    @ScaledMetric(relativeTo: .body) private var scaledPlateHeight: CGFloat = 64
    @ScaledMetric(relativeTo: .footnote) private var scaledStripHeight: CGFloat = 32
    @ScaledMetric(relativeTo: .footnote) private var scaledRibbonHeight: CGFloat = 32
    /// One player's line.
    private var plateHeight: CGFloat { min(scaledPlateHeight, 72) }
    @ScaledMetric(relativeTo: .footnote) private var scaledTauntRoom: CGFloat = 24
    /// The rival's line above the board is a line taller, so its taunt can run to two
    /// (Alex, 2026-11-08: the whole taunt, never cut off).
    private var topPlateHeight: CGFloat {
        let rivalOnTop = match.setup.opponent == .computer
            && !match.game.humanColors.contains(bottomColor.opposite)
        return plateHeight + (rivalOnTop ? min(scaledTauntRoom, 32) : 0)
    }
    /// Both players on one line, while the coach is open.
    private var stripHeight: CGFloat { min(scaledStripHeight, 40) }
    private var ribbonHeight: CGFloat { min(scaledRibbonHeight, 38) }

    @Environment(\.horizontalSizeClass) private var sizeClass
    /// The board stops growing here: larger across an iPad, and no phone is this wide.
    private var maxBoardSide: CGFloat { sizeClass == .regular ? 900 : 680 }

    var body: some View {
        // Fonts read the look from here: rounded on Neon, plain SF Pro on the rest.
        let _ = ThemeFont.use(theme)
        presented
            .overlay {
                if filmCurtain {
                    Color.black.ignoresSafeArea().transition(.opacity)
                }
            }
            .overlay {
                if showingWelcome {
                    WelcomeFlow(canStartGame: !match.newGameForfeits, page: Welcome.showcasePage()) { play, choice in
                        finishWelcome(play: play, choice: choice)
                    }
                    .transition(.opacity)
                }
            }
            .overlay {
                // The intro film, once, right after the welcome; the welcome counts as open until
                // it ends, so nothing else opens over it.
                if showingIntroFilm {
                    IntroFilmView {
                        IntroFilm.markSeen()
                        // The welcome goes first, unseen under the film, so its last page never
                        // flashes back; then the film fades to the home.
                        var quiet = Transaction()
                        quiet.disablesAnimations = true
                        withTransaction(quiet) { showingWelcome = false }
                        endWelcomeAtHome()
                        withAnimation(.easeInOut(duration: 0.5)) { showingIntroFilm = false }
                    }
                    .transition(.opacity)
                }
            }
            .onChange(of: showingWelcome || showingIntroFilm, initial: true) { _, onboarding in
                router.onboardingActive = onboarding
            }
            .onChange(of: router.isBlockingExternalLinks) { _, blocked in
                if !blocked {
                    if DailyLink.pending { openDaily() }
                    if LiveGameLink.pending { openLiveGame() }
                }
            }
            .onChange(of: welcomeSeen) { _, seen in
                // Settings › How it works › Replay the welcome.
                if !seen { withAnimation(.easeInOut(duration: 0.35)) { showingWelcome = true } }
            }
            .onAppear {
                if openNewGameOnAppear, !openedInitialSheet {
                    openedInitialSheet = true
                    router.present(.newGame)
                }
                syncCoachSettings()
                // A game picked up from before the app was closed waits like any game under a
                // screen (`MatchController.pickUp`); with its board already in sight, it goes on.
                if match.isSuspended, !boardHidden { match.resume() }
                // A game left unfinished when a new one starts is still kept.
                match.onArchive = { [vault] game in vault.record(game) }
                // A rival remembers the last game against him, and names a piece of yours he takes.
                match.lastMeeting = { [vault] level in RivalMemory.of(level, in: vault.games) }
                match.pieceName = { [army, weak match] start in
                    guard let match else { return nil }
                    return army.name(ofPieceFrom: start, color: match.setup.playerColor)
                }
                // So is a finished game against a person, and it counts for the day. Leo grades
                // the player's side of it quietly afterwards, so Chess DNA reads it too.
                let grader = gameReader()
                challenges?.vault = vault
                challenges?.onGameFinished = { [vault, daily] game in
                    // A game already graded isn't put back as it was before.
                    guard vault.game(game.id)?.graded != true else { return }
                    vault.record(game)
                    daily.record(.game)
                    if !Welcome.isUnderTest { grader.catchUp() }
                }
                hookUpDaily()
                match.onAbandon = { [army] ledger, setup, assisted in
                    // Leaving a game for a new one counts as a loss, like resigning. Stepping away
                    // and coming back does not (`KeptGames`).
                    army.record(ledger, playerColor: setup.playerColor, won: false,
                                stakes: GameStakes(level: setup.level, assisted: assisted, staked: setup.stake))
                }
                // A move Analyze shows and the player then plays in the game under way is help.
                analyzer.onShown = { [weak match] moves, fen in match?.noteShown(moves, at: fen) }
                // Every grade reaches the coach, shown or not, so real mistakes are saved to practice.
                match.onReview = { [weak match, coach, training] review, latest in
                    guard let match else { return }
                    coach.observe(review, in: match, store: training, quietly: !latest || !match.showVerdicts)
                }
            }
            .task {
                // The welcome chime as the app opens, once per launch, unless the opening film
                // plays: its soft tone is the opening's sound then.
                if !GildedKnightOpening.playsFilm { SoundPlayer.shared.playWelcome() }
                await StockfishEngine.shared.warmUp()
                // Games against people that ended before they could be graded are read now.
                if !Welcome.isUnderTest { gameReader().catchUp() }
            }
            .onChange(of: showBestMoves) { _, on in
                // Hints turned back on anywhere (Settings) bring the button back for good.
                if on {
                    hintsHidden = false
                    if match.isUnderway, match.setup.stake != nil {
                        match.markAssisted()
                    }
                }
                syncCoachSettings()
            }
            .onChange(of: showSecondBest) { _, _ in syncCoachSettings() }
            .onChange(of: showVerdicts) { _, _ in syncCoachSettings() }
            .onChange(of: router.cover?.id) { _, _ in
                if let current = router.cover {
                    lastCover = current
                    switch current {
                    case .training, .puzzles: setCoach(expanded: false)
                    default: break
                    }
                }
            }
            .onChange(of: router.sheet) { _, sheet in
                if let sheet {
                    lastSheet = sheet
                    if sheet == .newGame || sheet == .analyze { setCoach(expanded: false) }
                }
            }
            .onChange(of: coach.presentedLesson?.id) { _, _ in
                if let lesson = coach.presentedLesson {
                    coach.presentedLesson = nil
                    router.present(.lesson(lesson))
                }
            }
            .onChange(of: coach.presentedSession?.id) { _, _ in
                if let plan = coach.presentedSession {
                    coach.presentedSession = nil
                    router.present(.session(plan))
                }
            }
            // A beaten rival asks to give up, and the person chooses.
            .modifier(RivalYieldQuestion(match: match))
            .onChange(of: match.isOver) { _, over in
                guard over else { return }
                recordArmy()
                // Before the game is saved: the marks are counted against what was earned before it.
                recordMarks()
                recordGame()
                // The first win over a rival earns its victory scene; it plays before the summary.
                victoryDue = VictoryScenes.earned(by: match.savedGame(), among: vault.games,
                                                  remembered: vault.rememberedBefore[match.gameID]?.beaten ?? [])
                // A game played to its end makes the day; resigning before a move doesn't.
                if match.game.plyCount > 0 { daily.record(.game) }
                // Let the last move land and the ending play out on the board (the king goes
                // over for a mate, a resignation or a flag alike; a draw's lights settle),
                // then open the summary.
                let number = match.gameNumber
                let wait = summaryWait
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(wait))
                    guard match.isOver, match.gameNumber == number, router.sheet != .newGame else { return }
                    openSummaryOrVictory()
                }
            }
            // Tapping past the torchlight finale opens the summary at once.
            .onChange(of: match.finaleSkipped) { _, skipped in
                guard skipped, match.isOver, router.sheet != .newGame else { return }
                openSummaryOrVictory()
            }
            // Every pane's gilded edge is cut from this look's metal (see Polish).
            .environment(\.polishMetal, theme.polishMetal)
    }

    /// A screen is open over Home or over the game, and the music rests under it (`SoundBoss`):
    /// training, today's move, puzzles, games, the army, a lesson, a session, Leo, Analyze,
    /// onboarding, opening film, or a game with a person.
    private var coversHome: Bool {
        router.cover?.coversMusic == true
            || router.sheet == .analyze
            || coach.presentedLesson != nil || coach.presentedSession != nil
            // Opening film, welcome, intro film, and rival-to-game curtain: Home's strings rest.
            || router.launchFilmActive || showingWelcome || showingIntroFilm || filmCurtain
            // A game with a friend, a daily game or an online one has no music of its own:
            // neither Home's strings nor a rival's theme play on under it.
            || challenges?.isPresenting == true
    }

    /// The game screen with its single centralized full-screen cover and sheet presenters.
    private var presented: some View {
        observed
            .fullScreenCover(item: coverBinding, onDismiss: handleCoverDismiss) { active in
                coverContent(for: active)
            }
            .sheet(item: sheetBinding, onDismiss: handleSheetDismiss) { active in
                sheetContent(for: active)
            }
            .animation(.easeInOut(duration: 0.35), value: theme.id)
            .onChange(of: coversHome, initial: true) { _, covers in
                // The music rests under any screen opened over it, Home's strings and a rival's
                // theme alike, so Leo is heard alone.
                SoundBoss.shared.cover(.screen, covers)
            }
    }

    private func handleCoverDismiss() {
        zoomFrom = nil
        let dismissed = lastCover
        lastCover = nil
        if dismissed?.isTalk == true {
            playTalkMove()
        }
        router.coverDidDismiss()
    }

    private func handleSheetDismiss() {
        let dismissed = lastSheet
        lastSheet = nil
        switch dismissed {
        case .newGame: startIfNeeded()
        case .settings: refreshDaily()
        default: break
        }
        router.sheetDidDismiss()
    }

    @ViewBuilder
    private func coverContent(for active: AppRouter.Cover) -> some View {
        switch active {
        case .training(let door):
            TrainingHubView(theme: chosenTheme, door: door)
                .environment(training).environment(puzzles).environment(vault).environment(daily)
                .homeZoom(.coach, in: homeZoom, when: zooms(.coach))
        case .daily:
            DailyMoveView(theme: chosenTheme, morePuzzles: {
                router.present(.puzzles)
            })
            .environment(daily).environment(puzzles).environment(training)
            .homeZoom(.daily, in: homeZoom, when: zooms(.daily))
        case .puzzles:
            PuzzlesView(theme: chosenTheme)
                .environment(puzzles).environment(training)
                .homeZoom(.puzzles, in: homeZoom, when: zooms(.puzzles))
        case .games(let opening, let ply):
            RewindGamesView(theme: chosenTheme, opening: opening, openingPly: ply, forfeits: forfeits) { game in
                playAgain(game)
            }
            .environment(vault).environment(training)
            .homeZoom(.games, in: homeZoom, when: zooms(.games))
        case .army:
            // Opened from Home, the quest and a held piece each carry a button that plays the
            // rival; over a game they stay words only.
            ArmyView(theme: chosenTheme, color: match.setup.playerColor, nextRival: armyQuestRival,
                     play: showingHome && stageHome ? { level in playArmyQuest(level) } : nil)
                .environment(army)
                .homeZoom(.army, in: homeZoom, when: zooms(.army))
        case .welcomeFilm(let choice):
            RivalsHall(start: choice.experience.level, intro: true, begin: { level in
                var setup = choice.setup()
                setup.level = level
                startGame(setup, underFilm: { router.cover = nil })
            }, close: {
                router.cover = nil
                lookAround()
            })
            .environment(vault)
        case .nextRivalFilm(let targetLevel, let priorSetup):
            RivalsHall(start: targetLevel, intro: true, begin: { level in
                var setup = MatchController.Setup(playerColor: priorSetup.playerColor, level: level,
                                                  timeControl: priorSetup.timeControl)
                setup.opponent = priorSetup.opponent
                UserDefaults.standard.set(level.rawValue, forKey: "setup.level")
                startGame(setup, underFilm: { router.cover = nil })
            }, close: { router.cover = nil })
            .environment(vault)
        case .victory(let beaten):
            VictorySceneView(beaten: beaten) {
                router.cover = nil
                // The summary, with the rival's coin and the next rival's offer, waits under it.
                if match.isOver { setCoach(expanded: true) }
            }
        case .lesson(let lesson):
            LessonScreen(lesson: lesson, theme: chosenTheme)
                .environment(training).environment(daily)
        case .session(let plan):
            // Asked for with one tap, so it starts at once. The puzzle store lets a missed
            // puzzle in the session come back for review.
            SessionView(plan: plan, theme: chosenTheme, startsAtOnce: true)
                .environment(training).environment(puzzles).environment(daily)
                .homeZoom(stageHome ? .session : .coach, in: homeZoom, when: zooms(.session))
        case .talk(let session):
            TalkPanel(session: session, theme: theme, play: { (uci: String) in
                session.close()
                talkMove = PendingTalkMove(fen: session.fen, uci: uci)
                router.cover = nil
            }, close: {
                session.close()
                router.cover = nil
            })
        }
    }

    @ViewBuilder
    private func sheetContent(for active: AppRouter.Sheet) -> some View {
        switch active {
        case .newGame:
            NewGameSheet(theme: theme, forfeits: forfeits, start: { setup in
                withAnimation(.snappy) { match.start(setup) }
                router.sheet = nil
                leaveHome()
            }, challenge: {
                router.sheet = nil
                challenges?.compose()
            }, online: challenges == nil ? nil : {
                router.sheet = nil
                challenges?.playOnline()
            }, onlineWaiting: challenges?.onlineWaiting)
            .task { await challenges?.refreshOnlineCount() }
            .environment(army)
            .environment(vault)
            .boardSheetGrabber(boardSheet)
        case .settings:
            SettingsSheet()
                .boardSheetGrabber(boardSheet)
        case .premium:
            PremiumOfferView(feature: nil)
        case .analyze:
            AnalyzeSheet(
                theme: theme,
                // Not the game on the board while the Ashen King is still playing it: he
                // allows no engine lines (Alex, 2026-12-10).
                currentFEN: match.hasStarted && (match.setup.level.allowsHelp || match.isOver) ? match.game.fen : nil,
                engine: StockfishEngine.shared,
                session: analyzer,
                rival: fromHereSetup.rival.name,
                clock: fromHereSetup.timeControl,
                forfeits: forfeits,
                onAnalyzeGame: analyzeGame
            ) { draft in
                play(from: draft)
            }
            .environment(vault)
            .boardSheetGrabber(boardSheet)
        }
    }

    /// The screens in the player's look, with what they read and what reaches them from outside.
    /// Apart from `observed` below: as one chain the two took the compiler over a second.
    private var dressed: some View {
        screens
            // Switching between Neon and the executive look updates font design without destroying view identity.
            // Only Neon sets a design: .default here is not "leave it", it turns every font below it
            // (Geist, the serif headings, the Cinzel carving) into SF Pro (Alex's Home, 2026-12-05,
            // "Beauty of CHess"). nil leaves each view's own font alone.
            .fontDesign(theme.glows ? .rounded : nil)
            .tint(theme.accent)
            .preferredColorScheme(windowScheme)
            .environment(training)
            .environment(coach)
            .environment(army)
            .environment(vault)
            .environment(puzzles)
            .environment(daily)
            // Review game on a finished friend or online game: Rewind opens on it once that
            // game's own screen has slid away.
            .onChange(of: challenges?.reviewing) { _, id in
                guard let id else { return }
                challenges?.reviewing = nil
                router.present(.games(opening: id, ply: nil))
            }
            .onReceive(NotificationCenter.default.publisher(for: DailyLink.notification)) { _ in openDaily() }
            .onReceive(NotificationCenter.default.publisher(for: LiveGameLink.notification)) { _ in openLiveGame() }
            // The game under way on the Lock Screen and in the Dynamic Island.
            .modifier(LiveGameFollow(match: match))
            .modifier(KeepsGame(match: match))
            // A rival's theme plays while his game is on this screen, and follows the fight.
            .modifier(FollowsTheFight(match: match, atBoard: !showingHome))
    }

    /// The game screen, watching the match for the coach and the clock.
    private var observed: some View {
        dressed
            .onChange(of: match.reelLog.count) { _, _ in
                // The last grades can land just after the game ends.
                if match.isOver { recordGame() }
            }
            .onChange(of: match.gameNumber) { _, _ in
                newsTurn?.cancel()
                newsTurn = nil
                newsQueue.removeAll()
                armyNews = nil
                coach.gameStarted()
                announceGrudge()
                // Nothing on screen carries over from the last game.
                setCoach(expanded: false)
            }
            .onChange(of: match.game.moveCount) { _, _ in
                guard let played = match.game.lastPlayed else { return }
                if match.game.humanColors.contains(played.color) {
                    // Once the learner moves on, the tip about the move before is over.
                    coach.dismiss()
                } else {
                    sayRivalMove(played)
                }
            }
            .onChange(of: boardHidden) { _, hidden in
                if hidden { match.suspend() } else { match.resume() }
            }
            // The person's clock has run into its last ten seconds: felt once, with its tick.
            .sensoryFeedback(.impact(weight: .medium), trigger: match.lowTimeWarnings) { _, _ in hapticsOn }
            .onChange(of: hallOpen, initial: true) { _, open in
                AppOrientation.allowLandscape(open)
            }
            .onChange(of: CloudProgress.shared.arrivals) { _, _ in
                takeCloudProgress()
            }
            .onChange(of: scenePhase) { _, phase in
                // Progress goes to the player's iCloud on the way out, and what another phone
                // sent is picked up on the way back.
                if phase != .inactive { CloudProgress.shared.sync() }
                // A new day may have started while away; the reminders, widget, and entitlements follow.
                if phase == .active {
                    refreshDaily()
                    Task { await Premium.shared.refreshEntitlement() }
                    if !Welcome.isUnderTest { quietGrader?.catchUp() }
                } else if phase == .background {
                    refreshDaily()
                    quietGrader?.stop()
                    // iOS may end the app while it is away: a game long enough to keep is kept in
                    // Your games, flushed asynchronously inside a background task so the main thread
                    // is never blocked.
                    if match.hasStarted, !match.isOver,
                       match.game.plyCount >= MatchController.pliesWorthKeeping {
                        recordGame()
                        vault.flushInBackground()
                    }
                }
            }
            .onChange(of: BoardView.playsIn3D(theme, setting: sculpted3D), initial: true) { _, threeD in
                timeSounds(threeD: threeD)
            }
            .onChange(of: challenges?.isPresenting == true) { _, presenting in
                // Challenge a friend takes the place of whatever was up (the New Game sheet that opened
                // it, or any screen a friend's link arrived over); with no game under way, the sheet comes back after.
                if presenting {
                    closeCovers()
                } else {
                    if challenges?.reviewing != nil || router.isPresenting {
                        return
                    } else if DailyLink.pending {
                        // Today's Move was asked for during a friend game: it opens now that the game has closed.
                        openDaily()
                    } else if !match.hasStarted, !showingHome {
                        router.present(.newGame)
                    }
                }
            }
            .onChange(of: match.clock?.running, initial: true) { _, running in
                // The screen stays awake while a clock runs.
                IdleTimerCoordinator.shared.set(.rivalClock, active: running != nil)
            }
    }

    /// The home screen, or the game once one is under way.
    @ViewBuilder
    private var screens: some View {
        if showingHome {
            let homeCovered = router.isPresenting || challenges?.isPresenting == true
                || showingWelcome || showingIntroFilm || router.launchFilmActive || scenePhase != .active
            // The home is dressed in the player's own look, not a rival's board.
            HomeView(match: match, theme: .named(themeID), actions: homeActions, tab: homeTab, rises: homeRises,
                     onTab: { tab in homeTab = tab })
                .environment(\.homeZoom, homeZoom)
                .environment(\.homeZoomMark, { id in zoomFrom = id })
                .environment(\.weatherRests, homeCovered)
                .transition(.opacity)
        } else {
            gameScreen
                .transition(.opacity)
        }
    }

    private var homeActions: HomeActions {
        HomeActions(
            play: { router.present(.newGame) },
            start: { setup in
                withAnimation(.snappy) { match.start(setup) }
                leaveHome()
            },
            startFromFilm: { setup, closeFilm in startGame(setup, underFilm: closeFilm) },
            playRival: { level in
                // The New Game sheet opens on this rival.
                UserDefaults.standard.set(level.rawValue, forKey: "setup.level")
                router.present(.newGame)
            },
            resume: { leaveHome() },
            analyze: { router.present(.analyze) },
            analyzePosition: { fen in
                // Opened on a position (the home's masterpiece): straight to its analysis.
                analyzer.analyze(fen: fen)
                router.present(.analyze)
            },
            train: { router.present(.training(door: nil)) },
            chessDNA: { router.present(.training(door: .games)) },
            trainToday: { plan in router.present(.session(plan)) },
            puzzles: { router.present(.puzzles) },
            dailyMove: { openDaily() },
            rewind: { router.present(.games(opening: nil, ply: nil)) },
            openGame: { game, ply in
                router.present(.games(opening: game.id, ply: ply))
            },
            army: { router.present(.army) },
            settings: { router.present(.settings) },
            // The You panel's Premium row was built but never switched on, so a free player
            // could only find Premium in Settings or by running out of something (inspection, 2026-11-14).
            premium: { router.present(.premium) }
        )
    }

    /// VoiceOver hears the rival's move wherever their line stands, with the coach open or the board
    /// turned too: "The Hunter: Knight takes the pawn on e4, check".
    private func sayRivalMove(_ played: PlayedMove) {
        Spoken.now("\(match.setup.rival.name): \(HintWords.phrase(for: played))")
    }

    // MARK: The daily habit

    /// Everything that counts for the day reports to the daily store; a milestone marks a piece;
    /// every change reaches the widget and the reminders.
    private func hookUpDaily() {
        puzzles.onRated = { [daily] outcome in daily.record(.ratedPuzzle(solved: outcome != .missed)) }
        training.onFinished = { [daily] in daily.record(.training) }
        daily.onMilestone = { [army] days in
            guard let news = army.markStreak(days: days) else { return nil }
            // On the game screen the banner says so; the home's Today card says it too.
            if !showingHome { show(news, after: 3.0) }
            return news.name
        }
        daily.onChange = { refreshDaily() }
        refreshDaily()
        #if DEBUG
        // CI's pictures open Today's Move with `-showcaseDaily YES`; a normal launch never passes it.
        if UserDefaults.standard.bool(forKey: "showcaseDaily") { DailyLink.pending = true }
        #endif
        if DailyLink.pending { openDaily() }
        if LiveGameLink.pending { openLiveGame() }
        #if DEBUG
        // CI's pictures open one screen over the home with `-showcaseOpen learn`.
        if let screen = UserDefaults.standard.string(forKey: "showcaseOpen") { openForShowcase(screen) }
        #endif
    }

    #if DEBUG
    /// The screens CI can picture on the simulator: `-showcaseOpen learn` (or dna, settings, analyze,
    /// newgame, puzzles, army, games, premium). A normal launch never passes it.
    private func openForShowcase(_ screen: String) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            switch screen {
            case "learn": router.present(.training(door: nil))
            // Learn opened on Chess DNA, as Home's Chess DNA card opens it.
            case "dna": router.present(.training(door: .games))
            case "settings": router.present(.settings)
            case "analyze": router.present(.analyze)
            case "newgame": router.present(.newGame)
            case "puzzles": router.present(.puzzles)
            case "army": router.present(.army)
            case "games": router.present(.games(opening: nil, ply: nil))
            case "premium": router.present(.premium)
            default:
                // `-showcaseOpen victory-1000s`: the scene after that rival falls.
                if let beaten = MatchController.Level.allCases.first(where: { "victory-\($0.rival.slug)" == screen }) {
                    router.present(.victory(beaten: beaten))
                }
            }
        }
    }
    #endif

    /// iCloud brought progress back while the app is open (a new iPhone's first minute, or the
    /// player's other phone): the stores read their files again, and the widget follows.
    private func takeCloudProgress() {
        training.reloadFromDisk()
        daily.reloadFromDisk()
        puzzles.reloadFromDisk()
        army.reloadFromDisk()
        EndgameProgress.shared.reloadFromDisk()
        if vault.isOnDevice { RatingStanding.note(vault.games) }
        refreshDaily()
    }

    private func refreshDaily() {
        DailyUpkeep.refresh(daily: daily, army: army, lastGame: vault.games.map(\.date).max())
        // Today's Move on the Lock Screen until it's done (never over a game there).
        DailyActivityKeeper.shared.follow(daily: daily)
    }

    /// Closes every screen opened over the home or the game, here and in the views that own
    /// their own (the rivals' hall, Review game, Highlights), so a link's screen can come forward.
    private func closeCovers() {
        coach.presentedLesson = nil
        coach.presentedSession = nil
        confirmingResign = false
        confirmingDraw = false
        router.dismissAll()
    }

    /// The game on the Lock Screen was tapped: the game comes forward, over the home and any
    /// screen opened over it. (After a cold start there is no game, and the home stays.)
    private func openLiveGame() {
        guard !router.isBlockingExternalLinks else {
            LiveGameLink.pending = true
            return
        }
        LiveGameLink.pending = false
        guard match.hasStarted else { return }
        if challenges?.isPresenting == true { challenges?.dismiss() }
        closeCovers()
        leaveHome()
    }

    /// Opens Today's Move over whatever is showing (from Home, the widget or a reminder).
    private func openDaily() {
        guard !router.isBlockingExternalLinks else {
            DailyLink.pending = true
            return
        }
        DailyLink.pending = false
        // A game with a friend keeps the screen (leaving a timed one costs clock): Today's Move
        // opens when it closes.
        if challenges?.isPresenting == true {
            DailyLink.pending = true
            return
        }
        router.present(.daily)
    }

    /// The rival up next, as Home works it out: the one played last while it is open, else the
    /// first one on the ladder not yet beaten.
    private var armyQuestRival: MatchController.Level {
        let ladder = RivalLadder.live()
        if let raw = UserDefaults.standard.object(forKey: "setup.level") as? Int,
           let stored = MatchController.Level(rawValue: raw), ladder.isOpen(stored) {
            return stored
        }
        return ladder.current
    }

    /// The army screen's quest button: the army closes, and once it has dismissed Home plays
    /// that rival as its own quest button does.
    private func playArmyQuest(_ level: MatchController.Level) {
        router.dismissCover {
            NotificationCenter.default.post(name: ArmyQuestLink.play, object: level.rawValue)
        }
    }

    /// Tips keep out of the way of the army's news and the unfolded coach.
    private var tipsBlocked: Bool {
        armyNews != nil || coachExpanded || showingWelcome || showingIntroFilm
    }

    /// The welcome is done: tapping Skip goes straight to Home; finishing Welcome plays
    /// Road to the Throne once on first run and lands on Home.
    private func finishWelcome(play: Bool, choice: WelcomeChoice) {
        if !play {
            endWelcomeAtHome()
            return
        }
        if IntroFilm.shouldShow() {
            withAnimation(.easeInOut(duration: 0.5)) {
                showingIntroFilm = true
            }
            return
        }
        withAnimation(.easeInOut(duration: 0.35)) { showingWelcome = false }
        syncCoachSettings()
        match.start(choice.setup())
        leaveHome()
    }

    /// Lands cleanly on Home after the welcome or intro film.
    private func endWelcomeAtHome() {
        withAnimation(.easeInOut(duration: 0.35)) { showingWelcome = false }
        syncCoachSettings()
        if !showingHome { goHome() }
    }

    /// "Look around first", or backing out of the first rival's film: the home stays, or the New
    /// Game sheet opens over a bare board.
    private func lookAround() {
        if !showingHome, !match.hasStarted { router.present(.newGame) }
    }

    /// Begin on a rival's film. The film has faded to black (`RivalsHall.face`); `closeFilm`
    /// takes it away at once onto a black of our own, the game is set up behind that black, and
    /// the board fades up: the home, or the game just finished, is never seen between the film
    /// and the game.
    private func startGame(_ setup: MatchController.Setup, underFilm closeFilm: @escaping () -> Void) {
        var quiet = Transaction()
        quiet.disablesAnimations = true
        withTransaction(quiet) {
            filmCurtain = true
            closeFilm()
        }
        Task { @MainActor in
            // A beat, so the film is gone before the screen that showed it is.
            try? await Task.sleep(for: .milliseconds(80))
            withTransaction(quiet) {
                setCoach(expanded: false)
                match.start(setup)
                leaveHome(animated: false)
            }
            // Pieces walking home from a game just finished do it behind the black.
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(.easeInOut(duration: 0.45)) { filmCurtain = false }
        }
    }

    private func leaveHome(animated: Bool = true) {
        guard showingHome else { return }
        homeLit = false
        if animated {
            withAnimation(.easeInOut(duration: 0.35)) { showingHome = false }
        } else {
            showingHome = false
        }
    }

    private func goHome() {
        setCoach(expanded: false)
        // A victory theme still playing fades as the game leaves the screen.
        SoundPlayer.shared.stopAll(fade: 0.4)
        homeRises = true
        homeTab = .today
        withAnimation(.easeInOut(duration: 0.35)) {
            showingHome = true
        } completion: {
            homeLit = showingHome
        }
        // The home has started its rise by now; a later redraw of it (a new look) starts at rest.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            homeRises = false
        }
    }

    /// The window's light: Welcome follows the chosen home room's light or dark obsidian, the
    /// home's room follows Light/Middle/Dark while it shows, and the board's look rules elsewhere.
    private var windowScheme: ColorScheme? {
        if showingWelcome && !showingIntroFilm { return homeTone.scheme }
        if showingHome, homeLit, boardSheet || stageHome { return homeTone.scheme }
        return theme.isDark ? .dark : nil
    }

    /// Whether a screen grows out of the Home tile that opens it (iOS 18's zoom). On today's Home
    /// only the tile that was just tapped does: Today's Move, Puzzles and the coach's session.
    /// The same screens opened from the bar, a menu, a number or the game slide up, since there
    /// is nothing on screen for them to grow from. The older Home layouts keep their own rule.
    private func zooms(_ id: HomeZoomID) -> Bool {
        guard showingHome else { return false }
        if stageHome { return zoomFrom == id }
        switch id {
        case .daily, .coach, .session: return true
        case .puzzles, .games, .army: return boardSheet
        }
    }

    /// The board, the players and the dock inside the navigation bar, sized to the screen.
    private var gameScreen: some View {
        GeometryReader { screen in
            let showBroadcast = hallOpen && screen.size.width > screen.size.height
            ZStack {
                // Kept alive under the scene: turning the phone back finds the game as it was left.
                uprightGame(screen)
                    .opacity(showBroadcast ? 0 : 1)
                    .allowsHitTesting(!showBroadcast)
                    .accessibilityHidden(showBroadcast)
                if showBroadcast {
                    // The phone is on its side against the Ashen King or the Cub: his scene.
                    BroadcastView(match: match, theme: theme)
                        .transition(.opacity)
                }
            }
            .animation(Motion.scene, value: showBroadcast)
        }
    }

    /// The game as always: the board, the players and the dock inside the navigation bar.
    private func uprightGame(_ screen: GeometryProxy) -> some View {
        NavigationStack {
            GeometryReader { geo in
                boardLayout(in: geo.size)
            }
            // The army's news floats just above the dock, clear of both players' lines.
            .overlay(alignment: .bottom) {
                if let news = armyNews {
                    ArmyNewsBanner(news: news, color: match.setup.playerColor, theme: theme, open: {
                        armyNews = nil
                        router.present(.army)
                    })
                    .padding(.horizontal, Self.inset)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            // A banner is felt as it slides in: a happy buzz for a mark earned or a piece set
            // free, a light tap for the news before a game.
            .sensoryFeedback(trigger: armyNews) { _, news in
                guard hapticsOn, let news else { return nil }
                switch news.kind {
                case .grudge, .staked: return .impact(weight: .light)
                case .captured: return .warning
                default: return .success
                }
            }
            // A one-line tip the first time a hidden gesture or a rule would help.
            .overlay(alignment: .bottom) {
                GameTips(match: match, theme: theme, blocked: tipsBlocked)
                    .frame(maxWidth: Self.dockMaxWidth)
                    .padding(.horizontal, Self.inset)
                    .padding(.bottom, 8)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                let coachHeight = Self.coachHeight(screen: screen.size.height, isOver: match.isOver)
                // Its summary may grow past that, over the board, as far as its prizes need.
                let summaryHeight: CGFloat? = match.isOver ? screen.size.height * Self.prizesShare : nil
                if boardSheet {
                    gameSheet(coachHeight: coachHeight, summaryHeight: summaryHeight, bottom: screen.safeAreaInsets.bottom)
                } else {
                    dock(coachHeight: coachHeight, summaryHeight: summaryHeight)
                        .frame(maxWidth: Self.dockMaxWidth)
                        .padding(.horizontal, Self.inset)
                        .padding(.top, 8)
                        // Above the home indicator; on a phone without one, a little off the edge.
                        .padding(.bottom, screen.safeAreaInsets.bottom > 0 ? 0 : 8)
                }
            }
            .background {
                SheetBackdrop(theme: theme)
                    .overlay {
                        // The Ashen King plays in his storm (Alex, 2026-11-08).
                        if stormy { DragonStorm().transition(.opacity) }
                    }
                    .animation(.easeInOut(duration: 1.2), value: stormy)
            }
            .navigationTitle("Beauty of Chess")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
        }
    }

    /// The opponent's line above the board and the moves under it (your own line is in the dock);
    /// the whole block sits in the middle of the space. The board runs edge to edge on a
    /// phone. While the coach is open the two players fold into one line.
    /// Against the Ashen King, rain and lightning fill the backdrop behind the board.
    private var stormy: Bool {
        match.setup.level == .grandmaster
    }

    /// The side whose line is under the board: yours, unless the board is flipped.
    private var bottomColor: Piece.Color { match.isBoardFlipped ? .black : .white }

    private func boardLayout(in size: CGSize) -> some View {
        let compact = coachExpanded
        let aspect = boardAspect
        // Your own line sits in the dock.
        let lines = compact ? stripHeight : topPlateHeight
        let gaps = Self.gap * 2
        let fixed = lines + gaps + ribbonHeight + Self.edgeRoom * 2
        // The headroom over a flat board grows with the board, so it is solved for with it.
        let room = max(0, size.height - fixed)
        let byHeight = room * aspect / (1 + headroom * aspect)
        let side = max(0, min(size.width, maxBoardSide, byHeight))
        // A standing 3D board grows down into spare height (its camera tips higher to fill it),
        // keeping a little air for the plates around it.
        let tallest = BoardView.tallestAspect(theme, setting: sculpted3D, framing: framing)
        let boardHeight = min(side / max(tallest, 0.01), max(side / max(aspect, 0.01), room - side * headroom - Self.boardAir))
        let lineWidth = max(0, max(side, min(size.width, Self.phoneWidth)) - Self.inset * 2)
        // A tall phone has height to spare once the board fills the width. It is shared out
        // between the gaps and the edges, like the Home's cards, instead of pooling above and below.
        let used = fixed + side * headroom + boardHeight
        let spare = max(0, size.height - used)
        let slots: CGFloat = 2
        let gap = Self.gap + min(spare / (slots + 2), Self.maxExtraGap)
        let topColor = bottomColor.opposite
        return VStack(spacing: 0) {
            Spacer(minLength: Self.edgeRoom)
            Group {
                if compact {
                    PlayersStrip(match: match, theme: theme)
                        .frame(width: lineWidth, height: stripHeight)
                } else {
                    ExecutivePlate(match: match, theme: theme, color: topColor)
                        .frame(width: lineWidth, height: topPlateHeight)
                        .environment(\.weatherRests, boardHidden)
                }
            }
            Color.clear.frame(height: gap + side * headroom)
            board
                .frame(width: side, height: boardHeight)
            Color.clear.frame(height: gap)
            ribbonRow
                .frame(width: lineWidth, height: ribbonHeight)
            Spacer(minLength: Self.edgeRoom)
        }
        .frame(maxWidth: .infinity)
    }

    /// Room kept over a flat board of standing pieces, as a share of the board's width (the board
    /// with its frame is 9 squares wide, a little over 8 with coordinates off): the far rank's kings rise a little above its frame.
    /// The 3D board and Neon's flat pieces stay within the board.
    private var headroom: CGFloat {
        theme.spritePieces && !BoardView.playsIn3D(theme, setting: sculpted3D) ? SpriteFrame.sideOn.boardRise / theme.squaresAcross(coordinates: showsCoordinates) : 0
    }

    /// The live board.
    private var board: some View {
        BoardView(match: match, theme: theme, framing: framing)
    }

    /// The moves, beside them the Tilted / Flat switch.
    private var ribbonRow: some View {
        HStack(spacing: 8) {
            // The moves on their own glass, like the players' lines above them.
            MoveRibbon(moves: match.game.moves, theme: theme, isOver: match.isOver,
                       pliesBefore: TrainingChess.pliesBefore(match.startPosition.fen))
                .padding(.horizontal, 14)
                .frame(maxHeight: .infinity)
                .glassPane(Capsule())
            BoardViewSwitch(theme: theme)
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { foot in
            ribbonFoot = foot
        }
        .opacity(ribbonHidden ? 0 : 1)
        .allowsHitTesting(!ribbonHidden)
        .accessibilityHidden(ribbonHidden)
        .animation(.easeOut(duration: 0.2), value: ribbonHidden)
    }

    /// A finished game's summary has grown up over the moves under the board. They step out
    /// of sight while it has: its top edge would cut through them, and what was left showed
    /// as a sliver of their glass above it.
    private var ribbonHidden: Bool {
        // The summary's glass begins 4 points above the dock's row; 4 more is the least air
        // between it and the moves.
        coachExpanded && match.isOver && dockTop < ribbonFoot + 8
    }

    /// Width over height of the board in play: 1 for the flat looks, wider for the 3D board.
    private var boardAspect: CGFloat {
        BoardView.aspect(theme, setting: sculpted3D, framing: framing)
    }

    /// How the 3D board is seen: the Board view setting.
    private var framing: SculptedCamera.Framing {
        tilt.framing
    }

    /// Home, the game in the middle, then New game and everything else in one menu, so the
    /// title always has room. On iOS 26 each side sits on the system's own glass.
    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if homeScreenOn {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    goHome()
                } label: {
                    Label("Home", image: Glyphs.home)
                }
                .tint(.primary)
            }
        }
        ToolbarItem(placement: .principal) {
            ExecutiveMatchTitle(match: match)
        }
        if !homeScreenOn {
            // With Home on, new games start only from Home (Alex, 2026-11-07).
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    router.present(.newGame)
                } label: {
                    Label("New game", systemImage: "plus")
                }
                .tint(.primary)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            moreMenu
                .tint(.primary)
        }
    }

    /// Everything that leaves the board for a moment, one tap away.
    private var moreMenu: some View {
        Menu {
            // Resign comes first and is there from the start of the game, so it is never hunted
            // for (Alex, 2026-11-12). Offer a draw sits just below it (Alex, 2026-11-10, option B).
            if match.canResign {
                Section {
                    Button(role: .destructive) {
                        confirmingResign = true
                    } label: {
                        Label("Resign", systemImage: "flag.fill")
                    }
                    Button {
                        confirmingDraw = true
                    } label: {
                        Label("Offer a draw", systemImage: "equal.circle")
                    }
                    .disabled(!match.canOfferDraw)
                }
            }
            // Saves the game for Analyze › Your games, while it is still being played too
            // (Alex, 2026-11-29). Kept by id, so it is saved once the game is recorded.
            if match.hasStarted {
                Section {
                    let saved = vault.isStarred(match.gameID)
                    Button {
                        vault.toggleStar(match.gameID)
                    } label: {
                        Label(saved ? "Saved for analysis" : "Save for analysis",
                              systemImage: saved ? "star.fill" : "star")
                    }
                }
            }
            // Flip is in the dock, so it isn't repeated here (Alex, 2026-11-08).
            // Your games and Your pieces live on Home (the You tab, Rooms and the army tile), so
            // the menu keeps them only when Home is off (Alex, 2026-11-12).
            Section {
                if !homeScreenOn {
                    Button {
                        router.present(.games(opening: nil, ply: nil))
                    } label: {
                        Label("Your games", image: Glyphs.games)
                    }
                    Button {
                        router.present(.army)
                    } label: {
                        Label("Your army", image: Glyphs.army)
                    }
                }
                Button {
                    router.present(.settings)
                } label: {
                    Label("Settings", image: Glyphs.settings)
                }
            }
        } label: {
            Label("More", systemImage: "ellipsis")
        }
        .confirmationDialog("Resign this game?", isPresented: $confirmingResign, titleVisibility: .visible) {
            Button("Resign", role: .destructive) {
                withAnimation(.snappy) { match.resign() }
            }
            Button("Keep playing", role: .cancel) {}
        }
        .confirmationDialog("Offer \(match.opponentName.midSentence) a draw?", isPresented: $confirmingDraw, titleVisibility: .visible) {
            Button("Offer a draw") {
                withAnimation(.snappy) { _ = match.offerDraw() }
            }
            Button("Keep playing", role: .cancel) {}
        } message: {
            Text("If it's accepted, the game ends level.")
        }
    }

    /// The dock: the row of controls around the orb on one floating pane of glass. When the orb
    /// unfolds, the same glass grows to hold the coach.
    private func dock(coachHeight: CGFloat, summaryHeight: CGFloat?) -> some View {
        let shape = RoundedRectangle(cornerRadius: coachExpanded ? 30 : Self.dockHeight / 2, style: .continuous)
        return dockRow(coachHeight: coachHeight, summaryHeight: summaryHeight)
            .glassPane(shape)
            .background {
                if theme.glows {
                    // Neon's dock glows in its accent, behind the glass.
                    shape.fill((theme.accent ?? .accentColor).opacity(0.16))
                        .blur(radius: 18)
                }
            }
            // Behind the glass, the board under the part of an open summary that stands over it.
            .background(alignment: .top) {
                if let room = summaryReserve(coachHeight, summaryHeight) {
                    SummaryVeil(room: room, radius: 30)
                }
            }
            // A touch on the part of an open summary that stands over the board stays in the dock.
            .background {
                if summaryReserve(coachHeight, summaryHeight) != nil { Color.clear.contentShape(shape) }
            }
            .frame(height: summaryReserve(coachHeight, summaryHeight), alignment: .bottom)
    }

    /// While a finished game's summary is open: the room it takes from the screen, which is
    /// what it always took. What it grows past that, as its prizes arrive, stands over the foot
    /// of the board, so the board keeps its size. Nil the rest of the time: the dock takes the
    /// room it needs.
    private func summaryReserve(_ coachHeight: CGFloat, _ summaryHeight: CGFloat?) -> CGFloat? {
        coachExpanded && summaryHeight != nil ? coachHeight : nil
    }

    /// The board style's dock: the home's glass sheet across the foot of the screen, with the
    /// same controls. Pulled up, the coach unfolds into it.
    private func gameSheet(coachHeight: CGFloat, summaryHeight: CGFloat?, bottom: CGFloat) -> some View {
        GameSheet(theme: theme, isOpen: coachExpanded, bottomInset: bottom,
                  reserve: summaryReserve(coachHeight, summaryHeight), setOpen: { opened in
            setCoach(expanded: opened)
        }) {
            dockRow(coachHeight: coachHeight, summaryHeight: summaryHeight)
        }
        .padding(.top, 8)
    }

    /// Your line on the left of the orb, three controls on its right. They step aside while the orb is wide.
    /// No glass of its own: it sits on the dock's.
    private func dockRow(coachHeight: CGFloat, summaryHeight: CGFloat?) -> some View {
        // The closed dock is never shorter than this. An open summary gets no least height: a
        // frame with only a least height is never taller than it is offered, so a summary that
        // had grown past the dock's room spilled out of it, top and bottom alike, and left the
        // glass behind. With none, the row is as tall as the summary, and the glass with it.
        let least: CGFloat? = summaryReserve(coachHeight, summaryHeight) == nil ? Self.dockHeight : nil
        return ZStack {
            HStack(spacing: 0) {
                // Your line ("Your move", captures, clock) in bold green, in place of the card
                // that sat under the board (Alex, 2026-11-07). Analyze lives in the orb; Train and
                // Puzzles wait off the game screen.
                ExecutivePlate(match: match, theme: theme, color: bottomColor, inDock: true)
                // Room for the grade, its advice and your captures under them, inside the dock;
                // in a timed game your clock sits under the words, so the line is a little taller.
                .frame(height: match.clock == nil ? 60 : 72)
                .padding(.leading, 10)
                .padding(.trailing, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The orb's place. Only a width: a bare Color.clear takes every bit of
                // height it is offered, which pushed the dock up and squeezed the board to nothing.
                Color.clear.frame(width: CoachOrb.orbSize + 12, height: 1)
                HStack(spacing: 0) {
                    // The Ashen King allows no takebacks and no hints (Alex, 2026-12-10).
                    if match.setup.level.allowsHelp {
                        DockButton(title: "Undo", symbol: Glyphs.undo, theme: theme) {
                            withAnimation(Motion.tap) { match.undo() }
                        }
                        .disabled(!match.canUndo)
                    }
                    // Off in the New Game box means off: no button to peek with (Alex, 2026-11-12).
                    if !hintsHidden, match.setup.level.allowsHelp {
                        DockButton(title: "Hints", symbol: showBestMoves ? Glyphs.hints : Glyphs.hintsOff,
                                   isOn: showBestMoves, theme: theme) {
                            showBestMoves.toggle()
                        }
                    }
                    DockButton(title: "Flip", symbol: Glyphs.flip, theme: theme) {
                        withAnimation(.snappy(duration: 0.45)) { match.flipBoard() }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 6)
            // The dock keeps its height, so its type stops growing a little sooner.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .opacity(coachIsWide ? 0 : 1)
            .scaleEffect(coachIsWide ? 0.92 : 1)
            .allowsHitTesting(!coachIsWide)
            CoachOrb(match: match, theme: theme, isExpanded: $coachExpanded,
                     expandedMaxHeight: summaryHeight ?? coachHeight,
                     expandedMinHeight: summaryHeight == nil ? nil : coachHeight,
                     newGame: homeScreenOn ? nil : { router.present(.newGame) },
                     home: homeScreenOn ? { goHome() } : nil, showGames: { router.present(.games(opening: nil, ply: nil)) },
                     talk: { openTalk() }, analyze: {
                         // From a game, Analyze opens on its first page with "This game" on top,
                         // not on an old photo's analysis; Home's Analyze still remembers (#119).
                         analyzer.leaveReading()
                         analyzer.analysis?.stopLine()
                         analyzer.path = []
                         router.present(.analyze)
                     },
                     faceNext: { level in
                         // The victory theme gives way to the next rival's film.
                         SoundPlayer.shared.stopAll(fade: 0.4)
                         router.present(.nextRivalFilm(level: level, setup: match.setup))
                     },
                     showArmy: { router.present(.army) })
                .padding(.horizontal, coachExpanded ? 0 : 6)
        }
        .frame(minHeight: least)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top in
            dockTop = top
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: coachIsWide)
    }

    /// Talk it through for the position on the board, over the game, which waits under it.
    private func openTalk() {
        guard router.cover?.isTalk != true, let session = match.talkSession() else { return }
        setCoach(expanded: false)
        router.present(.talk(session))
    }

    /// The move the player pressed Play on in Talk it through, made as their own now that the
    /// board is back in sight, so they see it land. Only on the position they talked about.
    private func playTalkMove() {
        guard let pending = talkMove else { return }
        talkMove = nil
        guard match.game.fen == pending.fen else { return }
        withAnimation(.snappy) { _ = match.playOwnMove(pending.uci) }
    }

    private func setCoach(expanded: Bool) {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
            coachExpanded = expanded
        }
    }

    private func syncCoachSettings() {
        match.showBestMoves = showBestMoves
        match.showSecondBest = showSecondBest
        match.showVerdicts = showVerdicts
    }

    /// Adds a finished game against the computer to the army, and announces
    /// the best thing a piece earned.
    private func recordArmy() {
        // A game given up before a move was played is no game for the army: no XP, no game
        // counted, and a piece on the line is not taken (as it doesn't make the day, above).
        guard match.game.plyCount > 0 else { return }
        guard match.setup.opponent == .computer, let ledger = match.game.ledger else { return }
        let won = match.winner.map { $0 == match.setup.playerColor }
        // The news is kept on the army (`lastNews`), and the end-of-game summary shows it as
        // rows of its own: a banner here slid in over the summary a moment after it opened.
        _ = army.record(ledger, playerColor: match.setup.playerColor, won: won, stakes: match.armyStakes)
    }

    /// As a game against a rival starts: the piece that rival keeps taking. It waits until the
    /// rival's greeting has had its moment, and comes once a day per rival: before every game it
    /// would be a nag.
    private func announceGrudge() {
        guard match.setup.opponent == .computer, match.game.ledger != nil else { return }
        // On the line: what this game decides comes first, every game.
        let level = match.setup.level
        if let slot = match.setup.stake, army.canStake(slot, against: level) {
            show(army.stakeNews(slot, against: level), after: 4.0)
            return
        }
        if let rescue = army.rescueNews(against: level) {
            show(rescue, after: 4.0)
            return
        }
        guard let news = army.grudge(against: match.setup.level) else { return }
        let key = "grudge.told.\(match.setup.level.rawValue)"
        if let told = UserDefaults.standard.object(forKey: key) as? Date, Calendar.current.isDateInToday(told) { return }
        UserDefaults.standard.set(Date(), forKey: key)
        show(news, after: 4.0)
    }

    /// Lines the army banner up to slide in after `delay`. Banners take turns, each with its
    /// full six seconds (a streak milestone and the game's own news can come within a second
    /// of each other), and news from a game since left for a new one is dropped.
    private func show(_ news: ArmyNews, after delay: Double) {
        let number = match.gameNumber
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            guard match.gameNumber == number else { return }
            newsQueue.append(news)
            showQueuedNews()
        }
    }

    /// Shows the banners waiting, one after another.
    private func showQueuedNews() {
        guard newsTurn == nil else { return }
        newsTurn = Task { @MainActor in
            while !newsQueue.isEmpty {
                let news = newsQueue.removeFirst()
                withAnimation(Motion.panel) { armyNews = news }
                try? await Task.sleep(for: .seconds(6))
                if armyNews == news {
                    withAnimation(.easeOut(duration: 0.3)) { armyNews = nil }
                }
                // A breath between two banners, so the second reads as its own news.
                if !newsQueue.isEmpty { try? await Task.sleep(for: .seconds(0.45)) }
            }
            newsTurn = nil
        }
    }

    /// The quiet grader for games against people, made the first time it is wanted.
    private func gameReader() -> QuietGrader {
        if let quietGrader { return quietGrader }
        let made = QuietGrader(vault: vault, store: training)
        quietGrader = made
        return made
    }

    /// Counts a win over a rival toward his three marks (`RivalMarks`): beaten, beaten with no
    /// help, beaten with a piece on the line. The new ones are rows of the summary.
    private func recordMarks() {
        // The ladder's own rule: a win with the coach's moves, or from a set-up position, beats nobody.
        guard match.setup.opponent == .computer, match.game.plyCount > 0, match.winBeatsRival else { return }
        let marks = RivalMarks.marks(helped: match.hadHelp, staked: match.setup.stake != nil,
                                     fromTheStart: match.game.ledger != nil)
        RivalMarks.count(win: marks, over: match.setup.level, in: match.gameID, keep: vault.isOnDevice)
    }

    /// Keeps the game for Rewind. Called again as late grades arrive; the vault updates it in place.
    /// After a game's ending has played out: the victory scene first when this game is the
    /// first win over its rival (once, `VictoryScenes`), else the summary.
    private func openSummaryOrVictory() {
        guard let beaten = victoryDue, router.cover == nil else {
            // Over another screen it waits in the Trophy Hall instead.
            victoryDue = nil
            setCoach(expanded: true)
            return
        }
        victoryDue = nil
        VictoryScenes.mark(beaten)
        // The win's bell and choir give way to her voice.
        SoundPlayer.shared.stopAll(fade: 0.4)
        router.present(.victory(beaten: beaten))
    }

    private func recordGame() {
        guard let game = match.savedGame() else { return }
        vault.record(game)
    }

    /// The same game again, from a rewound one: the same rival, side and clock.
    private func playAgain(_ game: SavedGame) {
        var setup = NewGameSheet.savedSetup()
        if let raw = game.level, let level = MatchController.Level(rawValue: raw) {
            setup.level = level
            setup.playerColor = game.playerColor
        }
        if let clock = game.clock.flatMap({ TimeControl(rawValue: $0) }) {
            setup.timeControl = clock
        }
        withAnimation(.snappy) { match.start(setup) }
        router.dismissAll()
        leaveHome()
    }

    /// Starts a game from an analyzed position, with the player moving first, against the
    /// rival and on the clock the Analyze screen named.
    private func play(from draft: PositionDraft) {
        guard let position = draft.position else { return }
        var setup = fromHereSetup
        setup.playerColor = draft.sideToMove
        withAnimation(.snappy) { match.start(setup, from: position) }
        router.dismissAll()
        leaveHome()
    }

    /// The move's sound and the end of a game are heard when they are seen: on the 3D board
    /// when the piece touches down and when the mated king has settled.
    private func timeSounds(threeD: Bool) {
        match.keepTime(threeD: threeD)
    }

    /// Closing the sheet without starting still begins a game, with last time's choices.
    private func startIfNeeded() {
        // Closed for Challenge a friend: no game starts behind it.
        if challenges?.isPresenting == true { return }
        // From the home screen, closing the sheet just goes back home.
        if !match.hasStarted, !showingHome {
            match.start(NewGameSheet.savedSetup())
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// A move picked in Talk it through, and the position it was picked in.
private struct PendingTalkMove: Equatable {
    let fen: String
    let uci: String
}

#Preview { ContentView() }

/// A beaten rival's question (`MatchController.rivalAsksToYield`): take the win now, or play on
/// and give mate yourself. It is an alert, so both answers show on every iOS (a confirmation
/// dialog drops its second button where it opens as a popover), and it never hangs on a button
/// that the screen may have put away. It opens with his question and closes with the game.
@MainActor
private struct RivalYieldQuestion: ViewModifier {
    let match: MatchController
    @State private var asked = false

    func body(content: Content) -> some View {
        content
            .onChange(of: match.rivalAsksToYield, initial: true) { _, asking in
                asked = asking
            }
            .alert(title, isPresented: $asked) {
                Button("Accept the win") {
                    withAnimation(.snappy) { match.acceptYield() }
                }
                Button("Play on", role: .cancel) {
                    match.refuseYield()
                }
            } message: {
                Text("Take the win now, or play on and checkmate him yourself.")
            }
    }

    private var title: String {
        let rival = match.opponentName
        return "\(rival) \(rival.agreeing("asks", "ask")) to give up"
    }
}
