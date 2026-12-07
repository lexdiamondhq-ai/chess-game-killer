import ChessKit
import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// The Trophy Hall's stone busts (Alex's pick B1, 2026-11-30).
@MainActor
final class TrophyBustTests: XCTestCase {
    private static let keys = ["sculpted3D", RivalBoardsEarned.key]
    private var saved: [Any?] = []

    override func setUp() async throws {
        try await super.setUp()
        saved = Self.keys.map { UserDefaults.standard.object(forKey: $0) }
    }

    override func tearDown() async throws {
        for (key, value) in zip(Self.keys, saved) {
            if let value { UserDefaults.standard.set(value, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
        }
        try await super.tearDown()
    }

    // MARK: The Trophy Hall's busts

    func testEveryRivalHasABust() {
        for level in MatchController.Level.allCases {
            XCTAssertNotNil(UIImage(named: level.rival.bustName), "no bust for \(level.rival.name)")
        }
    }

    func testTheStandIsCarvedWithTheFirstWin() {
        let day = Date(timeIntervalSince1970: 1_764_400_000)
        let entry = TrophyHallRecords.RivalTrophy(level: .club, beaten: true, firstWin: day, firstWinMoves: 34)
        XCTAssertTrue(BustHall.carving(entry).hasPrefix("Beaten "))
        XCTAssertTrue(BustHall.carving(entry).hasSuffix("· 34 moves"))
        XCTAssertEqual(BustHall.carving(.init(level: .club, beaten: false)), "Not beaten yet")
        XCTAssertEqual(BustHall.carving(.init(level: .club, beaten: true)), "Beaten")

        let game = SavedGame(id: UUID(), date: day, opponent: "The Berserker", level: MatchController.Level.club.rawValue,
                             playerIsWhite: true, result: .win, accuracy: 80, positions: [], moves: [], moments: [])
        let records = TrophyHallRecords(games: [game], ladder: RivalLadder(beatenNames: [MatchController.Level.club.rival.name.lowercased()]))
        XCTAssertEqual(records.rivals.first { $0.level == .club }?.firstWin, day)
    }

    /// Every name fits whole on its stand in the carved letters, without shrinking.
    func testEveryNameFitsItsStand() throws {
        let font = try XCTUnwrap(UIFont(name: CastleStyle.titleFont, size: BustHall.nameSize))
        for level in MatchController.Level.allCases {
            let name = level.rival.shortName.uppercased()
            let wide = (name as NSString).size(withAttributes: [.font: font, .kern: 2.2]).width
            XCTAssertLessThanOrEqual(wide, BustHall.standWidth - 24, "\(name) is \(wide) points wide")
        }
    }

    // MARK: Pictures

    /// The Trophy Hall with three rivals beaten: the Berserker's bust in front.
    func testPictureTheBustHall() throws {
        UserDefaults.standard.set([MatchController.Level.beginner, .casual, .club].map { $0.rival.name.lowercased() },
                                  forKey: RivalBoardsEarned.key)
        let day = Date(timeIntervalSince1970: 1_764_400_000)
        let games = [MatchController.Level.beginner, .casual, .club].enumerated().map { index, level in
            SavedGame(id: UUID(), date: day.addingTimeInterval(Double(index) * 86_400), opponent: level.rival.name,
                      level: level.rawValue, playerIsWhite: true, result: .win, accuracy: 80 + index * 4,
                      positions: [], moves: [], moments: [])
        }
        let view = ZStack {
            CastleStyle.stone.ignoresSafeArea()
            TrophyHallView(theme: .named(.gilded))
        }
        .environment(GameVault(games: games))
        let window = try show(view, wait: 2.5)
        try save(window, "zz-busts-1-hall")
        window.isHidden = true
    }

    private func show(_ view: some View, wait: TimeInterval) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        return window
    }

    private func save(_ window: UIWindow, _ name: String) throws {
        window.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let data = image.pngData() {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
