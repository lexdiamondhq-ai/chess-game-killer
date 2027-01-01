import XCTest
@testable import ChessGameKiller

/// The Forge, the film between Home and Training (Alex's pick, 2027-01-01).
@MainActor
final class ForgeTransitionTests: XCTestCase {
    func testTheFilmAndItsClangAreInTheApp() {
        XCTAssertNotNil(ForgeFilmOverlay.filmURL)
        XCTAssertNotNil(Bundle.main.url(forResource: GameSound.trainingForge.rawValue, withExtension: "mp3"))
        XCTAssertTrue(GameSound.trainingForge.isLong)
    }

    func testTheBeatsComeInOrderInsideTheFilm() {
        typealias Beat = ForgeFilmOverlay.Beat
        XCTAssertLessThan(Beat.strike, Beat.swap)
        XCTAssertLessThan(Beat.swap, Beat.fadeFrom)
        // The film is 2.7 s long: the fade ends as it does, never on a frozen last frame.
        XCTAssertLessThanOrEqual(Beat.fadeFrom + Beat.fadeLength, 2.7)
    }

    func testUnitTestsOpenTrainingStraightAway() {
        XCTAssertFalse(ForgeFilmOverlay.plays)
        var swapped = false
        KintsugiCurtain.forge { swapped = true }
        XCTAssertTrue(swapped)
        XCTAssertFalse(KintsugiCurtain.isUp)
    }
}
