import AVFoundation
import XCTest
@testable import ChessGameKiller

/// The Gilded Knight, the opening as the app starts (Alex's pick, 2026-11-30).
final class OpeningTests: XCTestCase {
    /// The film is in the app and long enough for the title and the dissolve.
    func testTheFilmIsInTheApp() async throws {
        let url = try XCTUnwrap(GildedKnightOpening.url, "opening-knight.mp4 is missing from the app")
        let seconds = try await AVURLAsset(url: url).load(.duration).seconds
        typealias Beat = GildedKnightOpening.Beat
        XCTAssertGreaterThanOrEqual(seconds, Beat.dissolves + Beat.dissolveLength - 0.05)
    }

    /// The title rises before the dissolve, and the whole opening stays short.
    func testTheBeats() {
        typealias Beat = GildedKnightOpening.Beat
        XCTAssertLessThan(Beat.titleRises + Beat.titleLength, Beat.dissolves)
        XCTAssertLessThanOrEqual(Beat.dissolves + Beat.dissolveLength, 3)
    }
}
