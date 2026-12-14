import XCTest

/// The army's film, from Home's "Meet your army" card: Skip brings the player to the army page,
/// where the film points ("Every piece remembers."), not back to Home (Alex, 2026-12-14).
final class ArmyFilmTapTests: TapTestCase {
    func testSkipOnTheArmyFilmOpensTheArmyPage() {
        launch(["-armyExplainerSeen", "NO"])
        expectTouchable(buttons("Learn"), "The app did not open on Home")
        tap(buttons(startingWith: "Meet your army"), "Meet your army on Home")
        tap(buttons("Skip the film"), "Skip on the army film", scrolls: false)
        expect(app.staticTexts["Every piece remembers."],
               "Skip on the army film did not open the army page")
    }
}
