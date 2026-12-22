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

    func testBase() {
        look("a-middle", ["-showcaseDNA", "YES"], burst: true)
        look("a-light", ["-showcaseDNA", "YES", "-showcaseFull", "YES"], tone: "light")
        look("a-dark", ["-showcaseDNA", "YES"], tone: "dark", burst: true)
    }

    func testNew() {
        look("a-new", [], burst: true)
        look("b-env15", ["-showcaseDNA", "YES", "-dnaTune", "1.5,730,760,143,1"])
        look("b-env30", ["-showcaseDNA", "YES", "-dnaTune", "3.0,730,760,143,1"])
    }

    func testLights() {
        look("c-low", ["-showcaseDNA", "YES", "-dnaTune", "2.2,480,500,100,1"])
        look("c-high", ["-showcaseDNA", "YES", "-dnaTune", "2.2,1050,1050,220,1"])
        look("c-glow", ["-showcaseDNA", "YES", "-dnaTune", "2.2,730,760,143,0.55"])
    }
}
