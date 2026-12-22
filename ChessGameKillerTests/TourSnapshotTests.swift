import ChessKit
import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// The screens no other test pictures, at iPhone size, so the whole app can be looked over in
/// one run: Settings from top to foot, the rivals' hall, the You panel on the board home, a
/// lesson, Puzzles and Puzzle Rush, an opening line, Guess the Move, Today's Move before it is
/// solved, a game in Rewind on the default look and the coach's deep review of it, Your games
/// and How it works.
/// Saved to SNAPSHOT_DIR as tour-*.png, in the tone the run asked for (see SnapshotTone).
@MainActor
final class TourSnapshotTests: XCTestCase {
    private let theme = BoardTheme.named(.gilded)
    /// Leo stays quiet while the lesson is pictured.
    private static let keys = ["coachVoiceMuted", PieceSet.storageKey, "boardTheme", BoardTilt.storageKey]
    private var saved: [Any?] = []

    override func setUp() async throws {
        try await super.setUp()
        let defaults = UserDefaults.standard
        saved = Self.keys.map { defaults.object(forKey: $0) }
        defaults.set(true, forKey: "coachVoiceMuted")
    }

    override func tearDown() async throws {
        let defaults = UserDefaults.standard
        for (key, value) in zip(Self.keys, saved) {
            if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
        }
        try await super.tearDown()
    }

    /// A game against a friend on the Writing Desk (Alex's pick L2 "Seals and Gold", 2026-12-03):
    /// the friend on the marble above the board with the gold quill on their move, and below it the
    /// leather desk with the letter, you, the Tilted / Flat switch, the moves with Last move and the
    /// four keys; then a new letter from the friend under a red wax seal, the seal broken open with
    /// the quick answers, the same desk with the board flat, and the chat panel.
    func testAFriendGame() throws {
        var state = FriendGameState.sample(moves: ["d2d4", "d7d5", "e2e4"], clock: nil, white: "Alex", black: "Chris")
        state.knowsChat = true
        state.chat = [FriendGameState.ChatLine(seat: .black, text: "Good luck!", at: state.now - 60_000),
                      FriendGameState.ChatLine(seat: .white, text: "You too. Be gentle", at: state.now - 50_000)]
        let api = FakeChallengeAPI()
        api.games[state.code] = state
        let game = OnlineGame(record: .sample(state, seat: .white), api: api, sounds: nil, initial: state)
        let center = ChallengeCenter(api: api, store: ChallengeStore(), sounds: nil)
        let view = ZStack {
            TrainingBackdrop(theme: theme)
            ChallengeGameView(game: game, theme: theme)
        }
        .tint(theme.challengeAccent)
        .screenScheme(theme)
        .environment(center)
        let window = try show(view, wait: 4)
        try save(window, "tour-friend-game-1")
        // Chris writes: the words pop over Chris's line and the Chat coin gets its dot.
        var theirs = state
        theirs.now += 2_000
        theirs.updatedAt = theirs.now
        theirs.chat.append(FriendGameState.ChatLine(seat: .black, text: "Ooh, a gambit?", at: theirs.now))
        game.apply(theirs)
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        XCTAssertEqual(game.bubbles[.black]?.text, "Ooh, a gambit?")
        XCTAssertEqual(game.unreadChat, 1)
        try save(window, "tour-friend-game-2-sealed-letter")
        // A tap on the seal opens the letter: the words and three quick answers.
        game.markChatRead()
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        XCTAssertEqual(game.unreadChat, 0)
        try save(window, "tour-friend-game-3-open-letter")
        // The same desk with the board seen from straight above.
        UserDefaults.standard.set(BoardTilt.flat.rawValue, forKey: BoardTilt.storageKey)
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        try save(window, "tour-friend-game-4-flat")
        window.isHidden = true

        // The panel the coin opens.
        let panel = try show(FriendChatSheet(game: game, theme: theme).screenScheme(theme), wait: 2)
        try save(panel, "tour-friend-game-5-chat-panel")
        panel.isHidden = true
    }

    /// The friend game as it stands, timed (10+0) and with no clock, Tilted and Flat, to hold
    /// beside a mockup. Twenty moves in, White (you) to move.
    func testAFriendGameTimedAndNoClock() throws {
        let moves = ["e2e4", "e7e5", "g1f3", "b8c6", "d2d4", "e5d4", "f3d4", "g8f6", "b1c3", "f8b4",
                     "d4c6", "b7c6", "f1d3", "d7d5", "e4d5", "c6d5", "e1g1", "e8g8", "c1g5", "c7c6"]
        for (name, clock) in [("timed", FriendClock(initial: 600, increment: 0)), ("noclock", nil)] as [(String, FriendClock?)] {
            UserDefaults.standard.set(BoardTilt.tilted.rawValue, forKey: BoardTilt.storageKey)
            var state = FriendGameState.sample(moves: moves, clock: clock, white: "Alex", black: "Sam")
            state.knowsChat = true
            let api = FakeChallengeAPI()
            api.games[state.code] = state
            let game = OnlineGame(record: .sample(state, seat: .white), api: api, sounds: nil, initial: state)
            let center = ChallengeCenter(api: api, store: ChallengeStore(), sounds: nil)
            let view = ZStack {
                TrainingBackdrop(theme: theme)
                ChallengeGameView(game: game, theme: theme)
            }
            .tint(theme.challengeAccent)
            .screenScheme(theme)
            .environment(center)
            let window = try show(view, wait: 4)
            try save(window, "tour-friend-mockup-\(name)-tilted")
            UserDefaults.standard.set(BoardTilt.flat.rawValue, forKey: BoardTilt.storageKey)
            RunLoop.main.run(until: Date().addingTimeInterval(2))
            try save(window, "tour-friend-mockup-\(name)-flat")
            window.isHidden = true
        }
        UserDefaults.standard.set(BoardTilt.tilted.rawValue, forKey: BoardTilt.storageKey)
    }

    /// A player whose look is flat only (Classic) still gets the 3D walnut board and the 3D | 2D
    /// switch in a friend game, as on Alex's phone, 2026-12-05.
    func testAFriendGameOnAFlatOnlyLookStillPlaysIn3D() throws {
        let classic = BoardTheme.named(.classic)
        XCTAssertNil(classic.sculptedLook)
        XCTAssertEqual(ChallengeGameView.board(for: classic).id, .gilded)
        XCTAssertEqual(ChallengeGameView.board(for: .named(.portoro)).id, .portoro)
        UserDefaults.standard.set(BoardTilt.tilted.rawValue, forKey: BoardTilt.storageKey)
        var state = FriendGameState.sample(moves: ["e2e4", "e7e5", "f2f4", "d7d5"], clock: nil, white: "Alex", black: "Player")
        state.knowsChat = true
        let api = FakeChallengeAPI()
        api.games[state.code] = state
        let game = OnlineGame(record: .sample(state, seat: .white), api: api, sounds: nil, initial: state)
        let center = ChallengeCenter(api: api, store: ChallengeStore(), sounds: nil)
        let view = ZStack {
            TrainingBackdrop(theme: classic)
            ChallengeGameView(game: game, theme: classic)
        }
        .tint(classic.challengeAccent)
        .screenScheme(classic)
        .environment(center)
        let window = try show(view, wait: 4)
        try save(window, "tour-friend-mockup-classic-look")
        window.isHidden = true
    }

    /// The promotion picker as the Gold Card (Alex's pick A, 2026-12-09): the board blurred and
    /// dimmed behind a dark card with a gold rim, each choice on its own ivory coin with its name
    /// under it, for Black and for White, flat from above (the cut-outs) and standing.
    func testThePromotionPickerGoldCard() throws {
        let defaults = UserDefaults.standard
        let draft = PositionDraft(fen: "8/8/8/1R2pk2/4p3/4p2P/5pK1/3r4 b - - 0 1") ?? .standard
        for (tilt, label) in [(BoardTilt.flat, "flat"), (BoardTilt.tilted, "tilted")] {
            defaults.set(tilt.rawValue, forKey: BoardTilt.storageKey)
            for color in [Piece.Color.black, .white] {
                let view = ZStack {
                    TrainingBackdrop(theme: theme)
                    PositionBoard(draft: draft, theme: theme)
                        .frame(width: 390, height: 390)
                        .overlay {
                            PromotionPicker(color: color, theme: theme, squareSize: 390 / 8, cancel: {}, choose: { _ in })
                        }
                }
                let window = try show(view, wait: 1.5)
                try save(window, "tour-promotion-\(label)-\(color == .black ? "black" : "white")")
                window.isHidden = true
            }
        }
    }

    func testSettingsFromTopToFoot() throws {
        let window = try show(SettingsSheet(), wait: 3)
        try save(window, "tour-settings-1")
        for step in 1...5 {
            scroll(window, to: CGFloat(step) * 640)
            try save(window, "tour-settings-\(step + 1)")
        }
        window.isHidden = true
    }

    /// Pieces sits under Light or dark and above the boards, and the preview at the top follows
    /// a pick as it is made: first the pieces, then the board under them, then a board that plays flat.
    func testTheSettingsPreviewFollowsThePiecesAndTheBoard() throws {
        let defaults = UserDefaults.standard
        defaults.set(PieceSet.stone.rawValue, forKey: PieceSet.storageKey)
        defaults.set(BoardTheme.ID.gilded.rawValue, forKey: "boardTheme")
        let window = try show(SettingsSheet(), wait: 3)
        scroll(window, to: 150)
        try save(window, "settings-pieces-1-stone")
        defaults.set(PieceSet.porcelain.rawValue, forKey: PieceSet.storageKey)
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        try save(window, "settings-pieces-2-porcelain")
        defaults.set(BoardTheme.ID.midnight.rawValue, forKey: "boardTheme")
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        try save(window, "settings-pieces-3-porcelain-on-midnight")
        defaults.set(BoardTheme.ID.classic.rawValue, forKey: "boardTheme")
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        try save(window, "settings-pieces-4-flat-board")
        window.isHidden = true
    }

    /// The preview at the top of Settings is a close-up strip as wide as the card (Alex picked
    /// C, 2026-12-12): the near rows of the board, Tilted and Flat, on two boards.
    func testTheSettingsPreviewStrip() throws {
        let defaults = UserDefaults.standard
        defaults.set(PieceSet.stone.rawValue, forKey: PieceSet.storageKey)
        for (board, view) in [(BoardTheme.ID.noir, BoardTilt.flat), (.noir, .tilted), (.gilded, .tilted), (.classic, .flat)] {
            defaults.set(board.rawValue, forKey: "boardTheme")
            defaults.set(view.rawValue, forKey: BoardTilt.storageKey)
            let window = try show(SettingsSheet(), wait: 3)
            try save(window, "settings-pieces-strip-\(board.rawValue)-\(view.rawValue)")
            window.isHidden = true
        }
        defaults.set(BoardTheme.ID.gilded.rawValue, forKey: "boardTheme")
        defaults.set(BoardTilt.tilted.rawValue, forKey: BoardTilt.storageKey)
    }

    /// The game-over card as a scoreboard (Alex's pick A, 2026-11-24): the score carved between
    /// the two sides, the numbers on one gold line, one gold Rematch and quiet words under it.
    func testTheGameOverScoreboard() throws {
        let match = MatchController(engine: nil, sounds: nil)
        match.startTapping()
        XCTAssertTrue(match.playOwnMove("e2e4"))
        match.resign()
        XCTAssertTrue(match.isOver)
        let view = VStack {
            Spacer()
            CoachOrb(match: match, theme: theme, isExpanded: .constant(true),
                     newGame: nil, home: {}, showGames: {})
                .padding(.horizontal, 12)
        }
        .background(Color(red: 0.12, green: 0.09, blue: 0.06))
        let window = try show(view, wait: 2)
        try save(window, "tour-game-over-scoreboard")
        window.isHidden = true
    }

    func testTheRivalsHall() throws {
        let window = try show(RivalsHall(begin: { _ in }, close: {}), wait: 3)
        try save(window, "tour-rivals-hall")
        window.isHidden = true
    }

    /// A rival's film over the hall once it has ended: its last frame, its words and Face, and
    /// I to V under them.
    func testTheRivalsHallFilmEnded() throws {
        let window = try show(RivalsHall(ended: .club, begin: { _ in }, close: {}), wait: 3)
        try save(window, "tour-rivals-hall-ended")
        window.isHidden = true
    }

    /// What Play on a rival opens: its film, then the same words and Face as the hall's ending.
    func testARivalsWelcome() throws {
        let window = try show(RivalWelcome(film: .of(.beginner), begin: {}, back: {}), wait: 3)
        try save(window, "tour-rival-welcome")
        window.isHidden = true
    }

    func testTheYouPanelOnTheBoardHome() throws {
        let window = try show(HomeSample.home(showsYou: true), wait: 3)
        try save(window, "tour-home-you")
        window.isHidden = true
    }

    func testALesson() throws {
        let sample = TrainSample(settled: true)
        let lesson = try XCTUnwrap(TrainingLibrary.shared?.lessons.first)
        let window = try show(LessonScreen(lesson: lesson, theme: theme).environment(sample.training), wait: 3)
        try save(window, "tour-lesson")
        window.isHidden = true
    }

    func testPuzzlesAndPuzzleRush() throws {
        let sample = TrainSample(settled: true)
        let shots: [(PuzzlesView.Mode, String)] = [(.rated, "tour-puzzles-rated"), (.rush, "tour-puzzles-rush")]
        for (mode, name) in shots {
            let view = PuzzlesView(theme: theme, startMode: mode)
                .environment(sample.puzzles)
                .environment(sample.training)
            let window = try show(view, wait: 5)
            try save(window, name)
            window.isHidden = true
        }
    }

    func testAnOpeningLine() throws {
        let sample = TrainSample(settled: true)
        let line = try XCTUnwrap(GrandmasterContent.shared.openings.first { $0.name == "Italian Game" })
        let view = NavigationStack { OpeningLineView(line: line, theme: theme) }
            .tint(theme.trainingAccent)
            .screenScheme(theme)
            .environment(sample.repertoire)
            .environment(sample.training)
        let window = try show(view, wait: 4)
        try save(window, "tour-opening-line")
        window.isHidden = true
    }

    func testGuessTheMove() throws {
        let sample = TrainSample(settled: true)
        let game = try XCTUnwrap(GrandmasterContent.shared.games.first)
        let view = GuessTheMoveView(game: game, theme: theme)
            .screenScheme(theme)
            .environment(sample.training)
        let window = try show(view, wait: 4)
        try save(window, "tour-guess-the-move")
        window.isHidden = true
    }

    func testTodaysMoveBeforeSolving() throws {
        var record = DailyRecord()
        record.streak = Streak(current: 6, best: 9, lastDay: Trainer.dayString(.now.addingTimeInterval(-86_400)))
        record.seeded = true
        let view = DailyMoveView(theme: theme, morePuzzles: {}, stats: nil)
            .environment(DailyStore(state: record))
            .environment(PuzzleStore())
            .environment(TrainingStore(library: TrainingLibrary.shared))
        let window = try show(view, wait: 3)
        try save(window, "tour-daily-move")
        window.isHidden = true
    }

    func testRewindAndYourGames() throws {
        let vault = GameVault()
        vault.record(RewindSample.game(date: .now.addingTimeInterval(-86_400)))
        var won = RewindSample.game()
        won.result = .win
        vault.record(won)
        let game = try show(RewindView(game: won, theme: theme, engine: nil).environment(vault), wait: 3)
        try save(game, "tour-rewind")
        game.isHidden = true
        // The longest explanation there is, all of it in view, and a moment already rewritten.
        let long = try show(RewindView(game: won, theme: theme, startAt: 14, engine: nil).environment(vault), wait: 3)
        try save(long, "tour-rewind-long")
        long.isHidden = true
        var mended = won
        mended.rewritten = [11]
        let rewritten = try show(RewindView(game: mended, theme: theme, startAt: 10, engine: nil).environment(vault), wait: 3)
        try save(rewritten, "tour-rewind-rewritten")
        rewritten.isHidden = true
        let games = try show(RewindGamesView(theme: theme).environment(vault), wait: 2.5)
        try save(games, "tour-your-games")
        games.isHidden = true
    }

    /// The coach's deep review inside Rewind: waiting for it, then at a mistake, the board on the
    /// position before the move with the better one drawn.
    func testTheDeepReview() throws {
        let vault = GameVault()
        let game = RewindSample.game()
        vault.record(game)
        let waiting = try show(
            RewindView(game: game, theme: theme, engine: nil, reviews: DeepReviewTestTransport([.hang]),
                       reviewStore: DeepReviewSample.store(), reviewVoice: DeepReviewTestSpeaker(holds: true),
                       opensReview: true).environment(vault),
            wait: 2.5)
        try save(waiting, "tour-deep-review-waiting")
        waiting.isHidden = true

        // The voice holds on the first part, so the picture is of that part: the mistake.
        let review = DeepReview(coach: "leo", parts: Array(DeepReviewSample.review.parts.dropFirst(2)))
        let reading = try show(
            RewindView(game: game, theme: theme, engine: nil,
                       reviews: DeepReviewTestTransport([.event(.review(review)), .event(.done)]),
                       reviewStore: DeepReviewSample.store(), reviewVoice: DeepReviewTestSpeaker(holds: true),
                       opensReview: true).environment(vault),
            wait: 3)
        try save(reading, "tour-deep-review")
        reading.isHidden = true
    }

    func testHowItWorks() throws {
        let window = try show(NavigationStack { GuideView(theme: theme) {} }.screenScheme(theme), wait: 2.5)
        try save(window, "tour-guide-1")
        scroll(window, to: 700)
        try save(window, "tour-guide-2")
        window.isHidden = true
    }

    // MARK: Drawing

    /// Tapping the coach's "Blunder" verdict: the board before the move, the better move's arrow,
    /// and the piece glided there, see-through (Alex, 2026-11-24).
    func testTheMissedMoveAfterTappingTheVerdict() throws {
        let review = MoveReview(
            id: 1, grade: .blunder, played: "Bc4", best: "Rxe6", evaluation: nil,
            fenBefore: "r1bqk1nr/1p2b2p/2p1npp1/p5B1/P3R3/2NB4/1PP1QPPP/R5K1 w kq - 0 16",
            playedUCI: "d3c4", bestUCI: "e4e6"
        )
        let missed = try XCTUnwrap(MissedMove(review))
        XCTAssertEqual(missed.from, Square("e4"))
        XCTAssertEqual(missed.to, Square("e6"))
        XCTAssertEqual(missed.after[Square("e6")]?.piece(at: Square("e6")).kind, .rook)
        XCTAssertNil(missed.after[Square("e4")])
        let view = ZStack {
            Color.black.ignoresSafeArea()
            MissedMoveBoard(missed: missed, theme: theme, flipped: false, in3D: false, framing: .standing, close: {})
                .padding(.horizontal, 0)
                .padding(.bottom, 60)
        }
        let window = try show(view, wait: 2.6)
        try save(window, "tour-missed-move")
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

    private func scroll(_ window: UIWindow, to offset: CGFloat) {
        guard let scroll = Self.scrollViews(in: window).max(by: { $0.contentSize.height < $1.contentSize.height }) else { return }
        let top = -scroll.adjustedContentInset.top
        let bottom = max(top, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
        scroll.setContentOffset(CGPoint(x: 0, y: min(top + offset, bottom)), animated: false)
        RunLoop.main.run(until: Date().addingTimeInterval(1))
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

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap { scrollViews(in: $0) }
    }
}
