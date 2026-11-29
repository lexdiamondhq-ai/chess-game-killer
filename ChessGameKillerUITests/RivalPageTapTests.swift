import XCTest

/// A rival has a page of his own (Alex picked "Rivals with souls", 2026-11-28): how he plays,
/// what he remembers of the last game, and the three marks to earn against him. New Game opens
/// it from the row under the rivals, and the page's gold button starts the game.
///
/// The unit tests draw the page and check its words; this checks what only the real app can
/// show: the row takes a tap, the page comes up over New Game, its Close gives New Game back,
/// and its Play starts a game.
final class RivalPageTapTests: TapTestCase {
    /// The page, by the one element that stands for it (his rank, name and story).
    private var page: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "rival-page").firstMatch
    }

    func testTheRivalsPageOpensFromNewGameAndStartsTheGame() {
        launch(["-showcaseOpen", "newgame"] + Self.premium)
        let row = buttons("rival-page-row")
        expect(row.firstMatch, "New Game has no row that opens the rival's page")
        tap(row, "The row under the rivals")
        expect(page, "Tapping the row did not open the rival's page")
        note("The rival's page")
        expect(anything(labeled: "HOW HE PLAYS"), "The page does not say how he plays")
        expect(anything(labeled: "THREE MARKS TO EARN"), "The page does not show the three marks")
        expectTouchable(buttons("rival-page-play"), "The page has no button that starts the game")

        // Close gives New Game back, with the row where it was.
        close(buttons("rival-page-close"), backTo: row, "the rival's page")

        // Open again, and start the game from the page.
        tap(row, "The row under the rivals, again")
        expect(page, "The row did not open the rival's page a second time")
        tap(buttons("rival-page-play"), "Play on the rival's page", scrolls: false)
        expectTouchable(buttons("Flip"), "Play on the rival's page did not start a game")
        if page.exists { fail("The rival's page is still up over the game") }
    }
}
