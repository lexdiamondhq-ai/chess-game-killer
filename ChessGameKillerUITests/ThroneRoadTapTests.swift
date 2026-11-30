import XCTest

/// Your Rating at the top of Home opens the road to the throne (Alex picked it, 2026-11-29): the
/// five rivals as one road, with you standing on it. Its Close gives Home back, and its gold
/// button plays the next rival's film.
final class ThroneRoadTapTests: TapTestCase {
    /// The road, by its title: words only the road says.
    private var road: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "throne-road").firstMatch
    }

    /// The Rating at the top of Home ("Rating 1,336", or "Rating New").
    private var rating: XCUIElementQuery { buttons(startingWith: "Rating ") }

    func testTheRatingOpensTheRoadAndItsButtonFacesTheNextRival() {
        launch()
        expectTouchable(buttons("Learn"), "The app did not open on Home")
        if road.exists { fail("Home already shows the road before the Rating is touched") }
        tap(rating, "The Rating at the top of Home", scrolls: false)
        expect(road, "Tapping the Rating did not open the road to the throne")
        note("The road to the throne")
        expect(app.descendants(matching: .any).matching(identifier: "throne-road-you").firstMatch,
               "The road does not show where you stand")

        // Close gives Home back.
        close(buttons("throne-road-close"), backTo: rating, "the road to the throne")

        // Open again, and face the next rival: his hall opens on him, his film first, as Play on
        // Home does. The road named him ("The Cub waits."), and the hall offers to face him.
        tap(rating, "The Rating, again", scrolls: false)
        expect(road, "The Rating did not open the road a second time")
        let waits = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", " waits.")).firstMatch
        expect(waits, "The road does not say who waits")
        let name = String(waits.label.dropLast(" waits.".count))
        tap(buttons("throne-road-face"), "Face him on the road", scrolls: false)
        let film = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR label ==[c] %@", "\(name)'s film", "Face \(name)")).firstMatch
        expect(film, "Face him on the road did not bring up \(name)'s film or hall")
        if road.exists { fail("The road is still up over the rival's film") }
    }
}
