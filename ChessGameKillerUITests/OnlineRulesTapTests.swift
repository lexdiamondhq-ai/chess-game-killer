import XCTest

/// The one page of rules before the first game with a person (Alex's pick, 2026-12-24; App Store
/// guideline 1.2): it stands in front of whatever was opened, a no goes back, and a yes is asked for
/// once.
///
/// `-resetState YES` starts from a phone that never said yes, so a second try starts the same way.
final class OnlineRulesTapTests: TapTestCase {
    private var friend: XCUIElementQuery { buttons(startingWith: "Play a friend") }
    private var rules: XCUIElement { texts("Before you play people").firstMatch }

    func testTheRulesComeOnceBeforePlayingAFriend() {
        launch(["-resetState", "YES"])
        tap(friend, "Play a friend on Home")
        expect(rules, "The rules did not come before the first game with a friend")
        shoot("rules")
        close(buttons("Not now"), backTo: friend, "the rules")

        // A no is not a yes: they come again.
        tap(friend, "Play a friend, after a no to the rules")
        expect(rules, "After a no, the rules did not come again")
        tap(buttons("Agree to the terms and play"), "Agree", scrolls: false)
        expectTouchable(buttons("Close"), "Agreeing did not open Play a friend")
        if !leaves(rules) { fail("The rules stayed over Play a friend") }
        shoot("after-the-yes")
        close(buttons("Close"), backTo: friend, "Play a friend")

        // Said once, it is remembered, on the next launch too.
        launch()
        tap(friend, "Play a friend, after the yes")
        expectTouchable(buttons("Close"), "Play a friend did not open after the yes")
        if rules.exists { fail("The rules came a second time") }
    }
}
