import UIKit
import XCTest

/// TEMPORARY: pictures of what lands on the glass in a rival's scene, for one look on a test Mac.
/// Once with the glass flooded and what it keeps clear drawn in red, then as it really is.
final class GlassLookTests: TapTestCase {
    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    private func sit(_ rival: String, flood: Bool, flat: Bool = false) -> Bool {
        XCUIDevice.shared.orientation = .portrait
        launch(["-showcase", "game", "-showcase3D", flat ? "NO" : "YES", "-showcaseRival", rival, "-showcaseClock", "none",
                "-showcaseDNA", "YES", "-showcaseArmy", "fresh", "-showcaseHints", "NO"] + (flood ? ["-glassFlood"] : []))
        guard see("The game is not on the screen", { $0.last("e6, black King") != nil }) != nil else { return false }
        XCUIDevice.shared.orientation = .landscapeLeft
        return see("On its side the phone does not show the rival's scene") {
            $0.screen.width > $0.screen.height && $0.last("WOLF KNIGHT") != nil
        } != nil
    }

    private func snap(_ name: String) {
        guard let data = picture(width: 1_748).jpegData(compressionQuality: 0.8) else { return }
        print("TAPSHOT \(name) \(data.base64EncodedString())")
    }

    private func look(_ rival: String, _ name: String) {
        guard sit(rival, flood: true) else { return }
        Thread.sleep(forTimeInterval: 9)
        snap("glass-\(name)-flood")
        guard sit(rival, flood: false) else { return }
        Thread.sleep(forTimeInterval: 9)
        snap("glass-\(name)-1")
        Thread.sleep(forTimeInterval: 2.5)
        snap("glass-\(name)-2")
        Thread.sleep(forTimeInterval: 2.5)
        snap("glass-\(name)-3")
    }

    func testBerserker() { look("berserker", "berserker") }
    func testLionheart() { look("lionheart", "lionheart") }
    func testAshenKing() { look("masters", "king") }
    func testHunter() { look("hunter", "hunter") }
    func testCub() { look("cub", "cub") }
    func testApprentice() { look("apprentice", "apprentice") }

    /// The flat board is narrower and hangs lower: what stays clear follows it.
    func testFlatBoard() {
        guard sit("berserker", flood: true, flat: true) else { return }
        Thread.sleep(forTimeInterval: 9)
        snap("glass-berserker-flat-flood")
    }

    /// With a hint's words hanging under the board.
    func testHintWords() {
        guard sit("lionheart", flood: true) else { return }
        press("Hints", { look in
            look.things.last { $0.label == "Hints" && $0.kind != .staticText }.flatMap { $0.value == "Off" ? $0 : nil }
        }, until: { $0.last(startingWith: "Hint: ") != nil }, else: "No hint hangs under the board")
        Thread.sleep(forTimeInterval: 6)
        snap("glass-lionheart-hint-flood")
    }
}
