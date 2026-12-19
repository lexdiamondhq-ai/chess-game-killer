import ChessKit
import XCTest
@testable import ChessGameKiller

/// A stand-in engine with scripted answers. Unscripted positions get the
/// first legal moves it finds, scored as equal.
actor FakeEngine: ChessEngine {
    private let scripted: [String: [EngineLine]]
    private(set) var analyzed: [String] = []
    /// How many of the next move requests get no answer, like a search the real engine dropped.
    private var missedMoves: Int
    /// An engine that never answers anything.
    private let silent: Bool
    private(set) var moveRequests = 0
    /// The strength asked for with each move request, in order.
    private(set) var moveSearches: [MoveSearch] = []
    /// Every analysis asked for, in order: what the coach's searches cost.
    private(set) var searches: [Search] = []

    /// One request for the rival's move.
    struct MoveSearch: Equatable {
        let skill: Int
        let depth: Int?
        let thinkTimeMs: Int
    }

    /// One analysis.
    struct Search: Equatable {
        let fen: String
        let depth: Int
        let lines: Int
        let maxTimeMs: Int?
    }

    /// The score given to unscripted positions, for the side to move.
    private let score: Int

    init(scripted: [String: [EngineLine]] = [:], missedMoves: Int = 0, silent: Bool = false, score: Int = 0) {
        self.scripted = scripted
        self.score = score
        self.missedMoves = missedMoves
        self.silent = silent
    }

    func analyze(fen: String, depth: Int, lines: Int, maxTimeMs: Int?) async -> [EngineLine] {
        analyzed.append(fen)
        searches.append(Search(fen: fen, depth: depth, lines: lines, maxTimeMs: maxTimeMs))
        if silent { return [] }
        if let lines = scripted[fen] { return lines }
        return Self.legalMoves(fen: fen).prefix(lines).map { EngineLine(moves: [$0], evaluation: .centipawns(score)) }
    }

    func chooseMove(fen: String, skill: Int, depth: Int?, thinkTimeMs: Int) async -> String? {
        moveRequests += 1
        moveSearches.append(MoveSearch(skill: skill, depth: depth, thinkTimeMs: thinkTimeMs))
        if silent { return nil }
        if missedMoves > 0 {
            missedMoves -= 1
            return nil
        }
        if let line = scripted[fen]?.first { return line.firstMove }
        return Self.legalMoves(fen: fen).first
    }

    /// The same move, with the scripted lines for the position as what the search weighed: the
    /// first is its own choice, and a rival's style may play one of the others.
    func chooseMove(fen: String, skill: Int, depth: Int?, thinkTimeMs: Int, lines: Int) async -> EngineChoice? {
        guard let move = await chooseMove(fen: fen, skill: skill, depth: depth, thinkTimeMs: thinkTimeMs) else { return nil }
        return EngineChoice(move: move, lines: Array((scripted[fen] ?? []).prefix(lines)))
    }

    static func legalMoves(fen: String) -> [String] {
        guard let position = Position(fen: fen) else { return [] }
        let board = Board(position: position)
        return position.pieces
            .filter { $0.color == position.sideToMove }
            .sorted { $0.square.rawValue < $1.square.rawValue }
            .flatMap { piece in
                board.legalMoves(forPieceAt: piece.square).map { piece.square.notation + $0.notation }
            }
    }
}

extension MatchController {
    /// A game whose moves the test taps out for both sides: the computer never answers.
    func startTapping(_ setup: Setup = Setup(), from position: Position = .standard) {
        start(setup, from: position)
        game.humanColors = [.white, .black]
    }
}

@MainActor
final class SilentSounds: SoundPlaying {
    private(set) var played: [GameSound] = []
    func play(_ sound: GameSound) { played.append(sound) }
}

/// Keeps each sound with how long after it was asked for it plays.
@MainActor
final class TimedSounds: SoundPlaying {
    private(set) var played: [(sound: GameSound, delay: TimeInterval)] = []
    func play(_ sound: GameSound) { play(sound, after: 0) }
    func play(_ sound: GameSound, after delay: TimeInterval) { played.append((sound, delay)) }
}

@MainActor
final class MatchControllerTests: XCTestCase {

    /// Polls until `condition` holds. The deadline only catches a hang: a passing test returns as
    /// soon as the condition is met, so it is generous for a busy CI simulator.
    private func waitUntil(
        _ what: String,
        timeout: Duration = .seconds(20),
        _ condition: () -> Bool
    ) async {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while !condition() {
            if clock.now > deadline {
                XCTFail("Timed out waiting until \(what)")
                return
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    private func fen(after moves: String...) -> String {
        let game = GameModel()
        for move in moves { XCTAssertTrue(game.playEngineMove(move), "\(move) should be legal") }
        return game.fen
    }

    private func tapMove(_ match: MatchController, _ move: String) {
        match.tap(Square(String(move.prefix(2))))
        match.tap(Square(String(move.suffix(2))))
    }

    func testShowsTwoBestMovesForThePlayer() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.startTapping()
        await waitUntil("hints appear") { match.hints.count == 2 }
        XCTAssertEqual(match.hints.map(\.rank), [0, 1])
        XCTAssertFalse(match.hints[0].san.isEmpty)
    }

    func testTheAshenKingAllowsNoTakebacksOrHints() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.startTapping(.init(opponent: .computer, playerColor: .white, level: .grandmaster))
        tapMove(match, "e2e4")
        tapMove(match, "e7e5")
        await waitUntil("the engine has looked") { match.evaluation != nil }
        XCTAssertFalse(match.canUndo, "the King allows no takebacks")
        match.undo()
        XCTAssertEqual(match.game.plyCount, 2)
        match.showBestMoves = true
        XCTAssertTrue(match.hints.isEmpty, "and no hints")
        XCTAssertFalse(match.hadHelp)
        XCTAssertFalse(MatchController.Level.grandmaster.allowsHelp)
        XCTAssertTrue(MatchController.Level.allCases.filter { $0 != .grandmaster }.allSatisfy(\.allowsHelp))
    }

    func testHidingBestMovesClearsTheHints() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.startTapping()
        await waitUntil("hints appear") { match.hints.count == 2 }
        match.showBestMoves = false
        XCTAssertTrue(match.hints.isEmpty)
        match.showBestMoves = true
        XCTAssertEqual(match.hints.count, 2)
    }

    func testPlayingTheTopMoveIsGradedBest() async {
        let start = GameModel().fen
        let engine = FakeEngine(scripted: [
            start: [
                EngineLine(moves: ["e2e4", "e7e5"], evaluation: .centipawns(30)),
                EngineLine(moves: ["d2d4", "d7d5"], evaluation: .centipawns(25)),
            ],
        ])
        let match = MatchController(engine: engine, sounds: nil)
        match.startTapping()
        await waitUntil("hints appear") { match.hints.count == 2 }

        tapMove(match, "e2e4")
        await waitUntil("the move is reviewed") { match.review != nil }
        XCTAssertEqual(match.review?.grade, .best)
        XCTAssertEqual(match.review?.played, "e4")
        XCTAssertNil(match.review?.best)
    }

    func testABadMoveIsGradedAndTheBetterMoveNamed() async {
        let start = GameModel().fen
        let engine = FakeEngine(scripted: [
            start: [
                EngineLine(moves: ["e2e4"], evaluation: .centipawns(30)),
                EngineLine(moves: ["d2d4"], evaluation: .centipawns(25)),
            ],
            // After 1. a3 the engine likes Black's position a lot (from Black's side).
            fen(after: "a2a3"): [EngineLine(moves: ["e7e5"], evaluation: .centipawns(250))],
        ])
        let match = MatchController(engine: engine, sounds: nil)
        match.startTapping()
        await waitUntil("hints appear") { match.hints.count == 2 }

        tapMove(match, "a2a3")
        await waitUntil("the move is reviewed") { match.review != nil }
        XCTAssertEqual(match.review?.grade, .blunder)
        XCTAssertEqual(match.review?.best, "e4")
        XCTAssertEqual(match.review?.evaluation, .centipawns(-250))
    }

    /// Ten pawns down, a3 hangs the bishop. The coach used to call it Excellent.
    func testHangingAPieceInALostGameIsABlunder() async throws {
        let position = try XCTUnwrap(Position(fen: "r1bqkbnr/ppp2ppp/2n5/2B5/8/8/PPP2PPP/R3K2R w KQkq - 1 10"))
        let start = GameModel(position: position)
        let before = start.fen
        XCTAssertTrue(start.playEngineMove("a2a3"))
        let engine = FakeEngine(scripted: [
            before: [
                EngineLine(moves: ["c5f8", "e8f8", "e1g1", "f8e8"], evaluation: .centipawns(-1009)),
                EngineLine(moves: ["a1d1", "f8c5", "d1d8", "e8d8"], evaluation: .centipawns(-1146)),
            ],
            start.fen: [EngineLine(moves: ["f8c5", "e1g1", "g8f6", "f1e1", "c8e6", "b2b4"], evaluation: .centipawns(1204))],
        ])
        let match = MatchController(engine: engine, sounds: nil)
        match.startTapping(from: position)
        await waitUntil("hints appear") { match.hints.count == 2 }

        tapMove(match, "a2a3")
        await waitUntil("the move is reviewed") { match.review != nil }
        XCTAssertEqual(match.review?.grade, .blunder)
        XCTAssertEqual(match.review?.best, "Bxf8")
    }

    func testComputerRepliesAndPlayerCanMoveAgain() async {
        let sounds = SilentSounds()
        let match = MatchController(engine: FakeEngine(), sounds: sounds)
        match.start(.init(opponent: .computer, playerColor: .white, level: .beginner))
        tapMove(match, "e2e4")
        XCTAssertFalse(match.game.isHumanTurn)

        await waitUntil("the computer replies") { match.game.plyCount == 2 }
        XCTAssertTrue(match.game.isHumanTurn)
        XCTAssertFalse(match.isComputerThinking)
        XCTAssertEqual(sounds.played.filter { $0 == .move }.count, 1, "the person's move knocks")
        XCTAssertEqual(sounds.played.filter { $0 == .rivalMove }.count, 1, "the computer's move is the soft knock")
        await waitUntil("hints appear for the player") { match.hints.count == 2 }
    }

    func testComputerOpensWhenThePlayerTakesBlack() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .black, level: .club))
        XCTAssertTrue(match.isBoardFlipped)
        await waitUntil("the computer opens") { match.game.plyCount == 1 }
        XCTAssertEqual(match.game.sideToMove, .black)
    }

    func testCannotMoveTheComputersPieces() {
        let match = MatchController(engine: nil, sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .black))
        tapMove(match, "e2e4")
        XCTAssertEqual(match.game.plyCount, 0)
    }

    func testUndoAgainstTheComputerTakesBackBothMoves() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .white))
        tapMove(match, "e2e4")
        await waitUntil("the computer replies") { match.game.plyCount == 2 }

        match.undo()
        XCTAssertEqual(match.game.plyCount, 0)
        XCTAssertTrue(match.game.isHumanTurn)
    }

    func testCapturesAreRecordedForTheFall() {
        let match = MatchController(engine: nil, sounds: nil)
        match.startTapping()
        for move in ["e2e4", "d7d5", "e4d5"] { tapMove(match, move) }
        XCTAssertEqual(match.game.captureEvents.count, 1)
        XCTAssertEqual(match.game.captureEvents.first?.piece.kind, .pawn)
        XCTAssertEqual(match.game.captureEvents.first?.piece.square, .d5)
        // It falls away from the pawn that took it.
        XCTAssertEqual(match.game.captureEvents.first?.from, .e4)
        XCTAssertEqual(match.game.lastPlayed?.san, "exd5")
        XCTAssertTrue(match.game.lastPlayed?.isCapture == true)
    }

    func testCaptureAndCheckSounds() {
        let sounds = SilentSounds()
        let match = MatchController(engine: nil, sounds: sounds)
        match.startTapping()
        XCTAssertTrue(sounds.played.isEmpty, "a game starts quietly")
        for move in ["e2e4", "d7d5", "e4d5"] { tapMove(match, move) }
        XCTAssertEqual(sounds.played.last, .capture)
        for move in ["e7e6", "f1b5"] { tapMove(match, move) }
        XCTAssertEqual(sounds.played.last, .check)
    }

    /// The player's move and the rival's reply are the same recordings, so they are remembered
    /// as one voice: the reply is never the very knock just heard, and never cuts it short.
    func testAMoveAndTheRivalsReplyShareOneVoice() {
        XCTAssertEqual(SoundPlayer.voice(of: .move), .rivalMove)
        XCTAssertEqual(SoundPlayer.voice(of: .capture), .rivalCapture)
        for sound in GameSound.allCases where sound != .move && sound != .capture {
            XCTAssertEqual(SoundPlayer.voice(of: sound), sound)
        }
    }

    /// Off the game screen (lessons, rooms, puzzles) a capture that gives check is heard as the
    /// check, as it is in a game: check is the bigger news.
    func testACaptureWithCheckSoundsAsCheckOnALessonsBoard() throws {
        let position = try XCTUnwrap(Position(fen: "4k3/4p3/8/8/8/8/8/4RK2 w - - 0 1"))
        let game = GameModel(position: position)
        XCTAssertTrue(game.playEngineMove("e1e7"))
        XCTAssertTrue(game.lastPlayed?.isCapture == true)
        XCTAssertTrue(game.lastPlayed?.givesCheck == true)
        let sounds = SilentSounds()
        MoveSound.play(in: game, on: sounds)
        XCTAssertEqual(sounds.played, [.check])
    }

    /// A rematch puts no piece on the line: every stake is chosen afresh, on the New Game sheet.
    func testARematchPutsNoPieceOnTheLine() {
        let match = MatchController(engine: nil, sounds: nil)
        var setup = MatchController.Setup()
        setup.stake = .queen
        match.startTapping(setup)
        XCTAssertEqual(match.setup.stake, .queen)
        match.rematch()
        XCTAssertNil(match.setup.stake)
        XCTAssertEqual(match.setup.level, setup.level)
        XCTAssertEqual(match.setup.playerColor, setup.playerColor)
    }

    func testCheckmateIsReviewedAsCheckmate() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.startTapping()
        for move in ["f2f3", "e7e5", "g2g4", "d8h4"] { tapMove(match, move) }
        XCTAssertEqual(match.game.winner, .black)
        await waitUntil("the mate is reviewed") { match.review?.grade == .checkmate }
    }

    func testSavedSetupReadsLastChoices() {
        let defaults = UserDefaults(suiteName: "MatchControllerTests")!
        defaults.removePersistentDomain(forName: "MatchControllerTests")
        XCTAssertEqual(NewGameSheet.savedSetup(defaults).timeControl, .unlimited)
        // A friend game picked before pass-and-play was removed is ignored.
        defaults.set("friend", forKey: "setup.opponent")
        defaults.set("black", forKey: "setup.side")
        defaults.set(MatchController.Level.expert.rawValue, forKey: "setup.level")
        defaults.set("5+0", forKey: "setup.clock")
        // A rival still locked falls back to the first one open and not yet beaten.
        XCTAssertEqual(NewGameSheet.savedSetup(defaults).level, .novice)
        defaults.set(["the berserker"], forKey: RivalBoardsEarned.key)
        let setup = NewGameSheet.savedSetup(defaults)
        XCTAssertEqual(setup.opponent, .computer)
        XCTAssertEqual(setup.playerColor, .black)
        XCTAssertEqual(setup.level, .expert)
        XCTAssertEqual(setup.timeControl, .blitz5)
    }

    func testOnlyTheBestHintWhenTheSecondIsOff() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.showSecondBest = false
        match.startTapping()
        await waitUntil("the hint appears") { match.hints.count == 1 }
        XCTAssertEqual(match.hints.map(\.rank), [0])
        match.showSecondBest = true
        XCTAssertEqual(match.hints.count, 2)
    }

    func testPlayingAHintMakesTheMove() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.startTapping()
        await waitUntil("hints appear") { match.hints.count == 2 }
        let hint = match.hints[0]
        match.play(hint)
        XCTAssertEqual(match.game.plyCount, 1)
        XCTAssertEqual(match.game.moves, [hint.san])
        XCTAssertEqual(match.game.sideToMove, .black)
    }

    func testTheClockStartsWithTheFirstMove() {
        let match = MatchController(engine: nil, sounds: nil)
        match.startTapping(.init(timeControl: .blitz5))
        XCTAssertNil(match.clock?.running, "nobody's time runs before the first move")
        XCTAssertEqual(match.clock?.remaining(for: .white), .seconds(300))

        tapMove(match, "e2e4")
        XCTAssertEqual(match.clock?.running, .black)
        tapMove(match, "e7e5")
        XCTAssertEqual(match.clock?.running, .white)
        match.undo()
        XCTAssertEqual(match.clock?.running, .black)
        match.undo()
        XCTAssertNil(match.clock?.running, "back at the start, the clock waits for the first move again")

        match.startTapping()
        XCTAssertNil(match.clock)
    }

    func testABoardHiddenBeforeTheFirstMoveLeavesTheClockStopped() {
        let match = MatchController(engine: nil, sounds: nil)
        match.startTapping(.init(timeControl: .blitz5))
        match.suspend()
        match.resume()
        XCTAssertNil(match.clock?.running)
        tapMove(match, "e2e4")
        XCTAssertEqual(match.clock?.running, .black)
    }

    func testFlipTurnsTheBoardAround() {
        let match = MatchController(engine: nil, sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .black))
        XCTAssertTrue(match.isBoardFlipped)
        match.flipBoard()
        XCTAssertFalse(match.isBoardFlipped)
        match.start(.init(opponent: .computer, playerColor: .black))
        XCTAssertTrue(match.isBoardFlipped, "a new game puts the player's side back at the bottom")
    }

    func testTheComputerAnswersBeforeTheMoveIsGraded() async {
        let start = GameModel().fen
        let engine = FakeEngine(scripted: [
            start: [
                EngineLine(moves: ["e2e4"], evaluation: .centipawns(30)),
                EngineLine(moves: ["d2d4"], evaluation: .centipawns(25)),
            ],
        ])
        let match = MatchController(engine: engine, sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .white))
        await waitUntil("hints appear") { match.hints.count == 2 }

        tapMove(match, "e2e4")
        await waitUntil("the computer replies") { match.game.moveCount == 2 }
        await waitUntil("the move is reviewed") { match.review != nil }
        XCTAssertEqual(match.review?.played, "e4")
        // The verdict describes the position the person's move made, not the reply.
        XCTAssertEqual(match.review?.fenAfter, fen(after: "e2e4"))
        XCTAssertEqual(match.game.sideToMove, .white)
    }

    func testEveryStartCountsAGame() {
        let match = MatchController(engine: nil, sounds: nil)
        XCTAssertEqual(match.gameNumber, 0)
        match.startTapping()
        match.rematch()
        XCTAssertEqual(match.gameNumber, 2)
    }

    func testAFinishedGameCannotBeUndone() {
        let match = MatchController(engine: nil, sounds: nil)
        match.startTapping()
        for move in ["f2f3", "e7e5", "g2g4", "d8h4"] { tapMove(match, move) }
        XCTAssertTrue(match.isOver)
        XCTAssertFalse(match.canUndo)
        match.undo()
        XCTAssertEqual(match.game.plyCount, 4)
    }

    func testATakenBackMoveLeavesTheSummary() async {
        let start = GameModel().fen
        let engine = FakeEngine(scripted: [
            start: [
                EngineLine(moves: ["e2e4"], evaluation: .centipawns(30)),
                EngineLine(moves: ["d2d4"], evaluation: .centipawns(25)),
            ],
            fen(after: "a2a3"): [EngineLine(moves: ["e7e5"], evaluation: .centipawns(250))],
        ])
        let match = MatchController(engine: engine, sounds: nil)
        match.startTapping()
        await waitUntil("hints appear") { match.hints.count == 2 }

        tapMove(match, "a2a3")
        await waitUntil("the move is reviewed") { match.review?.grade == .blunder }
        XCTAssertEqual(match.gradeCounts[.blunder], 1)
        XCTAssertEqual(match.accuracy, 10)

        match.undo()
        XCTAssertTrue(match.gradeCounts.isEmpty)
        XCTAssertNil(match.accuracy)
    }

    func testUndoGivesBackTheIncrementOfTheUndoneMove() {
        let match = MatchController(engine: nil, sounds: nil)
        match.startTapping(.init(timeControl: .blitz3Plus2))
        tapMove(match, "e2e4")
        tapMove(match, "e7e5")
        match.undo()
        let left = match.clock?.remaining(for: .black) ?? .zero
        XCTAssertLessThanOrEqual(left, .seconds(180), "the two seconds for e5 must come off again")
        XCTAssertGreaterThan(left, .seconds(170))
        XCTAssertEqual(match.clock?.running, .black)
    }

    func testFlagFallIsADrawWhenTheOtherSideCannotMate() throws {
        let sounds = SilentSounds()
        let match = MatchController(engine: nil, sounds: sounds)
        // White has a queen, Black only a king: if White's flag falls, Black could never have won.
        let position = try XCTUnwrap(Position(fen: "k7/8/8/8/8/8/8/KQ6 w - - 0 1"))
        match.startTapping(.init(timeControl: .blitz5), from: position)
        match.flagFell(.white)
        XCTAssertEqual(match.outcome, .timeoutDraw(flagged: .white))
        XCTAssertNil(match.winner)
        XCTAssertTrue(match.isOver)
        XCTAssertEqual(sounds.played.last, .gameOver)
    }

    func testFlagFallIsALossWhenTheOtherSideCanMate() throws {
        let match = MatchController(engine: nil, sounds: nil)
        let position = try XCTUnwrap(Position(fen: "k6r/8/8/8/8/8/8/KQ6 w - - 0 1"))
        match.startTapping(.init(timeControl: .blitz5), from: position)
        match.flagFell(.white)
        XCTAssertEqual(match.outcome, .timeout(loser: .white))
        XCTAssertEqual(match.winner, .black)
    }

    func testMatingMaterial() throws {
        func canMate(_ fen: String, _ color: Piece.Color = .white) throws -> Bool {
            let position = try XCTUnwrap(Position(fen: fen))
            return MatchController.hasMatingMaterial(position.pieces, for: color)
        }
        XCTAssertFalse(try canMate("k7/8/8/8/8/8/8/K7 w - - 0 1"))
        XCTAssertFalse(try canMate("k7/8/8/8/8/8/8/KN6 w - - 0 1"))
        XCTAssertFalse(try canMate("k7/8/8/8/8/8/8/KB6 w - - 0 1"))
        // Two bishops on light squares.
        XCTAssertFalse(try canMate("k7/8/8/8/8/8/8/KB1B4 w - - 0 1"))
        // Bishops on both colours, a knight with a bishop, two knights, or any pawn.
        XCTAssertTrue(try canMate("k7/8/8/8/8/8/8/KBB5 w - - 0 1"))
        XCTAssertTrue(try canMate("k7/8/8/8/8/8/8/KNB5 w - - 0 1"))
        XCTAssertTrue(try canMate("k7/8/8/8/8/8/8/KNN5 w - - 0 1"))
        XCTAssertTrue(try canMate("k7/8/8/8/8/8/P7/K7 w - - 0 1"))
        XCTAssertTrue(try canMate("k6r/8/8/8/8/8/8/K7 w - - 0 1", .black))
    }

    func testAFlagDuringPromotionPutsThePawnBack() throws {
        let match = MatchController(engine: nil, sounds: nil)
        let position = try XCTUnwrap(Position(fen: "7k/P7/8/8/8/8/8/K7 w - - 0 1"))
        match.startTapping(.init(timeControl: .blitz5), from: position)
        tapMove(match, "a7a8")
        XCTAssertNotNil(match.game.pendingPromotion)

        match.flagFell(.white)
        XCTAssertNil(match.game.pendingPromotion)
        XCTAssertEqual(match.game.piece(at: .a7)?.kind, .pawn)
        XCTAssertEqual(match.outcome, .timeoutDraw(flagged: .white))
    }

    func testTheRivalAndTheClockWaitWhileTheBoardIsHidden() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .white, timeControl: .blitz5))
        tapMove(match, "e2e4")
        XCTAssertEqual(match.clock?.running, .black)

        match.suspend()
        XCTAssertNil(match.clock?.running)
        try? await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(match.game.plyCount, 1, "the rival doesn't move where nobody can see it")
        XCTAssertNil(match.clock?.running)

        match.resume()
        XCTAssertEqual(match.clock?.running, .black)
        await waitUntil("the computer replies") { match.game.plyCount == 2 }
        XCTAssertEqual(match.clock?.running, .white)
        await waitUntil("the move held back is graded") { match.review?.played == "e4" }
    }

    func testResumingTheClockOfAFinishedGameDoesNothing() {
        let match = MatchController(engine: nil, sounds: nil)
        match.startTapping(.init(timeControl: .blitz5))
        for move in ["f2f3", "e7e5", "g2g4", "d8h4"] { tapMove(match, move) }
        match.suspend()
        match.resume()
        XCTAssertNil(match.clock?.running)
    }

    /// Every rival plays the move its own search found. Its level is in that search (how deep
    /// it looks, how noisy its choice is) and never in a random move laid over the engine's:
    /// Spark once played any legal move 30% of the time, which made it a strong engine that
    /// threw pieces away by turns, not a beginner.
    func testEveryRivalPlaysTheEnginesMoveAtItsOwnStrength() async {
        let start = GameModel().fen
        for level in MatchController.Level.allCases {
            let engine = FakeEngine(scripted: [start: [EngineLine(moves: ["e2e4"], evaluation: .centipawns(30))]])
            let match = MatchController(engine: engine, sounds: nil)
            match.start(.init(opponent: .computer, playerColor: .black, level: level))
            await waitUntil("\(level) opens") { match.game.plyCount == 1 }
            XCTAssertEqual(match.game.moves, ["e4"], "\(level)")
            XCTAssertFalse(match.engineFailed, "\(level)")
            let searches = await engine.moveSearches
            // His own strength for this stage of the game: a rival's style may make him sharper
            // in one stage and softer in another (`RivalCharacter`).
            let search = level.search(in: .opening)
            XCTAssertEqual(searches, [FakeEngine.MoveSearch(skill: search.skill, depth: search.depth, thinkTimeMs: level.thinkTimeMs)],
                           "\(level) asks for its own strength")
        }
    }

    /// The rivals climb like Lichess's levels: noisier and quicker at the bottom, a few moves
    /// deep until Singularity, which is the whole engine.
    func testRivalsGetStrongerInOrder() {
        let levels = MatchController.Level.allCases
        for (weaker, stronger) in zip(levels, levels.dropFirst()) {
            XCTAssertLessThan(weaker.skill, stronger.skill, "\(stronger) picks its moves with less noise than \(weaker)")
            XCTAssertLessThan(weaker.thinkTimeMs, stronger.thinkTimeMs, "\(stronger) takes longer than \(weaker)")
        }
        XCTAssertEqual(MatchController.Level.novice.skill, 0, "the Apprentice is the gentlest the engine plays")
        XCTAssertEqual(MatchController.Level.grandmaster.skill, 20)
        // The two gentlest look less far: one move for the Apprentice, three for the Cub (Alex, 2026-12-06).
        XCTAssertEqual(MatchController.Level.novice.depth, 1)
        XCTAssertEqual(MatchController.Level.beginner.depth, 3)
        for level in levels where ![.novice, .beginner, .grandmaster].contains(level) {
            XCTAssertEqual(level.depth, 5, "\(level) looks a few moves ahead and no further")
        }
        XCTAssertNil(MatchController.Level.grandmaster.depth, "Singularity searches as deep as its time allows")
    }

    /// On a hot phone, or in Low Power Mode, the coach asks the engine for less: a shallower,
    /// shorter look-ahead on the person's turn and a lighter grading of their move.
    func testTheBudgetSetsHowHardTheCoachSearches() async {
        let engine = FakeEngine()
        let match = MatchController(engine: engine, sounds: nil)
        match.budget = { .light }
        match.startTapping()
        await waitUntil("hints appear") { match.hints.count == 2 }
        tapMove(match, "e2e4")
        await waitUntil("the move is reviewed") { match.review != nil }
        let searches = await engine.searches
        let light = EngineBudget.light
        XCTAssertEqual(searches.first, FakeEngine.Search(fen: GameModel().fen, depth: light.lookaheadDepth, lines: 2, maxTimeMs: light.lookaheadMs))
        XCTAssertTrue(searches.contains { $0.depth == light.gradeDepth && $0.maxTimeMs == light.gradeAfterMs },
                      "The move is graded within the light budget: \(searches)")
        XCTAssertFalse(searches.contains { $0.depth > max(light.lookaheadDepth, light.gradeDepth) },
                       "Nothing searches deeper than the budget: \(searches)")
    }

    /// With nothing holding the phone back, the coach has its full budget.
    func testTheFullBudgetIsTheDefault() async {
        let engine = FakeEngine()
        let match = MatchController(engine: engine, sounds: nil)
        match.startTapping()
        await waitUntil("hints appear") { match.hints.count == 2 }
        let searches = await engine.searches
        XCTAssertEqual(searches.first, FakeEngine.Search(fen: GameModel().fen, depth: EngineBudget.full.lookaheadDepth, lines: 2,
                                                        maxTimeMs: EngineBudget.full.lookaheadMs))
    }

    /// Alex played Spark with Spark as white and nothing moved: the engine's first
    /// answer went missing and the game sat on "Engine unavailable" for good.
    func testTheComputerOpensAsWhiteEvenWhenTheEngineMissesAnAnswer() async {
        for level in MatchController.Level.allCases {
            let engine = FakeEngine(missedMoves: 2)
            let match = MatchController(engine: engine, sounds: nil)
            match.chance = { 0.99 }
            match.start(.init(opponent: .computer, playerColor: .black, level: level))
            await waitUntil("\(level) opens") { match.game.plyCount == 1 }
            XCTAssertEqual(match.game.sideToMove, .black, "\(level)")
            XCTAssertFalse(match.engineFailed, "\(level) shouldn't say the engine is unavailable")
            let requests = await engine.moveRequests
            XCTAssertEqual(requests, 3, "\(level) should ask again after a missed answer")
        }
    }

    /// With no engine answer at all, the rival still moves rather than freezing the game.
    func testTheComputerStillMovesWhenTheEngineIsSilent() async {
        let match = MatchController(engine: FakeEngine(silent: true), sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .black, level: .beginner))
        await waitUntil("the computer opens") { match.game.plyCount == 1 }
        XCTAssertEqual(match.game.sideToMove, .black)
        tapMove(match, "e7e5")
        await waitUntil("the computer answers") { match.game.plyCount == 3 }
    }

    /// The fallback takes what is hanging rather than shuffling pieces.
    func testTheFallbackMoveTakesAHangingQueen() async {
        // White to move; the black queen on d5 is free for the knight on c3.
        let position = Position(fen: "4k3/8/8/3q4/8/2N5/8/4K3 w - - 0 1")!
        let match = MatchController(engine: FakeEngine(silent: true), sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .black, level: .club), from: position)
        await waitUntil("the computer moves") { match.game.plyCount == 1 }
        XCTAssertEqual(match.game.moves, ["Nxd5"])
    }

    func testThePersonCanResign() async {
        let sounds = SilentSounds()
        let match = MatchController(engine: FakeEngine(), sounds: sounds)
        match.start(.init(opponent: .computer, playerColor: .white, level: .club))
        XCTAssertTrue(match.canResign, "Resign is there from the start")
        XCTAssertFalse(match.canOfferDraw, "no draw before the first move")
        tapMove(match, "e2e4")
        await waitUntil("the computer answers") { match.game.plyCount == 2 }
        match.resign()
        XCTAssertEqual(match.outcome, .resigned(loser: .white))
        XCTAssertEqual(match.winner, .black)
        XCTAssertTrue(match.isOver)
        XCTAssertEqual(sounds.played.last, .defeat)
        XCTAssertFalse(match.canResign)
    }

    func testThePersonCanResignBeforeTheFirstMove() {
        let match = MatchController(engine: FakeEngine(), sounds: SilentSounds())
        XCTAssertFalse(match.canResign, "no game, nothing to resign")
        match.start(.init(opponent: .computer, playerColor: .white, level: .club))
        match.resign()
        XCTAssertEqual(match.outcome, .resigned(loser: .white))
        XCTAssertFalse(match.canResign)
    }

    func testAHopelessRivalResignsAndTheVictoryThemePlays() async {
        let sounds = SilentSounds()
        // Every position scores 20 pawns for the person on their turn.
        let match = MatchController(engine: FakeEngine(score: 2000), sounds: sounds)
        match.start(.init(opponent: .computer, playerColor: .white, level: .club))
        await waitUntil("the first look at the position") { match.evaluation != nil }
        XCTAssertNil(match.outcome, "one bad look isn't enough to resign")
        tapMove(match, "e2e4")
        await waitUntil("the rival resigns") { match.outcome != nil }
        XCTAssertEqual(match.outcome, .resigned(loser: .black))
        XCTAssertEqual(match.winner, .white)
        XCTAssertEqual(sounds.played.last, .victory)
    }

    func testARivalTakesADrawInALevelPosition() async {
        let sounds = SilentSounds()
        let match = MatchController(engine: FakeEngine(score: 0), sounds: sounds)
        match.start(.init(opponent: .computer, playerColor: .white, level: .club))
        XCTAssertFalse(match.canOfferDraw, "nothing to offer before the first move")
        tapMove(match, "e2e4")
        await waitUntil("the computer answers and looks again") { match.game.plyCount == 2 && match.evaluation != nil }
        XCTAssertTrue(match.offerDraw())
        XCTAssertEqual(match.outcome, .agreedDraw)
        XCTAssertNil(match.winner)
        XCTAssertTrue(match.isOver)
        XCTAssertEqual(sounds.played.last, .gameOver)
        XCTAssertNotNil(match.savedGame(), "a drawn game is kept, and counts as half a point")
    }

    func testARivalThatIsAheadTurnsTheDrawDown() async {
        // Every position scores the person three pawns down on their turn.
        let match = MatchController(engine: FakeEngine(score: -300), sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .white, level: .club))
        tapMove(match, "e2e4")
        // The grade of 1.e4 shows White three pawns up (+300) until the look at the position
        // after the reply lands, so wait for that look itself, not just any evaluation.
        await waitUntil("the computer answers and looks again") {
            match.game.plyCount == 2 && match.evaluation == .centipawns(-300)
        }
        XCTAssertFalse(match.offerDraw())
        XCTAssertNil(match.outcome)
        XCTAssertFalse(match.canOfferDraw, "not again right away")
    }

    func testWhenARivalTakesADraw() {
        XCTAssertTrue(MatchController.rivalTakesDraw(evaluation: .centipawns(0), rival: .black))
        XCTAssertTrue(MatchController.rivalTakesDraw(evaluation: .centipawns(-50), rival: .black), "half a pawn up is still level")
        XCTAssertFalse(MatchController.rivalTakesDraw(evaluation: .centipawns(-120), rival: .black))
        XCTAssertTrue(MatchController.rivalTakesDraw(evaluation: .centipawns(400), rival: .black), "a rival that is worse takes it")
        XCTAssertFalse(MatchController.rivalTakesDraw(evaluation: .mate(3), rival: .white))
        XCTAssertTrue(MatchController.rivalTakesDraw(evaluation: .mate(-3), rival: .white))
        XCTAssertFalse(MatchController.rivalTakesDraw(evaluation: nil, rival: .white))
        // The Ashen King takes a draw only when he is not better at all (and never before
        // move 30: FairPlayTests).
        let king = MatchController.Level.grandmaster.drawAcceptMargin
        XCTAssertTrue(MatchController.rivalTakesDraw(evaluation: .centipawns(0), rival: .black, margin: king))
        XCTAssertFalse(MatchController.rivalTakesDraw(evaluation: .centipawns(-30), rival: .black, margin: king))
        XCTAssertTrue(MatchController.rivalTakesDraw(evaluation: .centipawns(40), rival: .black, margin: king))
        XCTAssertEqual(MatchController.Level.club.drawAcceptMargin, MatchController.drawAcceptMargin)
    }

    func testCheckmatingTheRivalPlaysTheVictoryTheme() async {
        let sounds = SilentSounds()
        let match = MatchController(engine: FakeEngine(), sounds: sounds)
        match.startTapping()
        for move in ["f2f3", "e7e5", "g2g4", "d8h4"] { tapMove(match, move) }
        XCTAssertEqual(match.winner, .black)
        XCTAssertEqual(sounds.played.last, .victory)
    }

    func testEveryRivalHasSomethingToSay() {
        // A piece's name is 20 letters at most (`ArmyStore`).
        let moments: [RivalMoment] = [
            .greeting, .tookPiece(.knight), .tookNamed("Bartholomew the Bold", .bishop), .lostPiece(.queen),
            .givesCheck, .inCheck, .playerBlunder, .playerGreatMove, .rivalResigns, .asksToYield, .yieldRefused,
            .playerResigned, .rivalWins, .playerWins, .draw, .drawDeclined,
        ]
        for level in MatchController.Level.allCases {
            for moment in moments {
                for pick in [0, 0.5, 0.999] {
                    let line = RivalVoice.line(for: moment, level: level, pick: pick)
                    XCTAssertNotNil(line, "\(level.rival.name) says nothing for \(moment)")
                    XCTAssertLessThanOrEqual(line?.count ?? 0, 48, "too long for the bubble: \(line ?? "")")
                }
            }
        }
        // One rival, one voice: "I", never the old crowds' "we".
        XCTAssertEqual(RivalVoice.line(for: .tookPiece(.rook), level: .beginner, pick: 0), "I got your rook! I got it!")
    }

    func testTheRivalGreetsAndReactsToACapture() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.chance = { 0.1 }
        match.start(.init(opponent: .computer, playerColor: .white, level: .beginner))
        XCTAssertNotNil(match.rivalLine, "the rival says hello")
        let hello = match.rivalLine
        tapMove(match, "e2e4")
        await waitUntil("the rival answers") { match.game.plyCount == 2 }
        // A big moment always gets a line: taking the queen.
        let position = Position(fen: "4k3/8/8/3q4/4P3/8/8/4K3 w - - 0 1")!
        match.start(.init(opponent: .computer, playerColor: .white, level: .beginner), from: position)
        XCTAssertNotEqual(match.rivalLine, hello)
        tapMove(match, "e4d5")
        XCTAssertEqual(match.rivalLine?.text.contains("queen"), true, "\(match.rivalLine?.text ?? "nothing")")
    }

    /// Two moves made before the coach could grade the first: both are graded, only the newest is shown.
    func testAQuickPlayerStillGetsEveryMoveGraded() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.startTapping()
        var seen: [(played: String?, latest: Bool)] = []
        match.onReview = { review, latest in seen.append((review?.played, latest)) }
        tapMove(match, "e2e4")
        tapMove(match, "e7e5")
        await waitUntil("both moves are graded") { match.gradeCounts.values.reduce(0, +) == 2 }
        XCTAssertEqual(match.review?.played, "e5")
        XCTAssertEqual(seen.map { $0.played }, ["e4", "e5"])
        XCTAssertEqual(seen.map { $0.latest }, [false, true])
    }

    func testPlayingBlackTheRivalsOpeningCannotBeTakenBack() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .black))
        await waitUntil("the rival opens") { match.game.plyCount == 1 }
        XCTAssertFalse(match.canUndo)
        let opening = match.game.moves.first
        tapMove(match, "e7e5")
        await waitUntil("the rival answers") { match.game.plyCount == 3 }
        XCTAssertTrue(match.canUndo)
        match.undo()
        XCTAssertEqual(match.game.plyCount, 1)
        XCTAssertEqual(match.game.moves.first, opening)
        XCTAssertFalse(match.canUndo)
    }

    func testAPawnWaitingToPromoteCanGoBack() throws {
        let match = MatchController(engine: nil, sounds: nil)
        let position = try XCTUnwrap(Position(fen: "7k/P7/8/8/8/8/8/K7 w - - 0 1"))
        match.startTapping(from: position)
        tapMove(match, "a7a8")
        XCTAssertNotNil(match.game.pendingPromotion)
        match.cancelPromotion()
        XCTAssertNil(match.game.pendingPromotion)
        XCTAssertEqual(match.game.piece(at: .a7)?.kind, .pawn)
        XCTAssertEqual(match.game.plyCount, 0)
        XCTAssertFalse(match.wasAssisted, "changing your mind about a promotion isn't help")
    }

    func testAMovePlayedByTheCoachIsNotGraded() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.startTapping()
        await waitUntil("hints appear") { match.hints.count == 2 }
        match.play(match.hints[0])
        XCTAssertTrue(match.wasAssisted)
        await waitUntil("hints for the next move") { match.hints.count == 2 }
        XCTAssertTrue(match.gradeCounts.isEmpty)
        XCTAssertNil(match.review)
    }

    func testLeavingAGameForANewOneIsSavedAsALoss() {
        let match = MatchController(engine: nil, sounds: nil)
        var saved: [SavedGame] = []
        match.onArchive = { saved.append($0) }
        match.start(.init(opponent: .computer, playerColor: .white, level: .expert))
        for move in ["e2e4", "e7e5", "g1f3"] { XCTAssertTrue(match.game.playEngineMove(move)) }
        XCTAssertFalse(match.newGameForfeits, "three plies in, leaving costs nothing")
        XCTAssertTrue(match.game.playEngineMove("b8c6"))
        XCTAssertTrue(match.newGameForfeits)
        match.start(.init(opponent: .computer, playerColor: .white))
        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(saved.first?.result, .loss, "the saved game and the army agree")
        XCTAssertFalse(match.isOver, "the new game starts fresh")
        XCTAssertFalse(match.newGameForfeits)
    }

    func testTakingBackAMoveClearsTheRivalsRemark() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.chance = { 0.1 }
        match.start(.init(opponent: .computer, playerColor: .white, level: .beginner))
        XCTAssertNotNil(match.rivalLine)
        tapMove(match, "e2e4")
        await waitUntil("the rival answers") { match.game.plyCount == 2 }
        match.undo()
        XCTAssertNil(match.rivalLine)
    }

    func testARematchStartsFromTheSamePosition() throws {
        let match = MatchController(engine: nil, sounds: nil)
        let position = try XCTUnwrap(Position(fen: "4k3/8/8/3q4/4P3/8/8/4K3 w - - 0 1"))
        match.startTapping(from: position)
        let start = match.game.fen
        tapMove(match, "e4d5")
        match.rematch()
        XCTAssertEqual(match.game.fen, start)
        XCTAssertEqual(match.game.plyCount, 0)
    }

    func testTheVerdictLeavesTheLineWhenTheNextPieceIsPicked() async {
        let start = GameModel().fen
        let engine = FakeEngine(scripted: [
            start: [
                EngineLine(moves: ["e2e4", "e7e5"], evaluation: .centipawns(30)),
                EngineLine(moves: ["d2d4", "d7d5"], evaluation: .centipawns(25)),
            ],
        ])
        let match = MatchController(engine: engine, sounds: nil)
        match.startTapping()
        await waitUntil("hints appear") { match.hints.count == 2 }
        tapMove(match, "e2e4")
        await waitUntil("the verdict shows in the player's line") { match.verdictLine != nil }
        match.tap(.e7)
        XCTAssertNil(match.verdictLine)
        XCTAssertNotNil(match.review, "the coach still has it")
    }

    func testAnalyzingAGameUnderWayCountsAsHelp() {
        let match = MatchController(engine: nil, sounds: nil)
        match.startTapping()
        match.markAssisted()
        XCTAssertFalse(match.wasAssisted, "nothing to help with before the first move")
        tapMove(match, "e2e4")
        match.markAssisted()
        XCTAssertTrue(match.wasAssisted)
    }

    func testTheMoveIsHeardWhenItsPieceLandsAndTheEndWhenTheKingHasFallen() {
        let sounds = TimedSounds()
        let match = MatchController(engine: nil, sounds: sounds)
        match.landingDelay = { _ in 0.5 }
        match.finaleDelay = { _ in 1.9 }
        match.startTapping()
        tapMove(match, "e2e4")
        XCTAssertEqual(sounds.played.last?.sound, .move)
        XCTAssertEqual(sounds.played.last?.delay, 0.5)
        // Scholar's mate: 2. Bc4 Nc6 3. Qh5 Nf6 4. Qxf7#.
        for move in ["e7e5", "f1c4", "b8c6", "d1h5", "g8f6", "h5f7"] { tapMove(match, move) }
        XCTAssertTrue(match.game.isCheckmate)
        // A mate: the war horn as the king lands in the torchlight, the win as the summary opens.
        XCTAssertEqual(sounds.played.suffix(3).map { $0.sound }, [.capture, .checkmateHorn, .victory])
        XCTAssertEqual(sounds.played.suffix(2).first?.delay, 1.9)
        XCTAssertEqual(sounds.played.last?.delay ?? 0, 1.9 + match.finaleLength, accuracy: 0.001)
    }

    // MARK: The ending on the board

    /// However a game ends, its board has an ending to act out: the loser's king goes over, or,
    /// with nobody the winner, it is a draw. A game still going has none.
    func testEveryEndingHasAKingToFallOrIsADraw() throws {
        let match = MatchController(engine: nil, sounds: nil)
        XCTAssertNil(match.ending, "no game, no ending")
        match.startTapping()
        tapMove(match, "e2e4")
        XCTAssertNil(match.ending, "a game still going has none")

        // Mate on the board (fool's mate): White's king.
        match.startTapping()
        for move in ["f2f3", "e7e5", "g2g4", "d8h4"] { tapMove(match, move) }
        XCTAssertEqual(match.ending, .fallen(loser: .white))

        // A resignation: the player's own king.
        match.start(.init(opponent: .computer, playerColor: .black))
        match.resign()
        XCTAssertEqual(match.ending, .fallen(loser: .black))

        // The clock: a loss when the other side could still mate, a draw when it couldn't.
        match.startTapping(.init(timeControl: .blitz5), from: try XCTUnwrap(Position(fen: "k6r/8/8/8/8/8/8/KQ6 w - - 0 1")))
        match.flagFell(.white)
        XCTAssertEqual(match.ending, .fallen(loser: .white))
        match.startTapping(.init(timeControl: .blitz5), from: try XCTUnwrap(Position(fen: "k7/8/8/8/8/8/8/KQ6 w - - 0 1")))
        match.flagFell(.white)
        XCTAssertEqual(match.ending, .drawn)

        // Stalemate on the board: Qa2 leaves Black's king nowhere to go.
        match.startTapping(from: try XCTUnwrap(Position(fen: "7k/8/6K1/8/8/8/8/Q7 w - - 0 1")))
        tapMove(match, "a1a2")
        XCTAssertTrue(match.game.isGameOver)
        XCTAssertNil(match.winner)
        XCTAssertEqual(match.ending, .drawn)

        // The next game starts with every king on its feet.
        match.startTapping()
        XCTAssertNil(match.ending)
    }

    /// The end is heard once it has been seen, whatever ended the game: when a king laid down by
    /// a resignation or the clock has come to rest, a beat after a draw's last move has landed,
    /// and when a mated king has fallen. The board says how long each takes.
    func testEveryEndingIsHeardOnceItHasBeenSeen() throws {
        let sounds = TimedSounds()
        let match = MatchController(engine: nil, sounds: sounds)
        match.landingDelay = { _ in 0.5 }
        match.finaleDelay = { _ in 1.9 }
        match.restDelay = { decisive in decisive ? 1.4 : 0.3 }
        XCTAssertEqual(match.endingDelay, 0, "no game, nothing to wait for")

        // A resignation.
        match.start(.init(opponent: .computer, playerColor: .white))
        XCTAssertEqual(match.endingDelay, 0, "nor while the game is going")
        match.resign()
        XCTAssertEqual(match.endingDelay, 1.4)
        XCTAssertEqual(sounds.played.last?.sound, .defeat)
        XCTAssertEqual(sounds.played.last?.delay, 1.4)

        // The clock.
        match.startTapping(.init(timeControl: .blitz5), from: try XCTUnwrap(Position(fen: "k6r/8/8/8/8/8/8/KQ6 w - - 0 1")))
        match.flagFell(.black)
        XCTAssertEqual(sounds.played.last?.sound, .victory)
        XCTAssertEqual(sounds.played.last?.delay, 1.4)

        // A flag that is only a draw: no king falls, so it is the short wait.
        match.startTapping(.init(timeControl: .blitz5), from: try XCTUnwrap(Position(fen: "k7/8/8/8/8/8/8/KQ6 w - - 0 1")))
        match.flagFell(.white)
        XCTAssertEqual(match.endingDelay, 0.3)
        XCTAssertEqual(sounds.played.last?.sound, .gameOver)
        XCTAssertEqual(sounds.played.last?.delay, 0.3)

        // A draw on the board: one beat after its last move has landed.
        match.startTapping(from: try XCTUnwrap(Position(fen: "7k/8/6K1/8/8/8/8/Q7 w - - 0 1")))
        tapMove(match, "a1a2")
        XCTAssertEqual(match.endingDelay, 0.5 + MatchController.drawBeat)
        XCTAssertEqual(sounds.played.suffix(2).map { $0.sound }, [.move, .gameOver])
        XCTAssertEqual(sounds.played.last?.delay, 0.5 + MatchController.drawBeat)

        // Mate: once the king has fallen.
        match.startTapping()
        for move in ["f2f3", "e7e5", "g2g4", "d8h4"] { tapMove(match, move) }
        XCTAssertEqual(match.endingDelay, 1.9)
        XCTAssertEqual(sounds.played.suffix(2).first?.sound, .checkmateHorn)
        XCTAssertEqual(sounds.played.suffix(2).first?.delay, 1.9)
    }

    /// A game with a person that ends away from the board (they resigned, a clock ran out, a
    /// draw was agreed) is shown on the board like any other ending, and heard once. One that
    /// was already over when it was opened is shown, not played again.
    func testAGameEndedByTheServerIsShownAndHeardOnce() {
        let sounds = TimedSounds()
        let match = MatchController(engine: nil, sounds: sounds)
        match.restDelay = { decisive in decisive ? 1.4 : 0.3 }
        match.start(.init(opponent: .computer, playerColor: .black))
        // A far-away game's board is locked once it is over: no side answers a tap any more.
        match.game.humanColors = []
        XCTAssertTrue(match.endingIsLive)

        match.endedByServer(.resigned(loser: .white), live: true)
        XCTAssertTrue(match.isOver)
        XCTAssertEqual(match.ending, .fallen(loser: .white))
        XCTAssertEqual(sounds.played.map { $0.sound }, [.victory], "the seat the board was set up for won")
        XCTAssertEqual(sounds.played.last?.delay, 1.4, "heard when the king is down")
        // The same news arriving twice is heard once.
        match.endedByServer(.resigned(loser: .white), live: true)
        XCTAssertEqual(sounds.played.count, 1)

        // Already over when it was opened.
        match.start(.init(opponent: .computer, playerColor: .white))
        XCTAssertTrue(match.endingIsLive, "every new game is live again")
        match.endedByServer(.agreedDraw, live: false)
        XCTAssertEqual(match.ending, .drawn)
        XCTAssertFalse(match.endingIsLive)
        XCTAssertEqual(sounds.played.count, 1, "nothing is heard for it")

        // The board already says how it ended (a mate): the server adds nothing to it.
        match.startTapping()
        for move in ["f2f3", "e7e5", "g2g4", "d8h4"] { tapMove(match, move) }
        let heard = sounds.played.count
        match.endedByServer(nil, live: true)
        XCTAssertNil(match.outcome)
        XCTAssertEqual(match.ending, .fallen(loser: .white))
        XCTAssertEqual(sounds.played.count, heard)
    }

    func testHintsAreTurnedOffOnceForEveryone() {
        let defaults = UserDefaults(suiteName: "hints-\(UUID().uuidString)")!
        defaults.set(true, forKey: "showBestMoves")
        HintsIntroduction.applyOnce(defaults: defaults)
        XCTAssertFalse(defaults.bool(forKey: "showBestMoves"))
        // Turned back on by the player, they stay on.
        defaults.set(true, forKey: "showBestMoves")
        HintsIntroduction.applyOnce(defaults: defaults)
        XCTAssertTrue(defaults.bool(forKey: "showBestMoves"))
    }
}
