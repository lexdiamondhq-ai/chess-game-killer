import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// The road to the throne (tap your Rating on Home) and the sky that keeps time over Home
/// (Alex picked A and D, 2026-11-29).
@MainActor
final class ThroneRoadTests: XCTestCase {
    override func tearDown() async throws {
        UserDefaults.standard.removeObject(forKey: "skyHour")
        UserDefaults.standard.removeObject(forKey: HomeSky.key)
        UserDefaults.standard.removeObject(forKey: HomeToneMode.key)
        try await super.tearDown()
    }

    // MARK: The road

    func testANewPlayerStandsBeforeTheApprentice() {
        let road = ThroneRoad(ladder: RivalLadder(beatenNames: []))
        XCTAssertEqual(road.gates.map(\.film.level), Array(MatchController.Level.allCases.reversed()), "The road reads from the top")
        XCTAssertEqual(road.next, .novice)
        XCTAssertFalse(road.won)
        XCTAssertEqual(road.gates.last?.state, .next)
        XCTAssertEqual(road.gates[4].state, .open, "the Cub stays open beside him")
        XCTAssertEqual(road.gates.first?.state, .locked("Beat the Lionheart"), "Only a win opens the Ashen King")
        XCTAssertEqual(road.gates[3].state, .locked("Beat the Cub or reach 1200"))
        XCTAssertEqual(road.callout.title, "The Apprentice waits.")
        XCTAssertEqual(road.callout.detail, "Your first step. The Cub is next.")
        XCTAssertEqual(road.buttonTitle, "Face him")
    }

    func testBeatenRivalsFallBehindYou() {
        let road = ThroneRoad(ladder: RivalLadder(beatenNames: ["the cub", "the hunter"]))
        let states = Dictionary(uniqueKeysWithValues: road.gates.map { ($0.film.level, $0.state) })
        XCTAssertEqual(states[.beginner], .beaten)
        XCTAssertEqual(states[.casual], .beaten)
        XCTAssertEqual(states[.club], .next)
        XCTAssertEqual(road.next, .club)
        XCTAssertEqual(road.gates.first { $0.film.level == .club }?.status, "Your next gate")
    }

    func testTheKingSaysTheThroneIsNext() {
        let names: Set<String> = ["the cub", "the hunter", "the berserker", "the lionheart"]
        let road = ThroneRoad(ladder: RivalLadder(beatenNames: names))
        XCTAssertEqual(road.next, .grandmaster)
        XCTAssertEqual(road.callout.detail, "Beat him and the throne is yours.")
    }

    func testEveryRivalBeatenWinsTheThrone() {
        let names: Set<String> = ["the cub", "the hunter", "the berserker", "the lionheart", "the ashen king"]
        let road = ThroneRoad(ladder: RivalLadder(beatenNames: names))
        XCTAssertTrue(road.won)
        XCTAssertEqual(road.next, .grandmaster)
        XCTAssertEqual(road.callout.title, "The throne is yours.")
        XCTAssertEqual(road.buttonTitle, "Face the king")
        // The Apprentice came after the climb was long under way: the throne never waits on him.
        XCTAssertTrue(road.gates.filter { $0.film.level != .novice }.allSatisfy { $0.state == .beaten })
    }

    func testPremiumOpensTheRoadButTheNextGateStaysTheFirstUnbeaten() {
        let road = ThroneRoad(ladder: RivalLadder(beatenNames: ["the cub"], allOpen: true))
        let states = Dictionary(uniqueKeysWithValues: road.gates.map { ($0.film.level, $0.state) })
        XCTAssertEqual(states[.casual], .next)
        XCTAssertEqual(states[.grandmaster], .open)
    }

    // MARK: The sky

    func testTheSkyRestsAtEachTimeOfDay() {
        XCTAssertEqual(HomeSky.at(2), .night)
        XCTAssertEqual(HomeSky.at(23), .night)
        XCTAssertEqual(HomeSky.at(7), .dawn)
        XCTAssertEqual(HomeSky.at(12), .noon)
        XCTAssertEqual(HomeSky.at(19), .evening, "Dusk keeps the light Home always wore")
        XCTAssertEqual(HomeSky.at(0), HomeSky.at(24))
    }

    func testTheSkySlidesBetweenRests() {
        let between = HomeSky.at(6)
        XCTAssertNotEqual(between, .night)
        XCTAssertNotEqual(between, .dawn)
        XCTAssertGreaterThan(between.stars, 0)
        XCTAssertLessThan(between.stars, 1)
        XCTAssertEqual(HomeSky.at(21).stars, 0.5, accuracy: 0.01)
    }

    /// On the ivory and stone pages the sky is pale light at every hour: the night room's deep
    /// tones dulled the cream to a grey band there (crisp and color check, 2026-12-13).
    func testTheDaySkyIsPaleLightAtEveryHour() {
        for hour in stride(from: 0.0, through: 24.0, by: 1.5) {
            let sky = HomeSky.at(hour)
            for hex in [sky.dayLeftHex, sky.dayRightHex] {
                let red = Double((hex >> 16) & 0xFF)
                let green = Double((hex >> 8) & 0xFF)
                let blue = Double(hex & 0xFF)
                let brightness: Double = (red * 299 + green * 587 + blue * 114) / 1000
                XCTAssertGreaterThan(brightness, 170, "The day sky at \(hour) is too deep for a cream page")
            }
        }
        // The night room keeps the tones it always had.
        XCTAssertEqual(HomeSky.evening.leftHex, 0x4A3C2A)
        XCTAssertEqual(HomeSky.night.rightHex, 0x2B243B)
    }

    func testAPictureCanSetTheHour() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "ThroneRoadSky"))
        defaults.removePersistentDomain(forName: "ThroneRoadSky")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 13, minute: 30)))
        XCTAssertEqual(HomeSky.hour(of: date, calendar: calendar, defaults: defaults), 13.5)
        defaults.set(23.0, forKey: "skyHour")
        XCTAssertEqual(HomeSky.hour(of: date, calendar: calendar, defaults: defaults), 23)
    }

    // MARK: Living gates

    /// Your record against a rival counts only finished games against him that you played here.
    func testTheRecordCountsFinishedGamesAgainstHim() {
        let games = Self.games([(.casual, .win), (.casual, .win), (.casual, .loss), (.casual, .draw),
                                (.casual, .unfinished), (.club, .loss)])
        XCTAssertEqual(RivalRecord.of(.casual, in: games), RivalRecord(won: 2, lost: 1, drawn: 1))
        XCTAssertEqual(RivalRecord.of(.casual, in: games)?.words, "You 2 · Him 1 · Drawn 1")
        XCTAssertEqual(RivalRecord.of(.club, in: games)?.words, "You 0 · Him 1")
        XCTAssertNil(RivalRecord.of(.grandmaster, in: games))
    }

    /// The climb runs from 600 to the throne's 2500 and never leaves the bar.
    func testTheClimbBarStaysOnTheBar() {
        XCTAssertEqual(ThroneRoadView.climbShare(500), 0)
        XCTAssertEqual(ThroneRoadView.climbShare(600), 0)
        XCTAssertEqual(ThroneRoadView.climbShare(1_550), 0.5, accuracy: 0.001)
        XCTAssertEqual(ThroneRoadView.climbShare(2_500), 1)
        XCTAssertEqual(ThroneRoadView.climbShare(3_000), 1)
    }

    static func games(_ plan: [(MatchController.Level, SavedGame.Result)]) -> [SavedGame] {
        plan.map { level, result in
            let base = RewindSample.game(date: .now)
            return SavedGame(id: UUID(), date: .now, opponent: level.rival.name, level: level.rawValue,
                             playerIsWhite: true, result: result, accuracy: 80,
                             positions: base.positions, moves: base.moves, moments: base.moments)
        }
    }

    // MARK: Pictures

    /// The road for a player who has beaten the Cub and the Hunter, and for one who took the throne.
    func testPictureTheRoad() throws {
        let shots: [(String, Set<String>)] = [
            ("zz-road-1-climbing", ["the cub", "the hunter"]),
            ("zz-road-2-new", []),
            ("zz-road-3-throne", ["the cub", "the hunter", "the berserker", "the lionheart", "the ashen king"]),
        ]
        for (name, beaten) in shots {
            let view = ThroneRoadView(road: ThroneRoad(ladder: RivalLadder(beatenNames: beaten)), rating: 1_336,
                                      games: Self.games([(.beginner, .win), (.beginner, .win), (.casual, .win),
                                                         (.casual, .loss), (.club, .loss), (.club, .loss)]),
                                      marks: { level in level == .beginner ? [.beat, .alone] : level == .casual ? [.beat] : [] },
                                      still: HomeRivalWeatherPainter.restTime,
                                      face: { _ in }, close: {})
            try snapshot(name, view, wait: 2)
        }
    }

    /// Home at dawn, noon, dusk and night, dark and light.
    func testPictureTheSkyThroughTheDay() throws {
        for mode in [HomeToneMode.dark, .light] {
            UserDefaults.standard.set(mode.rawValue, forKey: HomeToneMode.key)
            for (hour, name) in [(7.0, "1-dawn"), (12.0, "2-noon"), (19.0, "3-dusk"), (23.0, "4-night")] {
                UserDefaults.standard.set(hour, forKey: "skyHour")
                try snapshot("zz-sky-\(mode.rawValue)-\(name)", HomeSample.home(), wait: 3)
            }
        }
    }

    private func snapshot(_ name: String, _ view: some View, wait: TimeInterval) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        window.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let data = image.pngData() {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        window.isHidden = true
    }
}
