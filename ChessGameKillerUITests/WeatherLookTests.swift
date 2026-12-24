import UIKit
import XCTest

/// TEMPORARY, never merged: photographs and films the sideways scenes with their weather, for a
/// look at the real screen. It never fails. Pictures go to /tmp/tour on the Mac, and a loop in the
/// workflow films the simulator between `<name>.start` and `<name>.stop`.
final class WeatherLookTests: TapTestCase {
    private let folder = URL(fileURLWithPath: "/tmp/tour")
    private var began = Date()

    func testBerserker() { play("berserker") }
    func testKing() { play("masters") }
    func testLionheart() { play("lionheart") }
    func testHunter() { play("hunter") }
    func testCub() { play("cub") }
    func testApprentice() { play("apprentice") }

    func testBerserkerMate() { mate("berserker") }
    func testKingMate() { mate("masters") }
    func testLionheartMate() { mate("lionheart") }
    func testHunterMate() { mate("hunter") }
    func testCubMate() { mate("cub") }
    func testApprenticeMate() { mate("apprentice") }

    /// A quiet stretch, then you take the knight on d5, then the rival answers.
    private func play(_ rival: String) {
        open(rival, [])
        shot("\(rival)-calm-1", full: true)
        start(rival)
        wait(6)
        shot("\(rival)-calm-2")
        wait(1)
        move("c4", "d5")
        say("\(rival) took")
        for i in 1...4 { shot("\(rival)-took-\(i)", full: i == 2) }
        wait(9)
        shot("\(rival)-after")
        stop(rival)
    }

    /// The scholar's mate: a pawn falls, and with it the game.
    private func mate(_ rival: String) {
        open(rival, ["-showcaseMoves", "e2e4-e7e5-d1h5-b8c6-f1c4-g8f6"])
        start("\(rival)-mate")
        wait(2)
        move("h5", "f7")
        say("\(rival) mated")
        for i in 1...3 { shot("\(rival)-mate-\(i)", full: i == 2) }
        wait(3)
        shot("\(rival)-mate-4")
        wait(7)
        shot("\(rival)-mate-5", full: true)
        stop("\(rival)-mate")
    }

    private func open(_ rival: String, _ more: [String]) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCUIDevice.shared.orientation = .portrait
        launch(["-showcase", "game", "-showcase3D", "YES", "-showcaseRival", rival, "-showcaseClock", "none"] + more)
        _ = square("e1").firstMatch.waitForExistence(timeout: 40)
        wait(1)
        XCUIDevice.shared.orientation = .landscapeLeft
        wait(4)
        note("\(rival) \(app.frame)")
    }

    private func move(_ from: String, _ to: String) {
        let spots = [from, to].map { square($0).firstMatch.frame }
        for spot in spots {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: spot.midX, dy: spot.midY)).tap()
        }
    }

    private func square(_ name: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ","))
    }

    private func wait(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    private func say(_ words: String) {
        print("TAPNOTE \(String(format: "%.2f", Date().timeIntervalSince(began))) \(words)")
    }

    private func start(_ name: String) {
        try? Data().write(to: folder.appendingPathComponent("\(name).start"))
        wait(3)
        began = Date()
    }

    private func stop(_ name: String) {
        try? Data().write(to: folder.appendingPathComponent("\(name).stop"))
        let filmed = folder.appendingPathComponent("\(name).filmed").path
        for _ in 0..<60 where !FileManager.default.fileExists(atPath: filmed) { wait(0.5) }
        say("\(name) filmed: \(FileManager.default.fileExists(atPath: filmed))")
    }

    private func shot(_ name: String, full: Bool = false) {
        let image = XCUIScreen.main.screenshot().image
        say("shot \(name) \(image.size) \(image.scale) \(image.imageOrientation.rawValue)")
        let share: CGFloat = full ? 1 : 0.5
        let size = CGSize(width: image.size.width * image.scale * share, height: image.size.height * image.scale * share)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        try? small.jpegData(compressionQuality: full ? 0.85 : 0.75)?.write(to: folder.appendingPathComponent("\(name).jpg"))
    }
}
