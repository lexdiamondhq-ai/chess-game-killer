import XCTest

/// TEMP-TUNE: the live card under several light settings, for choosing them. Goes before the pull request.
final class DNATuneTapTests: TapTestCase {
    private func look(_ name: String, _ arguments: [String], tone: String = "middle", burst: Bool = false) {
        launch(Self.premium + ["-homeTone", tone] + arguments)
        expectTouchable(buttons("Learn"), "The app did not open on Home")
        let card = buttons("home.chessDNA").firstMatch
        _ = park(card, { $0.maxY }, at: app.frame.height * 0.86, slack: 30)
        if burst {
            for shot in 0..<8 { shoot("\(name)-\(shot)", of: card) }
        }
        Thread.sleep(forTimeInterval: 4)
        shoot(name, of: card)
        if burst { shoot("\(name)-screen") }
    }

    private static let sample = ["-showcaseDNA", "YES"]
    private static let still = ["-showcaseDNA", "YES", "-dnaStill", "YES"]

    func testBase() {
        look("a-middle", Self.sample, burst: true)
        look("a-light", Self.still + ["-showcaseFull", "YES"], tone: "light")
        look("a-dark", Self.still, tone: "dark")
    }

    func testNew() {
        look("a-new", [], burst: true)
        look("b-env15", Self.still + ["-dnaTune", "1.5,730,760,143,1,1"])
        look("b-env30", Self.still + ["-dnaTune", "3.0,730,760,143,1,1"])
    }

    func testLights() {
        look("b-base", Self.still)
        look("c-low", Self.still + ["-dnaTune", "2.2,365,380,72,1,1"])
        look("c-high", Self.still + ["-dnaTune", "2.2,1095,1140,215,1,1"])
        look("c-notone", Self.still + ["-dnaTune", "2.2,730,760,143,1,0"])
    }
}
