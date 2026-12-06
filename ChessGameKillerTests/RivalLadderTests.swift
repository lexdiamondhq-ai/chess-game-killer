import XCTest
@testable import ChessGameKiller

/// The rivals' hall: the Apprentice and the Cub are always open, every other rival opens only once the rival before
/// it is beaten, and every rival has its film's media.
final class RivalLadderTests: XCTestCase {
    func testNewPlayerFacesTheApprenticeFirst() {
        let ladder = RivalLadder(beatenNames: [])
        XCTAssertTrue(ladder.isOpen(.novice))
        XCTAssertTrue(ladder.isOpen(.beginner), "the Cub was open before the Apprentice came, and stays so")
        XCTAssertFalse(ladder.isOpen(.casual))
        XCTAssertFalse(ladder.isOpen(.club))
        XCTAssertFalse(ladder.isOpen(.expert))
        XCTAssertFalse(ladder.isOpen(.grandmaster))
        XCTAssertEqual(ladder.current, .novice)
    }

    func testBeatingTheApprenticeSendsYouToTheCub() {
        let ladder = RivalLadder(beatenNames: ["the apprentice"])
        XCTAssertEqual(ladder.current, .beginner)
        XCTAssertFalse(ladder.isOpen(.casual), "the Hunter still waits for a win over the Cub")
    }

    func testSomeoneWhoClimbedPastTheApprenticeIsNeverSentBackToHim() {
        XCTAssertEqual(RivalLadder(beatenNames: ["the cub"]).current, .casual)
        XCTAssertEqual(RivalLadder(beatenNames: ["the hunter"], start: .casual).current, .club)
        XCTAssertEqual(RivalLadder(beatenNames: [], start: .club).current, .club, "a welcome pick above him skips him too")
    }

    func testPremiumOpensEveryRival() throws {
        let ladder = RivalLadder(beatenNames: [], allOpen: true)
        for level in MatchController.Level.allCases { XCTAssertTrue(ladder.isOpen(level)) }
        XCTAssertEqual(ladder.current, .novice)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "RivalLadderPremium"))
        defaults.removePersistentDomain(forName: "RivalLadderPremium")
        XCTAssertFalse(RivalLadder(defaults: defaults).isOpen(.grandmaster))
        defaults.set(true, forKey: Premium.activeKey)
        XCTAssertTrue(RivalLadder(defaults: defaults).isOpen(.grandmaster))
    }

    func testBeatingTheCubOpensTheHunterOnly() {
        let ladder = RivalLadder(beatenNames: ["the cub"])
        XCTAssertTrue(ladder.isOpen(.casual))
        XCTAssertFalse(ladder.isOpen(.club))
        XCTAssertEqual(ladder.current, .casual)
    }

    func testBeatingTheBerserkerOpensTheLionheart() {
        let ladder = RivalLadder(beatenNames: ["the berserker"])
        XCTAssertTrue(ladder.isOpen(.expert))
        XCTAssertFalse(ladder.isOpen(.grandmaster))
    }

    func testAWinUnderTheFormerNameCounts() {
        let ladder = RivalLadder(beatenNames: ["the 1600s", "the 2000s"])
        XCTAssertTrue(ladder.isOpen(.expert))
        XCTAssertTrue(ladder.isOpen(.grandmaster))
    }

    func testAWinOverTheLionheartUnderAnyNameOpensTheAshenKing() {
        XCTAssertTrue(RivalLadder(beatenNames: ["the lionheart"]).isOpen(.grandmaster))
        XCTAssertTrue(RivalLadder(beatenNames: ["the dragonlord"]).beaten(MatchController.Level.grandmaster.rival))
    }

    func testTheHallOpensOnTheFirstRivalNotYetBeaten() {
        let ladder = RivalLadder(beatenNames: ["the cub", "the hunter"])
        XCTAssertEqual(ladder.current, .club)
    }

    /// The welcome picks the first rival from how much chess the player has played; every
    /// rival up to it is open, and the climb goes on one rival at a time from there.
    func testTheWelcomesPickOpensEveryRivalUpToIt() {
        let ladder = RivalLadder(beatenNames: [], start: .expert)
        XCTAssertTrue(ladder.isOpen(.beginner))
        XCTAssertTrue(ladder.isOpen(.casual))
        XCTAssertTrue(ladder.isOpen(.club))
        XCTAssertTrue(ladder.isOpen(.expert))
        XCTAssertFalse(ladder.isOpen(.grandmaster), "the Ashen King still waits for a win over the Lionheart")
        XCTAssertEqual(ladder.current, .expert, "the hall opens on the rival the welcome picked")

        let won = RivalLadder(beatenNames: ["the lionheart"], start: .expert)
        XCTAssertTrue(won.isOpen(.grandmaster))
        XCTAssertEqual(won.current, .grandmaster)
    }

    @MainActor
    func testTheWelcomeSavesItsPickForTheLadder() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "RivalLadderStart"))
        defaults.removePersistentDomain(forName: "RivalLadderStart")
        XCTAssertFalse(RivalLadder(defaults: defaults).isOpen(.casual))

        WelcomeChoice(experience: .regular, look: .gilded).apply(defaults)
        var ladder = RivalLadder(defaults: defaults)
        XCTAssertTrue(ladder.isOpen(.club))
        XCTAssertFalse(ladder.isOpen(.expert))
        XCTAssertEqual(ladder.current, .club)
        XCTAssertEqual(NewGameSheet.savedSetup(defaults).level, .club, "the New Game sheet keeps the welcome's rival")

        // Replaying the welcome and picking less never locks a rival again.
        WelcomeChoice(experience: .new, look: .gilded).apply(defaults)
        ladder = RivalLadder(defaults: defaults)
        XCTAssertTrue(ladder.isOpen(.club))
        XCTAssertFalse(ladder.isOpen(.expert))
        defaults.removePersistentDomain(forName: "RivalLadderStart")
    }

    func testEachRivalsIntroIsRememberedOnceSeen() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "RivalIntrosTests"))
        defaults.removePersistentDomain(forName: "RivalIntrosTests")
        XCTAssertFalse(RivalIntros.seen(.casual, defaults: defaults))
        RivalIntros.mark(.casual, defaults: defaults)
        RivalIntros.mark(.casual, defaults: defaults)
        XCTAssertTrue(RivalIntros.seen(.casual, defaults: defaults))
        XCTAssertFalse(RivalIntros.seen(.club, defaults: defaults))
        XCTAssertEqual(defaults.stringArray(forKey: RivalIntros.key), ["1200s"])
    }

    func testEveryRivalHasItsFilmCardAndTheme() {
        for film in RivalFilm.all {
            // The Apprentice has no film or theme yet: his still stands in, in silence.
            if film.level != .novice {
                XCTAssertNotNil(film.filmURL, "\(film.rival.name) film")
                XCTAssertNotNil(film.themeURL, "\(film.rival.name) theme")
            }
            XCTAssertNotNil(film.cardImage, "\(film.rival.name) card")
            // Home's weather falls behind the rival, through a cut-out the shape of the still.
            let cut = film.cutImage
            XCTAssertNotNil(cut, "\(film.rival.name) cut-out")
            if let cut, let card = film.cardImage {
                XCTAssertEqual(cut.size.width / cut.size.height, card.size.width / card.size.height, accuracy: 0.001)
            }
            XCTAssertLessThan(film.beat, 8)
        }
        XCTAssertNil(RivalFilm.of(.novice).previous)
        XCTAssertEqual(RivalFilm.of(.beginner).previous?.name, "The Apprentice")
        XCTAssertEqual(RivalFilm.of(.grandmaster).previous?.name, "The Lionheart")
    }

    // MARK: Your rating opens rivals (Alex, 2026-11-28)

    func testReachingARivalsRatingOpensItWithoutBeatingTheOneBefore() {
        let ladder = RivalLadder(beatenNames: ["the cub"], bestRating: 1600)
        XCTAssertTrue(ladder.isOpen(.casual))
        XCTAssertTrue(ladder.isOpen(.club), "1600 reaches the Berserker's rating")
        XCTAssertFalse(ladder.isOpen(.expert), "the Lionheart needs 2000 or a win over the Berserker")
        XCTAssertEqual(ladder.current, .casual, "the hall still opens on the first rival not yet beaten")
    }

    func testRatingNeverOpensTheAshenKing() {
        let ladder = RivalLadder(beatenNames: [], bestRating: 3000)
        XCTAssertTrue(ladder.isOpen(.expert))
        XCTAssertFalse(ladder.isOpen(.grandmaster), "only a win over the Lionheart opens the Ashen King")
    }

    func testJustBelowTheRatingStaysLocked() {
        XCTAssertFalse(RivalLadder(beatenNames: [], bestRating: 1199).isOpen(.casual))
        XCTAssertTrue(RivalLadder(beatenNames: [], bestRating: 1200).isOpen(.casual))
    }

    func testTheLockSaysBothWaysIn() {
        XCTAssertEqual(RivalLadder.lockWords(.casual, beat: "the cub"), "Beat the cub or reach 1200")
        XCTAssertEqual(RivalLadder.lockWords(.expert, beat: "the berserker"), "Beat the berserker or reach 2000")
        XCTAssertEqual(RivalLadder.lockWords(.grandmaster, beat: "the lionheart"), "Beat the lionheart")
        XCTAssertEqual(RivalLadder.lockWords(after: MatchController.Level.casual.rival, beat: "Hunter"),
                       "Beat Hunter or reach 1600")
    }

    func testTheBestRatingIsKeptWhenItDips() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "RivalRatingReached"))
        defaults.removePersistentDomain(forName: "RivalRatingReached")
        let wins = (0..<6).map { _ in game(.club, .win) }
        RivalRatingReached.note(wins, defaults: defaults)
        let best = RivalRatingReached.best(defaults)
        XCTAssertGreaterThanOrEqual(best, 1200)
        XCTAssertTrue(RivalLadder(defaults: defaults).isOpen(.casual))

        let losses = wins + (0..<6).map { _ in game(.beginner, .loss) }
        RivalRatingReached.note(losses, defaults: defaults)
        XCTAssertEqual(RivalRatingReached.best(defaults), best, "a lower rating never locks a rival again")
    }

    private func game(_ level: MatchController.Level, _ result: SavedGame.Result) -> SavedGame {
        let base = RewindSample.game()
        return SavedGame(id: UUID(), date: .now, opponent: level.rival.name, level: level.rawValue,
                         playerIsWhite: true, result: result, accuracy: 80,
                         positions: base.positions, moves: base.moves, moments: base.moments)
    }
}
