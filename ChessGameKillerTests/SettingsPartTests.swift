import XCTest
@testable import ChessGameKiller

/// The jump buttons under Settings' title (Alex's pick A, 2026-12-22), and the mail Write to us opens.
@MainActor
final class SettingsPartTests: XCTestCase {
    func testTheButtonsFollowThePagesOrder() {
        XCTAssertEqual(SettingsPart.allCases.map(\.title), ["Look", "Pieces", "Board", "Coach", "Icon", "Sound", "About"])
    }

    func testTheGoldButtonIsTheLastPartThatCameUp() {
        XCTAssertEqual(SettingsPart.onScreen(reached: [], atEnd: false), .look)
        XCTAssertEqual(SettingsPart.onScreen(reached: [.pieces], atEnd: false), .pieces)
        XCTAssertEqual(SettingsPart.onScreen(reached: [.coach, .pieces, .board], atEnd: false), .coach)
    }

    /// About is too short to come up to the title, so the end of the page is its turn.
    func testTheEndOfThePageIsAbout() {
        XCTAssertEqual(SettingsPart.onScreen(reached: [.pieces, .board, .coach, .icon, .sound], atEnd: true), .about)
    }

    func testWriteToUsNamesTheVersion() throws {
        let mail = try XCTUnwrap(SettingsSheet.mail?.absoluteString)
        XCTAssertTrue(mail.hasPrefix("mailto:beautyofchessapp@gmail.com?subject=Beauty%20of%20Chess%20"), mail)
    }
}
