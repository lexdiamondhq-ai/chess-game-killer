import XCTest

/// Films each victory scene in the real app (the scene after a rival falls for the first time).
///
/// By hand only: run the workflow "iOS build and tests" with `only` naming the films wanted, like
/// "VictorySceneFilmTests/testTheCubFalls". Everywhere else these tests are skipped.
///
/// The scene runs four times slower than life on the test Mac (`-victoryPace 0.25`), so every picture
/// is drawn; `scripts/broadcast/puppet/film.sh` records the simulator's screen and runs the film four
/// times faster afterwards, upright and with every second kept (`<name>.upright`). The recording has
/// no sound: her voice and the music are laid under it afterwards, from the scene's black start.
final class VictorySceneFilmTests: TapTestCase {
    private static let pace = 0.25
    private let folder = ProcessInfo.processInfo.environment["FILMS"]

    override func setUpWithError() throws {
        try super.setUpWithError()
        guard folder != nil else { throw XCTSkip("Filmed by hand only: run the workflow with this test's name") }
        executionTimeAllowance = 900
    }

    func testTheApprenticeFalls() { film("600s", seconds: 28.3) }
    func testTheCubFalls() { film("1000s", seconds: 31.2) }
    func testTheHunterFalls() { film("1200s", seconds: 29.0) }
    func testTheBerserkerFalls() { film("1600s", seconds: 30.4) }
    func testLionheartFalls() { film("2000s", seconds: 35.0) }
    func testTheAshenKingFalls() { film("masters", seconds: 24.6) }

    /// `seconds`: how long she speaks in it.
    private func film(_ slug: String, seconds: Double) {
        guard let folder else { return }
        let name = "victory-\(slug)-\(Int(Date().timeIntervalSince1970))"
        _ = FileManager.default.createFile(atPath: "\(folder)/\(name).upright", contents: Data())
        addTeardownBlock { [self] in _ = camera(name, "cut", hears: "done", within: 180) }
        guard camera(name, "roll", hears: "rolling", within: 90) else { return fail("The recording never started") }
        launch(["-showcaseOpen", "victory-\(slug)", "-victoryPace", "\(Self.pace)"])
        guard see("The victory scene did not open", { $0.last("Skip the scene") != nil }) != nil else { return }
        print("TAPNOTE film \(name): the scene is up, \(stamp())")
        // Its black start, her voice, the hold on the name, and a little over.
        let scene = 1.2 + seconds + 3.4 + 1.0
        Thread.sleep(forTimeInterval: 1.5 + scene / Self.pace)
        print("TAPNOTE film \(name): the end, \(stamp())")
    }

    /// Leaves word for whoever records the screen, and waits for the answer.
    private func camera(_ name: String, _ word: String, hears answer: String, within patience: TimeInterval) -> Bool {
        guard let folder else { return false }
        _ = FileManager.default.createFile(atPath: "\(folder)/\(name).\(word)", contents: Data("\(Self.pace)\n".utf8))
        let deadline = Date().addingTimeInterval(patience)
        while Date() < deadline {
            if FileManager.default.fileExists(atPath: "\(folder)/\(name).\(answer)") {
                print("TAPNOTE film \(name): \(answer), \(stamp())")
                return true
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        print("TAPNOTE film \(name): no answer to \(word), \(stamp())")
        return false
    }

    private func stamp() -> String { String(format: "%.2f", Date().timeIntervalSince1970) }
}
