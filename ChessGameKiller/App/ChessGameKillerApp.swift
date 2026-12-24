import SwiftUI
import UserNotifications

@main
struct ChessGameKillerApp: App {
    /// Set only when CI launches the app for screenshots; see `Showcase`.
    private let showcase: Showcase?
    /// The rival game the player stepped away from, back on its board (`KeptGames`). Nil when
    /// there was none, which is most launches.
    private let pickedUp: MatchController?
    /// Keeps the app upright everywhere but the Ashen King's game (see `AppOrientation`).
    @UIApplicationDelegateAdaptor(AppOrientation.self) private var orientation
    /// Challenge a friend: the links, the live games and the screens they open. Made in `init`,
    /// once the saved files are known to open.
    @State private var challenges: ChallengeCenter
    /// Single presentation coordinator for root covers, sheets, and onboarding gating.
    @State private var router = AppRouter()

    init() {
        FilmProbe.listen() // TEMPORARY
        // After a restart iOS starts the app for its Live Activity before the phone was ever
        // unlocked. Nothing saved can be read then and nothing may be written over it, so the
        // app leaves at once and starts afresh when the player opens it.
        if ProgressFile.phoneNeverUnlocked() { exit(0) }
        _challenges = State(initialValue: Showcase.challenges() ?? ChallengeCenter.live())
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "resetState") {
            Self.resetDebugState()
        }
        #endif
        LookIntroduction.applyOnce()
        HintsIntroduction.applyOnce()
        HomeLayouts.settle()
        DungeonCells.renameOldDays()
        // Before the showcase, which may ask for the flat board for a screenshot.
        SculptedSetting.settle()
        // Every bar's title in the display face, set before any bar is made.
        DesignChrome.dressBars()
        let showcase = Showcase.fromLaunchArguments()
        self.showcase = showcase
        // What the player's iCloud holds (a reinstall, a new iPhone) is joined with this phone's
        // before any store reads its file. Off in the tests and CI's pictures.
        if showcase == nil { CloudProgress.shared.start() }
        // Stepping away is not a loss (Alex, 2026-11-28): a game the app was closed on is there
        // again. The unit tests' host shows no screen, and CI's pictures bring their own game.
        pickedUp = showcase == nil && !Self.isUnitTestHost
            ? Showcase.keptGame() ?? KeptGames.shared.matchAtLaunch() : nil
        // A tapped daily reminder opens Today's Move.
        UNUserNotificationCenter.current().delegate = DailyNotificationDelegate.shared
        if !Self.isUnitTestHost {
            Task.detached(priority: .utility) { ReelExporter.sweepOrphanedExports() }
        }
    }

    var body: some Scene {
        WindowGroup {
            // The unit tests run inside the app. Its own screen (the 3D home board, the welcome
            // chime, Stockfish warming up) would share the simulator's CPU, main thread and engine
            // with the tests and make their timings flaky, so the test host shows an empty window.
            // Tests that need the app's screens build their own windows on this scene.
            if Self.isUnitTestHost {
                Color.clear
            } else {
                Group {
                    if let showcase {
                        ContentView(startsWithNewGame: false, startsAtHome: showcase.atHome,
                                    match: showcase.match, coachOpen: showcase.coachOpen)
                    } else {
                        ContentView(match: pickedUp)
                            // The launch screen's picture stays over the first frame and fades.
                            .modifier(LaunchFade())
                    }
                }
                .challengeHost()
                .environment(challenges)
                .environment(router)
                // Loads the Premium plans and the player's subscription, and listens for renewals.
                .task { Premium.shared.start() }
            }
        }
    }

    /// Whether the app was launched to host the unit tests: XCTest sets these in its environment.
    static let isUnitTestHost: Bool = {
        let environment = ProcessInfo.processInfo.environment
        return ["XCTestConfigurationFilePath", "XCTestBundlePath", "XCTestSessionIdentifier"]
            .contains { environment[$0] != nil }
    }()

    #if DEBUG
    /// Wipes persisted user defaults and Application Support files when `-resetState YES` is passed
    /// by automated UI tests. Volatile launch-argument overrides remain intact.
    private static func resetDebugState() {
        if let bundleID = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleID)
        }
        let fm = FileManager.default
        if let support = try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                     appropriateFor: nil, create: false),
           let items = try? fm.contentsOfDirectory(at: support, includingPropertiesForKeys: nil) {
            for item in items {
                try? fm.removeItem(at: item)
            }
        }
    }
    #endif
}

/// The opening over the app's first frames, so the app arrives out of its launch screen instead of
/// cutting from it. Since 2026-12-13 it is Slow Motion Gold (`GildedKnightOpening`), on every
/// open (Alex's pick): the launch screen is plain black and the film rises out of it.
struct LaunchFade: ViewModifier {
    /// Tests and screenshots start on the app itself. The tap tests pass `-openingOff YES`, so
    /// their first tap reaches Home instead of skipping the opening.
    @State private var covered = GildedKnightOpening.showsOnLaunch
    @State private var filmActive = GildedKnightOpening.showsOnLaunch
    @Environment(AppRouter.self) private var router: AppRouter?

    func body(content: Content) -> some View {
        content
            .onChange(of: filmActive, initial: true) { _, active in
                router?.launchFilmActive = active
            }
            .overlay {
                // The Gilded Knight (`GildedKnightOpening`) rises out of the black launch screen,
                // plays, and dissolves into Home on every open. Home's live stage wakes as soon as
                // dissolve begins so the reveal never freezes then jerks.
                if covered {
                    GildedKnightOpening(
                        finished: {
                            covered = false
                            filmActive = false
                        },
                        onDissolveStart: { filmActive = false }
                    )
                }
            }
    }
}

/// Gilded, the black-and-gold set, replaced Noir as the default look. The first launch with it
/// switches to it once; the other looks stay in Settings, and anything picked after this is kept.
/// (An install that never had Sculpted also turns "Match rival" off, as Sculpted's introduction did.)
enum LookIntroduction {
    static let key = "gildedIntroduced"
    /// Set by the Sculpted introduction, which also turned "Match rival" off.
    static let sculptedKey = "sculptedIntroduced"

    static func applyOnce(defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        defaults.set(BoardTheme.ID.gilded.rawValue, forKey: "boardTheme")
        if !defaults.bool(forKey: sculptedKey) {
            defaults.set(true, forKey: sculptedKey)
            defaults.set(false, forKey: "matchRival")
        }
    }
}

/// Move hints (the best-move arrows) are off unless the player turns them on: seeing your
/// best moves before you play spoils the game. This turns them off once for players who
/// had them on from before; switching them back on afterwards sticks.
enum HintsIntroduction {
    static let key = "hintsOffByDefault"

    static func applyOnce(defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        defaults.set(false, forKey: "showBestMoves")
    }
}

/// A game already under way, for the screenshots CI takes on the simulator, where the system's
/// glass is drawn as on a phone. Launched with `-showcase game`, the app skips the home screen
/// and the New Game sheet and opens on a game against a rival, a few moves in, with captures on
/// both sides and you to move. A normal launch never passes it, and then nothing here runs.
///
/// Other arguments: `-showcaseLook midnight` (any look's id), `-showcase3D NO`,
/// `-showcaseRival 1000s` (a crowd), `-showcaseClock 15+10` (or `none`), `-showcaseCoach open`,
/// `-showcaseHome YES` (the home, with that game under way), `-showcaseMoves e2e4-e7e5-d1h5`
/// (the game's moves so far, in place of the usual fourteen), `-showcaseArmy fresh` (an army
/// that has fought no game, kept in memory), `-showcaseYield YES` (the rival asks to give up
/// after your second turn, whatever the position: the tap tests answer him), `-showcaseHints NO`
/// (hints there, and switched off).
/// `-showcaseGames YES`, with or without `-showcase game`, lists a few friend and online games
/// on the home's Current games.
/// The look and the 3D switch are saved as settings, so the screen draws exactly as it would for a player.
struct Showcase {
    let match: MatchController
    let coachOpen: Bool
    /// Opens on the home, with the game under way.
    var atHome = false

    /// 1. e4 e5 2. Nf3 Nc6 3. Bc4 Nf6 4. Ng5 d5 5. exd5 Nxd5 6. Nxf7 Kxf7 7. Qf3+ Ke6.
    static let moves = ["e2e4", "e7e5", "g1f3", "b8c6", "f1c4", "g8f6", "f3g5", "d7d5",
                        "e4d5", "f6d5", "g5f7", "e8f7", "d1f3", "f7e6"]

    @MainActor
    static func fromLaunchArguments(_ defaults: UserDefaults = .standard) -> Showcase? {
        #if DEBUG
        guard defaults.string(forKey: "showcase") == "game" else { return nil }
        let look = defaults.string(forKey: "showcaseLook").flatMap(BoardTheme.ID.init(rawValue:)) ?? .gilded
        defaults.set(look.rawValue, forKey: "boardTheme")
        defaults.set(flag("showcase3D", in: defaults) ?? true, forKey: "sculpted3D")
        defaults.set(false, forKey: "matchRival")
        // The Hints button there, lit or not, whatever the simulator's last game left behind (a
        // game started with hints off takes the button away).
        if let hints = flag("showcaseHints", in: defaults) {
            defaults.set(hints, forKey: "showBestMoves")
            defaults.set(false, forKey: "hintsHidden")
        }

        var setup = MatchController.Setup()
        let rival = defaults.string(forKey: "showcaseRival")?.lowercased()
        if let picked = rival.flatMap(Rival.named) {
            setup.level = picked.level
        }
        setup.timeControl = defaults.string(forKey: "showcaseClock").flatMap(TimeControl.init(rawValue:)) ?? .rapid10
        let match = MatchController(engine: StockfishEngine.shared, sounds: nil)
        if flag("showcaseYield", in: defaults) == true {
            match.rivalAsksBeforeResigning = true
            match.hopelessAt = .min
        }
        match.start(setup)
        for move in line(defaults) ?? moves {
            _ = match.game.playEngineMove(move)
        }
        return Showcase(match: match, coachOpen: defaults.string(forKey: "showcaseCoach") == "open",
                        atHome: flag("showcaseHome", in: defaults) ?? false)
        #else
        return nil
        #endif
    }

    /// Friend and online games for Current games, kept in memory and never checked with the server.
    @MainActor
    static func challenges(_ defaults: UserDefaults = .standard) -> ChallengeCenter? {
        #if DEBUG
        guard flag("showcaseGames", in: defaults) == true else { return nil }
        let now = Date.now
        let games = [
            FriendGame(code: "7KQ2XM", token: "showcase", seat: .white, isCreator: true, opponentName: "Sam",
                       clock: FriendClock(initial: 600, increment: 0), status: .active, turn: .white, moveCount: 4,
                       fen: "rnbqkbnr/pp2pppp/3p4/2p5/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 0 3",
                       updatedAt: now.addingTimeInterval(-120)),
            FriendGame(code: "R3ATED", token: "showcase", seat: .black, isCreator: false, opponentName: "Maya",
                       clock: FriendClock(initial: 180, increment: 2), status: .active, turn: .black, moveCount: 5,
                       fen: "rnbqkbnr/ppp2ppp/4p3/3p4/2PP4/2N5/PP2PPPP/R1BQKBNR b KQkq - 1 3",
                       rated: true, opponentRating: "1342", updatedAt: now.addingTimeInterval(-30)),
            FriendGame(code: "P4HRWN", token: "showcase", seat: .white, isCreator: true, opponentName: "Jordan",
                       clock: nil, status: .active, turn: .black, moveCount: 5,
                       fen: "r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 3 3",
                       updatedAt: now.addingTimeInterval(-3_600)),
            FriendGame(code: "M8TQ3D", token: "showcase", seat: .white, isCreator: true,
                       clock: FriendClock(initial: 180, increment: 2), status: .waiting,
                       updatedAt: now.addingTimeInterval(-7_200)),
        ]
        let center = ChallengeCenter(api: LiveChallengeAPI(), store: ChallengeStore(games: games), sounds: nil)
        center.holdsStill = true
        return center
        #else
        return nil
        #endif
    }

    /// A rival game the app was closed on, for the tap tests (`-showcaseKept YES`): five plies in
    /// against the first rival, the rival to move, put back on the board the way a real one is
    /// (`MatchController.pickUp`). It is never written to disk (`KeptGames.shared` is off for
    /// it), so no later launch finds it.
    @MainActor
    static func keptGame(_ defaults: UserDefaults = .standard) -> MatchController? {
        #if DEBUG
        guard flag("showcaseKept", in: defaults) == true else { return nil }
        let kept = KeptGame(
            id: UUID(), startedAt: Date.now.addingTimeInterval(-3_600),
            level: MatchController.Level.beginner.rawValue, playerIsWhite: true,
            clock: TimeControl.unlimited.rawValue, stake: nil,
            start: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
            moves: Array(moves.prefix(5)), assisted: false, whiteSeconds: nil, blackSeconds: nil, moments: []
        )
        let match = MatchController.live()
        return match.pickUp(kept) ? match : nil
        #else
        return nil
        #endif
    }

    /// A YES/NO launch argument. Arguments arrive as text, which a Bool setting won't read.
    private static func flag(_ key: String, in defaults: UserDefaults) -> Bool? {
        guard let text = defaults.string(forKey: key)?.lowercased() else { return nil }
        return ["yes", "true", "1"].contains(text)
    }
}
