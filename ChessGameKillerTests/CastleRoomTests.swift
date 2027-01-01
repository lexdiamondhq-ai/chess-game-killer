import ChessKit
import XCTest
@testable import ChessGameKiller

/// The castle's rooms behind Rooms (Alex, 2026-11-14): Trophy Hall, Famous Games, the Dungeon.
@MainActor
final class CastleRoomTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let name = "castle-\(UUID().uuidString)"
        let made = UserDefaults(suiteName: name)!
        made.removePersistentDomain(forName: name)
        return made
    }

    // MARK: Films

    /// Each room's film plays once by itself; after that the room opens at once.
    func testAFilmIsSeenOnce() {
        let store = defaults()
        XCTAssertFalse(CastleRoom.dungeon.filmSeen(store))
        CastleRoom.dungeon.markFilmSeen(store)
        CastleRoom.dungeon.markFilmSeen(store)
        XCTAssertTrue(CastleRoom.dungeon.filmSeen(store))
        XCTAssertFalse(CastleRoom.famous.filmSeen(store))
        XCTAssertEqual(store.stringArray(forKey: CastleRoom.seenKey), ["dungeon"])
    }

    /// Every room's film and backdrop are in the app.
    func testEveryRoomHasItsFilm() {
        for room in CastleRoom.allCases {
            XCTAssertNotNil(room.filmURL, "room-\(room.slug)-film.mp4 is missing")
            XCTAssertNotNil(room.cardImage, "room-\(room.slug)-card.jpg is missing")
        }
    }

    // MARK: Famous Games

    /// Every story line sits on a move the game really has, and every classic game has a story.
    func testEveryStoryLineIsOnARealMove() {
        let games = GrandmasterContent.shared.games
        XCTAssertFalse(games.isEmpty)
        for game in games {
            let story = FamousGameStory.stories[game.id]
            XCTAssertNotNil(story, "\(game.id) has a story")
            for index in story?.moments.keys.sorted() ?? [] {
                XCTAssertTrue(game.moves.indices.contains(index), "\(game.id) line at \(index)")
            }
        }
    }

    /// The Immortal Game's notes name what really happens: at 11.Rg1 the rook steps away and the
    /// bishop on b5 is left to be taken; Black takes one rook at 18...Bxg1 and the second at
    /// 19...Qxa1+.
    func testTheImmortalGameNotesNameTheRightPieces() throws {
        let game = try XCTUnwrap(GrandmasterContent.shared.games.first { $0.id == "immortal" })
        let story = try XCTUnwrap(FamousGameStory.stories["immortal"])
        XCTAssertEqual(game.moves[20], "h1g1")
        XCTAssertEqual(game.moves[21], "c6b5")
        XCTAssertEqual(story.moments[20]?.contains("bishop"), true)
        XCTAssertEqual(game.moves[35], "c5g1")
        XCTAssertEqual(story.moments[35]?.contains("second"), false)
        XCTAssertEqual(game.moves[37], "b2a1")
        XCTAssertEqual(story.moments[37]?.contains("second rook"), true)
    }

    /// The player plays the whole game by itself, and a step back lands on the move before.
    func testThePlayerStepsThroughTheGame() {
        let game = GrandmasterContent.shared.games.first { $0.id == "opera" }!
        let player = FamousGamePlayer(game: game)
        while !player.finished { player.stepForward(sound: false) }
        XCTAssertEqual(player.index, game.moves.count)
        XCTAssertEqual(player.board.moveCount, game.moves.count, "Every move was legal")
        player.stepBack()
        XCTAssertEqual(player.index, game.moves.count - 1)
        XCTAssertEqual(player.board.moveCount, game.moves.count - 1)
        player.restart()
        XCTAssertEqual(player.index, 0)
    }

    /// Every Monolith Meridian plate has a bundled 3D sculpture asset, climax notation, and
    /// in-bounds 8×8 climax vector coordinates.
    func testEveryMonolithPlateHasValidSculptureAndVectors() {
        let games = GrandmasterContent.shared.games.sorted { $0.year < $1.year }
        XCTAssertEqual(games.count, 11)
        for (index, game) in games.enumerated() {
            let plate = FamousGamePlate.plate(for: game, index: index)
            XCTAssertNotNil(UIImage(named: plate.sculpture.assetName), "Missing sculpture asset for \(game.id)")
            XCTAssertFalse(plate.titleLines.isEmpty, "Missing title for \(game.id)")
            XCTAssertFalse(plate.climaxLines.isEmpty, "Missing climax notation for \(game.id)")
            XCTAssertFalse(plate.vectors.isEmpty, "Missing climax vectors for \(game.id)")
            for vector in plate.vectors {
                XCTAssertTrue((0...7).contains(vector.fromFile), "\(game.id) fromFile out of bounds")
                XCTAssertTrue((0...7).contains(vector.fromRank), "\(game.id) fromRank out of bounds")
                XCTAssertTrue((0...7).contains(vector.toFile), "\(game.id) toFile out of bounds")
                XCTAssertTrue((0...7).contains(vector.toRank), "\(game.id) toRank out of bounds")
            }
        }
    }

    // MARK: The Dungeon

    /// The doors are numbered as a castle would: I to IX, one for each cell.
    func testTheDoorsAreNumberedInRoman() {
        XCTAssertEqual((1...9).map { DungeonDoor.roman($0) }, ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"])
        XCTAssertEqual(DungeonDoor.roman(14), "XIV")
    }

    /// The cells are the draws to hold, and the day picks one; the next day the next one.
    func testTheDayPicksTheCell() {
        let content = GrandmasterContent.shared
        let cells = DungeonCells.all(content)
        XCTAssertGreaterThan(cells.count, 3)
        XCTAssertTrue(cells.allSatisfy { $0.goal == .draw })
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        let day = calendar.date(from: DateComponents(year: 2026, month: 11, day: 14, hour: 9))!
        let next = calendar.date(byAdding: .day, value: 1, to: day)!
        let first = DungeonCells.today(day, cells: cells, calendar: calendar)
        XCTAssertEqual(first, DungeonCells.today(day.addingTimeInterval(3600), cells: cells, calendar: calendar))
        XCTAssertNotEqual(first, DungeonCells.today(next, cells: cells, calendar: calendar))
    }

    /// An escape counts once a day, and days in a row make a run.
    func testEscapesMakeARun() {
        let store = defaults()
        let study = DungeonCells.all(GrandmasterContent.shared)[0]
        let today = Date()
        XCTAssertEqual(DungeonCells.run(today, defaults: store), 0)
        DungeonCells.markEscaped(study, on: today.addingTimeInterval(-86_400), defaults: store)
        XCTAssertEqual(DungeonCells.run(today, defaults: store), 1, "Yesterday's escape still counts today")
        DungeonCells.markEscaped(study, on: today, defaults: store)
        DungeonCells.markEscaped(study, on: today, defaults: store)
        XCTAssertTrue(DungeonCells.escapedToday(today, defaults: store))
        XCTAssertEqual(DungeonCells.escapedCount(store), 2)
        XCTAssertEqual(DungeonCells.run(today, defaults: store), 2)
    }

    // MARK: Trophy Hall

    /// Wins are counted from rival games only, the best win is against the strongest rival,
    /// and the longest run of wins is found.
    func testTrophyHallReadsTheGames() {
        func game(_ result: SavedGame.Result, level: Int?, accuracy: Int?, day: Double, opponent: String = "The Cub") -> SavedGame {
            SavedGame(id: UUID(), date: Date(timeIntervalSince1970: day * 86_400), opponent: opponent, level: level,
                      playerIsWhite: true, result: result, accuracy: accuracy, positions: [], moves: [], moments: [])
        }
        let games = [
            game(.win, level: 0, accuracy: 80, day: 1),
            game(.win, level: 2, accuracy: 70, day: 2, opponent: "The Berserker"),
            game(.loss, level: 2, accuracy: 60, day: 3),
            game(.win, level: 0, accuracy: 91, day: 4),
            game(.win, level: nil, accuracy: 99, day: 5, opponent: "Friend"),
        ]
        let records = TrophyHallRecords(games: games, ladder: RivalLadder(beatenNames: ["the cub"]))
        XCTAssertEqual(records.wins, 3)
        XCTAssertEqual(records.bestAccuracy, 91)
        XCTAssertEqual(records.longestRun, 2)
        XCTAssertEqual(records.bestWins.first?.opponent, "The Berserker")
        XCTAssertEqual(records.rivals.filter { $0.beaten }.count, 1)
    }

    /// A win saved under a rival's old name hangs in the hall under today's name.
    func testABestWinWearsTheRivalsNameToday() {
        let old = SavedGame(id: UUID(), date: .now, opponent: "The 1600s", level: MatchController.Level.club.rawValue,
                            playerIsWhite: true, result: .win, accuracy: 88, positions: [], moves: [], moments: [])
        let records = TrophyHallRecords(games: [old], ladder: RivalLadder(beatenNames: ["the 1600s"]))
        XCTAssertEqual(records.bestWins.first?.opponent, "The Berserker")
    }

    /// An escape is kept under the day the cell was entered, not the day it was left.
    func testAnEscapeBelongsToTheDayItWasEntered() throws {
        let store = defaults()
        let entered = Date.now.addingTimeInterval(-86_400)
        let cell = try XCTUnwrap(DungeonCells.today(entered))
        DungeonCells.markEscaped(cell, on: entered, defaults: store)
        XCTAssertEqual(DungeonCells.escapes(store)[DungeonCells.dayKey(entered)], cell.id)
        XCTAssertFalse(DungeonCells.escapedToday(defaults: store))
    }

    func testDungeonDayNumberAndDayKeyStayGregorianUnderNonGregorianCalendars() throws {
        let tz = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = tz
        let date = try XCTUnwrap(gregorian.date(from: DateComponents(year: 2026, month: 10, day: 29, hour: 12)))

        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = tz
        var japanese = Calendar(identifier: .japanese)
        japanese.timeZone = tz

        XCTAssertEqual(DungeonCells.dayKey(date, calendar: buddhist), "2026-10-29")
        XCTAssertEqual(DungeonCells.dayKey(date, calendar: japanese), "2026-10-29")
        XCTAssertEqual(DungeonCells.dayNumber(date, calendar: buddhist), DungeonCells.dayNumber(date, calendar: gregorian))
        XCTAssertEqual(DungeonCells.dayNumber(date, calendar: japanese), DungeonCells.dayNumber(date, calendar: gregorian))
    }
}
