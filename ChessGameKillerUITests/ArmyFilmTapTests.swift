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

        // The launch argument holds "seen" at NO for the whole run, so the army page's own
        // first-open film plays once more here (a player's seen mark sticks). Skip it again.
        let skip = app.buttons["Skip the film"]
        if skip.waitForExistence(timeout: 4) {
            tap(buttons("Skip the film"), "Skip on the army page's film", scrolls: false)
        }

        // The army's Noir board: a tapped piece's name shows on the gold plate, and the plate
        // opens its story (Alex, 2026-12-14).
        tap(app.buttons.matching(identifier: "armySquare-queen"), "The queen on the army's board")
        let plate = app.buttons["armyNameplate"]
        expect(plate, "The army's name plate did not appear")
        let deadline = Date().addingTimeInterval(5)
        while !plate.label.contains("Queen"), Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertTrue(plate.label.contains("Queen"), "Tapping the queen did not put her on the plate (\(plate.label))")
        tap(app.buttons.matching(identifier: "armyNameplate"), "The army's name plate")
        expect(app.staticTexts["Recruit · Queen"], "The name plate did not open the queen's story")
    }
}
