import XCTest

/// Settings: the jump buttons under its title (Alex's pick A, 2026-12-22) and the row that
/// writes to us.
final class SettingsTapTests: TapTestCase {
    func testTheJumpButtonsGoToTheirPart() {
        openSettings()
        jump(to: "Coach", title: "COACH")
        // The row slid along with the page, so the buttons past the edge are in reach now.
        jump(to: "Sound", title: "SOUND & FEEL")
        jump(to: "About", title: "ABOUT", within: 0.9)
        // And back to the top, where the row starts.
        touchable(buttons("Sound"))?.swipeRight()
        jump(to: "Look", title: "PORTRAIT", within: 0.6)
    }

    /// The simulator has no mail app, so the address comes up to copy. Where there is one, the
    /// phone leaves for it.
    func testWriteToUsAnswers() {
        openSettings()
        tap(buttons(startingWith: "Write to us"), "Write to us")
        let copy = app.alerts.buttons.matching(NSPredicate(format: "label == 'Copy the address'")).firstMatch
        if copy.waitForExistence(timeout: 15) {
            copy.tap()
            if !leaves(copy) { fail("Copying the address did not close its note") }
        } else if app.state == .runningForeground {
            fail("Tapping Write to us did nothing")
        }
    }

    private func openSettings() {
        launch(["-showcaseOpen", "settings"])
        expectPage("Settings", after: "Opening Settings")
    }

    /// Taps a jump button, then fails unless it is the lit one and its part's title rests in the
    /// top of the screen, at most this far down.
    private func jump(to part: String, title: String, within height: CGFloat = 0.35,
                      file: StaticString = #filePath, line: UInt = #line) {
        tap(buttons(part), "The \(part) button", scrolls: false, file: file, line: line)
        let deadline = Date().addingTimeInterval(Self.patience)
        repeat {
            let heading = texts(title).firstMatch
            if touchable(buttons(part))?.isSelected == true, heading.exists,
               heading.frame.midY > 0, heading.frame.midY < app.frame.height * height { return }
            Thread.sleep(forTimeInterval: 0.4)
        } while Date() < deadline
        fail("Tapping \(part) did not bring \(title) up", file: file, line: line)
    }
}
