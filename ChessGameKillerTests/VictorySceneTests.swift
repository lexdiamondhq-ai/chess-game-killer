import XCTest
@testable import ChessGameKiller

/// The scenes after a rival falls for the first time (Alex, 2027-01-01): one for every rival,
/// each told by Beatrice in 20 to 35 seconds, the last one the throne. Checked here without
/// playing them: the words, their timing against her recordings, and when a scene is earned.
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
        XCTAssertEqual(Set(VictoryStory.all.map(\.weather)).count, VictoryStory.all.count,
                       "Each road looks and sounds different")
        for story in VictoryStory.all.dropLast() {
            XCTAssertEqual(story.next?.place, story.beaten.place + 1, "The road leads to the next rival")
        }
        XCTAssertNil(VictoryStory.after(.grandmaster).next, "After the King there is only the throne")
        XCTAssertEqual(VictoryStory.after(.expert).next, .grandmaster, "The Lionheart's road is the crescendo up to the King")
    }

    func testHerLinesFollowHerRecordingInOrder() {
        for story in VictoryStory.all {
            let name = story.voiceName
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
            XCTAssertLessThan(story.crackAt, story.revealAt, "\(name): the coin breaks before the next one shows")
            XCTAssertLessThanOrEqual(story.revealAt, story.nameAt, name)
            XCTAssertLessThan(story.nameAt, story.voiceLength, name)
            XCTAssertEqual(story.beats, story.beats.sorted(), name)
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

    func testHerVoiceAndTheMusicShipWithTheApp() {
        for story in VictoryStory.all {
            XCTAssertNotNil(story.voiceURL, "\(story.voiceName).mp3 is in the app")
            let music = story.next ?? .grandmaster
            XCTAssertNotNil(RivalFilm.of(music).themeURL, "The music under it")
        }
        for level in MatchController.Level.allCases.dropFirst() {
            XCTAssertNotNil(VictoryArt.figure(of: level), "\(level.rival.name) can stand in the smoke")
        }
    }

    func testOnlyTheFirstWinOverARivalEarnsItsSceneAndOnlyOnce() throws {
        let store = try defaults()
        let first = game(.win, .casual, day: 1)
        XCTAssertEqual(VictoryScenes.earned(by: first, among: [first], remembered: [], defaults: store), .casual)
        XCTAssertNil(VictoryScenes.earned(by: game(.loss, .casual), among: [], remembered: [], defaults: store), "A loss earns nothing")
        let again = game(.win, .casual, day: 2)
        XCTAssertNil(VictoryScenes.earned(by: again, among: [first, again], remembered: [], defaults: store),
                     "The second win over him does not")
        VictoryScenes.mark(.casual, defaults: store)
        XCTAssertTrue(VictoryScenes.seen(.casual, defaults: store))
        XCTAssertFalse(VictoryScenes.seen(.club, defaults: store))
        XCTAssertNil(VictoryScenes.earned(by: first, among: [first], remembered: [], defaults: store), "Once played, never again by itself")
    }

    func testTapTestsCanSkipThem() throws {
        let store = try defaults()
        store.set(true, forKey: "victoryScenesSeen")
        let win = game(.win, .novice)
        XCTAssertNil(VictoryScenes.earned(by: win, among: [win], remembered: [], defaults: store))
    }

    func testTheSceneFadesInAndOut() {
        let story = VictoryStory.after(.club)
        XCTAssertEqual(VictoryPainter.curtain(at: 0, length: story.length), 1)
        XCTAssertEqual(VictoryPainter.curtain(at: 10, length: story.length), 0)
        XCTAssertEqual(VictoryPainter.curtain(at: story.length, length: story.length), 1, accuracy: 0.001)
    }
}
