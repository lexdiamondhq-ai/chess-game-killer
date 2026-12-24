import ChessKit
import SwiftUI
import XCTest
@testable import ChessGameKiller

/// "Rivals with souls" (Alex's pick B, 2026-11-28): each rival fights his own way, speaks in one
/// voice, remembers the last game, names the piece he takes, asks before he gives up, and has
/// three marks to earn. The rivals' strength is checked by self-play (`scripts/rival-bench`);
/// here, that the app reads a move, picks one and tells of it the way that bench does.
@MainActor
final class RivalSoulTests: XCTestCase {

    /// The rival page's dark band behind the close button: nothing while the picture fills the
    /// top, whole before the page's words reach the button, and never out of 0...1.
    func testTheRivalPageTopBandComesInAsThePictureLeaves() {
        XCTAssertEqual(RivalPage.topBandOpacity(heroTop: 0), 0)
        XCTAssertEqual(RivalPage.topBandOpacity(heroTop: 40), 0, "pulled down")
        XCTAssertEqual(RivalPage.topBandOpacity(heroTop: -200), 0)
        XCTAssertEqual(RivalPage.topBandOpacity(heroTop: -245), 0.5, accuracy: 0.001)
        XCTAssertEqual(RivalPage.topBandOpacity(heroTop: -280), 1)
        XCTAssertEqual(RivalPage.topBandOpacity(heroTop: -900), 1)
    }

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

    private func fen(after moves: String...) -> String {
        let game = GameModel()
        for move in moves { XCTAssertTrue(game.playEngineMove(move), "\(move) should be legal") }
        return game.fen
    }

    private func traits(_ move: String, reply: String? = nil, in fen: String,
                        file: StaticString = #filePath, line: UInt = #line) throws -> MoveTraits {
        try XCTUnwrap(MoveTraits.of(move: move, reply: reply, fen: fen), "\(move) should be legal", file: file, line: line)
    }

    private func line(_ moves: String..., cp: Int) -> EngineLine {
        EngineLine(moves: moves, evaluation: .centipawns(cp))
    }

    private let start = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
    /// A bishop that can give itself up on h7 with check, or step quietly to e4.
    private let bishopAndKing = "6k1/5ppp/8/8/8/3B4/8/6K1 w - - 0 30"
    /// A queen that can check on d8 (the king steps out to h7), or step quietly up the file.
    private let queenAndKing = "6k1/5pp1/8/8/8/8/8/3Q2K1 w - - 0 30"
    /// An Italian game, White ready to castle.
    private let readyToCastle = "r1bqk1nr/pppp1ppp/2n5/2b1p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4"

    // MARK: Reading a move

    func testAMoveIsReadForWhatItIs() throws {
        let knight = try traits("g1f3", in: start)
        XCTAssertEqual(knight.kinds, [.knight, .develops, .approach])
        XCTAssertEqual(knight.piece, .knight)
        XCTAssertEqual(knight.advance, 2)
        XCTAssertEqual(knight.rank, 2)

        // A pawn to the middle. With the king still at home in front of it, it also counts as
        // thrown his way: the bench counts it so, and the two must agree.
        let pawn = try traits("e2e4", in: start)
        XCTAssertEqual(pawn.kinds, [.pawn, .centerPawn, .storm])
        XCTAssertEqual(pawn.rank, 3)
        XCTAssertEqual(try traits("a2a4", in: start).kinds, [.pawn], "a rook's pawn is far from the king and the middle")

        let queenOut = try traits("d1h5", in: fen(after: "e2e4", "e7e5"))
        XCTAssertEqual(queenOut.kinds, [.queen, .queenEarly, .approach])

        let castle = try traits("e1g1", in: readyToCastle)
        XCTAssertEqual(castle.kinds, [.castle, .king])

        // Black's moves are read from Black's side: forward is down the board.
        let reply = try traits("g8f6", in: fen(after: "e2e4"))
        XCTAssertEqual(reply.kinds, [.knight, .develops, .approach])
        XCTAssertEqual(reply.advance, 2)

        XCTAssertNil(MoveTraits.of(move: "e2e5", reply: nil, fen: start), "a move that isn't legal has no traits")
        XCTAssertNil(MoveTraits.of(move: "e7e5", reply: nil, fen: start), "nor has a move of the side that isn't to move")
    }

    func testASacrificeIsAPieceTheSearchExpectsToLose() throws {
        // Bxh7+ Kxh7: a bishop for a pawn.
        let given = try traits("d3h7", reply: "g8h7", in: bishopAndKing)
        XCTAssertEqual(given.kinds, [.capture, .check, .sacrifice, .approach, .nearKing])
        XCTAssertEqual(given.piece, .bishop)
        XCTAssertEqual(given.taken, .pawn)
        // The same move when nobody is expected to take back wins a pawn.
        let kept = try traits("d3h7", reply: "g8f8", in: bishopAndKing)
        XCTAssertFalse(kept.has(.sacrifice))
        XCTAssertTrue(kept.has(.winsMaterial))
        // Rook takes rook, king takes back: a trade, like for like.
        let trade = try traits("d1d8", reply: "e8d8", in: "3rk3/8/8/8/8/8/8/3RK3 w - - 0 40")
        XCTAssertTrue(trade.has(.trade))
        XCTAssertFalse(trade.has(.sacrifice))
        XCTAssertFalse(trade.has(.winsMaterial))
    }

    func testAPawnInFrontOfACastledKingLoosensHim() throws {
        // White has castled short: h3 moves a pawn from in front of his king, a3 doesn't.
        let castled = "r1bq1rk1/pppp1ppp/2n2n2/2b1p3/2B1P3/3P1N2/PPP2PPP/RNBQ1RK1 w - - 1 6"
        XCTAssertTrue(try traits("h2h3", in: castled).has(.loosensKing))
        XCTAssertFalse(try traits("a2a3", in: castled).has(.loosensKing))
        // A pawn past the middle beside the other king is a storm; a quiet step back is a retreat.
        let storm = try traits("g4g5", in: "6k1/5ppp/8/8/6P1/8/8/4K3 w - - 0 30")
        XCTAssertTrue(storm.has(.storm))
        XCTAssertEqual(storm.rank, 4)
        XCTAssertTrue(try traits("f3g1", in: fen(after: "g1f3", "d7d5")).has(.retreat))
    }

    func testTheStageOfAGameIsReadOffTheBoard() {
        XCTAssertEqual(GameStage.of(fen: start), .opening)
        XCTAssertEqual(GameStage.of(fen: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 13"), .middle,
                       "past move 12 with the pieces still on")
        XCTAssertEqual(GameStage.of(fen: "4k3/8/8/8/8/8/8/R3K2R w - - 0 5"), .end, "few pieces left is an endgame, however early")
        // Two queens and two rooks are 28: one more trade and it is an endgame.
        XCTAssertEqual(GameStage.of(fen: "3qk2r/8/8/8/8/8/8/3QK2R w - - 0 30"), .middle)
        XCTAssertEqual(GameStage.of(fen: "3qk3/8/8/8/8/8/8/3QK2R w - - 0 30"), .end)
    }

    // MARK: Choosing a move

    func testTheBerserkerGivesCheckWhereItCostsHimLittle() throws {
        let style = try XCTUnwrap(MatchController.Level.club.style)
        let near = [line("d1d2", cp: 30), line("d1d8", "g8h7", cp: 20)]
        XCTAssertEqual(style.choose(pick: "d1d2", lines: near, fen: queenAndKing), "d1d8",
                       "a check ten points off his own choice is his kind of move")
        let far = [line("d1d2", cp: 30), line("d1d8", "g8h7", cp: -60)]
        XCTAssertEqual(style.choose(pick: "d1d2", lines: far, fen: queenAndKing), "d1d2",
                       "ninety points off is too dear, even for a check")
        let better = [line("d1d2", cp: 30), line("d1d8", "g8h7", cp: 80)]
        XCTAssertEqual(style.choose(pick: "d1d2", lines: better, fen: queenAndKing), "d1d2",
                       "nor does his style make him play better than his search: a much stronger move stays unplayed")
        // A move he likes only a little more than his own isn't worth the change.
        let alike = [line("d1d2", cp: 30), line("d1d3", cp: 30)]
        XCTAssertEqual(style.choose(pick: "d1d2", lines: alike, fen: queenAndKing), "d1d2")
    }

    func testTheBerserkerPaysMoreForASacrificeThanForAnythingElse() throws {
        let style = try XCTUnwrap(MatchController.Level.club.style)
        let given = [line("d3e4", cp: 0), line("d3h7", "g8h7", cp: -80)]
        XCTAssertEqual(style.choose(pick: "d3e4", lines: given, fen: bishopAndKing), "d3h7",
                       "a piece given up may cost him most of a pawn")
        let dear = [line("d3e4", cp: 0), line("d3h7", "g8h7", cp: -90)]
        XCTAssertEqual(style.choose(pick: "d3e4", lines: dear, fen: bishopAndKing), "d3e4")
        // The same capture with nobody taking back is no sacrifice, and gets no such room.
        let pawn = [line("d3e4", cp: 0), line("d3h7", "g8f8", cp: -80)]
        XCTAssertEqual(style.choose(pick: "d3e4", lines: pawn, fen: bishopAndKing), "d3e4")
    }

    func testTheLionheartCastlesAndNeverGivesAPieceAway() throws {
        let style = try XCTUnwrap(MatchController.Level.expert.style)
        let lines = [line("d2d3", cp: 30), line("e1g1", cp: 20)]
        XCTAssertEqual(style.choose(pick: "d2d3", lines: lines, fen: readyToCastle), "e1g1")
        // The Berserker's bishop sacrifice, as near his own choice as can be: he still won't.
        let given = [line("d3e4", cp: 0), line("d3h7", "g8h7", cp: 0)]
        XCTAssertEqual(style.choose(pick: "d3e4", lines: given, fen: bishopAndKing), "d3e4")
        // And when the search itself picks the sacrifice, he plays the quiet move beside it.
        XCTAssertEqual(style.choose(pick: "d3h7", lines: [line("d3h7", "g8h7", cp: 0), line("d3e4", cp: -10)],
                                    fen: bishopAndKing), "d3e4")
    }

    func testTheHunterBringsOutAKnightAndTheCubGrabs() throws {
        let hunter = try XCTUnwrap(MatchController.Level.casual.style)
        XCTAssertEqual(hunter.choose(pick: "e2e4", lines: [line("e2e4", cp: 30), line("g1f3", cp: 25)], fen: start), "g1f3")
        let cub = try XCTUnwrap(MatchController.Level.beginner.style)
        XCTAssertEqual(cub.choose(pick: "d3e4", lines: [line("d3e4", cp: 0), line("d3h7", "g8h7", cp: -20)], fen: bishopAndKing),
                       "d3h7", "a capture with check: he takes it, whatever comes after")
    }

    func testAStyleLeavesTheSearchsMoveWhenItHasNothingToGoOn() throws {
        let style = try XCTUnwrap(MatchController.Level.club.style)
        XCTAssertEqual(style.choose(pick: "d1d2", lines: [], fen: queenAndKing), "d1d2", "no lines: his search's move")
        XCTAssertEqual(style.choose(pick: "d1d2", lines: [line("d1d8", cp: 30)], fen: queenAndKing), "d1d2",
                       "his own move isn't among the lines: nothing to measure the others by")
        XCTAssertEqual(RivalStyle().choose(pick: "d1d2", lines: [line("d1d2", cp: 0), line("d1d8", cp: 0)], fen: queenAndKing),
                       "d1d2", "a rival with no likings plays his search's move")
        XCTAssertEqual(RivalStyle.score(.mate(2)), 99_800)
        XCTAssertEqual(RivalStyle.score(.mate(-2)), -99_800)
        XCTAssertGreaterThan(RivalStyle.score(.mate(1)), RivalStyle.score(.mate(3)), "a sooner mate is worth more")
    }

    // MARK: Who each rival is

    func testEveryRivalHasFourDialsAndThreeHabits() {
        for level in MatchController.Level.allCases {
            let character = level.character
            XCTAssertEqual(character.dials.map(\.name), ["Aggression", "Risk", "Patience", "Endgames"], "\(level)")
            for dial in character.dials {
                XCTAssertFalse(dial.word.isEmpty, "\(level) \(dial.name)")
                XCTAssertTrue((0...1).contains(dial.amount), "\(level) \(dial.name)")
            }
            XCTAssertEqual(character.habits.count, 3, "\(level)")
            XCTAssertEqual(Set(character.habits).count, 3, "\(level)")
        }
        // The Ashen King has no style: the best move he finds, every time, at full strength.
        XCTAssertNil(MatchController.Level.grandmaster.style)
        for level in MatchController.Level.allCases where level != .grandmaster {
            XCTAssertNotNil(level.style, "\(level) has a way of his own")
        }
        // The Berserker's dials say what his style does: wild, and weak at the end.
        let berserker = MatchController.Level.club.character
        XCTAssertEqual(berserker.dials.first?.word, "Wild")
        XCTAssertEqual(berserker.habits.first, "Throws his pawns at your king")
    }

    /// Everyone shares one Stockfish, and the coach has often just looked at this very position,
    /// much deeper than a rival may. So a rival below full strength starts his move from an empty
    /// memory (Alex, 2026-12-24); the Ashen King, who is the whole engine, keeps his.
    func testOnlyTheAshenKingKeepsWhatTheEngineRemembers() {
        for level in MatchController.Level.allCases {
            for stage in GameStage.allCases {
                let settings = StockfishEngine.moveOptions(skill: level.search(in: stage).skill, lines: 4)
                XCTAssertEqual(settings.contains { $0.name == "Clear Hash" }, level != .grandmaster, "\(level) in the \(stage)")
                XCTAssertEqual(settings.first { $0.name == "MultiPV" }?.value, "4")
            }
        }
        // The skill stays inside what Stockfish takes.
        XCTAssertEqual(StockfishEngine.moveOptions(skill: 25, lines: 1).first { $0.name == "Skill Level" }?.value, "20")
        XCTAssertEqual(StockfishEngine.moveOptions(skill: -3, lines: 1).first { $0.name == "Skill Level" }?.value, "0")
    }

    func testARivalsStrengthFollowsTheStageOfTheGame() {
        // The Berserker is sharper than his level with the pieces on, and softer once they are gone.
        let berserker = MatchController.Level.club
        XCTAssertEqual(berserker.search(in: .opening).skill, 12)
        XCTAssertEqual(berserker.search(in: .middle).skill, 12)
        XCTAssertEqual(berserker.search(in: .end).skill, 9)
        XCTAssertEqual(berserker.search(in: .end).depth, 6)
        // The Lionheart is the other way round: his endgame is his best.
        XCTAssertGreaterThan(MatchController.Level.expert.search(in: .end).skill, MatchController.Level.expert.search(in: .middle).skill)
        // The Ashen King is the whole engine from the first move to the last.
        for stage in GameStage.allCases {
            XCTAssertEqual(MatchController.Level.grandmaster.search(in: stage).skill, 20)
            XCTAssertNil(MatchController.Level.grandmaster.search(in: stage).depth)
        }
        // In every stage the rivals still climb in their order.
        let levels = MatchController.Level.allCases
        for stage in GameStage.allCases {
            for (weaker, stronger) in zip(levels, levels.dropFirst()) {
                XCTAssertLessThan(weaker.search(in: stage).skill, stronger.search(in: stage).skill,
                                  "\(stronger) outplays \(weaker) in the \(stage)")
            }
        }
        XCTAssertEqual(berserker.search(at: start).skill, 12)
        XCTAssertEqual(berserker.search(at: bishopAndKing).skill, 9)
    }

    func testHisOwnKindOfMoveIsToldInHisWordsAndInPlainOnes() throws {
        let sacrifice = try traits("d3h7", reply: "g8h7", in: bishopAndKing)
        let way = try XCTUnwrap(MatchController.Level.club.way(of: sacrifice))
        XCTAssertEqual(way.line, "I do not need that bishop.")
        XCTAssertEqual(way.note, "He gives up a bishop to break in.")
        XCTAssertTrue(way.always, "a sacrifice is rare enough to point out every time")
        XCTAssertNil(MatchController.Level.grandmaster.way(of: sacrifice), "the Ashen King has no habits")

        let castle = try traits("e1g1", in: readyToCastle)
        XCTAssertEqual(MatchController.Level.casual.way(of: castle)?.note, "He hides his king, then waits.")
        XCTAssertEqual(MatchController.Level.expert.way(of: castle)?.note, "He locks his king away first.")
        XCTAssertNil(MatchController.Level.club.way(of: castle), "castling is not the Berserker's way")

        // A pawn on its fourth rank is on its way; over the middle it is thrown at the king.
        XCTAssertNil(MatchController.Level.club.way(of: try traits("e2e4", in: start)))
        let storm = try traits("g4g5", in: "6k1/5ppp/8/8/6P1/8/8/4K3 w - - 0 30")
        XCTAssertEqual(MatchController.Level.club.way(of: storm)?.note, "He throws his pawns at your king.")
        XCTAssertEqual(MatchController.Level.beginner.way(of: try traits("d1h5", in: fen(after: "e2e4", "e7e5")))?.note,
                       "His queen comes out too early.")
    }

    // MARK: In a game

    /// The Berserker steps his king up, the person pushes a pawn, and then the search settles on
    /// a quiet bishop move: he plays the sacrifice beside it, says so, and it is pointed out
    /// while the person answers.
    private func berserkerSacrifices() async throws -> MatchController {
        let position = try XCTUnwrap(Position(fen: bishopAndKing))
        // Scripted under the positions as the game itself writes them.
        let script = GameModel(position: position)
        let first = script.fen
        XCTAssertTrue(script.playEngineMove("g1g2"))
        XCTAssertTrue(script.playEngineMove("f7f6"))
        let engine = FakeEngine(scripted: [first: [line("g1g2", cp: 0)],
                                           script.fen: [line("d3e4", cp: 0), line("d3h7", "g8h7", cp: -60)]])
        let match = MatchController(engine: engine, sounds: nil)
        match.chance = { 0.1 }
        match.start(.init(opponent: .computer, playerColor: .black, level: .club), from: position)
        await waitUntil("the Berserker's first move") { match.game.plyCount == 1 }
        XCTAssertNil(match.rivalWay, "a king's step is nobody's way")
        tapMove(match, "f7f6")
        await waitUntil("the Berserker gives his bishop") { match.game.plyCount == 3 && match.rivalWay != nil }
        return match
    }

    func testTheBerserkerPlaysHisSacrificeAndItIsPointedOut() async throws {
        let match = try await berserkerSacrifices()
        XCTAssertEqual(match.game.lastPlayed?.uci, "d3h7")
        XCTAssertEqual(match.rivalWay?.note, "He gives up a bishop to break in.")
        XCTAssertEqual(match.rivalLine?.text, "I do not need that bishop.")
        // It is there to be answered: the person's move clears it.
        tapMove(match, "g8h7")
        XCTAssertNil(match.rivalWay)
    }

    func testHisFirstMoveDoesNotTalkOverHisGreeting() async {
        // The Lionheart opens with a pawn to the middle: it is pointed out as his way, but his
        // greeting, which may be about the last game, keeps his line.
        let engine = FakeEngine(scripted: [GameModel().fen: [line("e2e4", cp: 30)]])
        let match = MatchController(engine: engine, sounds: nil)
        match.chance = { 0.1 }
        match.start(.init(opponent: .computer, playerColor: .black, level: .expert))
        let hello = match.rivalLine
        XCTAssertNotNil(hello)
        await waitUntil("the Lionheart opens") { match.game.plyCount == 1 }
        XCTAssertEqual(match.rivalWay?.note, "He takes the middle and keeps it.")
        XCTAssertEqual(match.rivalLine, hello, "his greeting is still his line")
    }

    func testTheAshenKingPlaysHisSearchsMove() async throws {
        let position = try XCTUnwrap(Position(fen: bishopAndKing))
        let engine = FakeEngine(scripted: [GameModel(position: position).fen: [line("d3e4", cp: 0), line("d3h7", "g8h7", cp: 0)]])
        let match = MatchController(engine: engine, sounds: nil)
        match.start(.init(opponent: .computer, playerColor: .black, level: .grandmaster), from: position)
        await waitUntil("the Ashen King moves") { match.game.plyCount == 1 }
        XCTAssertEqual(match.game.lastPlayed?.uci, "d3e4")
        XCTAssertNil(match.rivalWay)
    }

    func testHeRemembersTheLastGame() {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.chance = { 0.1 }
        match.lastMeeting = { level in level == .club ? RivalMemory(ending: .playerLost, moves: 24) : nil }
        match.start(.init(opponent: .computer, playerColor: .white, level: .club))
        XCTAssertEqual(match.rivalLine?.text, "Last time you lasted 24 moves. Do better.")
        // A rival never played has only his greeting.
        match.start(.init(opponent: .computer, playerColor: .white, level: .beginner))
        XCTAssertEqual(match.rivalLine?.text, "A new one! Mother, can I keep it?")
    }

    func testWhatHeRemembersIsTheLastFinishedGameAgainstHim() {
        func game(_ result: SavedGame.Result, _ level: MatchController.Level?, moves: Int, source: String? = nil) -> SavedGame {
            SavedGame(id: UUID(), date: .now, opponent: level?.rival.name ?? "Friend", level: level?.rawValue,
                      playerIsWhite: true, result: result, accuracy: nil, positions: [],
                      moves: Array(repeating: "e4", count: moves * 2), moments: [], source: source)
        }
        // Newest first, as the saved games are kept.
        let games = [game(.unfinished, .club, moves: 4), game(.win, nil, moves: 30), game(.loss, .club, moves: 24),
                     game(.win, .club, moves: 40), game(.draw, .beginner, moves: 51), game(.win, .expert, moves: 33, source: "lichess")]
        XCTAssertEqual(RivalMemory.of(.club, in: games), RivalMemory(ending: .playerLost, moves: 24),
                       "the unfinished game and the one against a person are passed over")
        XCTAssertEqual(RivalMemory.of(.beginner, in: games), RivalMemory(ending: .draw, moves: 51))
        XCTAssertNil(RivalMemory.of(.expert, in: games), "a game brought in from a chess site was not against him")
        XCTAssertNil(RivalMemory.of(.grandmaster, in: games))
        // Every rival has a first line for every ending, in two rows at most.
        for level in MatchController.Level.allCases {
            for ending in [RivalMemory.Ending.playerWon, .playerLost, .draw] {
                let lines = RivalVoice.greetings(for: level, after: RivalMemory(ending: ending, moves: 124))
                XCTAssertFalse(lines.isEmpty, "\(level) \(ending)")
                for line in lines { XCTAssertLessThanOrEqual(line.count, 48, line) }
            }
        }
    }

    func testHeNamesThePieceHeTakes() async {
        // 1. e4 d5 2. a3 dxe4: the Cub takes the king's pawn, which has earned a name.
        let engine = FakeEngine(scripted: [
            fen(after: "e2e4"): [line("d7d5", cp: 0)],
            fen(after: "e2e4", "d7d5", "a2a3"): [line("d5e4", cp: 0)],
        ])
        let match = MatchController(engine: engine, sounds: nil)
        match.chance = { 0.1 }
        match.pieceName = { start in start == .e2 ? "Vesper" : nil }
        match.start(.init(opponent: .computer, playerColor: .white, level: .beginner))
        tapMove(match, "e2e4")
        await waitUntil("the Cub answers") { match.game.plyCount == 2 }
        tapMove(match, "a2a3")
        await waitUntil("the Cub takes the pawn") { match.game.plyCount == 4 }
        XCTAssertEqual(match.game.lastPlayed?.uci, "d5e4")
        XCTAssertEqual(match.rivalLine?.text, "I caught Vesper! Mine now.")
    }

    func testAPieceWithNoNameIsJustAPiece() async {
        let engine = FakeEngine(scripted: [
            fen(after: "e2e4"): [line("d7d5", cp: 0)],
            fen(after: "e2e4", "d7d5", "a2a3"): [line("d5e4", cp: 0)],
        ])
        let match = MatchController(engine: engine, sounds: nil)
        match.chance = { 0.1 }
        match.pieceName = { _ in nil }
        match.start(.init(opponent: .computer, playerColor: .white, level: .beginner))
        tapMove(match, "e2e4")
        await waitUntil("the Cub answers") { match.game.plyCount == 2 }
        tapMove(match, "a2a3")
        await waitUntil("the Cub takes the pawn") { match.game.plyCount == 4 }
        XCTAssertEqual(match.rivalLine?.text.contains("Vesper"), false)
    }

    // MARK: Giving up

    /// A game the rival finds hopeless on the person's every turn, with him asking first.
    private func hopelessRival() async -> MatchController {
        let match = MatchController(engine: FakeEngine(score: 2000), sounds: SilentSounds())
        match.rivalAsksBeforeResigning = true
        match.chance = { 0.1 }
        match.start(.init(opponent: .computer, playerColor: .white, level: .club))
        await waitUntil("the first look at the position") { match.evaluation != nil }
        XCTAssertFalse(match.rivalAsksToYield, "one bad look isn't enough to ask")
        tapMove(match, "e2e4")
        await waitUntil("the rival asks to give up") { match.rivalAsksToYield }
        return match
    }

    func testABeatenRivalAsksAndTheWinCanBeTaken() async {
        let match = await hopelessRival()
        XCTAssertNil(match.outcome, "he asks; the game is not over until the person says so")
        XCTAssertEqual(match.rivalLine?.text, "I am beaten. End it, or let me go.")
        XCTAssertEqual(match.rivalLine?.isAnswer, true, "his question shows even with Rival banter off")
        match.acceptYield()
        XCTAssertEqual(match.outcome, .resigned(loser: .black))
        XCTAssertEqual(match.winner, .white)
        XCTAssertFalse(match.rivalAsksToYield)
    }

    func testABeatenRivalPlaysOnWhenToldToAndDoesNotAskAgain() async {
        let match = await hopelessRival()
        match.refuseYield()
        XCTAssertFalse(match.rivalAsksToYield)
        XCTAssertNil(match.outcome)
        XCTAssertEqual(match.rivalLine?.text, "Good. I die standing!")
        // Two more hopeless turns: he keeps playing, and keeps quiet about it.
        let moves = match.game.plyCount
        tapMove(match, "d2d4")
        await waitUntil("the rival answers and the position is looked at again") {
            match.game.plyCount == moves + 2 && !match.hints.isEmpty
        }
        XCTAssertFalse(match.rivalAsksToYield)
        XCTAssertNil(match.outcome)
        // Accepting what is no longer on offer does nothing.
        match.acceptYield()
        XCTAssertNil(match.outcome)
    }

    func testAMoveWhileHeAsksMeansPlayOn() async {
        let match = await hopelessRival()
        tapMove(match, "d2d4")
        XCTAssertFalse(match.rivalAsksToYield, "moving is an answer too")
        XCTAssertNil(match.outcome)
    }

    func testOnItsOwnAMatchStillResignsForTheRival() {
        // The app turns the question on (`MatchController.live`); a bare match keeps the old way.
        let match = MatchController(engine: FakeEngine(score: 2000), sounds: nil)
        XCTAssertFalse(match.rivalAsksBeforeResigning)
        XCTAssertEqual(match.hopelessAt, MatchController.resignThreshold)
    }

    // MARK: The three marks

    private func emptyDefaults(_ name: String) -> UserDefaults {
        let suite = "rival-souls-\(name)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    func testAWinEarnsTheMarksItDeserves() {
        XCTAssertEqual(RivalMarks.marks(helped: true, staked: false, fromTheStart: true), [.beat])
        XCTAssertEqual(RivalMarks.marks(helped: false, staked: false, fromTheStart: true), [.beat, .alone])
        XCTAssertEqual(RivalMarks.marks(helped: false, staked: true, fromTheStart: true), [.beat, .alone, .staked])
        XCTAssertEqual(RivalMarks.marks(helped: true, staked: true, fromTheStart: true), [.beat, .staked])
        XCTAssertEqual(RivalMarks.marks(helped: false, staked: true, fromTheStart: false), [.beat],
                       "a position set up in Analyze earns only the first mark")
        XCTAssertEqual(RivalMark.allCases.map(\.task),
                       ["Beat him", "Beat him with no help", "Beat him with a piece on the line"])
    }

    func testMarksAreKeptRivalByRival() {
        let defaults = emptyDefaults("kept")
        XCTAssertEqual(RivalMarks.earned(.club, defaults: defaults), [])
        XCTAssertEqual(RivalMarks.total(defaults: defaults), 0)
        XCTAssertEqual(RivalMarks.note([.beat, .alone], for: .club, defaults: defaults), [.beat, .alone])
        XCTAssertEqual(RivalMarks.earned(.club, defaults: defaults), [], "no mark stands on a rival who isn't beaten")
        defaults.set([MatchController.Level.club.rival.name.lowercased()], forKey: RivalBoardsEarned.key)
        XCTAssertEqual(RivalMarks.note([.beat, .staked], for: .club, defaults: defaults), [.staked], "only the new one is news")
        XCTAssertEqual(RivalMarks.note([.beat], for: .club, defaults: defaults), [])
        XCTAssertEqual(RivalMarks.earned(.club, defaults: defaults), [.beat, .alone, .staked])
        XCTAssertEqual(RivalMarks.earned(.beginner, defaults: defaults), [], "the Cub's marks are his own")
        XCTAssertEqual(RivalMarks.total(defaults: defaults), 3)
        // A rival beaten before the marks existed has his first mark already.
        let ladder = RivalLadder(beatenNames: ["the cub"])
        XCTAssertEqual(RivalMarks.earned(.beginner, defaults: defaults, ladder: ladder), [.beat])
    }

    func testANewMarkIsAPrizeWithItsCount() {
        let defaults = emptyDefaults("prize")
        let first = UUID()
        // A first win: his coin tells of it, so the marks add no row of their own.
        RivalMarks.count(win: [.beat], over: .club, in: first, defaults: defaults)
        XCTAssertEqual(RivalMarks.won(in: first), [])
        // The game is saved next, and he is among the rivals beaten.
        defaults.set([MatchController.Level.club.rival.name.lowercased()], forKey: RivalBoardsEarned.key)
        XCTAssertEqual(RivalMarks.earned(.club, defaults: defaults), [.beat])
        // The next win, alone and with a piece on the line: two rows, counted as they arrive.
        let second = UUID()
        RivalMarks.count(win: [.beat, .alone, .staked], over: .club, in: second, defaults: defaults)
        let rows = RivalMarks.won(in: second)
        XCTAssertEqual(rows, [RivalMarkWon(level: .club, mark: .alone, earned: 2),
                              RivalMarkWon(level: .club, mark: .staked, earned: 3)])
        XCTAssertEqual(rows.first?.note, "2 of 3 marks against the Berserker")
        XCTAssertEqual(rows.last?.note, "All 3 marks against the Berserker")
        XCTAssertEqual(RivalMarks.won(in: first), [], "only the newest game's marks are news")
        // Counted again (the summary opened twice), the rows stay as they were.
        RivalMarks.count(win: [.beat, .alone, .staked], over: .club, in: second, defaults: defaults)
        XCTAssertEqual(RivalMarks.won(in: second), rows)
        // A third win earns nothing new.
        let third = UUID()
        RivalMarks.count(win: [.beat, .alone], over: .club, in: third, defaults: defaults)
        XCTAssertEqual(RivalMarks.won(in: third), [])

        // A game that is not saved on the device (the tests, CI's pictures) hands its marks
        // over all the same, and writes none.
        let unsaved = emptyDefaults("unsaved")
        let shown = UUID()
        RivalMarks.count(win: [.beat, .alone], over: .beginner, in: shown, keep: false, defaults: unsaved)
        XCTAssertEqual(RivalMarks.won(in: shown), [RivalMarkWon(level: .beginner, mark: .alone, earned: 2)])
        XCTAssertEqual(RivalMarks.earned(.beginner, defaults: unsaved), [], "nothing was written")

        // The marks come after the coin among a game's prizes, each its own.
        let prizes = Prize.all(rating: nil, hero: nil, news: [], coin: RivalCoinWon(level: .club, beaten: 3), marks: rows)
        XCTAssertEqual(prizes.map(\.id), ["coin-2", "mark-2-alone", "mark-2-staked"])
        XCTAssertEqual(prizes.last?.feel, .gift)
    }

    func testHintsOnTheBoardAreHelp() async {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        match.showBestMoves = false
        match.start(.init(opponent: .computer, playerColor: .white, level: .beginner))
        await waitUntil("the position is looked at") { match.evaluation != nil }
        XCTAssertFalse(match.hadHelp, "with hints off, nothing has helped yet")
        match.showBestMoves = true
        XCTAssertFalse(match.hints.isEmpty)
        XCTAssertTrue(match.sawHints)
        XCTAssertTrue(match.hadHelp, "a hint on the board is help, like a move taken back")
        // A new game starts with a clean slate.
        match.showBestMoves = false
        match.start(.init(opponent: .computer, playerColor: .white, level: .beginner))
        XCTAssertFalse(match.hadHelp)
    }

    func testMoveTraitsRejectsInvalidPromotionAndOpponentMove() {
        let promotionFEN = "7k/P7/8/8/8/8/8/K7 w - - 0 1"
        XCTAssertNil(MoveTraits.of(move: "a7a8k", reply: nil, fen: promotionFEN))
        XCTAssertNotNil(MoveTraits.of(move: "a7a8q", reply: nil, fen: promotionFEN))
    }

    // MARK: Pictures

    func testPictures() async throws {
        // His page: a rival played before, with two of his marks earned.
        func game(_ result: SavedGame.Result, moves: Int, day: Double) -> SavedGame {
            SavedGame(id: UUID(), date: Date.now.addingTimeInterval(-day * 86_400), opponent: "The Berserker",
                      level: MatchController.Level.club.rawValue, playerIsWhite: true, result: result, accuracy: 80,
                      positions: [], moves: Array(repeating: "e4", count: moves * 2), moments: [])
        }
        let games = [game(.loss, moves: 24, day: 0), game(.win, moves: 41, day: 1), game(.loss, moves: 33, day: 2),
                     game(.loss, moves: 19, day: 4), game(.draw, moves: 60, day: 6)]
        let beaten = RivalLadder(beatenNames: ["the cub", "the hunter", "the berserker"])
        RivalMarks.note([.beat, .alone], for: .club)
        defer { UserDefaults.standard.removeObject(forKey: RivalMarks.key) }
        try snapshot("souls-page-berserker", view: RivalPage(level: .club, games: games, ladder: beaten, play: {}), wait: 2)
        try snapshot("souls-page-cub-new", view: RivalPage(level: .beginner, games: [], ladder: RivalLadder(beatenNames: []), play: {}), wait: 2)
        try snapshot("souls-page-king-locked",
                     view: RivalPage(level: .grandmaster, games: [], ladder: RivalLadder(beatenNames: []), play: nil), wait: 2)
        try snapshot("souls-page-lionheart", view: RivalPage(level: .expert, games: [], ladder: beaten, play: {}), wait: 2)
        // The foot of the page: what he remembers and his three marks, above the pinned button.
        try snapshot("souls-page-berserker-end", view: RivalPage(level: .club, games: games, ladder: beaten, play: {}),
                     wait: 2, atItsEnd: true)
        try snapshot("souls-page-king-locked-end",
                     view: RivalPage(level: .grandmaster, games: [], ladder: RivalLadder(beatenNames: []), play: nil),
                     wait: 2, atItsEnd: true)

        // A new mark as a row of the summary.
        let theme = BoardTheme.named(.gilded)
        try snapshot("souls-mark-row", view: ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 10) {
                CoinPrizeRow(coin: RivalCoinWon(level: .club, beaten: 3), theme: theme)
                MarkPrizeRow(won: RivalMarkWon(level: .club, mark: .alone, earned: 2), theme: theme)
                MarkPrizeRow(won: RivalMarkWon(level: .club, mark: .staked, earned: 3), theme: theme)
            }
            .padding(20)
        }
        .environment(\.colorScheme, .dark), wait: 2)

        // His card on the game screen: his own words as the sacrifice lands, then what it was.
        let match = try await berserkerSacrifices()
        let card = ZStack {
            Color.black.ignoresSafeArea()
            ExecutivePlate(match: match, theme: theme, color: .white)
                .frame(height: 88)
                .padding(.horizontal, 16)
        }
        .environment(\.colorScheme, .dark)
        try snapshot("souls-card-his-words", view: card, wait: 1)
        // His line stays a few seconds; then the card says what the move was.
        await waitUntil("his line has had its moment") { match.rivalLine == nil }
        XCTAssertNotNil(match.rivalWay)
        try snapshot("souls-card-his-way", view: card, wait: 1)

        // With Rival banter off he keeps his taunts to himself too.
        let quiet = MatchController(engine: FakeEngine(), sounds: nil)
        quiet.start(.init(opponent: .computer, playerColor: .white, level: .club))
        UserDefaults.standard.set(false, forKey: "rivalBanter")
        defer { UserDefaults.standard.removeObject(forKey: "rivalBanter") }
        try snapshot("souls-card-banter-off", view: ZStack {
            Color.black.ignoresSafeArea()
            ExecutivePlate(match: quiet, theme: theme, color: .black)
                .frame(height: 88)
                .padding(.horizontal, 16)
        }
        .environment(\.colorScheme, .dark), wait: 1)
    }

    /// Pictures `view` on a screen of its own, scrolled to its end first when `atItsEnd`.
    private func snapshot(_ name: String, view: some View, wait: TimeInterval, atItsEnd: Bool = false) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        if atItsEnd, let scroll = Self.scrollViews(in: window).max(by: { $0.contentSize.height < $1.contentSize.height }) {
            let top = -scroll.adjustedContentInset.top
            let end = max(top, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
            scroll.setContentOffset(CGPoint(x: 0, y: end), animated: false)
            RunLoop.main.run(until: Date().addingTimeInterval(1))
        }
        window.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let data = image.pngData() {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        window.rootViewController?.presentedViewController?.dismiss(animated: false)
        window.isHidden = true
    }

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap { scrollViews(in: $0) }
    }
}
