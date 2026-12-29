import UIKit
import XCTest

/// The living painting behind a rival's game, with the phone on its side: the two players' hands
/// move the real pieces on the little table.
///
/// Whether the hands look right is for a person to judge, from the pictures this prints on its
/// way ("TAPSHOT"). What a test can hold the painting to is the game: the hall really is drawn
/// as a living painting, your move is still on the board at once, and the rival's still arrives,
/// though it now waits for his hand.
final class LivingPaintingTapTests: TapTestCase {
    override func tearDown() {
        // The tests after this one find the phone upright.
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    func testTheHandsMoveThePiecesInTheCubsForest() {
        // Two plies in, yours to move, against the Cub.
        launch(["-showcase", "game", "-showcase3D", "YES", "-showcaseRival", "cub", "-showcaseClock", "none",
                "-showcaseMoves", "e2e4-e7e5", "-showcaseDNA", "YES", "-showcaseArmy", "fresh", "-showcaseHints", "NO"])
        see("The game is not on the screen") { $0.last("e5, black Pawn") != nil }
        XCUIDevice.shared.orientation = .landscapeLeft
        // The challenger's name plate carries the mark once the painting is up (BroadcastView).
        guard let hall = see("On its side the phone does not show the Cub's hall as a living painting", {
            $0.screen.width > $0.screen.height && $0.last(identifier: "broadcast-challenger-living") != nil
        }) else {
            // Why not: the mark says so when the painting's kit could not be read.
            let mark = look()?.things.last { $0.identifier.hasPrefix("broadcast-challenger") }?.identifier
            print("TAPNOTE The challenger's name plate is marked: \(mark ?? "nothing, it is not on the screen")")
            return
        }
        let screen = hall.screen.size

        // It fades in over the still plate.
        Thread.sleep(forTimeInterval: 2)
        shootPart("living-1-rest", Self.whole, width: 1_100)
        shootPart("living-1-rest-table", Self.table(on: screen))

        // Your knight, from g1 to f3: nothing stands in front of either square.
        let before = blackPieces(hall)
        press("Your knight on g1", { $0.last(startingWith: "g1, white Knight") },
              until: { $0.last(startingWith: "f3, move here") != nil },
              else: "A touch on the knight on g1 did not pick it up")
        guard let target = glimpse({ $0.last(startingWith: "f3, move here") }) else {
            return fail("f3 is not offered to the knight")
        }
        touch(target, "f3, for the knight")

        // Your challenger's hand sets out at once, and the Cub's after it: about seven seconds in
        // all. A picture can't be asked for at a moment, so they are taken as fast as they come.
        let touched = Date()
        var shots = 0
        while shots < 16, Date().timeIntervalSince(touched) < 8 {
            let started = Date()
            shots += 1
            shootPart("living-2-hands-\(shots < 10 ? "0" : "")\(shots)", Self.table(on: screen), scale: 0.75, quality: 0.72)
            print("TAPNOTE living-2-hands-\(shots) was taken \(String(format: "%.2f", started.timeIntervalSince(touched))) s after the touch")
            let wait = 0.45 - Date().timeIntervalSince(started)
            if wait > 0 { Thread.sleep(forTimeInterval: wait) }
        }

        // Your move is on the big board at once, as ever.
        see("Your knight is not on f3: your own move did not land") {
            $0.last(startingWith: "f3, white Knight") != nil
        }
        // His waits for his hand, and comes.
        see("The Cub never answered: his move waits for his hand, and the hand never came") {
            self.blackPieces($0) != before
        }
        // Both hands are home again.
        Thread.sleep(forTimeInterval: 3.5)
        shootPart("living-3-after", Self.whole, width: 1_100)
        shootPart("living-3-after-table", Self.table(on: screen))
    }

    /// You mate the Berserker: your knight's hand brings the queen, his own lays his king down, and he takes it
    /// hard. The words under the board come once one has seen that. However slow this Mac is, his film has to come:
    /// a mark on his name plate says whether it did, and the pictures show what he looks like.
    func testTheBerserkerTakesItHard() {
        // The scholar's mate, yours to give.
        launch(["-showcase", "game", "-showcase3D", "YES", "-showcaseRival", "berserker", "-showcaseClock", "none",
                "-showcaseMoves", "e2e4-e7e5-d1h5-b8c6-f1c4-g8f6", "-showcaseDNA", "YES", "-showcaseArmy", "fresh", "-showcaseHints", "NO"])
        see("The game is not on the screen") { $0.last("f6, black Knight") != nil }
        XCUIDevice.shared.orientation = .landscapeLeft
        guard see("On its side the phone does not show the Berserker's hall as a living painting", {
            $0.screen.width > $0.screen.height && $0.last(identifier: "broadcast-challenger-living") != nil
        }) != nil else { return }
        // It fades in over the still plate.
        Thread.sleep(forTimeInterval: 2)
        press("Your queen on h5", { $0.last(startingWith: "h5, white Queen") },
              until: { $0.last("f7, black Pawn, capture") != nil },
              else: "A touch on the queen on h5 did not pick it up")
        guard let target = glimpse({ $0.last("f7, black Pawn, capture") }) else {
            return fail("f7 is not offered to the queen")
        }
        touch(target, "f7, for the queen")

        let touched = Date()
        var shots = 0
        while shots < 12, Date().timeIntervalSince(touched) < 12 {
            let started = Date()
            shots += 1
            shootPart("living-4-beaten-\(shots < 10 ? "0" : "")\(shots)", Self.whole, width: 900, quality: 0.72)
            print("TAPNOTE living-4-beaten-\(shots) was taken \(String(format: "%.2f", started.timeIntervalSince(touched))) s after the touch")
            let wait = 0.9 - Date().timeIntervalSince(started)
            if wait > 0 { Thread.sleep(forTimeInterval: wait) }
        }
        let mark = glimpse(for: 150) { look in
            look.things.last { $0.identifier.hasPrefix("broadcast-rival-shows") || $0.identifier.hasPrefix("broadcast-rival-without") }
        }?.identifier ?? "no word of what he feels"
        print("TAPNOTE \(mark), read \(String(format: "%.2f", Date().timeIntervalSince(touched))) s after the touch")
        guard mark.hasPrefix("broadcast-rival-shows") else { return fail("He only looks at the board: \(mark)") }
        see("The words that the game is over never came") {
            $0.last(startingWith: "The Berserker is beaten") != nil
        }
        // His film and your challenger's grin take three seconds each, and stay as they end. A test Mac without a chip
        // that reads films needs far longer for them.
        for (shot, seconds) in [5.0, 20, 20].enumerated() {
            Thread.sleep(forTimeInterval: seconds)
            shootPart("living-5-over-\(shot + 1)", Self.whole, width: 1_100)
        }
    }

    /// Where his pieces stand, as the squares say it: it changes when he has moved.
    private func blackPieces(_ look: Look) -> [String] {
        look.things.map(\.label).filter { $0.contains(", black ") }.sorted()
    }

    // MARK: Pictures

    /// The whole screen, in shares of it.
    private static let whole = CGRect(x: 0, y: 0, width: 1, height: 1)

    /// The part of the screen, in shares of it, that holds the little table, both players' arms and
    /// the taken pieces beside the board: the painting's pixels 560...1360 across and from 500 down
    /// (`BroadcastLayout`: the painting fills the width, and loses a little of its top and more of its foot).
    private static func table(on screen: CGSize) -> CGRect {
        let scale = max(screen.width / 1_920, screen.height / 1_080)
        let left = (screen.width - 1_920 * scale) / 2
        let top = -(1_080 * scale - screen.height) * 0.15
        let box = CGRect(x: left + 560 * scale, y: top + 500 * scale, width: 800 * scale, height: 580 * scale)
            .intersection(CGRect(origin: .zero, size: screen))
        guard !box.isNull, box.width > 1, box.height > 1 else { return whole }
        return CGRect(x: box.minX / screen.width, y: box.minY / screen.height,
                      width: box.width / screen.width, height: box.height / screen.height)
    }

    /// Prints a part of the screen into the log as a JPEG ("TAPSHOT name data", as `shoot` does),
    /// at the size the phone draws it, times `scale`, or `width` pixels wide.
    private func shootPart(_ name: String, _ part: CGRect, scale: CGFloat = 1, width: CGFloat? = nil, quality: CGFloat = 0.8) {
        let shot = XCUIScreen.main.screenshot().image
        let pixels = CGSize(width: shot.size.width * shot.scale, height: shot.size.height * shot.scale)
        guard pixels.width >= 1, pixels.height >= 1 else { return }
        let zoom = width.map { $0 / (pixels.width * part.width) } ?? scale
        let size = CGSize(width: (pixels.width * part.width * zoom).rounded(), height: (pixels.height * part.height * zoom).rounded())
        guard size.width >= 1, size.height >= 1 else { return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let cut = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            shot.draw(in: CGRect(x: -pixels.width * part.minX * zoom, y: -pixels.height * part.minY * zoom,
                                 width: pixels.width * zoom, height: pixels.height * zoom))
        }
        guard let data = cut.jpegData(compressionQuality: quality) else { return }
        print("TAPSHOT \(name) \(data.base64EncodedString())")
    }
}
