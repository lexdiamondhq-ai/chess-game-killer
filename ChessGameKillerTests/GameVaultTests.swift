import XCTest
@testable import ChessGameKiller

/// Saved games survive an update and a file that can't be fully read: a game written by
/// another build still loads, one broken game doesn't cost the others, and nothing this build
/// couldn't read is ever written over.
@MainActor
final class GameVaultTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("vault-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private var url: URL { folder.appendingPathComponent("games.json") }

    /// Two games as an early build wrote them: nothing but what a game had from the start. No
    /// `bestLine`, `reply` or engine scores on a move, no `rewritten`, `clock`, `source`,
    /// `graded`, `helped` or `setUp` on a game. Dates are seconds since 2001, as the app writes them.
    private static let fromAnEarlyBuild = """
    [{"id":"0E4B9A4C-6E6B-4F3A-9C8C-5B1E2D3F4A5B","date":786000000,"opponent":"Pulse","level":3,"playerIsWhite":true,
      "result":"win","accuracy":88,
      "positions":["rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
                   "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1",
                   "rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2"],
      "moves":["e4","e5"],
      "moments":[{"ply":1,"grade":"best","san":"e4","uci":"e2e4","byWhite":true,
                  "fenBefore":"rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
                  "fenAfter":"rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1",
                  "before":0.05,"after":0.06}]},
     {"id":"1F5CAB5D-7F7C-4A4B-8D9D-6C2F3E4A5B6C","date":785000000,"opponent":"Friend","playerIsWhite":false,
      "result":"draw",
      "positions":["rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
                   "rnbqkbnr/pppppppp/8/8/3P4/8/PPP1PPPP/RNBQKBNR b KQkq - 0 1"],
      "moves":["d4"],
      "moments":[]}]
    """

    // MARK: Games from other builds

    func testGamesFromAnEarlyBuildAllLoad() throws {
        try Data(Self.fromAnEarlyBuild.utf8).write(to: url)

        let games = GameVault.load(from: url)
        XCTAssertEqual(games.count, 2, "Every game, not only the ones with the newest fields")
        let first = try XCTUnwrap(games.first)
        XCTAssertEqual(first.id, UUID(uuidString: "0E4B9A4C-6E6B-4F3A-9C8C-5B1E2D3F4A5B"))
        XCTAssertEqual(first.date, Date(timeIntervalSinceReferenceDate: 786_000_000))
        XCTAssertEqual(first.opponent, "Pulse")
        XCTAssertEqual(first.level, 3)
        XCTAssertEqual(first.result, .win)
        XCTAssertEqual(first.accuracy, 88)
        XCTAssertEqual(first.moves, ["e4", "e5"])
        XCTAssertEqual(first.positions.count, 3)
        XCTAssertEqual(first.rewritten, [])
        XCTAssertNil(first.clock)
        XCTAssertNil(first.source)
        XCTAssertNil(first.graded)
        XCTAssertNil(first.helped)
        XCTAssertNil(first.setUp)
        XCTAssertTrue(first.countsAsBeatingRival, "An old win counts as it always did")
        let moment = try XCTUnwrap(first.moments.first)
        XCTAssertEqual(first.moments.count, 1)
        XCTAssertEqual(moment.ply, 1)
        XCTAssertEqual(moment.moveGrade, .best)
        XCTAssertEqual(moment.uci, "e2e4")
        XCTAssertEqual(moment.bestLine, [])
        XCTAssertNil(moment.reply)
        XCTAssertNil(moment.beforeEval)
        XCTAssertEqual(moment.after, 0.06)

        XCTAssertEqual(games[1].result, .draw)
        XCTAssertNil(games[1].level)
        XCTAssertNil(games[1].accuracy)
        XCTAssertFalse(games[1].playerIsWhite)

        XCTAssertTrue(ProgressFile.asides(for: url).isEmpty, "Everything read: nothing to keep aside")
        XCTAssertEqual(try Data(contentsOf: url), Data(Self.fromAnEarlyBuild.utf8))
    }

    /// The trap itself: every field that has a default in the code may be missing from the file.
    func testAGameWithOnlyWhatAGameNeedsStillLoads() throws {
        let full = RewindSample.game(id: UUID())
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(full)) as? [String: Any])
        for key in ["rewritten", "moments", "result", "accuracy", "level", "clock", "source", "sourceID", "opponentRating",
                    "graded", "helped", "setUp"] {
            json.removeValue(forKey: key)
        }
        let read = try JSONDecoder().decode(SavedGame.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(read.id, full.id)
        XCTAssertEqual(read.moves, full.moves)
        XCTAssertEqual(read.positions, full.positions)
        XCTAssertEqual(read.rewritten, [])
        XCTAssertEqual(read.moments, [])
        XCTAssertEqual(read.result, .unfinished, "A game with no result counts for nothing")
    }

    func testAMomentWithOnlyTheMoveStillLoads() throws {
        let json = """
        {"ply":2,"san":"e5","uci":"e7e5",
         "fenBefore":"rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1",
         "fenAfter":"rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2"}
        """
        let moment = try JSONDecoder().decode(SavedMoment.self, from: Data(json.utf8))
        XCTAssertEqual(moment.ply, 2)
        XCTAssertFalse(moment.byWhite, "Black was to move in the position before")
        XCTAssertEqual(moment.moveGrade, .good)
        XCTAssertEqual(moment.bestLine, [])
        XCTAssertEqual(moment.before, 0)
        XCTAssertEqual(moment.after, 0)
        XCTAssertNil(moment.best)
        XCTAssertNil(moment.afterEval)
    }

    /// What a newer build may write: a field this one has never heard of, a result and an
    /// engine score in a shape it doesn't know. The game is read; only the detail is lost.
    func testAGameFromANewerBuildStillLoads() throws {
        let full = RewindSample.game(id: UUID())
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(full)) as? [String: Any])
        json["tags"] = ["sharp", "long"]
        json["result"] = "abandoned"
        json["clock"] = 300
        var moments = try XCTUnwrap(json["moments"] as? [[String: Any]])
        moments[0]["afterEval"] = ["tablebase": ["_0": "win"]]
        moments[0]["nodes"] = 123_456
        json["moments"] = moments
        let read = try JSONDecoder().decode(SavedGame.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(read.id, full.id)
        XCTAssertEqual(read.moments.count, full.moments.count)
        XCTAssertNil(read.moments[0].afterEval)
        XCTAssertEqual(read.result, .unfinished)
        XCTAssertNil(read.clock)
    }

    /// A game goes to disk and comes back the same, engine scores and all, and the scores keep
    /// the shape they have always had on disk.
    func testAGameWrittenNowReadsBackTheSame() throws {
        var game = RewindSample.game(id: UUID(), date: Date(timeIntervalSinceReferenceDate: 787_000_000))
        game.moments[0].beforeEval = .centipawns(35)
        game.moments[0].afterEval = .mate(-3)
        game.moments[0].reply = "e7e5"
        game.rewritten = [11, 15]
        game.clock = "3+2"
        game.helped = true
        let data = try JSONEncoder().encode([game])
        XCTAssertEqual(try JSONDecoder().decode([SavedGame].self, from: data), [game])
        XCTAssertEqual(try JSONDecoder().decode(Evaluation.self, from: Data(#"{"centipawns":{"_0":35}}"#.utf8)), .centipawns(35))
        XCTAssertEqual(try JSONDecoder().decode(Evaluation.self, from: Data(#"{"mate":{"_0":-3}}"#.utf8)), .mate(-3))
    }

    // MARK: A game that can't be read

    func testOneUnreadableGameDoesNotCostTheOthers() throws {
        let kept = RewindSample.game(id: UUID())
        let broken = RewindSample.game(id: UUID())
        let other = RewindSample.game(id: UUID())
        let data = try JSONEncoder().encode([kept, broken, other])
        var objects = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        // A game with no moves to show: nothing can stand in for those.
        objects[1].removeValue(forKey: "moves")
        let original = try JSONSerialization.data(withJSONObject: objects)
        try original.write(to: url)

        let games = GameVault.load(from: url)
        XCTAssertEqual(games.map(\.id), [kept.id, other.id])

        // The whole file, broken game included, is kept aside before any save can drop that game.
        let asides = ProgressFile.asides(for: url)
        XCTAssertEqual(asides.count, 1)
        let aside = try XCTUnwrap(asides.first)
        XCTAssertTrue(aside.lastPathComponent.hasPrefix("games.unreadable-"), aside.lastPathComponent)
        XCTAssertEqual(try Data(contentsOf: aside), original)
        XCTAssertEqual(try Data(contentsOf: url), original, "The games file itself is left as it was")

        // The next game saved writes the shorter list, and the copy still holds all three.
        let vault = GameVault(games: games, fileURL: url)
        let new = RewindSample.game(id: UUID())
        vault.record(new)
        vault.waitUntilSaved()
        XCTAssertEqual(GameVault.load(from: url).map(\.id), [new.id, kept.id, other.id])
        XCTAssertEqual(try Data(contentsOf: aside), original)
        XCTAssertEqual(ProgressFile.asides(for: url).count, 1, "The file reads in full now: no further copy")
    }

    func testOpeningTheAppAgainKeepsNoSecondCopyOfTheSameFile() throws {
        let data = try JSONEncoder().encode([RewindSample.game(id: UUID()), RewindSample.game(id: UUID())])
        var objects = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        objects[0].removeValue(forKey: "positions")
        try JSONSerialization.data(withJSONObject: objects).write(to: url)

        XCTAssertEqual(GameVault.load(from: url).count, 1)
        XCTAssertEqual(GameVault.load(from: url).count, 1)
        XCTAssertEqual(GameVault.load(from: url).count, 1)
        XCTAssertEqual(ProgressFile.asides(for: url).count, 1)
    }

    /// One graded move that can't be read costs that move only, and the file is still copied
    /// aside, because the next save writes the game without it.
    func testOneUnreadableMomentDoesNotCostTheGame() throws {
        let game = RewindSample.game(id: UUID())
        let data = try JSONEncoder().encode([game])
        var objects = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        var moments = try XCTUnwrap(objects[0]["moments"] as? [[String: Any]])
        moments[2].removeValue(forKey: "fenBefore")
        objects[0]["moments"] = moments
        let original = try JSONSerialization.data(withJSONObject: objects)
        try original.write(to: url)

        let games = GameVault.load(from: url)
        XCTAssertEqual(games.map(\.id), [game.id])
        XCTAssertEqual(games.first?.moments.count, game.moments.count - 1)
        XCTAssertEqual(try ProgressFile.asides(for: url).map { try Data(contentsOf: $0) }, [original])
    }

    // MARK: A file that can't be read

    func testAFileThatCantBeReadIsMovedAsideNotOverwritten() throws {
        let garbage = Data("not the games".utf8)
        try garbage.write(to: url)

        XCTAssertEqual(GameVault.load(from: url), [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        let aside = try XCTUnwrap(ProgressFile.asides(for: url).first)
        XCTAssertEqual(try Data(contentsOf: aside), garbage)

        // The next save starts a fresh file and leaves the old bytes alone.
        let vault = GameVault(fileURL: url)
        vault.record(RewindSample.game(id: UUID()))
        vault.waitUntilSaved()
        XCTAssertEqual(GameVault.load(from: url).count, 1)
        XCTAssertEqual(try Data(contentsOf: aside), garbage)

        // A second file that can't be read is kept too: it never replaces the first.
        let more = Data("{\"games\": \"in a shape from the future\"}".utf8)
        try more.write(to: url)
        XCTAssertEqual(GameVault.load(from: url), [])
        XCTAssertEqual(Set(try ProgressFile.asides(for: url).map { try Data(contentsOf: $0) }), [garbage, more])
    }

    /// The list of games saved for analysis is read the same way: what reads is kept, and a
    /// file that doesn't is set aside.
    func testTheSavedForAnalysisListSurvivesABadEntry() throws {
        let starred = folder.appendingPathComponent("games.saved.json")
        let id = UUID()
        try Data("[\"\(id.uuidString)\", \"not an id\", 7]".utf8).write(to: starred)
        let vault = GameVault(fileURL: url)
        XCTAssertTrue(vault.isStarred(id))
        XCTAssertEqual(ProgressFile.asides(for: starred).count, 1)
        XCTAssertTrue(ProgressFile.asides(for: url).isEmpty, "The games file's own list of files set aside is separate")
    }
}
