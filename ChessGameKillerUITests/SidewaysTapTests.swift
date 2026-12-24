import UIKit
import XCTest

/// Undo and Hints in a rival's scene, with the phone on its side (Alex's pick "In your corner",
/// 2026-12-24).
///
/// The pictures show where they sit. Only real taps show that they answer there, with the films and
/// the weather running behind them, and that the Ashen King's hall has neither.
final class SidewaysTapTests: TapTestCase {
    /// The hint in words, under the board.
    private var hint: XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Hint: '")).firstMatch
    }

    /// A switch to VoiceOver, and so to the test: it is not among the plain buttons.
    private var hints: XCUIElementQuery {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "label == 'Hints' AND elementType != %lu", XCUIElement.ElementType.staticText.rawValue))
    }

    override func tearDown() {
        // The tests after this one find the phone upright.
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    /// Opens a game seven moves in, yours to move, and turns the phone on its side.
    private func sitDown(with rival: String, file: StaticString = #filePath, line: UInt = #line) {
        launch(["-showcase", "game", "-showcase3D", "YES", "-showcaseRival", rival, "-showcaseClock", "none",
                "-showcaseDNA", "YES", "-showcaseArmy", "fresh", "-hintsHidden", "NO"])
        expect(buttons("e6, black King").firstMatch, "The game is not on the screen", file: file, line: line)
        XCUIDevice.shared.orientation = .landscapeLeft
        expect(texts("WOLF KNIGHT").firstMatch, "On its side the phone does not show the rival's scene", file: file, line: line)
    }

    func testAHintAndATakeBackInARivalsScene() {
        sitDown(with: "berserker")
        // The simulator remembers the switch from test to test.
        if waitTouchable(hints)?.value as? String == "On" { tap(hints, "Hints, to turn them off", scrolls: false) }
        tap(hints, "Hints", scrolls: false)
        // The engine's first search on CI's simulator can be slow.
        if !hint.waitForExistence(timeout: Self.patience * 3) { fail("Hints is on, and no hint hangs under the board") }
        note("A hint: \(hint.exists ? hint.label : "none")")

        // The queen's check and his king's step both go back. The next hint is on one of your own
        // squares, and its name goes on with it: "d1, white Queen, hint: Queen to f3, check".
        tap(buttons("Undo"), "Undo", scrolls: false)
        expect(buttons(startingWith: "f7, black King").firstMatch, "Undo did not put his king back")
        expect(buttons(startingWith: "d1, white Queen").firstMatch, "Undo did not put your queen back")

        tap(hints, "Hints, off again", scrolls: false)
        let gone = Date().addingTimeInterval(Self.patience)
        while hint.exists, Date() < gone { Thread.sleep(forTimeInterval: 0.4) }
        if hint.exists { fail("Hints is off, and the hint still hangs there") }
    }

    func testTheAshenKingGivesNoHelpInHisHall() {
        sitDown(with: "masters")
        if buttons("Undo").firstMatch.exists { fail("The Ashen King allows no takebacks") }
        if hints.firstMatch.exists { fail("The Ashen King allows no hints") }
    }
}
