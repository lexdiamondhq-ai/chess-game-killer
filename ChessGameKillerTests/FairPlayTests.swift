import ChessKit
import XCTest
@testable import ChessGameKiller

/// Fairness and truth: what a win with the coach's moves is worth, what a game from a set-up
/// position is worth, when the Ashen King hears a draw offer, what help he allows, when a
/// sacrifice is called a mistake, and when the coach may say "wins your queen".
@MainActor
final class FairPlayTests: XCTestCase {

    private func waitUntil(_ what: String, timeout: Duration = .seconds(20), _ condition: () -> Bool) async {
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

    private func tapMove(_ match: MatchController, _ move: String) {
        match.tap(Square(String(move.prefix(2))))
        match.tap(Square(String(move.suffix(2))))
    }

    private func game(_ result: SavedGame.Result, _ level: MatchController.Level? = .beginner, day: Int = 0,
                      helped: Bool? = nil, setUp: Bool? = nil) -> SavedGame {
        SavedGame(id: UUID(), date: Date(timeIntervalSince1970: 1_800_000_000 + Double(day) * 86_400),
                  opponent: level?.rival.name ?? "Friend", level: level?.rawValue,
                  playerIsWhite: true, result: result, accuracy: 80, positions: ["start", "end"],
                  moves: ["e4"], moments: [], helped: helped, setUp: setUp)
    }

    // MARK: Q1: a win with the coach's moves

    func testAHelpedWinMovesTheRatingHalfAsFar() {
        let wins: [(rating: Int, score: Double)] = [(1500, 1), (1500, 1), (1500, 1)]
        let plain = HomeLadder.elo(wins) ?? 0
        let helped = HomeLadder.elo(wins, halved: [0, 1, 2]) ?? 0
        let lastHelped = HomeLadder.elo(wins, halved: [2]) ?? 0
        XCTAssertEqual(Double(plain), 1299, accuracy: 1)
        XCTAssertEqual(Double(helped), 1250, accuracy: 1, "every gain halved")
        XCTAssertEqual(Double(lastHelped), 1283, accuracy: 1, "only the third win halved")
        XCTAssertEqual(HomeLadder.elo(wins, halved: []), HomeLadder.elo(wins), "nothing changes without help")
    }

    func testTheLadderHalvesOnlyHelpedWins() {
        let plain = HomeLadder(games: [game(.win, day: 0), game(.win, day: 1), game(.win, day: 2)], start: 1_200)
        let helped = HomeLadder(games: [game(.win, day: 0), game(.win, day: 1), game(.win, day: 2, helped: true)],
                                start: 1_200)
        XCTAssertEqual(plain.yourRating, 1_211)
        XCTAssertEqual(helped.yourRating, 1_209, "the third win was worth +4, and half of it with help")
        XCTAssertEqual(helped.rungs[MatchController.Level.beginner.place].wins, 3, "it is still a win on the scoresheet")
        // A loss with hints costs what any loss costs: help never softens a loss.
        let lost = HomeLadder(games: [game(.win, day: 0), game(.win, day: 1), game(.loss, day: 2)], start: 1_200)
        let lostHelped = HomeLadder(games: [game(.win, day: 0), game(.win, day: 1), game(.loss, day: 2, helped: true)],
                                    start: 1_200)
        XCTAssertEqual(lost.yourRating, lostHelped.yourRating)
    }

    func testAHelpedWinDoesNotOpenTheNextRival() {
        let cub = MatchController.Level.beginner.rival.name.lowercased()
        XCTAssertEqual(RivalBoardsEarned.beaten(in: [game(.win)]), [cub])
        XCTAssertEqual(RivalBoardsEarned.beaten(in: [game(.win, helped: true)]), [], "won with help: he isn't beaten yet")
        XCTAssertFalse(game(.win, helped: true).countsAsBeatingRival)
        XCTAssertTrue(game(.win).countsAsBeatingRival)
        XCTAssertFalse(game(.loss).countsAsBeatingRival)
        // And so no coin either, until he is beaten without help.
        let helped = game(.win, helped: true)
        XCTAssertNil(RivalCoinWon(by: helped, among: [helped], remembered: []))
        let alone = game(.win, day: 1)
        XCTAssertNotNil(RivalCoinWon(by: alone, among: [helped, alone], remembered: []))
    }

    func testTheEndSheetSaysSoGently() throws {
        let played = [game(.win, day: 0), game(.win, day: 1)]
        let helped = game(.win, day: 2, helped: true)
        let change = try XCTUnwrap(RatingChange(after: helped, among: played, start: 1_200, bestBefore: 0))
        XCTAssertEqual(change.note, "Won with help: half rating")
        XCTAssertTrue(change.spoken.contains("Won with help: half rating"))
        let plain = try XCTUnwrap(RatingChange(after: game(.win, day: 2), among: played, start: 1_200, bestBefore: 0))
        XCTAssertNil(plain.caveat)
        // A loss with hints is a plain loss: nothing to add.
        let lost = try XCTUnwrap(RatingChange(after: game(.loss, day: 2, helped: true), among: played,
                                              start: 1_200, bestBefore: 0))
        XCTAssertNil(lost.caveat)
    }

    func testPlayingAShownHintIsRemembered() async throws {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.startTapping()
        await waitUntil("hints appear") { match.hints.count == 2 }
        XCTAssertFalse(match.playedHint, "a hint on the board, not yet followed")
        let shown = Set(match.hints.map(\.uci))
        let own = try XCTUnwrap(FakeEngine.legalMoves(fen: match.game.fen).first { !shown.contains($0) && $0.count == 4 })
        tapMove(match, own)
        XCTAssertEqual(match.game.plyCount, 1)
        XCTAssertFalse(match.playedHint, "their own move, though a hint was showing")
        XCTAssertNil(match.savedGame()?.helped)

        await waitUntil("hints appear again") { match.hints.count == 2 }
        let hint = try XCTUnwrap(match.hints.first { $0.uci.count == 4 })
        tapMove(match, hint.uci)
        XCTAssertEqual(match.game.plyCount, 2)
        XCTAssertTrue(match.playedHint, "the very move the board was showing")
        XCTAssertEqual(match.savedGame()?.helped, true)

        // A new game starts clean.
        match.startTapping()
        XCTAssertFalse(match.playedHint)
    }

    /// Only the best move is lit on the board. The coach's second choice is never shown there, so a
    /// player who finds it alone was not helped.
    func testTheUnlitSecondChoiceIsNotHelp() async throws {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.startTapping()
        await waitUntil("hints appear") { match.hints.count == 2 }
        let second = try XCTUnwrap(match.hints.first { $0.rank == 1 && $0.uci.count == 4 })
        tapMove(match, second.uci)
        XCTAssertEqual(match.game.plyCount, 1)
        XCTAssertFalse(match.playedHint, "nothing on the board showed that move")
    }

    /// His open list shows the runner-up too: read there, it was his.
    func testTheSecondChoiceReadInTheListIsHelp() async throws {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.startTapping()
        await waitUntil("hints appear") { match.hints.count == 2 }
        let second = try XCTUnwrap(match.hints.first { $0.rank == 1 && $0.uci.count == 4 })
        match.noteShown(second) // what its row in the open list does
        tapMove(match, second.uci)
        XCTAssertEqual(match.game.plyCount, 1)
        XCTAssertTrue(match.playedHint)
    }

    /// The summary offers the next rival, and his page its marks, after a win on the player's own moves.
    func testAWinBeatsTheRivalOnTheirOwnMovesOnly() async throws {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.showBestMoves = false
        match.startTapping()
        for move in ["b1c3", "e7e5", "e2e4", "a7a6", "d1h5", "b8c6", "f1c4", "g8f6"] { tapMove(match, move) }
        XCTAssertFalse(match.winBeatsRival, "not over yet")
        tapMove(match, "h5f7")
        XCTAssertEqual(match.winner, .white)
        XCTAssertTrue(match.winBeatsRival)

        // The same win, with one move that was lit on the board.
        match.showBestMoves = true
        match.startTapping()
        await waitUntil("hints appear") { !match.hints.isEmpty }
        let lit = try XCTUnwrap(match.hints.first { $0.rank == 0 })
        XCTAssertTrue(lit.uci.hasPrefix("b1"), "the knight's own move leaves the mate as it is")
        tapMove(match, lit.uci)
        match.showBestMoves = false
        for move in ["e7e5", "e2e4", "a7a6", "d1h5", "b8c6", "f1c4", "g8f6", "h5f7"] { tapMove(match, move) }
        XCTAssertEqual(match.winner, .white)
        XCTAssertFalse(match.winBeatsRival)
        XCTAssertEqual(match.savedGame()?.helped, true)
    }

    /// Hints on, look, hints off, play it: the move was still the coach's.
    func testAHintPutAwayBeforeTheMoveIsStillHelp() async throws {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.startTapping()
        await waitUntil("hints appear") { !match.hints.isEmpty }
        let hint = try XCTUnwrap(match.hints.first { $0.rank == 0 })
        match.showBestMoves = false
        XCTAssertTrue(match.hints.isEmpty)
        tapMove(match, hint.uci)
        XCTAssertEqual(match.game.plyCount, 1)
        XCTAssertTrue(match.playedHint)
    }

    func testLettingTheCoachPlayIsHelp() async throws {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.startTapping()
        await waitUntil("hints appear") { !match.hints.isEmpty }
        let hint = try XCTUnwrap(match.hints.first)
        match.play(hint)
        XCTAssertTrue(match.playedHint)
    }

    // MARK: Q2: games from a set-up position

    /// The Trophy Hall, the score and the rival's memory follow the ladder: a win with the coach's
    /// moves in it beats nobody there either, and practice isn't a game against him at all.
    func testHelpedAndPracticeWinsHangNowhere() {
        let ladder = RivalLadder(beatenNames: [])
        for games in [[game(.win, helped: true)], [game(.win, setUp: true)]] {
            let hall = TrophyHallRecords(games: games, ladder: ladder)
            XCTAssertTrue(hall.bestWins.isEmpty)
            XCTAssertNil(hall.rivals.first { $0.level == .beginner }?.firstWin)
        }
        let practice = [game(.win, setUp: true)]
        XCTAssertEqual(TrophyHallRecords(games: practice, ladder: ladder).wins, 0)
        XCTAssertNil(RivalRecord.of(.beginner, in: practice))
        XCTAssertNil(RivalMemory.of(.beginner, in: practice))
        XCTAssertEqual(TrophyHallRecords(games: [game(.win)], ladder: ladder).bestWins.count, 1)
    }

    func testAGameFromASetUpPositionIsPractice() throws {
        // White mates in one: Ra8#.
        let position = try XCTUnwrap(Position(fen: "6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1"))
        let match = MatchController(engine: nil, sounds: nil)
        match.startTapping(.init(opponent: .computer, playerColor: .white, level: .expert), from: position)
        XCTAssertTrue(match.isFromSetUp)
        tapMove(match, "a1a8")
        let saved = try XCTUnwrap(match.savedGame())
        XCTAssertEqual(saved.result, .win)
        XCTAssertEqual(saved.setUp, true)
        XCTAssertTrue(saved.isPractice)
        XCTAssertFalse(saved.countsAsBeatingRival, "the Ashen King stays shut")
        XCTAssertEqual(match.winner, match.setup.playerColor)
        XCTAssertFalse(match.winBeatsRival, "so the summary has nobody new to offer")
        XCTAssertEqual(RivalBoardsEarned.beaten(in: [saved]), [])

        let fromTheStart = MatchController(engine: nil, sounds: nil)
        fromTheStart.startTapping()
        tapMove(fromTheStart, "e2e4")
        XCTAssertFalse(fromTheStart.isFromSetUp)
        XCTAssertNil(fromTheStart.savedGame()?.setUp)
    }

    func testPracticeGamesLeaveTheRatingAndTheLadderAlone() throws {
        let played = [game(.win, day: 0), game(.win, day: 1), game(.loss, day: 2)]
        let practice = game(.win, .expert, day: 3, setUp: true)
        let before = HomeLadder(games: played, start: 1_200)
        let after = HomeLadder(games: played + [practice], start: 1_200)
        XCTAssertEqual(after.yourRating, before.yourRating)
        XCTAssertEqual(after.gamesCounted, before.gamesCounted)
        XCTAssertEqual(after.rungs[MatchController.Level.expert.place].played, 0)
        // A practice loss costs nothing either.
        let lost = HomeLadder(games: played + [game(.loss, .novice, day: 3, setUp: true)], start: 1_200)
        XCTAssertEqual(lost.yourRating, before.yourRating)

        let change = try XCTUnwrap(RatingChange(after: practice, among: played, start: 1_200, bestBefore: 0))
        XCTAssertNil(change.moved)
        XCTAssertEqual(change.note, "Practice game: no rating")
        XCTAssertNil(RivalCoinWon(by: practice, among: played, remembered: []))
    }

    func testGamesSavedBeforeTheseFieldsStillLoad() throws {
        // A game as it was written before `helped` and `setUp` existed.
        let old = game(.win)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        json.removeValue(forKey: "helped")
        json.removeValue(forKey: "setUp")
        let read = try JSONDecoder().decode(SavedGame.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(read.id, old.id)
        XCTAssertNil(read.helped)
        XCTAssertNil(read.setUp)
        XCTAssertTrue(read.countsAsBeatingRival, "an old win counts as it always did")
    }

    // MARK: E1: the Ashen King and draws

    func testTheAshenKingHearsNoDrawBeforeMoveThirty() {
        XCTAssertFalse(MatchController.rivalHearsDraw(level: .grandmaster, moveNumber: 1))
        XCTAssertFalse(MatchController.rivalHearsDraw(level: .grandmaster, moveNumber: 29))
        XCTAssertTrue(MatchController.rivalHearsDraw(level: .grandmaster, moveNumber: 30))
        for level in MatchController.Level.allCases where level != .grandmaster {
            XCTAssertTrue(MatchController.rivalHearsDraw(level: level, moveNumber: 1), "\(level) hears one any time")
        }
    }

    func testTheAshenKingOnlyTakesADrawWhenHeIsNotBetter() {
        let king = MatchController.Level.grandmaster.drawAcceptMargin
        XCTAssertTrue(MatchController.rivalTakesDraw(evaluation: .centipawns(0), rival: .black, margin: king), "dead level")
        XCTAssertTrue(MatchController.rivalTakesDraw(evaluation: .centipawns(40), rival: .black, margin: king), "he is worse")
        XCTAssertFalse(MatchController.rivalTakesDraw(evaluation: .centipawns(-1), rival: .black, margin: king),
                       "better by a hundredth of a pawn: he plays on")
        XCTAssertFalse(MatchController.rivalTakesDraw(evaluation: .centipawns(10), rival: .white, margin: king))
        XCTAssertFalse(MatchController.rivalTakesDraw(evaluation: nil, rival: .black, margin: king))
    }

    func testTheAshenKingRefusesAnEarlyDrawEvenWhenLevel() async {
        let match = MatchController(engine: FakeEngine(score: 0), sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .white, level: .grandmaster))
        tapMove(match, "e2e4")
        await waitUntil("the King answers and the engine looks again") {
            match.game.plyCount == 2 && match.evaluation != nil
        }
        XCTAssertEqual(match.moveNumber, 2)
        XCTAssertFalse(match.offerDraw(), "move 2: he doesn't hear it")
        XCTAssertNil(match.outcome)
    }

    // MARK: E2: no Talk it through against the King

    func testNoTalkItThroughAgainstTheAshenKing() {
        let king = MatchController(engine: nil, sounds: nil)
        king.start(.init(opponent: .computer, playerColor: .white, level: .grandmaster))
        XCTAssertFalse(king.canTalkItThrough)
        XCTAssertNil(king.talkSession())

        let lionheart = MatchController(engine: nil, sounds: nil)
        lionheart.start(.init(opponent: .computer, playerColor: .white, level: .expert))
        XCTAssertTrue(lionheart.canTalkItThrough)
    }

    // MARK: Q6: sound sacrifices

    func testAMoveWithinHalfAPawnOfTheBestIsNeverAMistakeOrABlunder() {
        // The report's own case: a bishop sacrifice at +3.2 where the engine's move is +3.5.
        XCTAssertEqual(MoveReview.grade(before: .centipawns(350), after: .centipawns(320), playedBest: false,
                                        materialLoss: 3), .inaccuracy)
        // The Greek gift: +1.2 against a best move of +1.5.
        XCTAssertEqual(MoveReview.grade(before: .centipawns(150), after: .centipawns(120), playedBest: false,
                                        materialLoss: 2), .inaccuracy)
        // Exactly half a pawn below is still inside.
        let edge = MoveReview.grade(before: .centipawns(100), after: .centipawns(50), playedBest: false, materialLoss: 3)
        XCTAssertFalse([.mistake, .blunder].contains(edge))
        for material in 0...9 {
            for drop in stride(from: 0, through: 50, by: 5) {
                for before in [-600, -150, 0, 80, 300, 900] {
                    let grade = MoveReview.grade(before: .centipawns(before), after: .centipawns(before - drop),
                                                 playedBest: false, materialLoss: material)
                    XCTAssertFalse([.mistake, .blunder].contains(grade),
                                   "\(before) to \(before - drop), \(material) down, was called \(grade)")
                }
            }
        }
    }

    func testARealBlunderIsStillABlunder() {
        // Past half a pawn, giving a piece away is what it was.
        XCTAssertEqual(MoveReview.grade(before: .centipawns(50), after: .centipawns(-250), playedBest: false,
                                        materialLoss: 3), .blunder)
        XCTAssertEqual(MoveReview.grade(before: .centipawns(-1009), after: .centipawns(-1204), playedBest: false,
                                        materialLoss: 3), .blunder)
        // Walking into a forced mate is a blunder however close the numbers look.
        XCTAssertEqual(MoveReview.grade(before: .centipawns(-1990), after: .mate(-2), playedBest: false), .blunder)
    }

    // MARK: Q7: "wins your queen"

    private func review(_ grade: MoveReview.Grade, played: String, fen: String, best: String? = nil,
                        reply: String? = nil) -> MoveReview {
        let fenAfter = TrainingChess.fen(after: [played], from: fen)
        return MoveReview(id: 1, grade: grade, played: Notation.san(of: played, fen: fen) ?? played,
                          best: best.flatMap { Notation.san(of: $0, fen: fen) }, evaluation: .centipawns(-150),
                          fenBefore: fen, fenAfter: fenAfter, playedUCI: played, bestUCI: best,
                          before: .centipawns(60), reply: reply, fenEarlier: nil)
    }

    func testAnEvenQueenTradeIsNotAHungQueen() {
        // Queen takes queen on d8, rook takes back: queens were swapped, nothing was hung.
        let fen = "r2q2k1/ppp2ppp/8/8/8/8/PPP2PPP/3Q2K1 w - - 0 1"
        let found = MomentFinder.find(in: review(.mistake, played: "d1d8", fen: fen, best: "d1e2", reply: "a8d8"))
        XCTAssertNotEqual(found?.kind, .hungPiece)
    }

    func testBishopForKnightIsNotAHungBishop() {
        // Bishop takes the knight on c6, the b-pawn takes back.
        let fen = "r1bqkbnr/pppp1ppp/2n5/1B2p3/4P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 0 4"
        let found = MomentFinder.find(in: review(.mistake, played: "b5c6", fen: fen, best: "e1g1", reply: "b7c6"))
        XCTAssertNotEqual(found?.kind, .hungPiece)
    }

    func testWinningTheExchangeIsNotAHungBishop() {
        // Bishop takes the rook on a8, the queen takes back: White came out two points ahead.
        let fen = "r2qk3/8/8/8/8/5B2/8/4K3 w - - 0 1"
        let found = MomentFinder.find(in: review(.mistake, played: "f3a8", fen: fen, best: "e1e2", reply: "d8a8"))
        XCTAssertNotEqual(found?.kind, .hungPiece)
    }

    func testAQueenForAPawnIsStillAHungQueen() {
        // Queen takes the defended pawn on d5, the e6 pawn takes the queen.
        let fen = "4k3/8/4p3/3p4/8/8/8/3QK3 w - - 0 1"
        let found = MomentFinder.find(in: review(.blunder, played: "d1d5", fen: fen, best: "e1e2", reply: "e6d5"))
        XCTAssertEqual(found?.kind, .hungPiece)
        XCTAssertEqual(found?.values["piece"], "queen")
        XCTAssertEqual(found?.values["square"], "d5")
    }

    func testAPieceLeftWhereItCanBeTakenIsStillNamed() {
        // 1.e4 e5 2.Nf3 Nc6 3.Bc4 h6, then 4.Ng5?? hxg5: nothing was taken on the way.
        let fen = "r1bqkbnr/pppp1pp1/2n4p/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 0 4"
        let found = MomentFinder.find(in: review(.mistake, played: "f3g5", fen: fen, best: "d2d3", reply: "h6g5"))
        XCTAssertEqual(found?.kind, .hungPiece)
        XCTAssertEqual(found?.values["piece"], "knight")
    }

    func testMaterialLostCountsWhatWasTakenAndWhatCanBeTakenBack() throws {
        func lost(_ fen: String, _ played: String, _ reply: String) throws -> Int {
            let before = try XCTUnwrap(BoardGeometry(fen: fen))
            let after = before.applying(uci: played)
            return MomentFinder.materialLost(to: reply, before: before, after: after, me: .white)
        }
        XCTAssertEqual(try lost("r2q2k1/ppp2ppp/8/8/8/8/PPP2PPP/3Q2K1 w - - 0 1", "d1d8", "a8d8"), 0, "queen for queen")
        XCTAssertEqual(try lost("r2qk3/8/8/8/8/5B2/8/4K3 w - - 0 1", "f3a8", "d8a8"), -2, "bishop for rook")
        XCTAssertEqual(try lost("4k3/8/4p3/3p4/8/8/8/3QK3 w - - 0 1", "d1d5", "e6d5"), 8, "queen for pawn")
        // A knight left to a pawn with nothing covering g5: three points down.
        XCTAssertEqual(try lost("4k3/8/7p/8/8/5N2/8/3QK3 w - - 0 1", "f3g5", "h6g5"), 3)
        // The same with the queen on d2 covering g5: she takes the pawn back, two points down.
        XCTAssertEqual(try lost("4k3/8/7p/8/8/5N2/3Q4/4K3 w - - 0 1", "f3g5", "h6g5"), 2)
    }
}
