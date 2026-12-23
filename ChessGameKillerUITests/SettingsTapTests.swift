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
    /// A slow test Mac can take a touch back before the finger lifts: once in 24 tries the app
    /// heard "touch cancelled", so the button never heard a tap (2026-12-23). So while the button
    /// has not lit up, it is touched once or twice more. One that really does nothing still fails.
    private func jump(to part: String, title: String, within height: CGFloat = 0.35,
                      file: StaticString = #filePath, line: UInt = #line) {
        tap(buttons(part), "The \(part) button", scrolls: false, file: file, line: line)
        var seen = Look()
        for touchesLeft in [2, 1, 0] {
            let deadline = Date().addingTimeInterval(touchesLeft > 0 ? 8 : Self.patience)
            repeat {
                seen = look(for: title)
                if seen.lit == part, seen.title > 0, seen.title < height { return }
                Thread.sleep(forTimeInterval: 0.4)
            } while Date() < deadline
            guard touchesLeft > 0, seen.lit != part, let again = touchable(buttons(part)) else { continue }
            print("TAPNOTE The \(part) button was not lit after a tap (\(seen.lit) was), so it is touched again")
            again.tap()
        }
        fail("Tapping \(part) did not bring \(title) up: \(seen.lit) is lit, the title is at \(seen.title) of the screen",
             file: file, line: line)
    }

    /// Which jump button is lit, and how far down the screen a part's title is (0 to 1, more when
    /// it is below the screen).
    private struct Look {
        var lit = "none"
        var title: CGFloat = -1
    }

    /// Read from one picture of the screen's tree: asked one by one, each of these questions
    /// takes a slow Mac seconds.
    private func look(for title: String) -> Look {
        var look = Look()
        guard let screen = try? app.snapshot(), screen.frame.height > 0 else { return look }
        func walk(_ node: XCUIElementSnapshot) {
            if node.elementType == .button, node.isSelected, Self.parts.contains(node.label) { look.lit = node.label }
            if node.elementType == .staticText, node.label == title { look.title = node.frame.midY / screen.frame.height }
            node.children.forEach(walk)
        }
        walk(screen)
        return look
    }

    private static let parts = ["Look", "Pieces", "Board", "Coach", "Icon", "Sound", "About"]
}
