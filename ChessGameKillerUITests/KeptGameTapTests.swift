import XCTest

/// A rival game the app was closed on is there when the app opens again, and it goes on (Alex,
/// 2026-11-28: stepping away is not a loss, only leaving like a resignation is).
///
/// `-showcaseKept YES` opens the app the way it opens after being closed five plies into a game
/// against the first rival, with the rival to move. The unit tests check what is written down
/// and read back; this checks what only the real app can show: Home offers the game, Resume
/// opens it with its moves, and the rival, who waited out of sight, plays once the board is seen.
final class KeptGameTapTests: TapTestCase {
    /// The moves under the board, as VoiceOver reads them.
    private func moves(_ pattern: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES %@", pattern)).firstMatch
    }

    func testAGameLeftComesBackAndGoesOn() {
        launch(["-showcaseKept", "YES"])
        expectTouchable(buttons("Learn"), "The app did not open on Home")
        // Home offers the game that was left, not a new one.
        tap(buttons(startingWith: "Resume your game against"), "Resume on Home")
        // It is on its board with every move it had...
        expect(moves("Moves: e4 e5 Nf3 Nc6 Bc4.*"), "Resume did not open the game with its five moves")
        // ...and it goes on: the rival, whose turn it was, makes its move. (It waited while the
        // Home was up, so a sixth move also says the board really came into sight.) The engine's
        // first search on CI's simulator can be slow, so this one gets longer than a screen does.
        if !moves("Moves: e4 e5 Nf3 Nc6 Bc4 .+").waitForExistence(timeout: Self.patience * 3) {
            fail("The rival never made its move in the game that came back")
        }
    }
}
