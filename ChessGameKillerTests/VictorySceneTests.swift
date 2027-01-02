import XCTest
@testable import ChessGameKiller

/// The scenes after a rival falls for the first time (Alex, 2027-01-01): one for every rival,
/// each a short film told by Beatrice in 20 to 35 seconds, the last one the throne. Checked here
/// without playing them: the films are in the app, her words, and when a scene is earned.
@MainActor
final class VictorySceneTests: XCTestCase {

    private func game(_ result: SavedGame.Result, _ level: MatchController.Level, day: Int = 0) -> SavedGame {
        SavedGame(id: UUID(), date: Date(timeIntervalSince1970: 1_800_000_000 + Double(day) * 86_400),
                  opponent: level.rival.name, level: level.rawValue,
                  playerIsWhite: true, result: result, accuracy: 80, positions: ["start", "end"],
                  moves: ["e4"], moments: [], source: nil)
    }

    private func defaults() throws -> UserDefaults {
        try XCTUnwrap(UserDefaults(suiteName: "victory-scenes-\(UUID())"))
    }

    func testEveryRivalHasItsOwnSceneAndTheKingsEndsTheRoad() {
        XCTAssertEqual(VictoryStory.all.map(\.beaten), MatchController.Level.allCases)
        XCTAssertEqual(Set(VictoryStory.all.map(\.filmName)).count, VictoryStory.all.count, "One film each")
        for story in VictoryStory.all.dropLast() {
            XCTAssertEqual(story.next?.place, story.beaten.place + 1, "The road leads to the next rival")
        }
        XCTAssertNil(VictoryStory.after(.grandmaster).next, "After the King there is only the throne")
        XCTAssertEqual(VictoryStory.after(.expert).next, .grandmaster, "The Lionheart's road is the crescendo up to the King")
    }

    func testHerLinesFollowHerRecordingInOrder() {
        for story in VictoryStory.all {
            let name = story.filmName
            XCTAssertGreaterThanOrEqual(story.voiceLength, 20, "\(name): twenty to thirty-odd seconds of story")
            XCTAssertLessThanOrEqual(story.voiceLength, 36, name)
            XCTAssertFalse(story.lines.isEmpty, name)
            var last = -1.0
            for line in story.lines {
                XCTAssertGreaterThanOrEqual(line.start, last, "\(name): \(line.text)")
                XCTAssertLessThan(line.start, line.end, "\(name): \(line.text)")
                XCTAssertLessThanOrEqual(line.end, story.voiceLength + 0.1, "\(name): \(line.text)")
                XCTAssertFalse(line.text.contains("\u{2014}"), "No long dashes on screen")
                last = line.end
            }
            XCTAssertGreaterThan(story.length, story.voiceLength + 3, "\(name): it holds on the name a moment")
        }
    }

    func testTheRightLineShowsAtTheRightTime() throws {
        let cub = VictoryStory.after(.beginner)
        XCTAssertNil(cub.line(at: -1), "Nothing before she speaks")
        XCTAssertEqual(cub.line(at: 1)?.text, "The Cub fought with everything he had.")
        XCTAssertEqual(cub.line(at: 27)?.text, "The Hunter does not chase.")
        XCTAssertNil(cub.line(at: 40), "Nothing after she ends")
        XCTAssertTrue(try XCTUnwrap(VictoryStory.after(.grandmaster).lines.last).text.contains("Beauty of Chess"))
    }

    /// Each film is a real movie, cut from six shots, with her voice, the music and her words in it.
    func testTheFilmsShipWithTheApp() throws {
        for story in VictoryStory.all {
            let url = try XCTUnwrap(story.filmURL, "\(story.filmName).mp4 is in the app")
            let size = try XCTUnwrap(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize)
            XCTAssertGreaterThan(size, 1_000_000, "\(story.filmName): a whole film")
            XCTAssertLessThan(size, 8_000_000, "\(story.filmName): small enough for the phone")
        }
    }

    /// Alex, 2027-01-02: "Every win, plus Next rival".
    func testEveryWinOverARivalEarnsItsScene() throws {
        let store = try defaults()
        let first = game(.win, .casual, day: 1)
        XCTAssertEqual(VictoryScenes.earned(by: first, among: [first], remembered: [], defaults: store), .casual)
        XCTAssertNil(VictoryScenes.earned(by: game(.loss, .casual), among: [], remembered: [], defaults: store), "A loss earns nothing")
        XCTAssertNil(VictoryScenes.earned(by: game(.draw, .casual), among: [], remembered: [], defaults: store), "Nor a draw")
        let again = game(.win, .casual, day: 2)
        VictoryScenes.mark(.casual, defaults: store)
        XCTAssertEqual(VictoryScenes.earned(by: again, among: [first, again], remembered: ["the hunter"], defaults: store), .casual,
                       "The second win over him plays it again")
        XCTAssertTrue(VictoryScenes.seen(.casual, defaults: store), "Seen once, it waits in the Trophy Hall")
        XCTAssertFalse(VictoryScenes.seen(.club, defaults: store))
    }

    func testTapTestsCanSkipThem() throws {
        let store = try defaults()
        store.set(true, forKey: "victoryScenesSeen")
        let win = game(.win, .novice)
        XCTAssertNil(VictoryScenes.earned(by: win, among: [win], remembered: [], defaults: store))
    }
}
