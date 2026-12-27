import UIKit
import XCTest

/// Undo and Hints in a rival's scene, with the phone on its side (Alex's pick "In your corner",
/// 2026-12-24).
///
/// The pictures show where they sit. Only real taps show that they answer there, with the living
/// painting and the weather running behind them, and that the Ashen King's hall has neither.
final class SidewaysTapTests: TapTestCase {
    override func tearDown() {
        // The tests after this one find the phone upright.
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    /// Opens a game seven moves in, yours to move, with hints there and switched off, and turns the
    /// phone on its side.
    @discardableResult
    private func sitDown(with rival: String, file: StaticString = #filePath, line: UInt = #line) -> Look? {
        launch(["-showcase", "game", "-showcase3D", "YES", "-showcaseRival", rival, "-showcaseClock", "none",
                "-showcaseDNA", "YES", "-showcaseArmy", "fresh", "-showcaseHints", "NO"])
        see("The game is not on the screen", file: file, line: line) { $0.last("e6, black King") != nil }
        XCUIDevice.shared.orientation = .landscapeLeft
        return see("On its side the phone does not show the rival's scene", file: file, line: line) {
            $0.screen.width > $0.screen.height && $0.last("WOLF KNIGHT") != nil && $0.last("Flat") != nil
        }
    }

    // The upright game stays in the tree under the scene, with an Undo and a Hints of its own. The
    // scene's come after them.

    private func hints(_ state: String) -> (Look) -> Thing? {
        // A toggle is a switch to VoiceOver, and so to the test.
        { look in look.things.last { $0.label == "Hints" && $0.kind != .staticText }.flatMap { $0.value == state ? $0 : nil } }
    }

    func testAHintAndATakeBackInARivalsScene() {
        sitDown(with: "berserker")
        // The hint in words hangs under the board.
        press("Hints", hints("Off"), until: { $0.last(startingWith: "Hint: ") != nil },
              else: "Hints is on, and no hint hangs under the board")

        // The queen's check and his king's step both go back. The next hint is on one of your own
        // squares, and its name goes on with it: "d1, white Queen, hint: Queen to f3, check".
        press("Undo", { look in
            look.last(startingWith: "e6, black King") == nil ? nil : look.things.last { $0.label == "Undo" && $0.kind == .button }
        }, until: { $0.last(startingWith: "f7, black King") != nil && $0.last(startingWith: "d1, white Queen") != nil },
              else: "Undo did not put his king and your queen back")

        press("Hints, off again", hints("On"), until: { $0.last(startingWith: "Hint: ") == nil },
              else: "Hints is off, and the hint still hangs there")
    }

    func testTheAshenKingGivesNoHelpInHisHall() {
        guard let hall = sitDown(with: "masters") else { return }
        for help in ["Undo", "Hints"] where hall.last(help) != nil { fail("The Ashen King allows no \(help)") }
    }
}
