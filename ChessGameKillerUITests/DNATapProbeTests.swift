import UIKit
import XCTest

/// TEMP: how often a tap on Home's Chess DNA card opens its page, with the knight turning, held
/// still, and gone, and on the words beside him.
final class DNATapProbeTests: TapTestCase {
    func testMoving() { taps("moving") }
    func testHeld() { taps("held", ["-dnaHeld", "YES"]) }
    func testGone() { taps("gone", ["-dnaGone", "YES"]) }
    func testWords() { taps("words", at: CGVector(dx: 0.25, dy: 0.2)) }

    private func taps(_ name: String, _ extra: [String] = [], at spot: CGVector = CGVector(dx: 0.75, dy: 0.35)) {
        let start = Date()
        func since(_ date: Date) -> String { String(format: "%.1f", Date().timeIntervalSince(date)) }
        launch(Self.premium + ["-showcaseDNA", "YES", "-dnaTapProbe", name] + extra)
        expectTouchable(buttons("Learn"), "The app did not open on Home")
        let card = buttons("home.chessDNA").firstMatch
        let parked: Bool = park(card, { $0.maxY }, at: app.frame.height * 0.86, slack: 30)
        Thread.sleep(forTimeInterval: 10)
        var lines: [String] = ["parked \(parked) after \(since(start))"]
        for round in 1...12 where Date().timeIntervalSince(start) < 215 {
            // Every other time a picture first, as the real test takes one just before its tap.
            if round % 2 == 1 { _ = picture(of: card, width: 400) }
            let before = Date()
            tap(buttons("home.chessDNA"), "The card", at: spot)
            let took: String = since(before)
            let tapped = Date()
            let opened: Bool = bar("Chess DNA").waitForExistence(timeout: 12)
            lines.append("\(round) \(opened ? "opened" : "NOTHING") (tap \(took), page \(since(tapped)))")
            guard opened else { continue }
            waitTouchable(buttons("Back"), patience: 6)?.tap()
            _ = waitTouchable(buttons("home.chessDNA"), patience: 15)
            Thread.sleep(forTimeInterval: 1.5)
        }
        print("TAPNOTE PROBE \(name): " + lines.joined(separator: " | ") + " | \(since(start)) in all")
    }
}
