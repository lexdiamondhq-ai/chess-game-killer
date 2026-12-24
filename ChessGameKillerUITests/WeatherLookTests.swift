import UIKit
import XCTest

/// TEMPORARY, never merged: photographs and films the sideways scenes with their weather, for a
/// look at the real screen. It never fails. Pictures go to /tmp/tour on the Mac, and a loop in the
/// workflow films the simulator between `<name>.start` and `<name>.stop`.
final class WeatherLookTests: TapTestCase {
    private let folder = URL(fileURLWithPath: "/tmp/tour")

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

    func testBerserkerLost() { lost("berserker") }
    func testKingLost() { lost("masters") }
    func testHunterLost() { lost("hunter") }

    func testBerserkerHelp() { help("berserker") }
    func testHunterHelp() { help("hunter") }
    func testCubHelp() { help("cub") }
    func testApprenticeHelp() { help("apprentice") }
    func testLionheartHelp() { help("lionheart") }
    func testKingHelp() { help("masters") }

    /// Hints on, the knight on d5 taken, the move taken back at once, then Flat.
    private func help(_ rival: String) {
        open(rival, ["-hintsHidden", "NO"])
        turn()
        let taken = spots("c4", "d5")
        guard rival != "masters" else {
            shot("\(rival)-help-none", full: true)
            say("King: \(app.buttons["Undo"].exists) \(app.buttons["Hints"].exists)")
            return
        }
        let hints = spots("Hints"), undo = spots("Undo"), flat = spots("Flat"), three = spots("3D")
        if reached("Hints").value as? String == "On" { tap(hints) }
        start("\(rival)-help")
        wait(3)
        tap(hints)
        say("\(rival) hints")
        wait(4)
        shot("\(rival)-help-hint", full: true)
        tap(taken)
        say("\(rival) took")
        wait(1.5)
        tap(undo)
        say("\(rival) undo")
        wait(4)
        shot("\(rival)-help-undone", full: true)
        tap(taken)
        say("\(rival) took again")
        wait(9)
        shot("\(rival)-help-answered")
        stop("\(rival)-help")
        tap(flat)
        wait(3)
        shot("\(rival)-help-flat", full: true)
        tap(three)
        tap(hints)
        wait(2)
    }

    /// A quiet stretch, then you take the knight on d5, then the rival answers.
    private func play(_ rival: String) {
        open(rival, [])
        turn()
        let spots = spots("c4", "d5")
        start(rival)
        wait(8)
        shot("\(rival)-calm", full: true)
        tap(spots)
        say("\(rival) took")
        for i in 1...3 { shot("\(rival)-took-\(i)") }
        wait(12)
        shot("\(rival)-after", full: true)
        stop(rival)
    }

    /// The scholar's mate: a pawn falls, and with it the game.
    private func mate(_ rival: String) {
        open(rival, ["-showcaseMoves", "e2e4-e7e5-d1h5-b8c6-f1c4-g8f6"])
        turn()
        let spots = spots("h5", "f7")
        start("\(rival)-mate")
        wait(2)
        tap(spots)
        say("\(rival) mated")
        shot("\(rival)-mate-1")
        wait(5)
        shot("\(rival)-mate-2")
        wait(5)
        shot("\(rival)-mate-3", full: true)
        wait(7)
        shot("\(rival)-mate-4")
        stop("\(rival)-mate")
    }

    /// The fool's mate, already played: the phone is turned after the game, and the rival has won.
    private func lost(_ rival: String) {
        open(rival, ["-showcaseMoves", "f2f3-e7e5-g2g4-d8h4"])
        start("\(rival)-lost")
        turn()
        say("\(rival) turned")
        shot("\(rival)-lost-1")
        wait(6)
        shot("\(rival)-lost-2", full: true)
        wait(6)
        shot("\(rival)-lost-3")
        stop("\(rival)-lost")
    }

    private func open(_ rival: String, _ more: [String]) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCUIDevice.shared.orientation = .portrait
        launch(["-showcase", "game", "-showcase3D", "YES", "-showcaseRival", rival, "-showcaseClock", "none"] + more)
        _ = square("e1").firstMatch.waitForExistence(timeout: 40)
        wait(1)
        say("\(rival) open")
    }

    private func turn() {
        XCUIDevice.shared.orientation = .landscapeLeft
        wait(4)
    }

    /// Looked up before the filming starts: it takes this Mac a minute.
    private func spots(_ names: String...) -> [CGPoint] {
        let frames = names.map { $0.count == 2 && $0 != "3D" ? square($0).firstMatch.frame : reached($0).frame }
        say("spots \(frames)")
        return frames.map { CGPoint(x: $0.midX, y: $0.midY) }
    }

    private func tap(_ spots: [CGPoint]) {
        for spot in spots {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: spot.x, dy: spot.y)).tap()
        }
    }

    private func square(_ name: String) -> XCUIElementQuery {
        guard name != "Hints" else {
            // A switch, not a plain button; and the upright game's own lies under the scene.
            let all = app.descendants(matching: .any).matching(
                NSPredicate(format: "label == 'Hints' AND elementType != %lu", XCUIElement.ElementType.staticText.rawValue))
            for i in 0..<all.count { say("hints \(i) type \(all.element(boundBy: i).elementType.rawValue) \(all.element(boundBy: i).frame) \(all.element(boundBy: i).isHittable) \(all.element(boundBy: i).value ?? "-")") }
            return all
        }
        return app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ","))
    }

    /// The one of these that a finger reaches: the upright game lies under the scene.
    private func reached(_ name: String) -> XCUIElement {
        let all = square(name)
        return all.allElementsBoundByIndex.first { $0.isHittable } ?? all.firstMatch
    }

    private func wait(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    /// With the day's seconds, as the app's own notes have them (FilmProbe).
    private func say(_ words: String) {
        print("TAPNOTE \(String(format: "%.2f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 86400))) \(words)")
    }

    private func start(_ name: String) {
        try? Data().write(to: folder.appendingPathComponent("\(name).start"))
        let log = folder.appendingPathComponent("\(name).log")
        for _ in 0..<60 where !((try? String(contentsOf: log, encoding: .utf8)) ?? "").contains("started") { wait(0.25) }
        say("\(name) filming")
    }

    private func stop(_ name: String) {
        try? Data().write(to: folder.appendingPathComponent("\(name).stop"))
        let filmed = folder.appendingPathComponent("\(name).filmed").path
        for _ in 0..<80 where !FileManager.default.fileExists(atPath: filmed) { wait(0.5) }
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
