import ChessKit
import XCTest
@testable import ChessGameKiller

/// An engine whose searches end only when the test says so, even when nobody waits for them any
/// more: as late as a real one could ever answer.
private actor LateEngine: ChessEngine {
    private var searches: [(fen: String, answer: CheckedContinuation<String?, Never>)] = []
    private var looks: [(fen: String, answer: CheckedContinuation<[EngineLine], Never>)] = []
    private let holdsLooks: Bool
    /// The answers given for each position.
    private(set) var given: [String: Set<String>] = [:]

    init(holdsLooks: Bool = false) {
        self.holdsLooks = holdsLooks
    }

    func chooseMove(fen: String, skill: Int, depth: Int?, thinkTimeMs: Int) async -> String? {
        await withCheckedContinuation { searches.append((fen, $0)) }
    }

    func analyze(fen: String, depth: Int, lines: Int, maxTimeMs: Int?) async -> [EngineLine] {
        guard holdsLooks else { return [] }
        return await withCheckedContinuation { looks.append((fen, $0)) }
    }

    func isSearching(_ fen: String) -> Bool { searches.contains { $0.fen == fen } }
    func isLooking(at fen: String) -> Bool { looks.contains { $0.fen == fen } }
    var open: [String] { searches.map(\.fen) }

    /// Ends every search still open for `fen` with `move`.
    func answer(_ fen: String, with move: String) {
        given[fen, default: []].insert(move)
        for search in searches where search.fen == fen { search.answer.resume(returning: move) }
        searches.removeAll { $0.fen == fen }
    }

    func answer(_ fen: String, with lines: [EngineLine]) {
        for look in looks where look.fen == fen { look.answer.resume(returning: lines) }
        looks.removeAll { $0.fen == fen }
    }

    /// Lets everything still open go, at the end of a test.
    func letGo() {
        for search in searches { search.answer.resume(returning: nil) }
        for look in looks { look.answer.resume(returning: []) }
        searches = []
        looks = []
    }
}

/// The engine's answer comes after the player has moved on: a new game, an Undo, the other color,
/// another screen. It must never land on the board that is there now.
@MainActor
final class LateAnswerTests: XCTestCase {
    private var engine = LateEngine()
    private lazy var match = MatchController(engine: engine, sounds: nil)
    private let asWhite = MatchController.Setup(opponent: .computer, playerColor: .white)
    private let asBlack = MatchController.Setup(opponent: .computer, playerColor: .black)

    override func tearDown() async throws {
        match.suspend()
        await engine.letGo()
    }

    private func fen(after moves: String...) -> String {
        let game = GameModel()
        for move in moves { XCTAssertTrue(game.playEngineMove(move), move) }
        return game.fen
    }

    private func tapMove(_ move: String) {
        match.tap(Square(String(move.prefix(2))))
        match.tap(Square(String(move.suffix(2))))
    }

    private func waitUntil(_ what: String, line: UInt = #line, _ condition: () async -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(20)
        while !(await condition()) {
            if ContinuousClock.now > deadline { return XCTFail("Timed out waiting until \(what)", line: line) }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    /// Longer than the pause before a reply: a move that was going to land has landed.
    private func givenTimeToLand() async {
        try? await Task.sleep(for: MatchController.replyPause(afterLanding: 0) + .milliseconds(300))
    }

    func testAnAnswerAfterARestartIsDropped() async {
        match.start(asWhite)
        tapMove("e2e4")
        let old = match.game.fen
        await waitUntil("the rival thinks") { await engine.isSearching(old) }

        match.start(asWhite)
        await engine.answer(old, with: "e7e5")
        await givenTimeToLand()
        XCTAssertEqual(match.game.fen, Position.standard.fen)
        XCTAssertEqual(match.game.playedUCIs, [])
        XCTAssertFalse(match.isComputerThinking)
    }

    /// The old answer would even be legal in the new position.
    func testAnAnswerAfterAnUndoIsDropped() async {
        match.start(asWhite)
        tapMove("e2e4")
        let old = match.game.fen
        await waitUntil("the rival thinks") { await engine.isSearching(old) }

        match.undo()
        tapMove("d2d4")
        let new = match.game.fen
        await waitUntil("the rival thinks again") { await engine.isSearching(new) }
        await engine.answer(old, with: "e7e5")
        await givenTimeToLand()
        XCTAssertEqual(match.game.playedUCIs, ["d2d4"])
        XCTAssertTrue(match.isComputerThinking, "still on the new position")

        await engine.answer(new, with: "d7d5")
        await waitUntil("the rival answers the new move") { match.game.plyCount == 2 }
        XCTAssertEqual(match.game.playedUCIs, ["d2d4", "d7d5"])
    }

    /// The rival was choosing White's first move; now White is the player.
    func testAnAnswerAfterSwitchingSidesIsDropped() async {
        match.start(asBlack)
        await waitUntil("the rival thinks") { await engine.isSearching(Position.standard.fen) }

        match.start(asWhite)
        await engine.answer(Position.standard.fen, with: "e2e4")
        await givenTimeToLand()
        XCTAssertEqual(match.game.playedUCIs, [], "nobody plays the player's move for them")
        XCTAssertTrue(match.game.isHumanTurn)
    }

    func testAnAnswerWhileTheBoardIsAwayIsDroppedAndAskedForAgain() async {
        match.start(asWhite)
        tapMove("e2e4")
        let fen = match.game.fen
        await waitUntil("the rival thinks") { await engine.isSearching(fen) }

        match.suspend()
        await engine.answer(fen, with: "e7e5")
        await givenTimeToLand()
        XCTAssertEqual(match.game.playedUCIs, ["e2e4"])

        match.resume()
        await waitUntil("the rival thinks again") { await engine.isSearching(fen) }
        await engine.answer(fen, with: "c7c5")
        await waitUntil("the rival replies") { match.game.plyCount == 2 }
        XCTAssertEqual(match.game.playedUCIs, ["e2e4", "c7c5"])
    }

    func testAnAnswerAfterResigningIsDropped() async {
        match.start(asWhite)
        tapMove("e2e4")
        let fen = match.game.fen
        await waitUntil("the rival thinks") { await engine.isSearching(fen) }

        match.resign()
        await engine.answer(fen, with: "e7e5")
        await givenTimeToLand()
        XCTAssertEqual(match.game.playedUCIs, ["e2e4"])
        XCTAssertEqual(match.outcome, .resigned(loser: .white))
    }

    /// Turning the board around is only a view: the reply still comes, once.
    func testFlippingTheBoardWhileTheRivalThinksChangesNothing() async {
        match.start(asWhite)
        tapMove("e2e4")
        let fen = match.game.fen
        await waitUntil("the rival thinks") { await engine.isSearching(fen) }
        match.flipBoard()
        await engine.answer(fen, with: "e7e5")
        await waitUntil("the rival replies") { match.game.plyCount == 2 }
        await givenTimeToLand()
        XCTAssertEqual(match.game.playedUCIs, ["e2e4", "e7e5"])
    }

    /// The coach's look at the last position never marks a move on this one.
    func testTheCoachsHintsForAnOldPositionAreDropped() async {
        engine = LateEngine(holdsLooks: true)
        match.showBestMoves = true
        match.start(asWhite)
        let start = Position.standard.fen
        await waitUntil("the coach looks") { await engine.isLooking(at: start) }

        tapMove("e2e4")
        let lines = ["g1f3", "d2d4"].map { EngineLine(moves: [$0], evaluation: .centipawns(500)) }
        await engine.answer(start, with: lines)
        await givenTimeToLand()
        XCTAssertEqual(match.hints, [])
        XCTAssertNil(match.evaluation, "a stale look says nothing about this position")
    }

    /// Forty quick changes of mind, with the answers coming whenever they like: every move of the
    /// rival's that lands was chosen for exactly the position it is played in.
    func testNoOrderOfAnswersPutsAMoveOnTheWrongBoard() async {
        // On a stage the rival waits only the shortest time before a reply.
        match.rivalStage = { _ in 0 }
        var dice: UInt64 = 20_261_223
        func roll(_ sides: Int) -> Int {
            dice = dice &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int(truncatingIfNeeded: dice >> 33) % sides
        }
        var replies = 0

        match.start(asWhite)
        for _ in 0..<40 {
            switch roll(8) {
            case 0:
                match.start(roll(2) == 0 ? asWhite : asBlack)
            case 1:
                match.undo()
            case 2:
                match.suspend()
                match.resume()
            case 3, 4:
                // One of the open searches answers, the one on the board or one long given up.
                let open = await engine.open
                guard !open.isEmpty else { break }
                let fen = open[roll(open.count)]
                let legal = FakeEngine.legalMoves(fen: fen)
                await engine.answer(fen, with: legal[roll(legal.count)])
            default:
                guard match.game.isHumanTurn else { break }
                let legal = FakeEngine.legalMoves(fen: match.game.fen)
                if !legal.isEmpty { tapMove(legal[roll(legal.count)]) }
            }
            try? await Task.sleep(for: .milliseconds(roll(4) * 100))

            let given = await engine.given
            let person = match.setup.playerColor
            for (index, (fen, move)) in zip(match.game.positionFENs, match.game.playedUCIs).enumerated() {
                let mover: Piece.Color = fen.split(separator: " ")[1] == "w" ? .white : .black
                guard mover != person else { continue }
                XCTAssertTrue(given[fen]?.contains(String(move.prefix(4))) == true, "move \(index + 1), \(move), was never the answer for \(fen)")
                replies += 1
            }
        }
        XCTAssertGreaterThan(replies, 0, "the rival never got a word in: the test proves nothing")
    }

    // MARK: The real engine

    private static let mateInOne = "6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1"

    /// A new search takes the engine from the old one at once, and gets its own answer. Anything left
    /// over from the starting position isn't even legal here.
    func testANewSearchNeverGetsTheOldOnesAnswer() async throws {
        try XCTSkipUnless(StockfishEngine.hasNetworks)
        await StockfishEngine.shared.warmUp()
        for _ in 0..<5 {
            let old = Task { await StockfishEngine.shared.analyze(fen: Position.standard.fen, depth: 60, lines: 1, maxTimeMs: 20_000) }
            try await Task.sleep(for: .milliseconds(200))
            let asked = ContinuousClock.now
            let move = await StockfishEngine.shared.chooseMove(fen: Self.mateInOne, skill: 20, depth: 4, thinkTimeMs: 1000)
            XCTAssertEqual(move, "a1a8")
            _ = await old.value
            XCTAssertLessThan(ContinuousClock.now - asked, .seconds(4), "the old search was asked for twenty seconds")
        }
    }

    func testACancelledSearchGivesTheEngineBack() async throws {
        try XCTSkipUnless(StockfishEngine.hasNetworks)
        await StockfishEngine.shared.warmUp()
        let search = Task { await StockfishEngine.shared.analyze(fen: Position.standard.fen, depth: 60, lines: 1, maxTimeMs: 20_000) }
        try await Task.sleep(for: .milliseconds(200))
        let cancelled = ContinuousClock.now
        search.cancel()
        _ = await search.value
        XCTAssertLessThan(ContinuousClock.now - cancelled, .seconds(2))
        let move = await StockfishEngine.shared.chooseMove(fen: Self.mateInOne, skill: 20, depth: 4, thinkTimeMs: 1000)
        XCTAssertEqual(move, "a1a8")
        XCTAssertLessThan(ContinuousClock.now - cancelled, .seconds(4))
    }
}
