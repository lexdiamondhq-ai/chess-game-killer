import XCTest
@testable import ChessGameKiller

/// The first run and the tips: the welcome shows once and saves what was picked, each tip
/// shows once at the moment it helps, and the banners explain the rule behind the news.
@MainActor
final class OnboardingTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "OnboardingTests")
        defaults.removePersistentDomain(forName: "OnboardingTests")
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: "OnboardingTests")
        super.tearDown()
    }

    // MARK: Welcome

    func testWelcomeShowsOnceAndCanComeBack() {
        XCTAssertTrue(Welcome.shouldShow(defaults))
        Welcome.markSeen(defaults)
        XCTAssertFalse(Welcome.shouldShow(defaults))
        Welcome.reset(defaults)
        XCTAssertTrue(Welcome.shouldShow(defaults))
    }

    func testTheIntroFilmShipsAndNeverPlaysInTests() {
        XCTAssertNotNil(IntroFilm.url, "intro-film.mp4 is in the app")
        XCTAssertFalse(IntroFilm.shouldShow(defaults))
        IntroFilm.markSeen(defaults)
        XCTAssertTrue(defaults.bool(forKey: IntroFilm.key))
    }

    func testCIGamePicturesNeverShowTheWelcome() {
        defaults.set("game", forKey: "showcase")
        XCTAssertFalse(Welcome.shouldShow(defaults))
    }

    func testTheChoiceBecomesTheSettings() {
        let choice = WelcomeChoice(experience: .new, look: .midnight)
        choice.apply(defaults)
        XCTAssertEqual(defaults.integer(forKey: "setup.level"), MatchController.Level.novice.rawValue)
        XCTAssertEqual(defaults.string(forKey: "boardTheme"), "midnight")
        XCTAssertTrue(defaults.bool(forKey: "showBestMoves"), "New players see the best move")
        XCTAssertEqual(choice.setup(defaults).level, .novice, "A new player meets the Apprentice first")
        XCTAssertEqual(HomeLadder.savedStart(defaults), 800, "The rating counts from a learner's")

        WelcomeChoice(experience: .club, look: .gilded).apply(defaults)
        XCTAssertEqual(defaults.integer(forKey: "setup.level"), MatchController.Level.expert.rawValue)
        XCTAssertFalse(defaults.bool(forKey: "showBestMoves"), "Everyone else plays a fair game")
        // The rival the welcome promised is the one the next game is against, not the Cub.
        XCTAssertEqual(NewGameSheet.savedSetup(defaults).level, .expert)
        XCTAssertTrue(RivalLadder(defaults: defaults).isOpen(.expert))
        XCTAssertEqual(HomeLadder.savedStart(defaults), 1800, "A club player's rating counts from a club player's")
    }

    /// Settings › How it works › Replay the welcome: skipping it, or reading it through without
    /// touching a picker, changes no setting; a pick changed there is saved, and only that one.
    func testAReplayedWelcomeKeepsThePlayersSettings() {
        WelcomeChoice(experience: .club, look: .gilded).apply(defaults)
        Welcome.markSeen(defaults)
        // Since the welcome: a board it doesn't offer, another rival up next, hints turned on.
        defaults.set("classic", forKey: "boardTheme")
        defaults.set(MatchController.Level.casual.rawValue, forKey: "setup.level")
        defaults.set(true, forKey: "showBestMoves")
        XCTAssertFalse(Welcome.isReplay(defaults), "the first run is not a replay")

        Welcome.reset(defaults)
        XCTAssertTrue(Welcome.shouldShow(defaults))
        XCTAssertTrue(Welcome.isReplay(defaults))
        let old = WelcomeChoice.saved(defaults)
        XCTAssertEqual(old, WelcomeChoice(experience: .club, look: .classic))
        old.apply(defaults, replaying: old)
        Welcome.markSeen(defaults)
        XCTAssertFalse(Welcome.isReplay(defaults))
        XCTAssertEqual(HomeLadder.savedStart(defaults), 1800, "the rating counts from where it did")
        XCTAssertEqual(defaults.string(forKey: "boardTheme"), "classic")
        XCTAssertEqual(defaults.integer(forKey: "setup.level"), MatchController.Level.casual.rawValue)
        XCTAssertTrue(defaults.bool(forKey: "showBestMoves"))

        var changed = old
        changed.look = .midnight
        changed.apply(defaults, replaying: old)
        XCTAssertEqual(defaults.string(forKey: "boardTheme"), "midnight")
        XCTAssertEqual(HomeLadder.savedStart(defaults), 1800)
        XCTAssertEqual(defaults.integer(forKey: "setup.level"), MatchController.Level.casual.rawValue)
    }

    func testEveryLevelLeadsToADifferentRival() {
        let levels = Experience.allCases.map(\.level)
        XCTAssertEqual(Set(levels).count, levels.count)
        XCTAssertEqual(levels.first, .novice)
        XCTAssertEqual(Experience.allCases.map(\.startingRating), [800, 1200, 1500, 1800], "More chess, a higher start")
    }

    func testTheWelcomeOffersOnlyFreeLooks() {
        for look in Welcome.looks {
            XCTAssertTrue(BoardTheme.freeLooks.contains(look), "\(look) is locked for a new player")
        }
        XCTAssertEqual(Welcome.looks.first, .gilded, "The default look comes first")
    }

    // MARK: Tips

    func testEachTipShowsOnce() {
        XCTAssertEqual(TipBook.next(playerMoves: 1, justUndid: false, defaults), .coachOrb)
        TipBook.markSeen(.coachOrb, defaults)
        XCTAssertNil(TipBook.next(playerMoves: 1, justUndid: false, defaults))
        XCTAssertNil(TipBook.next(playerMoves: 4, justUndid: false, defaults))
        TipBook.resetAll(defaults)
        XCTAssertEqual(TipBook.next(playerMoves: 1, justUndid: false, defaults), .coachOrb)
    }

    func testAnUndoIsExplainedFirst() {
        XCTAssertEqual(TipBook.next(playerMoves: 5, justUndid: true, defaults), .undoHelp)
        TipBook.markSeen(.undoHelp, defaults)
        XCTAssertEqual(TipBook.next(playerMoves: 5, justUndid: true, defaults), .coachOrb)
    }

    func testTheKingsHallIsToldOnlyAgainstTheKing() {
        TipBook.markSeen(.coachOrb, defaults)
        XCTAssertNil(TipBook.next(playerMoves: 3, justUndid: false, defaults))
        XCTAssertNil(TipBook.next(playerMoves: 1, justUndid: false, facingKing: true, defaults), "Not on the first move")
        XCTAssertEqual(TipBook.next(playerMoves: 2, justUndid: false, facingKing: true, defaults), .kingsHall)
        TipBook.markSeen(.kingsHall, defaults)
        XCTAssertNil(TipBook.next(playerMoves: 3, justUndid: false, facingKing: true, defaults))
        // The Cub's forest turns sideways too, with its own tip.
        XCTAssertEqual(TipBook.next(playerMoves: 2, justUndid: false, facingCub: true, defaults), .cubForest)
        // And the other rivals' scenes, with one tip between them.
        XCTAssertEqual(TipBook.next(playerMoves: 2, justUndid: false, facingScene: true, defaults), .rivalScene)
    }

    func testPicturesShowNoTipsUnlessAsked() {
        defaults.set(true, forKey: "tipsOff")
        XCTAssertNil(TipBook.next(playerMoves: 1, justUndid: true, defaults))
    }

    func testTipsAreOneLine() {
        for tip in AppTip.allCases {
            XCTAssertLessThanOrEqual(tip.text.count, 80, "\(tip) is more than a line")
        }
    }

    /// The guide says every rival's game turns sideways, as the tips do.
    func testTheGuideSaysEveryRivalsGameTurnsSideways() throws {
        let row = try XCTUnwrap(GuideView.gestures.first { $0.symbol == AppTip.kingsHall.symbol })
        XCTAssertTrue(row.title.contains("any rival"), row.title)
        for rival in ["the Apprentice", "the Cub", "the Ashen King"] {
            XCTAssertTrue(row.text.contains(rival), row.text)
        }
        for level in MatchController.Level.allCases {
            XCTAssertNotNil(BroadcastHall(level), "\(level) has a scene")
        }
    }

    // MARK: Rules on the banners

    func testBannersSayTheRuleBehindTheNews() {
        let grudge = ArmyNews(slot: .queen, rank: .veteran, name: "Vesper", kind: .grudge(rival: "Pulse", times: 3))
        XCTAssertEqual(grudge.rule, "Beat Pulse with Vesper making a capture for bonus XP.")
        let staked = ArmyNews(slot: .queen, rank: .veteran, name: "Vesper", kind: .staked(rival: "Pulse"))
        XCTAssertTrue(staked.rule?.contains("Pulse keeps Vesper") == true)
        XCTAssertNil(ArmyNews(slot: .queen, rank: .veteran, name: "Vesper").rule)
    }
}
