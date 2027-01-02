import ChessKit
import SwiftUI
import UIKit
import XCTest
import simd
@testable import ChessGameKiller

/// The home screen at iPhone size: at rest, scrolled and at the foot; pulled down and with
/// the You panel open; on a first launch; in the real app; with a timed game under way as
/// Black; with friend games; and on other looks.
/// When SNAPSHOT_DIR is set the pictures are saved there, named to sort last so CI prints them at the log's end.
@MainActor
final class HomeSnapshotTests: XCTestCase {

    /// These pictures are of the tiles home; the board home has its own test, which turns it on.
    override func setUp() async throws {
        try await super.setUp()
        UserDefaults.standard.set(false, forKey: HomeLayout.key)
    }

    override func tearDown() async throws {
        UserDefaults.standard.removeObject(forKey: HomeLayout.key)
        UserDefaults.standard.removeObject(forKey: HomeToneMode.key)
        try await super.tearDown()
    }

    /// The board home (1A): the sheet halfway on Today, all the way up on Learn and on Today (the
    /// masterpiece and the army), on You, and folded down to the strip with the board filling the screen.
    func testTheBoardHome() throws {
        UserDefaults.standard.set(true, forKey: HomeLayout.key)
        let shots: [(HomeSheetDetent, HomeSheetTab, String)] = [
            (.half, .today, "zz-home-sheet-1-today"), (.full, .learn, "zz-home-sheet-2-learn"),
            (.full, .today, "zz-home-sheet-3-today-up"), (.half, .you, "zz-home-sheet-4-you"),
            (.board, .today, "zz-home-sheet-5-folded"),
        ]
        for (detent, tab, name) in shots {
            let window = try show(HomeSample.home(sheet: detent, tab: tab))
            try save(window, name)
            window.isHidden = true
        }
    }

    /// The board home in Light, Middle and Dark, as the You tab and Settings set them (Dark is the
    /// default, above): halfway on Today, on You with the switch, and folded.
    func testTheBoardHomeInMiddleAndDark() throws {
        UserDefaults.standard.set(true, forKey: HomeLayout.key)
        let shots: [(HomeSheetDetent, HomeSheetTab, String)] = [
            (.half, .today, "today"), (.half, .you, "you"), (.board, .today, "folded"),
        ]
        for mode in [HomeToneMode.light, HomeToneMode.middle, HomeToneMode.dark] {
            UserDefaults.standard.set(mode.rawValue, forKey: HomeToneMode.key)
            for (detent, tab, name) in shots {
                let window = try show(HomeSample.home(sheet: detent, tab: tab))
                try save(window, "zz-home-sheet-\(mode.rawValue)-\(name)")
                window.isHidden = true
            }
        }
    }

    /// Every look's room in all three tones keeps its text readable: the quietest ink against
    /// the room passes 3:1 at least, and the main ink 4.5:1.
    func testTheTonesKeepTextReadable() {
        for look in SculptedLook.all {
            let name: String = look.name
            for mode in HomeToneMode.allCases {
                let tone = HomeTone.of(look, mode: mode)
                XCTAssertEqual(tone.scheme, mode.scheme, "\(name) \(mode.title)")
                XCTAssertGreaterThan(Self.contrast(tone.ink, on: tone.canvas), 4.5, "\(name) \(mode.title) ink")
                XCTAssertGreaterThan(Self.contrast(tone.ink3, on: tone.canvas), 3, "\(name) \(mode.title) quiet ink")
            }
        }
    }

    /// The contrast ratio of a color (with its opacity laid over the room) against the room.
    private static func contrast(_ ink: Color, on room: Color) -> Double {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        UIColor(ink).getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        UIColor(room).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let mixed: [CGFloat] = [r1 * a1 + r2 * (1 - a1), g1 * a1 + g2 * (1 - a1), b1 * a1 + b2 * (1 - a1)]
        let first: Double = luminance(mixed)
        let second: Double = luminance([r2, g2, b2])
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    private static func luminance(_ rgb: [CGFloat]) -> Double {
        let linear: [Double] = rgb.map { channel in
            let c = Double(channel)
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    /// The sheet's rests, and the rubber band past them.
    func testTheSheetSnapsAndStretches() {
        let metrics = HomeSheetMetrics(total: 852, safeTop: 59, safeBottom: 34)
        XCTAssertLessThan(metrics.height(of: .board), metrics.height(of: .half))
        XCTAssertLessThan(metrics.height(of: .half), metrics.height(of: .full))
        XCTAssertEqual(metrics.progress(metrics.lowest), 0)
        XCTAssertEqual(metrics.progress(metrics.highest), 1)
        // Pulled far past the top, it gives only a little.
        let over = metrics.height(.full, drag: -400)
        XCTAssertGreaterThan(over, metrics.highest)
        XCTAssertLessThan(over, metrics.highest + 70)
        XCTAssertEqual(metrics.nearest(to: metrics.height(of: .half) + 20), .half)
        XCTAssertEqual(metrics.nearest(to: 0), .board)
    }

    /// Your Chess DNA on Home: the black card with the strands round the knight (Alex, 2026-12-22),
    /// a few weeks in and at the start, on the light, middle and dark page.
    func testTheChessDNACardOnHome() throws {
        let sample = TrainSample(settled: true)
        let dna = ChessDNA.make(games: sample.vault.games, puzzleStats: sample.puzzles.themeStats,
                                puzzlesPlayed: sample.puzzles.progress.played)
        XCTAssertGreaterThan(dna.gamesRead, 0)
        let fresh = ChessDNA.make(games: [])
        for mode in HomeToneMode.allCases {
            let palette = HomeAuroraPalette(mode: mode)
            let page = VStack(spacing: 0) {
                HomeAuroraSection(title: "Your Chess DNA", palette: palette, note: ChessDNAView.basis(dna))
                HomeAuroraDNA(dna: dna, palette: palette, action: {})
                    .padding(.horizontal, 16)
                HomeAuroraSection(title: "Before the first game", palette: palette)
                HomeAuroraDNA(dna: fresh, palette: palette, action: {})
                    .padding(.horizontal, 16)
                Spacer(minLength: 0)
            }
            .padding(.top, 50)
            .background(palette.sheet.ignoresSafeArea())
            .background(palette.bg.ignoresSafeArea())
            .environment(\.colorScheme, mode.scheme)
            let window = try show(page, wait: 2)
            try save(window, "zz-home-dna-\(mode.rawValue)")
            window.isHidden = true
        }
    }

    /// The same card where it is hardest to fit: every style, the longest names on the narrowest
    /// phone, a weapon and a leak on two lines, and five games in, with the strands part of the way up.
    func testTheChessDNACardForEveryPlayer() throws {
        let sample = TrainSample(settled: true)
        let dna = ChessDNA.make(games: sample.vault.games, puzzleStats: sample.puzzles.themeStats,
                                puzzlesPlayed: sample.puzzles.progress.played)
        let palette = HomeAuroraPalette(mode: .middle)
        let long = "Middlegame decisions"
        let pages: [(name: String, cards: [(dna: ChessDNA, width: CGFloat)])] = [
            ("styles-1", [(dna.dressed(as: .builder), 370), (dna.dressed(as: .counterpuncher, weapon: long), 370)]),
            ("styles-2", [(dna.dressed(as: .attacker), 361), (dna.dressed(as: .allRounder), 361)]),
            ("styles-3", [(dna.dressed(as: .tactician), 343), (dna.dressed(as: .grinder), 343)]),
            ("narrow", [(dna.dressed(as: .counterpuncher, weapon: long), 288), (dna.dressed(as: .allRounder), 288)]),
            ("growing", [(dna.dressed(as: nil, games: 5), 370), (ChessDNA.make(games: []).dressed(as: nil, games: 7), 288)]),
        ]
        for (name, cards) in pages {
            let page = VStack(spacing: 22) {
                ForEach(cards.indices, id: \.self) { index in
                    HomeAuroraDNA(dna: cards[index].dna, palette: palette, action: {})
                        .frame(width: cards[index].width)
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 60)
            .frame(maxWidth: .infinity)
            .background(palette.sheet.ignoresSafeArea())
            .background(palette.bg.ignoresSafeArea())
            .environment(\.colorScheme, .light)
            let window = try show(page, wait: 2)
            try save(window, "zz-home-dna-\(name)")
            window.isHidden = true
        }
    }

    /// The jewel emblems the rooms and the rows on Home wear, and each style's own.
    func testEveryJewelEmblem() throws {
        for dark in [false, true] {
            let palette = HomeAuroraPalette(dark: dark)
            let page = LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 14) {
                HomeAuroraJewel(glyph: Glyphs.fineEye, stone: .amethyst).frame(width: 64, height: 64)
                HomeAuroraJewel(glyph: Glyphs.fineLaurel, stone: .jade).frame(width: 64, height: 64)
                ForEach(ChessDNA.Style.allCases) { style in
                    HomeAuroraJewel(style: style).frame(width: 64, height: 64)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxHeight: .infinity)
            .background(palette.sheet.ignoresSafeArea())
            .background(palette.bg.ignoresSafeArea())
            .environment(\.colorScheme, dark ? .dark : .light)
            let window = try show(page, wait: 1)
            try save(window, "zz-home-jewels-\(dark ? "dark" : "light")")
            window.isHidden = true
        }
    }

    /// For today with Today's Move in the large card and your finest move as a row under it; Rooms
    /// with New game and the castle's three rooms (Alex, 2026-11-14). By day and by night.
    func testForTodayAndRooms() throws {
        let game = RewindSample.game(date: .now.addingTimeInterval(-86_400))
        let finest = try XCTUnwrap(HomeFinestMove.pick(games: [game]))
        let shortcuts: [HomeShortcut] = HomeShortcutKind.rooms.map { HomeShortcut(kind: $0, action: {}) }
        for dark in [false, true] {
            let palette = HomeAuroraPalette(dark: dark)
            let tone = HomeTone.of(.gilded, mode: dark ? .dark : .light)
            let page = VStack(spacing: 0) {
                HomeAuroraSection(title: "For today", palette: palette)
                VStack(spacing: 10) {
                    HomeAuroraTodayCard(eyebrow: "Today's Move", fen: finest.fen, flipped: false,
                                        title: "White to play and win", detail: "Keep your 5-day streak",
                                        button: "Play", symbol: "play.fill", palette: palette, open: {})
                    // Today's things as tiles, two by two (Alex, 2026-11-11).
                    Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                        GridRow {
                            HomeAuroraFinestRow(finest: finest, palette: palette, tile: true, replay: {})
                            HomeAuroraRow(eyebrow: "Puzzles", title: "Sharpen your eye", detail: "Tactics at your level",
                                          accent: palette.violet, palette: palette, tile: true, action: {}) {
                                HomeAuroraJewel(glyph: Glyphs.fineEye, stone: .amethyst)
                            }
                        }
                        GridRow {
                            HomeAuroraRow(eyebrow: "Coach Leo", title: "Today's training", detail: "Done today. Another round?",
                                          accent: palette.teal, palette: palette, tile: true, action: {}) {
                                HomeAuroraJewel(glyph: Glyphs.fineLaurel, stone: .jade)
                            }
                            HomeAuroraRow(eyebrow: "Game of the day", title: "Réti – Tartakower", detail: "Réti v Tartakower · 1910",
                                          accent: palette.gold, eyebrowInk: palette.goldInk, palette: palette, tile: true, action: {}) {
                                HomeAuroraBoard(fen: finest.fen, flipped: false, lit: false)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                Spacer(minLength: 24)
                HomeShortcutsPanel(tone: tone, next: .club, underWay: false, shortcuts: shortcuts,
                                   playRival: { _ in }, close: {}, asRooms: true)
                    .padding(.horizontal, 16)
            }
            .padding(.top, 60)
            .padding(.bottom, 30)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(palette.sheet.ignoresSafeArea())
            .background(palette.bg.ignoresSafeArea())
            .environment(\.colorScheme, dark ? .dark : .light)
            let window = try show(page, wait: 2)
            try save(window, "zz-home-rooms-\(dark ? "dark" : "light")")
            window.isHidden = true
        }
    }

    func testHomeScrolling() throws {
        let window = try show(HomeSample.home())
        // The page fits on about a screen: at rest, partway (the board turning in its window), and at its foot.
        for (name, offset) in [("zz-home-0-top", 0.0), ("zz-home-1-turning", 140.0), ("zz-home-2-cards", 260.0),
                               ("zz-home-3-foot", 2000.0)] {
            scroll(window, to: offset)
            try save(window, name)
        }
        window.isHidden = true
    }

    /// Pulling the board down shows the cue; the You panel holds your rating, games and Settings.
    func testPullAndTheYouPanel() throws {
        let window = try show(HomeSample.home())
        scroll(window, to: -60)
        try save(window, "zz-home-4-pulling")
        window.isHidden = true

        let open = try show(HomeSample.home(showsYou: true))
        try save(open, "zz-home-5-you")
        open.isHidden = true
    }

    /// Holding the gold knight in the dock: the five rivals and the shortcuts under them rise
    /// out of it over the veiled page, and the jewel wears a cross to close them.
    func testTheJewelsShortcuts() throws {
        let window = try show(HomeSample.home(showsShortcuts: true))
        try save(window, "zz-home-9-shortcuts")
        window.isHidden = true
    }

    /// The knight held on the board home, with players to reach online: the five rivals, then
    /// Online, A friend, Today's Move and Puzzles over Analyze, Train and Your games.
    func testTheKnightsShortcutsOnTheBoardHome() throws {
        UserDefaults.standard.set(true, forKey: HomeLayout.key)
        let center = ChallengeCenter(api: FakeChallengeAPI(), store: ChallengeStore(), sounds: nil)
        let window = try show(HomeSample.home(showsShortcuts: true).environment(center))
        try save(window, "zz-home-sheet-6-shortcuts")
        window.isHidden = true
    }

    /// The Play vine open with Today's Move not yet played: its coin wears the glowing dot
    /// (Alex picked B, 2026-12-14, when For today left Home).
    func testVineDoorDotForTodaysMove() throws {
        let page = GeometryReader { geo in
            HomeKnightBranchMenu(knight: CGPoint(x: geo.size.width - 52, y: geo.size.height - 70),
                                 doors: HomeKnightDoor.list(online: true), waiting: [.todaysMove],
                                 pick: { _ in }, close: {})
        }
        .background(Color(hex: 0x0C0906).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        let window = try show(page, wait: 2)
        try save(window, "zz-home-vine-today-dot")
        window.isHidden = true
    }

    func testFirstLaunch() throws {
        let window = try show(HomeSample.home(empty: true))
        try save(window, "zz-home-first-launch")
        window.isHidden = true
    }

    /// A timed game against Pulse, playing Black, left at move 5: the board window says so.
    func testGameUnderWayAsBlack() throws {
        let match = MatchController(engine: nil, sounds: nil)
        let position = try XCTUnwrap(Position(fen: HomeSample.italianFEN))
        match.start(MatchController.Setup(playerColor: .black, level: .club, timeControl: .blitz5), from: position)
        match.suspend()
        let window = try show(HomeSample.home(match: match))
        try save(window, "zz-home-6-black-timed")
        window.isHidden = true
    }

    /// Play a person (Online, or A friend by link) sits right under the board window; further
    /// down, every game still going with a person, with a small board and whose move it is, your move first.
    func testCurrentGamesUnderTheClock() throws {
        let api = FakeChallengeAPI()
        let now = Date().timeIntervalSince1970 * 1000
        let yourMove = FriendGameState.sample(code: "7KQ2XM", moves: ["e2e4", "c7c5"], black: "Sam", now: now - 60_000)
        let theirMove = FriendGameState.sample(code: "P4HRWN", moves: ["d2d4", "g8f6", "c2c4"],
                                               clock: FriendClock(initial: 300, increment: 0), black: "Jordan",
                                               now: now - 600_000)
        var online = FriendGameState.sample(code: "R3ATED", moves: ["d2d4", "d7d5", "c2c4", "e7e6", "b1c3"],
                                            clock: FriendClock(initial: 180, increment: 2), white: "Maya", black: "Alex",
                                            now: now - 30_000)
        online.rated = true
        online.ratings = .init(white: .init(rating: 1342), black: .init(rating: 1262))
        let waiting = FriendGameState.sample(code: "M8TQ3D", status: .waiting,
                                             clock: FriendClock(initial: 180, increment: 2), now: now - 3_600_000)
        let states = [yourMove, theirMove, online, waiting]
        for state in states {
            api.games[state.code] = state
        }
        let records = [FriendGame.sample(yourMove, seat: .white), FriendGame.sample(theirMove, seat: .white),
                       FriendGame.sample(online, seat: .black), FriendGame.sample(waiting, seat: .white)]
        let center = ChallengeCenter(api: api, store: ChallengeStore(games: records), sounds: nil)
        // The Unified Friends Atelier, in sight before any scroll (2-game and 4-game states).
        let twoCenter = ChallengeCenter(api: api, store: ChallengeStore(games: Array(records.prefix(2))), sounds: nil)
        let twoShelf = try show(HomeSample.home(theme: .gilded).environment(twoCenter))
        try save(twoShelf, "zz-home-games-atelier-two")
        twoShelf.isHidden = true
        for (look, name) in [(BoardTheme.ID.gilded, "zz-home-games-shelf"), (.midnight, "zz-home-games-shelf-night")] {
            let shelf = try show(HomeSample.home(theme: look).environment(center))
            try save(shelf, name)
            shelf.isHidden = true
        }
        let window = try show(HomeSample.home().environment(center))
        scroll(window, to: 300)
        try save(window, "zz-home-8-friends")
        window.isHidden = true

        // With a game against the computer under way too.
        let match = MatchController(engine: nil, sounds: nil)
        let position = try XCTUnwrap(Position(fen: HomeSample.italianFEN))
        match.start(MatchController.Setup(playerColor: .black, level: .club, timeControl: .blitz5), from: position)
        match.suspend()
        let all = try show(HomeSample.home(match: match).environment(center))
        scroll(all, to: 300)
        try save(all, "zz-home-8-current-all")
        all.isHidden = true

        let none = ChallengeCenter(api: FakeChallengeAPI(), store: ChallengeStore(), sounds: nil)
        let quiet = try show(HomeSample.home().environment(none))
        try save(quiet, "zz-home-8-friends-none-rest")
        scroll(quiet, to: 260)
        try save(quiet, "zz-home-8-friends-none")
        quiet.isHidden = true
    }

    /// Your move first, then theirs, then open challenges; the header counts the games waiting on you.
    func testCurrentGamesPutYourMoveFirst() {
        let now = Date().timeIntervalSince1970 * 1000
        let theirs = FriendGame.sample(.sample(code: "AAAAAA", moves: ["e2e4"], now: now), seat: .white)
        let open = FriendGame.sample(.sample(code: "BBBBBB", status: .waiting, now: now), seat: .white)
        var ratedState = FriendGameState.sample(code: "CCCCCC", moves: ["e2e4"], now: now)
        ratedState.rated = true
        ratedState.ratings = .init(white: .init(rating: 1300), black: .init(rating: 1200, provisional: true))
        let yours = FriendGame.sample(ratedState, seat: .black)
        let list = HomeCurrentGame.sorted([open, theirs, yours].map(HomeCurrentGame.friend))
        XCTAssertEqual(list.map(\.id), ["CCCCCC", "AAAAAA", "BBBBBB"])
        XCTAssertEqual(list.map(\.status), [.yourMove, .theirMove, .waiting])
        XCTAssertEqual(list[0].kind, .online)
        XCTAssertEqual(list[0].detail, "Online · 1300 · 10+0 · Move 1")
        XCTAssertTrue(list[0].flipped, "Playing Black, Black is at the bottom")
        XCTAssertEqual(list[1].detail, "Friend · 10+0 · Move 1")
        XCTAssertEqual(list[1].shortDetail, "Friend · 10+0")
        XCTAssertEqual(HomeCurrentGame.note(list), "1 needs your move")
        XCTAssertEqual(HomeCurrentGame.note([list[1]]), "Waiting on them")
        XCTAssertNil(HomeCurrentGame.note([]))
        XCTAssertNotNil(yours.fen)
    }

    /// The gold bar above Next game (Alex, 2026-11-13, picked A): a game against a person that
    /// waits on you comes first; the game against the computer never counts; with nobody waiting
    /// there is no bar at all (Alex, 2026-11-25: Quick play lives on the gold Play coin now).
    /// Pictured by day and by night.
    func testTheQuickBarShowsOnlyYourMove() throws {
        let now = Date().timeIntervalSince1970 * 1000
        let start = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
        let computerTurn = HomeUpNext(kind: .resume, level: .club, playerColor: .white, randomSide: false,
                                      timeControl: .unlimited, yourTime: nil, theirTime: nil, yourMove: true,
                                      moveNumber: 1, plies: 0)
        let alone = HomeCurrentGame.list(computerTurn, fen: start, friends: [])
        XCTAssertNil(HomeAuroraQuickBar.mode(games: alone), "The game against the computer is not a person waiting on you")
        XCTAssertNil(HomeAuroraQuickBar.mode(games: []), "No bar when nobody waits")

        let theirs = FriendGame.sample(.sample(code: "AAAAAA", moves: ["e2e4"], now: now), seat: .white)
        let yours = FriendGame.sample(.sample(code: "CCCCCC", moves: ["e2e4"], now: now), seat: .black)
        let alsoYours = FriendGame.sample(.sample(code: "EEEEEE", moves: ["e2e4"], now: now), seat: .black)
        let all = HomeCurrentGame.list(computerTurn, fen: start, friends: [theirs, yours, alsoYours])
        guard let mode = HomeAuroraQuickBar.mode(games: all), case .yourMove(let game, let more) = mode else {
            return XCTFail("A friend waits on your move")
        }
        XCTAssertEqual(game.id, "CCCCCC")
        XCTAssertEqual(more, 1)
        XCTAssertEqual(HomeAuroraQuickBar.detail(game, more: more), "Friend · 10+0 · +1 more")
        XCTAssertNil(HomeAuroraQuickBar.mode(games: HomeCurrentGame.list(computerTurn, fen: start, friends: [theirs])),
                     "Waiting on them is not your move")

        for dark in [false, true] {
            let palette = HomeAuroraPalette(dark: dark)
            let page = VStack(spacing: 18) {
                HomeAuroraQuickBar(mode: mode, palette: palette, action: {})
                HomeAuroraQuickBar(mode: .yourMove(game, more: 0), palette: palette, action: {})
            }
            .padding(16)
            .padding(.top, 60)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(palette.sheet.ignoresSafeArea())
            .background(palette.bg.ignoresSafeArea())
            .environment(\.colorScheme, dark ? .dark : .light)
            let window = try show(page, wait: 2)
            try save(window, "zz-home-quick-bar-\(dark ? "dark" : "light")")
            window.isHidden = true
        }
    }

    /// Play a friend, the slim row under the gold bar (Alex, 2026-11-20, picked A): your people's
    /// faces on the left send them a game at once; the line names them. Pictured on Home with
    /// three friends (by day and by night) and with nobody yet.
    func testThePlayAFriendRowSitsUnderTheGoldBar() throws {
        let sam = FriendPerson(username: "sam", name: "Sam Ortiz", online: true)
        let mia = FriendPerson(username: "mia", name: "Mia", online: false)
        let jo = FriendPerson(username: "jo", name: "Jo", online: false)
        let max = FriendPerson(username: "max", name: "Max", online: false)
        XCTAssertEqual(HomeAuroraFriendRow.detail([]), "Send a game to anyone you know")
        XCTAssertEqual(HomeAuroraFriendRow.detail([sam]), "Sam or anyone")
        XCTAssertEqual(HomeAuroraFriendRow.detail([sam, mia, jo, max]), "Sam, Mia, Jo or anyone")

        let suite = "home.friend-row"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defaults.set(try JSONEncoder().encode([sam, mia, jo]), forKey: FriendDirectory.peopleKey)
        let center = ChallengeCenter(api: FakeChallengeAPI(), store: ChallengeStore(), sounds: nil, defaults: defaults)
        XCTAssertEqual(center.friends.people.map(\.username), ["sam", "mia", "jo"])
        for (look, name) in [(BoardTheme.ID.gilded, "zz-home-friend-row"), (.midnight, "zz-home-friend-row-night")] {
            let window = try show(HomeSample.home(theme: look).environment(center))
            try save(window, name)
            window.isHidden = true
        }
        let none = ChallengeCenter(api: FakeChallengeAPI(), store: ChallengeStore(), sounds: nil)
        let empty = try show(HomeSample.home().environment(none))
        try save(empty, "zz-home-friend-row-nobody")
        empty.isHidden = true
        defaults.removePersistentDomain(forName: suite)
    }

    /// The Your games shelf holds the games with people only, your move first; the game against
    /// the computer stays in the Next game card (Alex, 2026-12-05).
    func testTheGamesShelfListsPeopleYourMoveFirst() {
        let now = Date().timeIntervalSince1970 * 1000
        let start = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
        let computerTurn = HomeUpNext(kind: .resume, level: .club, playerColor: .white, randomSide: false,
                                      timeControl: .unlimited, yourTime: nil, theirTime: nil, yourMove: true,
                                      moveNumber: 1, plies: 0)
        let alone = HomeCurrentGame.list(computerTurn, fen: start, friends: [])
        XCTAssertTrue(HomeAuroraGamesShelf.shown(alone).isEmpty, "No shelf for the game against the computer alone")
        XCTAssertNil(HomeAuroraGamesShelf.note(alone))

        let theirs = FriendGame.sample(.sample(code: "AAAAAA", moves: ["e2e4"], now: now), seat: .white)
        let yours = FriendGame.sample(.sample(code: "CCCCCC", moves: ["e2e4"], now: now), seat: .black)
        let alsoYours = FriendGame.sample(.sample(code: "EEEEEE", moves: ["e2e4"], now: now), seat: .black)
        let all = HomeCurrentGame.list(computerTurn, fen: start, friends: [theirs, yours, alsoYours])
        XCTAssertEqual(HomeAuroraGamesShelf.shown(all).map(\.id), ["CCCCCC", "EEEEEE", "AAAAAA"])
        XCTAssertEqual(HomeAuroraGamesShelf.note(all), "2 waiting on you")
        XCTAssertEqual(HomeAuroraGamesShelf.subtitle(all), "2 waiting on you · 3 active")
        let onlyTheirs = HomeCurrentGame.list(computerTurn, fen: start, friends: [theirs])
        XCTAssertEqual(HomeAuroraGamesShelf.note(onlyTheirs), "Their move")
        XCTAssertEqual(HomeAuroraGamesShelf.subtitle(onlyTheirs), "1 active match")

        // Three glass cases to a page (Alex found two tall ones too large, 2026-12-13), so a
        // fourth game starts a second page and no case is cut off.
        let fourth = FriendGame.sample(.sample(code: "DDDDDD", status: .waiting,
                                              clock: FriendClock(initial: 180, increment: 2), now: now), seat: .white)
        let fourGames = HomeCurrentGame.list(computerTurn, fen: start, friends: [theirs, yours, alsoYours, fourth])
        XCTAssertEqual(HomeAuroraGamesShelf.perPage, 3)
        XCTAssertEqual(HomeAuroraGamesShelf.pages(fourGames).map { $0.map(\.id) },
                       [["CCCCCC", "EEEEEE", "AAAAAA"], ["DDDDDD"]])
        XCTAssertEqual(HomeAuroraGamesShelf.pages(all).map { $0.map(\.id) }, [["CCCCCC", "EEEEEE", "AAAAAA"]])
        XCTAssertEqual(HomeAuroraGamesShelf.pages(onlyTheirs).count, 1)
        XCTAssertTrue(HomeAuroraGamesShelf.pages(alone).isEmpty)

        // Every case is a third of its row. A full row leaves the slim Invite case its place at
        // the end first; with one or two games the Invite case takes a place of its own, so the
        // cases are a third of the whole row and never stretch to fill it.
        let row: CGFloat = 361
        let gaps: CGFloat = HomeAuroraGamesShelf.gap * 2
        let slim: CGFloat = HomeAuroraGamesShelf.inviteWidth + HomeAuroraGamesShelf.gap
        XCTAssertEqual(HomeAuroraGamesShelf.caseWidth(row: row, games: 3, invite: true), (row - slim - gaps) / 3,
                       accuracy: 0.01)
        XCTAssertEqual(HomeAuroraGamesShelf.caseWidth(row: row, games: 3, invite: true), 96, accuracy: 0.01)
        XCTAssertEqual(HomeAuroraGamesShelf.caseWidth(row: row, games: 2, invite: true), (row - gaps) / 3,
                       accuracy: 0.01)
        XCTAssertEqual(HomeAuroraGamesShelf.caseWidth(row: row, games: 1, invite: true),
                       HomeAuroraGamesShelf.caseWidth(row: row, games: 2, invite: true), accuracy: 0.01)
        XCTAssertEqual(HomeAuroraGamesShelf.caseWidth(row: row, games: 3, invite: false), (row - gaps) / 3,
                       accuracy: 0.01)
        XCTAssertEqual(HomeAuroraGamesShelf.caseWidth(row: 0, games: 3, invite: true), 0,
                       "A row with no width yet never gives a case a width below zero")

        let chris = FriendGame.sample(.sample(code: "CHRIS1", moves: ["e2e4", "c7c5"], black: "Chris", now: now),
                                      seat: .white)
        let chrisCurrent = HomeCurrentGame.friend(chris)
        XCTAssertEqual(HomeAuroraGamesShelf.displayName(for: chrisCurrent), "Chris")
        XCTAssertEqual(HomeAuroraGamesShelf.rowMeta(for: chrisCurrent), "Move 2 · 10+0")
        XCTAssertEqual(HomeAuroraGamesShelf.caseMeta(for: chrisCurrent), "Move 2 · 10+0")
        let waitingCurrent = HomeCurrentGame.friend(fourth)
        XCTAssertEqual(HomeAuroraGamesShelf.displayName(for: waitingCurrent), "Open challenge")
        XCTAssertEqual(HomeAuroraGamesShelf.rowMeta(for: waitingCurrent), "Link sent · 3+2")
        XCTAssertEqual(HomeAuroraGamesShelf.caseMeta(for: waitingCurrent), "Link sent · 3+2")
        var ratedState = FriendGameState.sample(code: "ONLINE", moves: ["e2e4", "e7e5"],
                                                clock: FriendClock(initial: 180, increment: 2),
                                                white: "Maya", black: "Alex", now: now)
        ratedState.rated = true
        ratedState.ratings = .init(white: .init(rating: 1342), black: .init(rating: 1262))
        let onlineCurrent = HomeCurrentGame.friend(FriendGame.sample(ratedState, seat: .black))
        XCTAssertEqual(HomeAuroraGamesShelf.rowMeta(for: onlineCurrent), "Online · 1342 · Move 2")
        // A case a third of the row wide has no room for "Online": the rating says it.
        XCTAssertEqual(HomeAuroraGamesShelf.caseMeta(for: onlineCurrent), "1342 · Move 2")

        // The piece in each glass case. A link nobody has taken is a pawn of your own color. A
        // game under way is the other side's piece in their color, never a pawn, and the same
        // friend is the same piece every time.
        XCTAssertEqual(HomeAuroraGamesShelf.standing(for: waitingCurrent),
                       HomeAuroraStanding(kind: .pawn, white: true))
        XCTAssertEqual(HomeAuroraGamesShelf.standing(for: waitingCurrent).imageName, "gilded-wP")
        let chrisPiece = HomeAuroraGamesShelf.standing(for: chrisCurrent)
        XCTAssertFalse(chrisPiece.white, "You play White against Chris, so his piece is black")
        XCTAssertNotEqual(chrisPiece.kind, .pawn)
        XCTAssertEqual(HomeAuroraGamesShelf.standing(for: chrisCurrent), chrisPiece)
        XCTAssertTrue(HomeAuroraGamesShelf.standing(for: onlineCurrent).white,
                      "You play Black against Maya, so her piece is white")
        // Every piece a case can hold has its picture, in both colors.
        for kind in HomeAuroraStanding.Kind.allCases {
            for white in [true, false] {
                let name = HomeAuroraStanding(kind: kind, white: white).imageName
                XCTAssertNotNil(UIImage(named: name), "\(name) is missing from the asset catalog")
            }
        }
    }

    /// The glass pedestals by day, in the three shapes a row can take. On the Light page: two
    /// games (one on your move, one link nobody has taken yet) beside an Invite case as wide as
    /// they are, then a full row of three with the slim Invite case at its end. On the Middle
    /// page: four games, so three cases, the slim Invite case and the dots of a second page.
    /// (The Dark page is pictured on Home itself, in zz-home-games-atelier-two and
    /// zz-home-games-shelf.)
    func testTheGlassPedestalsByDay() throws {
        let now = Date().timeIntervalSince1970 * 1000
        let yours = FriendGame.sample(.sample(code: "CCCCCC", moves: ["e2e4"], white: "Sam", now: now), seat: .black)
        let waiting = FriendGame.sample(.sample(code: "DDDDDD", status: .waiting, now: now), seat: .white)
        let theirs = FriendGame.sample(.sample(code: "AAAAAA", moves: ["d2d4", "g8f6", "c2c4"],
                                              clock: FriendClock(initial: 300, increment: 0), black: "Jordan",
                                              now: now), seat: .white)
        var rated = FriendGameState.sample(code: "EEEEEE", moves: ["d2d4", "d7d5", "c2c4", "e7e6", "b1c3"],
                                           clock: FriendClock(initial: 180, increment: 2), white: "Maya", black: "Alex",
                                           now: now)
        rated.rated = true
        rated.ratings = .init(white: .init(rating: 1342), black: .init(rating: 1262))
        let online = FriendGame.sample(rated, seat: .black)
        let two: [HomeCurrentGame] = HomeCurrentGame.sorted([yours, waiting].map(HomeCurrentGame.friend))
        let three: [HomeCurrentGame] = HomeCurrentGame.sorted([yours, theirs, waiting].map(HomeCurrentGame.friend))
        let four: [HomeCurrentGame] = HomeCurrentGame.sorted([yours, online, theirs, waiting].map(HomeCurrentGame.friend))
        XCTAssertEqual(two.map(\.status), [.yourMove, .waiting])
        XCTAssertEqual(three.map(\.status), [.yourMove, .theirMove, .waiting])
        XCTAssertEqual(HomeAuroraGamesShelf.pages(four).map(\.count), [3, 1])
        let light = HomeAuroraPalette(mode: .light)
        let middle = HomeAuroraPalette(mode: .middle)
        let view = VStack(spacing: 0) {
            HomeAuroraGamesShelf(games: two, palette: light, open: { _ in }, invite: {})
                .padding(.bottom, 16)
                .background(light.bg)
            HomeAuroraGamesShelf(games: three, palette: light, open: { _ in }, invite: {})
                .padding(.bottom, 16)
                .background(light.bg)
            HomeAuroraGamesShelf(games: four, palette: middle, open: { _ in }, invite: {})
                .padding(.bottom, 16)
                .background(middle.bg)
            Spacer(minLength: 0)
        }
        let window = try show(view)
        try save(window, "zz-home-games-pedestals-day")
        window.isHidden = true
    }

    /// The game against the computer is listed with the rest, so Your move shows even when it is
    /// the only game going; among games that wait on the same side, it comes first.
    func testCurrentGamesListTheGameAgainstTheComputer() {
        let now = Date().timeIntervalSince1970 * 1000
        let start = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
        let yourTurn = HomeUpNext(kind: .resume, level: .club, playerColor: .white, randomSide: false,
                                  timeControl: .unlimited, yourTime: nil, theirTime: nil, yourMove: true,
                                  moveNumber: 1, plies: 0)
        let alone = HomeCurrentGame.list(yourTurn, fen: start, friends: [])
        XCTAssertEqual(alone.map(\.id), ["computer"], "The only game going still gets its chip")
        XCTAssertEqual(alone.first?.title, "vs The Berserker")
        XCTAssertEqual(alone.first?.kind, .computer)
        XCTAssertEqual(alone.first?.status, .yourMove)
        XCTAssertEqual(alone.first?.detail, "Computer · No clock · Move 1")
        XCTAssertNil(alone.first?.friendGame, "Its chip resumes the game against the computer")
        XCTAssertEqual(HomeCurrentGame.note(alone), "1 needs your move")

        let theirs = FriendGame.sample(.sample(code: "AAAAAA", moves: ["e2e4"], now: now), seat: .white)
        let yours = FriendGame.sample(.sample(code: "CCCCCC", moves: ["e2e4"], now: now), seat: .black)
        let ended = FriendGame.sample(.sample(code: "DDDDDD", status: .over, moves: ["e2e4"], now: now), seat: .black)
        let all = HomeCurrentGame.list(yourTurn, fen: start, friends: [theirs, yours, ended])
        XCTAssertEqual(all.map(\.id), ["computer", "CCCCCC", "AAAAAA"], "Your move first; a game that ended is gone")

        let computersTurn = HomeUpNext(kind: .resume, level: .club, playerColor: .white, randomSide: false,
                                       timeControl: .unlimited, yourTime: nil, theirTime: nil, yourMove: false,
                                       moveNumber: 1, plies: 1)
        let waiting = HomeCurrentGame.list(computersTurn, fen: start, friends: [theirs, yours])
        XCTAssertEqual(waiting.map(\.id), ["CCCCCC", "computer", "AAAAAA"])
        XCTAssertEqual(waiting[1].status, .theirMove)

        let ready = HomeUpNext(kind: .ready, level: .club, playerColor: .white, randomSide: false,
                               timeControl: .unlimited, yourTime: nil, theirTime: nil, yourMove: true,
                               moveNumber: 1, plies: 0)
        XCTAssertTrue(HomeCurrentGame.list(ready, fen: start, friends: []).isEmpty, "Nothing under way, nothing listed")
    }

    /// The home takes its colors from the board look.
    func testOtherLooks() throws {
        for (look, name, offset) in [(BoardTheme.ID.midnight, "zz-home-7-midnight", 0.0),
                                     (.bordeaux, "zz-home-7-bordeaux", 520.0)] {
            let window = try show(HomeSample.home(theme: look))
            scroll(window, to: offset)
            try save(window, name)
            window.isHidden = true
        }
    }

    /// The real app opening on the home screen.
    func testAppOpensHome() throws {
        // The engine warms up on launch, so the hero picture is given longer to arrive.
        let window = try show(ContentView(startsAtHome: true), wait: 7)
        try save(window, "zz-home-app")
        window.isHidden = true
    }

    func testEveryGlyphIsInTheCatalog() {
        for name in Glyphs.all {
            XCTAssertNotNil(UIImage(named: name), "\(name) is missing from Assets.xcassets/Glyphs")
        }
        XCTAssertTrue(HomeScreen.defaultOn, "The app opens on the home screen")
    }

    // MARK: The camera

    func testTheCameraWalksInAsThePageScrolls() {
        let rest = HomeHeroCamera.camera(aspect: 0.8, progress: 0, pull: 0)
        let walked = HomeHeroCamera.camera(aspect: 0.8, progress: 1, pull: 0)
        let pulled = HomeHeroCamera.camera(aspect: 0.8, progress: 0, pull: 1)
        XCTAssertEqual(rest, HomeHeroCamera.camera(aspect: 0.8))
        XCTAssertGreaterThan(walked.azimuth - rest.azimuth, 0.8, "The board turns as the page scrolls")
        XCTAssertLessThan(walked.distance, rest.distance * 0.75, "and the camera comes closer")
        XCTAssertGreaterThan(pulled.elevation, rest.elevation, "Pulled down, the camera rises")
        // At the end of the walk White's king stands in the middle of the picture, looked at by the crown.
        let king = walked.normalized(SIMD3(0.5, 0.6, 3.5))
        XCTAssertLessThan(abs(king.x), 0.35)
        XCTAssertLessThan(abs(king.y), 0.5)
        let crown = walked.normalized(SIMD3(0.5, 1.15, 3.5))
        XCTAssertLessThan(abs(crown.x), 0.1)
        XCTAssertLessThan(abs(crown.y), 0.15)
    }

    /// Through the board window the pieces stand in its top and its foot is left for the words.
    /// The camera settles in from higher and further back, and turns as the page scrolls.
    func testTheWindowFramesThePieces() {
        let size = CGSize(width: 370, height: 247)
        let rest = HomeWindowBoard.camera(size: size, scrolled: 0, arrival: 0, black: false)
        // White's queen, the top of her crown: in the window, right of the middle, in its top half.
        let queen = rest.screenPoint(SIMD3(-0.5, 1.2, 3.5), in: size)
        XCTAssertGreaterThan(queen.x, size.width * 0.5)
        XCTAssertLessThan(queen.x, size.width * 0.95)
        XCTAssertGreaterThan(queen.y, 8, "The crown clears the window's top")
        XCTAssertLessThan(queen.y, size.height * 0.45, "and stands above the words at the foot")
        // The pieces' feet on White's back rank sit above the title too.
        let foot = rest.screenPoint(SIMD3(-0.5, 0, 3.5), in: size)
        XCTAssertLessThan(foot.y, size.height * 0.72)

        let start = HomeWindowBoard.camera(size: size, scrolled: 0, arrival: 1, black: false)
        XCTAssertGreaterThan(start.elevation, rest.elevation, "It settles in from above")
        XCTAssertGreaterThan(start.distance, rest.distance, "and from further back")
        let turned = HomeWindowBoard.camera(size: size, scrolled: 1, arrival: 0, black: false)
        XCTAssertGreaterThan(turned.azimuth - rest.azimuth, 0.3, "Scrolling turns the board")
        let black = HomeWindowBoard.camera(size: size, scrolled: 0, arrival: 0, black: true)
        XCTAssertLessThan(black.eye.z, 0, "Playing Black, the window looks from Black's side")
    }

    // MARK: Someone at the Table

    /// The rival's light hangs in the studio's rig, above the window and out of sight, and
    /// pools on the board right under the orb in the window's top, from either side.
    func testTheRivalsLightPoolsUnderTheOrb() {
        let size = CGSize(width: 370, height: 247)
        let orb = HomeRivalPresence.center(in: size)
        let light = HomeWindowBoard.presence(.orange, arrival: 0, leaning: false)
        let below = SIMD3<Float>(light.position.x, 0, light.position.z)
        for black in [false, true] {
            let camera = HomeWindowBoard.camera(size: size, scrolled: 0, arrival: 0, black: black)
            let turn = simd_quatf(angle: camera.azimuth, axis: SculptedCamera.up)
            let pool = camera.screenPoint(turn.act(below), in: size)
            XCTAssertEqual(pool.x, orb.x, accuracy: 30, "The light falls under the orb, across (black: \(black))")
            XCTAssertEqual(pool.y, orb.y, accuracy: 30, "and down (black: \(black))")
            let lamp = camera.screenPoint(turn.act(light.position), in: size)
            XCTAssertLessThan(lamp.y, 0, "The lamp itself hangs above the window")
        }
    }

    /// The light comes up as the camera settles in, and leans in while a game waits on your move.
    func testTheRivalsLightComesUpAsTheCameraSettles() {
        let arriving = HomeWindowBoard.presence(.orange, arrival: 1, leaning: false)
        let settled = HomeWindowBoard.presence(.orange, arrival: 0, leaning: false)
        let leaning = HomeWindowBoard.presence(.orange, arrival: 0, leaning: true)
        XCTAssertLessThan(arriving.strength, settled.strength * 0.5)
        XCTAssertEqual(settled.strength, 1, accuracy: 0.001)
        XCTAssertGreaterThan(leaning.strength, settled.strength)
        XCTAssertLessThan(SculptedPresence.game(.orange).strength, settled.strength * 0.5, "Softer in a game, where the board is the point")
    }

    /// In a game the rival's light is low behind its back rank, so its gleam on the polished
    /// board (where the eye sees the light mirrored) lands past the far edge, not on the squares
    /// in play, from either side of the board.
    func testTheRivalsLightInAGameGleamsPastTheFarEdge() {
        let light = SculptedPresence.game(.orange).position
        for flipped in [false, true] {
            let camera = SculptedCamera.fitted(aspect: Float(SculptedCamera.Framing.standing.aspect), flipped: flipped)
            // The light turns with the camera (it hangs in the studio's rig).
            let turn = simd_quatf(angle: camera.azimuth, axis: SculptedCamera.up)
            let lamp: SIMD3<Float> = turn.act(light)
            // The gleam is where the line from the eye to the lamp's mirror image under the
            // board crosses the board.
            let mirrored = SIMD3<Float>(lamp.x, -lamp.y, lamp.z)
            let eye: SIMD3<Float> = camera.eye
            let part: Float = eye.y / (eye.y + lamp.y)
            let toMirror: SIMD3<Float> = mirrored - eye
            let gleam: SIMD3<Float> = eye + part * toMirror
            let across: Float = simd_length(SIMD2<Float>(gleam.x, gleam.z))
            XCTAssertGreaterThan(across, SculptedCamera.boardHalfWidth + 0.5, "The gleam lands past the board (flipped: \(flipped))")
            XCTAssertLessThan(lamp.y, SculptedCamera.tallest, "Lower than the king's cross, so it edges the pieces rather than lighting them")
        }
    }

    func testTheHeroCameraLooksAtTheBoard() {
        let camera = HomeHeroCamera.camera(aspect: 402.0 / 520.0)
        let center = camera.normalized(SIMD3(0, 0, 0))
        XCTAssertLessThan(abs(center.x), 0.2)
        XCTAssertLessThan(abs(center.y), 0.4)
        // White's back rank stands in the picture, below Black's.
        let whiteQueen = camera.normalized(SIMD3(-0.5, 1.2, 3.5))
        let blackQueen = camera.normalized(SIMD3(-0.5, 1.2, -3.5))
        XCTAssertLessThan(abs(whiteQueen.x), 1)
        XCTAssertLessThan(whiteQueen.y, blackQueen.y)
    }

    /// Tilting keeps the eye where it is and puts the old look point where it was asked for.
    func testTiltingStandsTheBoardInTheTopOfTheScreen() {
        let level = HomeHeroCamera.camera(aspect: 402.0 / 874.0, progress: 0.4, pull: 0)
        let look = level.target
        for anchor: Float in [0.35, 0.45] {
            let tilted = HomeHeroCamera.camera(aspect: 402.0 / 874.0, anchor: anchor, progress: 0.4, pull: 0)
            XCTAssertLessThan(simd_distance(tilted.eye, level.eye), 0.001, "The eye stays put")
            XCTAssertEqual(tilted.azimuth, level.azimuth, accuracy: 0.0001)
            let point = tilted.normalized(look)
            XCTAssertEqual(point.x, 0, accuracy: 0.01)
            XCTAssertEqual(point.y, anchor, accuracy: 0.01, "The look point sits at the anchor")
        }
    }

    /// Playing Black, the walk happens on Black's side and ends on Black's king.
    func testPlayingBlackTheWalkEndsOnBlacksKing() {
        let white = HomeHeroCamera.camera(aspect: 0.8, progress: 1, pull: 0)
        let black = HomeHeroCamera.camera(aspect: 0.8, progress: 1, pull: 0, black: true)
        XCTAssertGreaterThan(white.eye.z, 0, "White's camera stands on White's side")
        XCTAssertLessThan(black.eye.z, 0, "Black's on Black's")
        let king = black.normalized(SIMD3(0.5, 0.6, -3.5))
        XCTAssertLessThan(abs(king.x), 0.35)
        XCTAssertLessThan(abs(king.y), 0.5)
        // The mirror: Black's picture is White's, seen across the middle of the board.
        let whiteKing = white.normalized(SIMD3(0.5, 0.6, 3.5))
        XCTAssertEqual(king.x, -whiteKing.x, accuracy: 0.02)
        XCTAssertEqual(king.y, whiteKing.y, accuracy: 0.02)
    }

    // MARK: Drawing

    /// The weather behind each rival on the Next game card (Alex, 2026-11-28), large enough to
    /// judge: leaves around the Cub, snow around the Hunter, rain around the Berserker, embers
    /// around the Lionheart, and the Ashen King twice, between strikes and as lightning falls.
    func testTheWeatherBehindEachRival() throws {
        let strike: Double = HomeRivalWeatherPainter.strike(5) + 0.2
        let frames: [(MatchController.Level, Double)] = [
            (.beginner, 20.75), (.casual, 20.75), (.club, 20.75), (.expert, 20.75),
            (.grandmaster, HomeRivalWeatherPainter.strike(5) - 0.3), (.grandmaster, strike),
        ]
        let study = VStack(spacing: 14) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 14) {
                    ForEach(0..<2, id: \.self) { column in
                        let frame = frames[row * 2 + column]
                        HomeRivalFrame(rival: frame.0.rival, side: 176, weatherTime: frame.1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0xF6F2EB))
        let window = try show(study, wait: 1)
        try save(window, "study-rival-weather")
        window.isHidden = true
    }

    /// The weather on each rival's card above the board, like Alex's rain clip (2026-12-13):
    /// rain that splashes on the Berserker's bottom rim, snow landing on the Hunter's, embers
    /// rising in the Ashen King's and the Lionheart's, all kept inside the card (Alex, 2026-12-20).
    func testTheWeatherOnEachRivalsCard() throws {
        let levels: [MatchController.Level] = [.club, .casual, .grandmaster, .expert]
        let study = VStack(spacing: 44) {
            ForEach(levels, id: \.self) { level in
                HStack(spacing: 12) {
                    RivalCoin(rival: level.rival, size: 44)
                    Text(level.rival.name).font(.headline).foregroundStyle(.white)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .frame(height: 88)
                .background {
                    RivalCardBackdrop(rival: level.rival)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        let window = try show(study, wait: 2)
        try save(window, "study-rival-card-weather")
        window.isHidden = true
    }

    /// Alex's three signature screen transitions (2026-12-31) — Twin Royal Guard, Ribbon Knight
    /// Glide, and Living Vine Veil — held across four timestamps plus asset existence checks.
    func testTheKintsugiKnightBetweenScreens() throws {
        XCTAssertNotNil(UIImage(named: "TransitionGoldKing"))
        XCTAssertNotNil(UIImage(named: "TransitionCrystalQueen"))
        XCTAssertNotNil(UIImage(named: "TransitionRibbonKnight"))
        XCTAssertNotNil(UIImage(named: "LearnVineSpine"))
        XCTAssertNotNil(UIImage(named: "LearnVineTendril1"))
        XCTAssertNotNil(UIImage(named: "LearnVineTendril2"))
        let points: [Double] = [0.22, 0.46, 0.68, 0.85]
        let rows: [(KintsugiTransitionOverlay.Style, String)] = [
            (.twinRoyalGuard, "Twin Royal Guard · Rivals & Throne Road"),
            (.ribbonKnight, "Ribbon Knight Glide · Analyze, Games, Army, Puzzles, DNA"),
            (.livingVine, "Living Vine Veil · Learn"),
        ]
        let study = VStack(spacing: 10) {
            ForEach(rows, id: \.0) { style, label in
                VStack(alignment: .leading, spacing: 5) {
                    Text(label)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xECD291))
                        .padding(.horizontal, 6)
                    HStack(spacing: 6) {
                        ForEach(points, id: \.self) { point in
                            ZStack {
                                LinearGradient(colors: [Color(hex: 0x3A3326), Color(hex: 0x15120E)], startPoint: .top, endPoint: .bottom)
                                KintsugiTransitionOverlay(mode: .hero, style: style, onMidpoint: {}, onComplete: {}, stillAt: point)
                            }
                            .aspectRatio(9.0 / 19.5, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Color(hex: 0xECD291).opacity(0.22), lineWidth: 0.75)
                            )
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 58)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0x090A0D))
        let window = try show(study, wait: 1)
        try save(window, "study-kintsugi-knight")
        window.isHidden = true
    }

    /// The castle doors into a room (Alex picked Castle doors, 2026-12-14): swinging in, shut,
    /// parting onto the room, nearly gone.
    func testTheCastleDoorsIntoARoom() throws {
        XCTAssertEqual(CastleDoorsOverlay.angle(at: 0), 90, accuracy: 0.001)
        XCTAssertEqual(CastleDoorsOverlay.angle(at: CastleDoorsOverlay.shutAt), 0, accuracy: 0.001)
        XCTAssertEqual(CastleDoorsOverlay.angle(at: CastleDoorsOverlay.midpoint), 0, accuracy: 0.001)
        XCTAssertEqual(CastleDoorsOverlay.angle(at: 1), -95, accuracy: 0.001)
        XCTAssertLessThan(CastleDoorsOverlay.shutAt, CastleDoorsOverlay.midpoint)
        XCTAssertLessThan(CastleDoorsOverlay.midpoint, CastleDoorsOverlay.openFrom)
        let points: [Double] = [0.15, 0.38, 0.62, 0.85]
        let study = HStack(spacing: 0) {
            ForEach(points, id: \.self) { point in
                ZStack {
                    if let image = CastleRoom.famous.cardImage {
                        Image(uiImage: image).resizable().scaledToFill()
                    }
                    CastleDoorsOverlay(onMidpoint: {}, onComplete: {}, stillAt: point)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
        }
        let window = try show(study, wait: 1)
        try save(window, "study-castle-doors")
        window.isHidden = true
    }

    /// The You panel risen from the bar over the gargoyle's painting (Alex picked it, 2027-01-01),
    /// one for each of Light / Middle / Dark: the storm night, the gold sunset, the silver morning,
    /// each with its looping film and live weather above, the panel's glass below.
    func testTheCastleBehindTheYouPanel() throws {
        let tone = HomeTone.of(.gilded)
        for (mood, name) in [(YouCastleMood.dark, "study-you-castle"), (.middle, "study-you-castle-middle"),
                             (.light, "study-you-castle-light")] {
            let study = ZStack {
                YouCastleWall(mood: mood).ignoresSafeArea()
                // With Friends and Premium, as on a phone signed in to friend games.
                HomeYouPanel(tone: tone, piecesLine: "16 pieces", gamesLine: "44 games to replay and rewrite",
                             actions: HomeActions(premium: {}), fromTop: false, close: {},
                             friends: {}, friendsLine: "@alex · 3 friends", mood: mood)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            let window = try show(study, wait: 2.5)
            try save(window, name)
            window.isHidden = true
        }
    }

    /// Each of Light / Middle / Dark has its painting and its film in the app, and the player's
    /// setting picks the right one.
    func testEachToneHasItsPaintingAndFilm() throws {
        XCTAssertNil(UIImage(named: "YouCastleDragon"), "the dragon now flies in the films")
        for mood in YouCastleMood.allCases {
            XCTAssertNotNil(UIImage(named: mood.painting), "no painting for \(mood)")
            let url = try XCTUnwrap(mood.filmURL, "no film for \(mood)")
            let size = try XCTUnwrap(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize)
            XCTAssertGreaterThan(size, 100_000)
        }
        XCTAssertEqual(YouCastleMood(.light), .light)
        XCTAssertEqual(YouCastleMood(.middle), .middle)
        XCTAssertEqual(YouCastleMood(.dark), .dark)
    }

    /// The painting fills a phone by its height, cut evenly at both sides, and a wider screen by
    /// its width from the top; the weather's spots land where they were measured.
    func testTheCastleMapFollowsThePainting() {
        let phone = YouCastleMap(size: CGSize(width: 390, height: 844))
        XCTAssertEqual(phone.height, 844, accuracy: 0.5)
        XCTAssertEqual(phone.left, (390 - phone.width) / 2, accuracy: 0.01)
        XCTAssertEqual(phone.scale, 1, accuracy: 0.01)
        let wide = YouCastleMap(size: CGSize(width: 1024, height: 1366))
        XCTAssertEqual(wide.width, 1024, accuracy: 0.01)
        XCTAssertEqual(wide.left, 0, accuracy: 0.01)
        // The gargoyle's water starts at its mouth and lands in the lake, left of it.
        let mouth = YouCastleStorm.streamPoint(0, phone)
        let end = YouCastleStorm.streamPoint(1, phone)
        XCTAssertGreaterThan(end.y, mouth.y + 150)
        XCTAssertLessThan(end.x, mouth.x)
        // Every torch and the dragon are on the screen.
        for (u, v) in YouCastleSpots.torches {
            let p = phone.point(u, v)
            XCTAssertTrue((-20...410).contains(p.x) && (0...844).contains(p.y), "torch off screen at \(p)")
        }
        let d = YouCastleSpots.dragon
        XCTAssertTrue(CGRect(x: 0, y: 0, width: 390, height: 844).intersects(phone.rect(d.u, d.v, d.w, d.h)))
    }

    /// Lightning lights the sky once in each stretch, briefly, and the sky is dark most of the time.
    func testTheStormLightningIsBriefAndRare() {
        var lit = 0
        let steps = 6_000
        for i in 0..<steps {
            let f = YouCastleStorm.lightning(at: Double(i) * 0.01 + 123)
            XCTAssertTrue((0...1).contains(f))
            if f > 0.05 { lit += 1 }
        }
        XCTAssertGreaterThan(lit, 0)
        XCTAssertLessThan(Double(lit) / Double(steps), 0.15)
    }

    /// Lightning strikes once in each stretch and is over before the next begins; between
    /// strikes nothing lights the sky.
    func testLightningStrikesOnceInEachStretch() {
        for cycle in [0, 5, 1_000, 180_000_000] {
            let start: Double = HomeRivalWeatherPainter.strike(cycle)
            let stretch: Double = Double(cycle) * HomeRivalWeatherPainter.strikeEvery
            XCTAssertGreaterThanOrEqual(start, stretch)
            XCTAssertLessThanOrEqual(start + HomeRivalWeatherPainter.strikeLasts, stretch + HomeRivalWeatherPainter.strikeEvery)
        }
        XCTAssertEqual(HomeRivalSky(.novice), .smoke)
        XCTAssertEqual(HomeRivalSky(.beginner), .leaves)
        XCTAssertEqual(HomeRivalSky(.casual), .snow)
        XCTAssertEqual(HomeRivalSky(.club), .rain)
        XCTAssertEqual(HomeRivalSky(.expert), .embers)
        XCTAssertEqual(HomeRivalSky(.grandmaster), .lightning)
    }

    /// The castle's three rooms behind Rooms (Alex, 2026-11-14), each past its film: the Trophy
    /// Hall, Famous Games and the Dungeon; and a famous game being played out.
    func testTheCastleRooms() throws {
        let seen = UserDefaults.standard.stringArray(forKey: CastleRoom.seenKey)
        UserDefaults.standard.set(CastleRoom.allCases.map(\.rawValue), forKey: CastleRoom.seenKey)
        defer { UserDefaults.standard.set(seen, forKey: CastleRoom.seenKey) }
        for room in CastleRoom.allCases {
            let window = try show(CastleRoomScreen(room: room, theme: .named(.gilded)), wait: 2)
            try save(window, "zz-rooms-\(room.slug)")
            window.isHidden = true
        }
        // The Dungeon's doors a few days in: the cells of the last three days stand open.
        let escapes = UserDefaults.standard.dictionary(forKey: DungeonCells.escapesKey)
        defer { UserDefaults.standard.set(escapes, forKey: DungeonCells.escapesKey) }
        for day in 1...3 {
            let date = Date.now.addingTimeInterval(-86_400 * Double(day))
            DungeonCells.markEscaped(try XCTUnwrap(DungeonCells.today(date)), on: date)
        }
        let doors = try show(CastleRoomScreen(room: .dungeon, theme: .named(.gilded)), wait: 2)
        try save(doors, "zz-rooms-dungeon-doors")
        doors.isHidden = true

        let game = try XCTUnwrap(GrandmasterContent.shared.games.first { $0.id == "opera" })
        let window = try show(FamousGameTheater(game: game, theme: .named(.gilded)), wait: 5)
        try save(window, "zz-rooms-famous-game-playing")
        window.isHidden = true
    }

    private func show(_ view: some View, wait: TimeInterval = 3) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        return window
    }

    private func scroll(_ window: UIWindow, to offset: CGFloat) {
        guard let scroll = Self.scrollViews(in: window).max(by: { $0.contentSize.height < $1.contentSize.height }) else { return }
        let top = -scroll.adjustedContentInset.top
        let bottom = max(top, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
        scroll.setContentOffset(CGPoint(x: 0, y: min(top + offset, bottom)), animated: false)
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
    }

    private func save(_ window: UIWindow, _ name: String) throws {
        window.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let data = image.pngData() {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap { scrollViews(in: $0) }
    }
}

/// A player a week in: games most days against most rivals, a training streak, a puzzle rating.
@MainActor
enum HomeSample {
    /// An Italian Game, Black to play its fifth move.
    static let italianFEN = "r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/2NP1N2/PPP2PPP/R1BQK2R b KQkq - 0 5"

    static func home(empty: Bool = false, theme: BoardTheme.ID = .gilded, match: MatchController? = nil,
                     showsYou: Bool = false, showsShortcuts: Bool = false,
                     sheet: HomeSheetDetent = .half, tab: HomeSheetTab = .today) -> some View {
        let game = match ?? MatchController(engine: nil, sounds: nil)
        let vault = GameVault(games: empty ? [] : games())
        let army = empty ? ArmyStore() : ArmyStore(army: armyRecords())
        var progress = TrainingProgress()
        if !empty {
            progress.streak.current = 5
            progress.streak.best = 9
            progress.streak.lastDay = Trainer.dayString(.now, calendar: .current)
        }
        let training = TrainingStore(library: TrainingLibrary.shared, progress: progress)
        var puzzleProgress = PuzzleProgress()
        if !empty {
            puzzleProgress.rating = 1_412
            puzzleProgress.streak = 7
        }
        let puzzles = PuzzleStore(progress: puzzleProgress)
        // Five days in a row up to yesterday, and two of today's three puzzles solved.
        var daily = DailyRecord()
        if !empty {
            daily.streak = Streak(current: 5, best: 9, lastDay: Trainer.dayString(.now.addingTimeInterval(-86_400)))
            daily.day = Trainer.dayString(.now)
            daily.puzzlesSolved = 2
        }
        daily.seeded = true
        return HomeView(match: game, theme: .named(theme), actions: HomeActions(premium: {}), showsYou: showsYou,
                        showsShortcuts: showsShortcuts, sheet: sheet, tab: tab)
            .environment(DailyStore(state: daily))
            .environment(vault)
            .environment(army)
            .environment(training)
            .environment(puzzles)
    }

    static func games() -> [SavedGame] {
        let calendar = Calendar.current
        let plan: [(daysAgo: Int, level: MatchController.Level, result: SavedGame.Result, accuracy: Int)] = [
            (0, .club, .win, 88), (0, .club, .loss, 74), (1, .expert, .loss, 69), (2, .club, .win, 91),
            (2, .casual, .win, 94), (2, .club, .draw, 82), (3, .grandmaster, .loss, 63), (5, .club, .win, 86),
            (6, .beginner, .win, 97),
        ]
        return plan.map { item in
            let date = calendar.date(byAdding: .day, value: -item.daysAgo, to: .now)!
            let base = RewindSample.game(date: date)
            return SavedGame(id: UUID(), date: date, opponent: item.level.rival.name, level: item.level.rawValue,
                             playerIsWhite: true, result: item.result, accuracy: item.accuracy,
                             positions: base.positions, moves: base.moves, moments: base.moments)
        }
    }

    private static func armyRecords() -> ArmyStore.Army {
        var army = ArmyStore.Army()
        let named: [(ArmySlot, String, Int)] = [
            (.queen, "Seraphine", 420), (.kingsKnight, "Ghost", 260), (.queensBishop, "Abbot", 150),
            (.kingsRook, "Bastion", 120), (.ePawn, "Pip", 90),
        ]
        func record(xp: Int, name: String? = nil) -> PieceRecord {
            var record = PieceRecord()
            record.games = 9
            record.xp = xp
            record.name = name
            return record
        }
        for slot in ArmySlot.allCases { army.records[slot] = record(xp: 20) }
        for (slot, name, xp) in named { army.records[slot] = record(xp: xp, name: name) }
        return army
    }
}
