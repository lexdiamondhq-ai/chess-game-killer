import XCTest

/// Home's question about a daily reminder (Alex's pick, 2026-12-24): once, after Today's Move has
/// been played, and iOS's own question only after a yes to it.
///
/// `-showcaseMovePlayed YES` brings a day whose Move is played, and `-resetState YES` a phone that
/// was never asked. The app's part comes first and iOS's last, because iOS asks only once for each
/// install: a second try of this test must find the same start.
final class DailyReminderTapTests: TapTestCase {
    private let played = ["-showcaseMovePlayed", "YES"]
    private var question: XCUIElement { app.alerts["A reminder tomorrow?"] }

    func testHomeAsksOnceAndIOSOnlyAfterAYes() {
        launch(["-resetState", "YES"] + played)
        expect(question, "Home did not ask about a reminder after Today's Move")
        shoot("reminder")
        question.buttons["Not now"].tap()
        if !leaves(question) { fail("Not now did not close the question") }

        // Asked and answered: the next visit is quiet.
        launch(played)
        expectTouchable(buttons("Learn"), "The app did not open on Home")
        if question.waitForExistence(timeout: 8) { fail("Home asked about the reminder a second time") }

        launch(["-resetState", "YES"] + played)
        expect(question, "Home did not ask a phone that was never asked")
        question.buttons["Remind me"].tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = system.alerts.buttons["Allow"]
        expect(allow, "Remind me did not bring iOS's own question")
        shoot("reminder-ios")
        allow.tap()
    }
}
