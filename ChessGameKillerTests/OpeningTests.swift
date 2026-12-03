import AVFoundation
import XCTest
import UIKit
@testable import ChessGameKiller

/// The opening as the app starts: Eclipse, a ring of gold light behind the gilded knight
/// (Alex's pick, 2026-12-03).
final class OpeningTests: XCTestCase {
    /// The film is in the app and long enough for the title and the dissolve.
    func testTheFilmIsInTheApp() async throws {
        let url = try XCTUnwrap(GildedKnightOpening.url, "opening-knight.mp4 is missing from the app")
        let seconds = try await AVURLAsset(url: url).load(.duration).seconds
        typealias Beat = GildedKnightOpening.Beat
        XCTAssertGreaterThanOrEqual(seconds, Beat.dissolves + Beat.dissolveLength - 0.05)
    }

    /// The film carries its soft tone.
    func testTheFilmHasItsSound() async throws {
        let url = try XCTUnwrap(GildedKnightOpening.url)
        let tracks = try await AVURLAsset(url: url).loadTracks(withMediaType: .audio)
        XCTAssertFalse(tracks.isEmpty, "opening-knight.mp4 has lost its sound")
    }

    /// The title's two faces are in the app.
    func testTheTitleFontsAreInTheApp() {
        XCTAssertNotNil(UIFont(name: GildedKnightOpening.titleFont, size: 20))
        XCTAssertNotNil(UIFont(name: GildedKnightOpening.titleItalicFont, size: 20))
    }

    /// The title rises before the dissolve, and the whole opening stays short.
    func testTheBeats() {
        typealias Beat = GildedKnightOpening.Beat
        XCTAssertLessThan(Beat.titleRises + Beat.titleLength, Beat.dissolves)
        XCTAssertLessThanOrEqual(Beat.dissolves + Beat.dissolveLength, 4)
    }
}
