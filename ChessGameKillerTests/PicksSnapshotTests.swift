import ChessKit
import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// TEMPORARY, for the audit: the screens the owner's choices change, drawn before a pick.
@MainActor
final class PicksSnapshotTests: XCTestCase {
    private let theme = BoardTheme.named(.gilded)
    private let defaults = UserDefaults.standard
    private static let small = CGSize(width: 375, height: 667)

    override func setUp() async throws {
        try await super.setUp()
        defaults.set(true, forKey: "coachVoiceMuted")
        defaults.set(BoardTheme.ID.gilded.rawValue, forKey: "boardTheme")
        defaults.set(true, forKey: "auditTrial")
    }

    override func tearDown() async throws {
        Premium.shared.pose(premium: nil)
        defaults.removeObject(forKey: "auditTrial")
        defaults.removeObject(forKey: Premium.activeKey)
        try await super.tearDown()
    }

    func testPremium() throws {
        Premium.shared.pose(premium: false)
        defaults.set(false, forKey: Premium.activeKey)
        try picture(PremiumOfferView(feature: nil), "picks-1-premium")
        try picture(PremiumOfferView(feature: nil), "picks-1-premium-small", size: Self.small)
        defaults.set(false, forKey: "auditTrial")
        try picture(PremiumOfferView(feature: .scan), "picks-1-premium-no-trial")
    }

    func testRules() throws {
        let page = ZStack {
            TrainingBackdrop(theme: theme)
            OnlineRulesView(theme: theme, agree: {}, decline: {})
        }
        .tint(theme.challengeAccent)
        .screenScheme(theme)
        try picture(page, "picks-2-rules")
        try picture(page, "picks-2-rules-small", size: Self.small)
    }

    func testChat() throws {
        var state = FriendGameState.sample(moves: ["d2d4", "d7d5", "e2e4"], clock: nil, white: "Alex", black: "Chris")
        state.knowsChat = true
        state.chat = [FriendGameState.ChatLine(seat: .black, text: "Good luck!", at: state.now - 60_000),
                      FriendGameState.ChatLine(seat: .white, text: "You too. Be gentle", at: state.now - 50_000)]
        let api = FakeChallengeAPI()
        api.games[state.code] = state
        let game = OnlineGame(record: .sample(state, seat: .white), api: api, sounds: nil, initial: state)
        try picture(FriendChatSheet(game: game, theme: theme).screenScheme(theme), "picks-3-chat")
    }

    func testAHelpedWinSaysSo() async throws {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.showBestMoves = true
        match.startTapping()
        for _ in 0..<500 where match.hints.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        let lit = try XCTUnwrap(match.hints.first { $0.rank == 0 })
        tapMove(match, lit.uci)
        match.showBestMoves = false
        for move in ["e7e5", "e2e4", "a7a6", "d1h5", "b8c6", "f1c4", "g8f6", "h5f7"] { tapMove(match, move) }
        XCTAssertEqual(match.winner, .white)
        XCTAssertFalse(match.winBeatsRival)
        let card = VStack {
            Spacer()
            CoachOrb(match: match, theme: theme, isExpanded: .constant(true),
                     newGame: nil, home: {}, showGames: {})
                .padding(.horizontal, 12)
        }
        .background(Color(red: 0.12, green: 0.09, blue: 0.06))
        try picture(card, "picks-4-helped-win")
    }

    func testSettingsReminder() throws {
        try picture(SettingsSheet(), "picks-5-settings")
    }

    private func tapMove(_ match: MatchController, _ move: String) {
        match.tap(Square(String(move.prefix(2))))
        match.tap(Square(String(move.suffix(2))))
    }

    private func picture(_ view: some View, _ name: String, size: CGSize? = nil) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = size.map { CGRect(origin: .zero, size: $0) } ?? scene.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        window.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        let dir = try XCTUnwrap(ProcessInfo.processInfo.environment["SNAPSHOT_DIR"])
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }
}
