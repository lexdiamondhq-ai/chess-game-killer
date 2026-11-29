import XCTest

/// A beaten rival asks to give up, and the person chooses: take the win, or play on and give
/// mate (Alex picked "Rivals with souls", 2026-11-28).
///
/// `-showcaseYield YES` makes the Cub ask once two of the person's turns have been looked at,
/// whatever the position, so no lost game has to be staged. The unit tests check what each
/// answer does to the match; this checks what only the real app can show: his question comes
/// up over the board with both answers on it, Accept the win ends the game as his resignation,
/// and Play on puts the board back under a finger with the game still going.
final class RivalYieldTapTests: TapTestCase {
    /// His question, over the board.
    private var question: XCUIElement { app.alerts.firstMatch }

    /// Anything that says the Cub resigned, whatever case the summary sets it in.
    private var resigned: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", "The Cub resigns")).firstMatch
    }

    /// Puts a finger on the middle of a square of the board, as soon as it is on the screen.
    private func touch(_ square: String, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let element = buttons(startingWith: square).firstMatch
        guard element.waitForExistence(timeout: Self.patience) else {
            fail("\(name) is not on the screen", file: file, line: line)
            return
        }
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// The moves under the board, as VoiceOver reads them.
    private func moves(_ pattern: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES %@", pattern)).firstMatch
    }

    /// Opens a game against the Cub after 1. e4 e5, and plays until he asks.
    ///
    /// The tap tests share one simulator, and a win saved on it is there for every test after
    /// this one: the Cub stood beaten in the Trophy Hall, and its shelf's test failed. So the
    /// game comes with the sample player and a new army, both kept in memory (`-showcaseDNA`,
    /// `-showcaseArmy`): the win that is taken here is never saved.
    ///
    /// He asks after the second of the person's turns the engine has looked at. The first look
    /// starts as the app opens; when the first move is made before it is done, that look is
    /// dropped, and a second move gives him his second turn. Both knight moves are always
    /// there to play: nothing of his reaches f3 or c3, or gives check, in one move or two.
    private func playUntilHeAsks(file: StaticString = #filePath, line: UInt = #line) {
        launch(["-showcase", "game", "-showcase3D", "NO", "-showcaseRival", "cub", "-showcaseClock", "none",
                "-showcaseDNA", "YES", "-showcaseArmy", "fresh",
                "-showcaseMoves", "e2e4-e7e5", "-showcaseYield", "YES"])
        touch("g1,", "The knight on g1", file: file, line: line)
        touch("f3", "The square f3", file: file, line: line)
        // The engine's first search on CI's simulator can be slow, so his reply gets longer
        // than a screen does.
        if !moves("Moves: e4 e5 Nf3 \\S+.*").waitForExistence(timeout: Self.patience * 3) {
            fail("The Cub never answered the knight's move", file: file, line: line)
            return
        }
        if question.waitForExistence(timeout: Self.patience) { return }
        note("No question after one move: a second one")
        touch("b1,", "The knight on b1", file: file, line: line)
        touch("c3", "The square c3", file: file, line: line)
        if !question.waitForExistence(timeout: Self.patience * 4) {
            fail("The Cub never asked to give up", file: file, line: line)
        }
    }

    func testTheWinIsTakenWhenHeAsks() {
        playUntilHeAsks()
        note("He asks to give up")
        let accept = question.buttons["Accept the win"]
        expect(accept, "His question has no button that takes the win")
        expect(question.buttons["Play on"], "His question has no button that plays on")
        accept.tap()
        // The game ends as his resignation, and the summary opens by itself.
        expect(resigned, "Accept the win did not end the game as the Cub's resignation")
        note("After Accept the win")
        if question.exists { fail("His question is still up after it was answered") }
    }

    func testPlayingOnGivesTheBoardBack() {
        playUntilHeAsks()
        let playOn = question.buttons["Play on"]
        expect(playOn, "His question has no button that plays on")
        playOn.tap()
        if !leaves(question) { fail("His question stayed up after Play on") }
        // The game goes on: the board's own buttons are under a finger again.
        expectTouchable(buttons("Flip"), "Play on did not give the board back")
        note("After Play on")
        // He does not ask twice, and nothing says he resigned.
        Thread.sleep(forTimeInterval: 5)
        if question.exists { fail("He asked again after being told to play on") }
        if resigned.exists { fail("The game ended although the answer was to play on") }
    }
}
