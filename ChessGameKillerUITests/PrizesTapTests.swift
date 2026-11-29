import XCTest

/// A finished game hands its prizes over on the summary, one at a time, and a piece that has
/// just earned its name can be renamed right on its row (Alex's pick, 2026-11-28).
///
/// The app opens on a game against the Cub one move from mate (`-showcaseMoves`), with the
/// showcase's saved games and an army that has fought no game (`-showcaseArmy fresh`), so the
/// prizes are the same every time: the rating, the queen as Piece of the Match, her new name,
/// and the Cub's coin. The unit tests check which prizes a game gives; this checks what only the
/// real app can show: the board takes the mating move from two taps, the summary opens by
/// itself, each prize arrives, the row's pencil opens Rename, a typed name lands on the row,
/// and the part of the summary that stands over the board still takes a touch.
final class PrizesTapTests: TapTestCase {
    /// Anything whose label starts with these words, whatever kind of element SwiftUI made it.
    private func anything(startingWith words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
    }

    /// Puts a finger on the middle of the first match, as soon as it is on the screen. What
    /// happens next says whether the touch landed: a square of the board, and the handle of a
    /// summary that stands over the board, are touched where they are drawn.
    private func touch(_ matches: XCUIElementQuery, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let element = matches.firstMatch
        guard element.waitForExistence(timeout: Self.patience) else {
            fail("\(name) is not on the screen", file: file, line: line)
            return
        }
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    func testAPieceIsRenamedOnTheRowThatNamedIt() {
        launch(["-showcase", "game", "-showcase3D", "NO", "-showcaseRival", "cub", "-showcaseClock", "none",
                "-showcaseDNA", "YES", "-showcaseArmy", "fresh",
                "-showcaseMoves", "e2e4-e7e5-d1h5-b8c6-f1c4-g8f6"])
        // 4. Qxf7#: the queen, then the pawn in front of the king's bishop.
        touch(buttons(startingWith: "h5,"), "The queen on h5")
        touch(buttons(startingWith: "f7,"), "The pawn on f7")

        // The king goes over, the summary opens by itself, and the prizes come one at a time.
        // The queen's name is the third of the four.
        let row = buttons(containing: "earned a name")
        expectTouchable(row, "The summary never handed over the queen's new name")
        note("The prizes")
        expect(anything(startingWith: "Rating "), "The rating's card is not among the prizes")
        expect(anything(startingWith: "Trophy Hall."), "The Cub's coin never arrived")

        // The pencil on the row opens Rename, with the name she was given in it.
        tap(row, "The row that named the queen", scrolls: false)
        let alert = app.alerts.firstMatch
        expect(alert, "Tapping the row did not ask for a new name")
        let field = alert.textFields.firstMatch
        expect(field, "Rename has nowhere to type a name")
        field.tap()
        // Typed after the name already there, wherever the cursor stands.
        field.typeText("Zed")
        note("Rename, with a name typed")
        alert.buttons["Save"].tap()

        // The row says the new name, and so does the Piece of the Match above it.
        let renamed = app.buttons.matching(NSPredicate(format: "label CONTAINS 'earned a name' AND label CONTAINS 'Zed'"))
        expectTouchable(renamed, "Saving the new name did not change the row")
        note("After the rename")

        // With four prizes the summary stands over the foot of the board, its handle at the
        // very top: a touch up there still belongs to the summary, and folds it away.
        touch(buttons("Close the coach"), "The summary's handle")
        expectTouchable(buttons("Flip"), "A touch on the handle, over the board, did not fold the summary away")
        note("The summary folded away")
    }
}
