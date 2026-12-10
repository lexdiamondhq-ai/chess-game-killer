import UIKit
import XCTest

/// Board scan, See ahead (Calculation) and Coordinates on the real board: the same stone board
/// with the 3D | Flat switch as the rest of the app (Alex, 2026-12-10: "It should've been removed
/// and replaced with our beautiful board"). Each test taps squares on the 3D board itself, so a
/// tap is proven to land on the square under the finger, and not only drawn.
final class StoneBoardTapTests: TapTestCase {
    /// Taps on squares of the 3D board in Board scan light them on the stone, tilted and flat.
    func testBoardScanMarksTheSquaresTapped() {
        openRoom("Board scan")
        startUntil(buttons("That's all"), "Board scan's first position")
        expectSwitch(in: "Board scan")

        let (near, other) = frontCorners()
        tap(square(near), "Square \(near) on the 3D board")
        expectHighlighted(near, after: "Tapping \(near) in Board scan, standing")
        shoot("board-scan-3d")

        // From above (Flat), the same board lies flat: a tap there lands on its square too.
        tap(buttons("Flat"), "Flat under the board", scrolls: false)
        let stillScanning = buttons("That's all").firstMatch
        if square(other).firstMatch.waitForExistence(timeout: 5), stillScanning.exists, stillScanning.isEnabled,
           !square(other).firstMatch.label.contains("highlighted") {
            tap(square(other), "Square \(other) on the flat 3D board")
            expectHighlighted(other, after: "Tapping \(other) in Board scan, flat")
            shoot("board-scan-flat")
        } else {
            note("Board scan ended its position on the first tap")
        }
        // The simulator is shared by every tap test: put the board back as it was.
        tap(buttons("3D"), "3D under the board", scrolls: false)
    }

    /// In See ahead, a tap on a square of the 3D board picks it, and a second tap answers.
    func testSeeAheadTakesTapsOnTheBoard() {
        openRoom("See ahead")
        expectSwitch(in: "See ahead")
        expectTouchable(buttons("Show me"), "See ahead never showed its position")

        let (near, other) = frontCorners()
        tap(square(near), "Square \(near) on the 3D board")
        let picked = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "From \(near)."))
        expect(picked.firstMatch, "Tapping \(near) did not pick it")
        shoot("see-ahead-picked")

        tap(square(other), "Square \(other) on the 3D board")
        expectTouchable(buttons("Next"), "Tapping \(other) after \(near) did not answer")
        Thread.sleep(forTimeInterval: 1.5)
        shoot("see-ahead-answered")
    }

    /// In Coordinates, a tap on the square asked for, on the 3D board with no letters, counts.
    func testCoordinatesCountsATapOnTheRightSquare() {
        openRoom("Coordinates")
        expectSwitch(in: "Coordinates")
        tap(buttons("Start"), "Start")

        // Only the square asked for reads "Find e4. Next, b7." (Leo's line before a round starts "Find every").
        let asked = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label MATCHES %@", "Find [a-h][1-8]\\. .*")).firstMatch
        expect(asked, "Coordinates never asked for a square")
        // "Find e4. Next, b7."
        let square = String(asked.label.dropFirst("Find ".count).prefix(2))
        tap(self.square(square), "Square \(square) on the 3D board")
        let found = app.descendants(matching: .any).matching(NSPredicate(format: "label == '1 found'")).firstMatch
        expect(found, "Tapping \(square), the square asked for, did not count")
        shoot("coordinates-3d")
    }

    // MARK: Helpers

    /// The screen as the simulator shows it, printed into the log as a small JPEG on one
    /// "TAPSHOT name data" line: the taps job's last step turns each into a picture that can be
    /// read from the log, as the tests' own pictures are.
    private func shoot(_ name: String) {
        let shot = XCUIScreen.main.screenshot().image
        let width: CGFloat = 640
        let size = CGSize(width: width, height: (shot.size.height * width / max(shot.size.width, 1)).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            shot.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let data = small.jpegData(compressionQuality: 0.7) else { return }
        print("TAPSHOT \(name) \(data.base64EncodedString())")
    }

    /// One of the Calculation door's rooms, opened by its row.
    private func openRoom(_ room: String) {
        openDoor("Calculation", Self.premium)
        tap(buttons(startingWith: room), room)
        expectRoom(room, after: "Tapping \(room)")
    }

    /// Start, again until the round begins: it waits for the puzzles to load first.
    private func startUntil(_ begun: XCUIElementQuery, _ name: String) {
        for _ in 0..<5 {
            if let start = touchable(buttons("Start")) { start.tap() }
            if begun.firstMatch.waitForExistence(timeout: 6) { return }
        }
        fail("\(name) never began")
    }

    /// The 3D | Flat switch under the board, as on every other board: the old flat board had none.
    private func expectSwitch(in room: String) {
        expectTouchable(buttons("Flat"), "\(room) has no 3D | Flat switch under its board")
        expectTouchable(buttons("3D"), "\(room) has no 3D | Flat switch under its board")
    }

    /// The two corners nearest the player, lowest on the screen first: nothing stands in front
    /// of them on the tilted board, so the finger lands on the square and not on a piece.
    private func frontCorners() -> (String, String) {
        let corners = ["a1", "h1", "a8", "h8"]
        let deadline = Date().addingTimeInterval(Self.patience)
        var frames: [(String, CGRect)] = []
        repeat {
            frames = corners.compactMap { name in
                let element = square(name).firstMatch
                return element.exists ? (name, element.frame) : nil
            }
            if frames.count == 4 { break }
            Thread.sleep(forTimeInterval: 0.4)
        } while Date() < deadline
        guard frames.count == 4 else {
            fail("The board's corner squares never came")
            return ("a1", "h1")
        }
        let sorted = frames.sorted { $0.1.midY > $1.1.midY }
        return (sorted[0].0, sorted[1].0)
    }

    /// A square of the board, as the 3D board names it: "a1", or "a1, White rook" with a piece on it.
    private func square(_ name: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ","))
    }

    private func expectHighlighted(_ square: String, after action: String) {
        let lit = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS 'highlighted'", square + ","))
        if !lit.firstMatch.waitForExistence(timeout: 8) {
            fail("\(action) did not light it on the board")
        }
    }
}
