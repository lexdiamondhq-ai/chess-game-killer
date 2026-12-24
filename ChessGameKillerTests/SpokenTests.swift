import ChessKit
import SwiftUI
import XCTest
@testable import ChessGameKiller

/// What VoiceOver is told in the training rooms, where the other side's moves play by themselves.
@MainActor
final class SpokenTests: XCTestCase {
    private struct Line: Equatable {
        let words: String
        /// Said at once and to its end; the rest wait their turn.
        let atOnce: Bool
    }

    private var heard: [Line] = []
    private var window: UIWindow?

    override func setUp() async throws {
        heard = []
        Spoken.heard = { [weak self] words, atOnce in self?.heard.append(Line(words: words, atOnce: atOnce)) }
    }

    override func tearDown() async throws {
        Spoken.heard = nil
        window?.isHidden = true
        window = nil
    }

    func testAReplyIsSaidAndTheLearnersOwnMoveIsNot() async throws {
        let game = GameModel()
        try show(TrainerBoard(game: game, theme: .named(.gilded), side: 320, onPromote: { _ in }))
        XCTAssertTrue(game.playEngineMove("e2e4"))
        try await settle()
        XCTAssertEqual(heard, [], "the learner knows their own move")
        XCTAssertTrue(game.playEngineMove("d7d5"))
        try await settle()
        XCTAssertTrue(game.playEngineMove("e4d5"))
        try await settle()
        XCTAssertTrue(game.playEngineMove("d8d5"))
        try await settle()
        XCTAssertEqual(heard, [Line(words: "Black: Pawn to d5", atOnce: false),
                               Line(words: "Black: Queen takes the pawn on d5", atOnce: false)],
                       "after the coach's words, which come before the move")
    }

    /// "Show me", a third miss: the learner's side plays by itself too.
    func testAShownAnswerIsSaidOnBothSides() async throws {
        let game = GameModel()
        try show(TrainerBoard(game: game, theme: .named(.gilded), side: 320, onPromote: { _ in }, saysBothSides: true))
        XCTAssertTrue(game.playEngineMove("e2e4"))
        try await settle()
        XCTAssertEqual(heard.map(\.words), ["White: Pawn to e4"])
    }

    func testAMissedDrillShowsItsAnswer() async throws {
        let json = """
        {"id": "t-1", "skill": "back-rank", "type": "move", "rating": 500, "fen": "6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1", "solution": ["a1a8"], "mate": 1}
        """
        let drill = try JSONDecoder().decode(Drill.self, from: Data(json.utf8))
        let runner = try XCTUnwrap(DrillRunner(item: SessionItem(content: .drill(drill), role: .focus), library: nil,
                                               engine: nil, playsSounds: false))
        runner.begin()
        for _ in 0..<40 where runner.phase != .solving { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertFalse(runner.showsAnswer)
        runner.reveal()
        XCTAssertTrue(runner.showsAnswer)
    }

    func testAWatchedGameSaysBothSidesAndALessonSaysNone() async throws {
        let watched = GameModel()
        try show(TrainerBoard(game: watched, theme: .named(.gilded), side: 320))
        XCTAssertTrue(watched.playEngineMove("e2e4"))
        try await settle()
        XCTAssertTrue(watched.playEngineMove("e7e5"))
        try await settle()
        XCTAssertEqual(heard.map(\.words), ["White: Pawn to e4", "Black: Pawn to e5"])

        heard = []
        let lesson = GameModel()
        try show(TrainerBoard(game: lesson, theme: .named(.gilded), side: 320, saysReplies: false))
        XCTAssertTrue(lesson.playEngineMove("e2e4"))
        try await settle()
        XCTAssertEqual(heard, [], "Leo tells the moves of a lesson")
    }

    func testTheCoachsLineWaitsItsTurn() async throws {
        try show(RoomMessage(text: "Good. Keep going.", tone: .success, theme: .named(.gilded)))
        try await settle()
        XCTAssertEqual(heard, [Line(words: "Good. Keep going.", atOnce: false)])
    }

    private func show(_ view: some View) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        self.window?.isHidden = true
        self.window = window
    }

    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(400))
    }
}
