import XCTest

/// The You page over the gargoyle's night (Alex picked it, 2027-01-01): the You tab opens it,
/// and its doors still open their pages under the live storm and the hovering dragon.
final class YouPageTapTests: TapTestCase {
    private func openYou() {
        launch()
        expectTouchable(buttons("Learn"), "The app did not open on Home")
        tap(buttons("You"), "The You tab on Home", scrolls: false)
    }

    func testSettingsOpensFromTheYouPage() {
        openYou()
        tap(buttons("Settings"), "Settings on the You page", scrolls: false)
        expectPage("Settings", after: "Tapping Settings on the You page")
    }

    func testYourGamesOpensFromTheYouPage() {
        openYou()
        tap(buttons("Your games"), "Your games on the You page", scrolls: false)
        expectPage("Your games", after: "Tapping Your games on the You page")
    }
}
