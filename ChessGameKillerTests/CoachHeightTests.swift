import XCTest
@testable import ChessGameKiller

/// How tall the open coach stands on the game screen, by the screen's height.
final class CoachHeightTests: XCTestCase {
    /// An iPhone SE (647 pt of safe height): the coach gives up height so the board keeps about 250 pt.
    func testAShortPhoneKeepsRoomForTheBoard() {
        XCTAssertEqual(ContentView.coachHeight(screen: 647, isOver: false), 249, accuracy: 0.5)
        XCTAssertLessThan(ContentView.coachHeight(screen: 647, isOver: false), 647 * 0.45)
    }

    /// From an iPhone mini up the coach keeps its share, as before.
    func testTallerPhonesAreAsTheyWere() {
        for height: CGFloat in [728, 759, 839, 1100] {
            XCTAssertEqual(ContentView.coachHeight(screen: height, isOver: false), height * 0.45, accuracy: 0.01)
        }
    }

    /// The coach is never taller than its share, and never asked below its floor on a phone held upright.
    func testNeverTallerThanItsShare() {
        for height in stride(from: CGFloat(300), through: 1000, by: 25) {
            XCTAssertLessThanOrEqual(ContentView.coachHeight(screen: height, isOver: false), height * 0.45 + 0.01)
        }
        XCTAssertEqual(ContentView.coachHeight(screen: 560, isOver: false), 200, accuracy: 0.01)
    }

    /// A finished game's summary keeps its own share on every phone.
    func testAFinishedGameIsUnchanged() {
        XCTAssertEqual(ContentView.coachHeight(screen: 647, isOver: true), 647 * 0.53, accuracy: 0.01)
    }
}
