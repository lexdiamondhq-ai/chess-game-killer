import ChessKit
import XCTest
@testable import ChessGameKiller

/// The prizes a finished game hands over on its summary, one at a time (Alex's pick,
/// 2026-11-28): what the game did to the rating, the Piece of the Match, what the army earned,
/// and a rival's coin for the Trophy Hall. Checked here without drawing them.
@MainActor
final class PrizeTests: XCTestCase {

    /// A game against a rival (or a person, with no level). A higher `day` was played later.
    private func game(_ result: SavedGame.Result, _ level: MatchController.Level? = .beginner, day: Int = 0,
                      opponent: String? = nil, source: String? = nil, id: UUID = UUID()) -> SavedGame {
        SavedGame(id: id, date: Date(timeIntervalSince1970: 1_800_000_000 + Double(day) * 86_400),
                  opponent: opponent ?? level?.rival.name ?? "Friend", level: level?.rawValue,
                  playerIsWhite: true, result: result, accuracy: 80, positions: ["start", "end"],
                  moves: ["e4"], moments: [], source: source)
    }

    /// Games against the Cub, one a day, in this order.
    private func games(_ results: SavedGame.Result...) -> [SavedGame] {
        results.enumerated().map { game($0.element, day: $0.offset) }
    }

    private let hero = MatchHero(gameID: UUID(), slot: .queen, name: "Talon", line: "Talon delivered checkmate.", xp: 5)

    // MARK: The order

    func testPrizesComeInTheOrderTheyAreHandedOver() {
        let rating = RatingChange(before: 1_228, now: 1_236, isBest: true)
        let named = ArmyNews(slot: .queen, rank: .veteran, name: "Talon")
        let freed = ArmyNews(slot: .kingsKnight, rank: .recruit, name: "Your kingside knight", kind: .rescued(rival: "The Cub"))
        let scarred = ArmyNews(slot: .ePawn, rank: .elite, name: "Vesper")
        let coin = RivalCoinWon(level: .beginner, beaten: 1)

        let prizes = Prize.all(rating: rating, hero: hero, news: [freed, named, scarred], coin: coin)
        XCTAssertEqual(prizes, [.rating(rating), .army(named), .armyMore(2), .coin(coin)],
                       "The rating, one card from the army (the piece that earned its name, which is also the Piece of the Match), one line for the rest, then the coin")
        XCTAssertEqual(prizes.map(\.id), ["rating", "army-queen-VETERAN", "army-more", "coin-0"])
        XCTAssertEqual(Set(prizes.map(\.id)).count, prizes.count, "Each prize is told apart from the others")
        XCTAssertEqual(Prize.all(rating: nil, hero: hero, news: [], coin: nil), [.hero(hero)])
        XCTAssertEqual(Prize.all(rating: nil, hero: nil, news: [], coin: nil), [], "A game can end with nothing to hand over")
    }

    // MARK: One card from the army (Alex, 2026-12-09)

    func testTheArmyGivesOneCardAndOneLineForTheRest() {
        let scarred = ArmyNews(slot: .ePawn, rank: .elite, name: "Vesper")
        let freed = ArmyNews(slot: .kingsKnight, rank: .recruit, name: "Your kingside knight", kind: .rescued(rival: "The Cub"))
        XCTAssertEqual(Prize.army(hero: hero, news: [scarred, freed]), [.hero(hero), .armyMore(2)],
                       "With nothing that must be seen, the Piece of the Match is the card")
        XCTAssertEqual(Prize.army(hero: nil, news: [scarred, freed]), [.army(scarred), .armyMore(1)],
                       "With no Piece of the Match, the biggest news")
        let taken = ArmyNews(slot: .kingsRook, rank: .veteran, name: "Brand", kind: .captured(rival: "The Cub"))
        XCTAssertEqual(Prize.army(hero: hero, news: [scarred, taken]), [.army(taken), .armyMore(2)],
                       "A piece taken prisoner is the card, and the Piece of the Match is counted in the line")
        XCTAssertEqual(Prize.army(hero: hero, news: []), [.hero(hero)], "No line when there is nothing more")
        XCTAssertEqual(Prize.army(hero: nil, news: []), [])
        XCTAssertEqual(Prize.armyMore(2).feel, .quiet)
        XCTAssertTrue(Prize.armyMore(2).isArmy)
        XCTAssertFalse(Prize.coin(RivalCoinWon(level: .club, beaten: 3)).isArmy)
        XCTAssertEqual(ArmyMoreRow.words(2), "+ 2 more in Your army")
    }

    func testTheArmysFilmShipsAndShowsOnceAndNeverInTests() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "army-explainer-\(UUID())"))
        XCTAssertNotNil(ArmyExplainer.url, "army-film.mp4 is in the app")
        XCTAssertFalse(ArmyExplainer.shouldShow(defaults, underTest: true), "Never in tests")
        XCTAssertTrue(ArmyExplainer.shouldShow(defaults, underTest: false))
        ArmyExplainer.markSeen(defaults)
        XCTAssertFalse(ArmyExplainer.shouldShow(defaults, underTest: false), "Once")
    }

    func testHomeIntroducesTheArmyUntilTheFilmIsWatched() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "army-home-card-\(UUID())"))
        XCTAssertTrue(ArmyExplainer.showsHomeCard(seen: false, defaults), "Meet your army, before the film")
        XCTAssertFalse(ArmyExplainer.showsHomeCard(seen: true, defaults), "Gone once it has been watched")
        defaults.set("home", forKey: "showcase")
        XCTAssertFalse(ArmyExplainer.showsHomeCard(seen: false, defaults), "Not in the App Store pictures")
    }

    func testGoodNewsTicksBadNewsWarnsAndTheRestIsQuiet() {
        XCTAssertEqual(Prize.rating(RatingChange(before: 1_228, now: 1_236, isBest: false)).feel, .gift)
        XCTAssertEqual(Prize.rating(RatingChange(before: nil, now: 1_228, isBest: false)).feel, .gift,
                       "A first rating is a gift")
        XCTAssertEqual(Prize.rating(RatingChange(before: 1_228, now: 1_196, isBest: false)).feel, .quiet)
        XCTAssertEqual(Prize.rating(RatingChange(before: 1_228, now: 1_228, isBest: false)).feel, .quiet)
        XCTAssertEqual(Prize.hero(hero).feel, .gift)
        XCTAssertEqual(Prize.coin(RivalCoinWon(level: .club, beaten: 3)).feel, .gift)
        XCTAssertEqual(Prize.army(ArmyNews(slot: .queen, rank: .veteran, name: "Talon")).feel, .gift)
        let taken = ArmyNews(slot: .queen, rank: .veteran, name: "Talon", kind: .captured(rival: "The Cub"))
        XCTAssertEqual(Prize.army(taken).feel, .blow, "A piece taken prisoner is the one piece of bad news")
    }

    // MARK: The rating

    func testTheThirdFinishedGameGivesTheFirstRating() throws {
        let played = games(.win, .win)
        XCTAssertNil(RatingChange(after: played[1], among: played, start: 1_200, bestBefore: 0), "Two games are too few")
        let third = game(.win, day: 2)
        let change = try XCTUnwrap(RatingChange(after: third, among: played, start: 1_200, bestBefore: 0))
        XCTAssertEqual(change, RatingChange(before: nil, now: 1_211, isBest: false))
        XCTAssertTrue(change.rose)
        XCTAssertNil(change.moved)
        XCTAssertNil(change.movedText)
        XCTAssertEqual(change.note, "Your first rating")
        XCTAssertEqual(change.spoken, "Rating 1211. Your first rating")
        // The same whether or not the saved games hold the game already.
        XCTAssertEqual(RatingChange(after: third, among: played + [third], start: 1_200, bestBefore: 0), change)
    }

    func testAWinRaisesTheRatingAndALossLowersIt() throws {
        let played = games(.win, .win, .win)
        let won = try XCTUnwrap(RatingChange(after: game(.win, day: 3), among: played, start: 1_200, bestBefore: 0))
        XCTAssertEqual(won, RatingChange(before: 1_211, now: 1_214, isBest: true))
        XCTAssertTrue(won.rose)
        XCTAssertEqual(won.moved, 3)
        XCTAssertEqual(won.movedText, "+3")
        XCTAssertEqual(won.note, "Your best yet")
        XCTAssertEqual(won.spoken, "Rating 1214, up 3 from 1211. Your best yet")

        let lost = try XCTUnwrap(RatingChange(after: game(.loss, day: 3), among: played, start: 1_200, bestBefore: 0))
        XCTAssertEqual(lost, RatingChange(before: 1_211, now: 1_174, isBest: false))
        XCTAssertFalse(lost.rose)
        XCTAssertEqual(lost.moved, -37)
        XCTAssertEqual(lost.movedText, "\u{2212}37", "With a real minus sign")
        XCTAssertNil(lost.note)
        XCTAssertEqual(lost.spoken, "Rating 1174, down 37 from 1211")

        let drawn = try XCTUnwrap(RatingChange(after: game(.draw, day: 3), among: played, start: 1_200, bestBefore: 0))
        XCTAssertEqual(drawn, RatingChange(before: 1_211, now: 1_194, isBest: false), "A draw with a weaker rival costs a little")

        // The welcome's answer is where the count starts.
        let strong = try XCTUnwrap(RatingChange(after: game(.win, day: 3), among: played, start: 1_600, bestBefore: 0))
        XCTAssertEqual(strong, RatingChange(before: 1_601, now: 1_602, isBest: true))
    }

    func testARatingThatStoodStillSaysSoPlainly() throws {
        // Losing to the Ashen King costs a new player next to nothing.
        let played = games(.win, .win, .win)
        let lost = game(.loss, .grandmaster, day: 3)
        let change = try XCTUnwrap(RatingChange(after: lost, among: played, start: 1_200, bestBefore: 0))
        XCTAssertEqual(change, RatingChange(before: 1_211, now: 1_211, isBest: false))
        XCTAssertFalse(change.rose)
        XCTAssertNil(change.moved)
        XCTAssertNil(change.movedText)
        XCTAssertNil(change.note)
        XCTAssertEqual(change.spoken, "Rating 1211")
    }

    func testTheBestYetLooksAtEveryEarlierGameAndAtWhatThePhoneRemembers() throws {
        // Four wins, then two losses: the rating stood highest after the fourth game (1214).
        let played = games(.win, .win, .win, .win, .loss, .loss)
        let back = try XCTUnwrap(RatingChange(after: game(.win, day: 6), among: played, start: 1_200, bestBefore: 0))
        XCTAssertEqual(back, RatingChange(before: 1_142, now: 1_147, isBest: false), "Up, but not past the 1214 of before")
        XCTAssertNil(back.note)

        // The phone remembers further back than the saved games go.
        let steady = games(.win, .win, .win)
        let next = game(.win, day: 3)
        XCTAssertEqual(RatingChange(after: next, among: steady, start: 1_200, bestBefore: 1_300)?.isBest, false)
        XCTAssertEqual(RatingChange(after: next, among: steady, start: 1_200, bestBefore: 1_214)?.isBest, false,
                       "Reaching the best again is not beating it")
        XCTAssertEqual(RatingChange(after: next, among: steady, start: 1_200, bestBefore: 1_213)?.isBest, true)
    }

    func testAGameLeftUnfinishedMovesNoRating() {
        let played = games(.win, .win, .win)
        XCTAssertNil(RatingChange(after: game(.unfinished, day: 3), among: played, start: 1_200, bestBefore: 0))
    }

    // MARK: The rival's coin

    func testTheFirstWinOverARivalWinsHisCoin() throws {
        let win = game(.win)
        let coin = try XCTUnwrap(RivalCoinWon(by: win, among: [], remembered: []))
        XCTAssertEqual(coin, RivalCoinWon(level: .beginner, beaten: 1))
        XCTAssertEqual(coin.note, "1 of 6 rivals beaten")
        // The same once the game itself is among the saved ones.
        XCTAssertEqual(RivalCoinWon(by: win, among: [win], remembered: []), coin)

        // With rivals beaten before, on this phone and in the saved games.
        let berserker = game(.win, .club, day: 5)
        let third = try XCTUnwrap(RivalCoinWon(by: berserker, among: [game(.win, .casual, day: 1), berserker],
                                               remembered: ["the cub"]))
        XCTAssertEqual(third, RivalCoinWon(level: .club, beaten: 3))
        XCTAssertEqual(third.note, "3 of 6 rivals beaten")
    }

    func testOnlyTheFirstWinWinsTheCoin() {
        let win = game(.win, day: 4)
        XCTAssertNil(RivalCoinWon(by: win, among: [win], remembered: ["the cub"]), "The phone remembers the win")
        XCTAssertNil(RivalCoinWon(by: win, among: [win], remembered: ["the 1000s"]), "Under the name he had then")
        XCTAssertNil(RivalCoinWon(by: win, among: [game(.win, day: 1), win], remembered: []), "An earlier saved win")
        XCTAssertNil(RivalCoinWon(by: win, among: [game(.win, day: 1, opponent: "The 1000s"), win], remembered: []),
                     "An earlier win saved under his former name")
        // Losing to him before changes nothing.
        XCTAssertNotNil(RivalCoinWon(by: win, among: [game(.loss, day: 1), game(.draw, day: 2), win], remembered: []))
    }

    func testOnlyAWinOverARivalHereWinsACoin() {
        XCTAssertNil(RivalCoinWon(by: game(.loss), among: [], remembered: []))
        XCTAssertNil(RivalCoinWon(by: game(.draw), among: [], remembered: []))
        XCTAssertNil(RivalCoinWon(by: game(.unfinished), among: [], remembered: []))
        XCTAssertNil(RivalCoinWon(by: game(.win, nil), among: [], remembered: []), "A game with a person")
        XCTAssertNil(RivalCoinWon(by: game(.win, nil, opponent: "The Cub", source: "lichess"), among: [], remembered: []),
                     "A game brought in from a chess site, against someone with a rival's name")
        XCTAssertNil(RivalCoinWon(by: game(.win, .club, opponent: "Drift"), among: [], remembered: []),
                     "A game kept under a name the rival never had")
    }

    func testTheLastCoinFillsTheHall() throws {
        let king = game(.win, .grandmaster)
        let others: Set<String> = ["the apprentice", "the cub", "the hunter", "the berserker", "the lionheart"]
        let coin = try XCTUnwrap(RivalCoinWon(by: king, among: [king], remembered: others))
        XCTAssertEqual(coin, RivalCoinWon(level: .grandmaster, beaten: 6))
        XCTAssertEqual(coin.note, "All six rivals beaten. The hall is full.")
    }

    // MARK: What was known before the game

    func testAVaultKeptInMemoryRemembersNothingFromThePhone() {
        let vault = GameVault()
        let id = UUID()
        vault.record(game(.unfinished, id: id))
        XCTAssertNil(vault.rememberedBefore[id], "Nothing to remember until the game is over")
        vault.record(game(.win, id: id))
        XCTAssertEqual(vault.rememberedBefore[id], GameVault.Remembered())
    }

    func testTheVaultRemembersWhatWasKnownJustBeforeAGameWasSaved() {
        let defaults = UserDefaults.standard
        let keys = [RivalBoardsEarned.key, RivalRatingReached.key]
        let saved = keys.map { defaults.object(forKey: $0) }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("prizes-\(UUID().uuidString).json")
        defer {
            for (key, value) in zip(keys, saved) {
                if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
            }
            try? FileManager.default.removeItem(at: url)
        }
        defaults.set(["the hunter"], forKey: RivalBoardsEarned.key)
        defaults.set(1_310, forKey: RivalRatingReached.key)

        let vault = GameVault(fileURL: url)
        let id = UUID()
        vault.record(game(.unfinished, id: id))
        XCTAssertNil(vault.rememberedBefore[id])
        vault.record(game(.win, id: id))
        let before = GameVault.Remembered(beaten: ["the hunter"], bestRating: 1_310)
        XCTAssertEqual(vault.rememberedBefore[id], before, "What was known before the win, not what the win added")
        XCTAssertTrue(RivalBoardsEarned.names().contains("the cub"), "From then on the win itself is remembered")
        // Saved again as its last grades land: still what was known before the first time.
        var graded = game(.win, id: id)
        graded.accuracy = 91
        vault.record(graded)
        XCTAssertEqual(vault.rememberedBefore[id], before)
        // So the summary can still tell this was the first win over the Cub.
        XCTAssertEqual(RivalCoinWon(by: graded, among: vault.games, remembered: before.beaten),
                       RivalCoinWon(level: .beginner, beaten: 2))
        vault.waitUntilSaved()
    }

    // MARK: A name, changed on its row

    /// 1. e4 e5 2. Qh5 Nc6 3. Bc4 Nf6 4. Qxf7#: the queen takes a pawn and mates.
    private func scholarsMate() -> GameModel {
        let game = GameModel()
        for move in ["e2e4", "e7e5", "d1h5", "b8c6", "f1c4", "g8f6", "h5f7"] {
            XCTAssertTrue(game.playEngineMove(move), "\(move) should be legal")
        }
        return game
    }

    func testAQueenThatMatesTheCubEarnsHerName() throws {
        let army = ArmyStore()
        let ledger = try XCTUnwrap(scholarsMate().ledger)
        let news = army.record(ledger, playerColor: .white, won: true, stakes: GameStakes(level: .beginner, assisted: false))
        XCTAssertEqual(news, [ArmyNews(slot: .queen, rank: .veteran, name: "Talon")])
        XCTAssertEqual(news.first?.headline, "Your queen earned a name: Talon")
        XCTAssertEqual(army.lastNews, ArmyStore.GameNews(gameID: ledger.gameID, items: news))
        let hero = try XCTUnwrap(army.lastHero)
        XCTAssertEqual(hero.slot, .queen)
        XCTAssertEqual(hero.line, "Talon delivered checkmate.")
    }

    func testRenamingAPieceOnItsRowChangesTheRowAndTheHero() throws {
        let army = ArmyStore()
        let ledger = try XCTUnwrap(scholarsMate().ledger)
        army.record(ledger, playerColor: .white, won: true, stakes: GameStakes(level: .beginner, assisted: false))
        let row = try XCTUnwrap(army.lastNews?.items.first)

        army.rename(.queen, to: "  Zed ")
        XCTAssertEqual(army.record(for: .queen).name, "Zed")
        let renamed = try XCTUnwrap(army.lastNews?.items.first)
        XCTAssertEqual(renamed.headline, "Your queen earned a name: Zed")
        XCTAssertEqual(renamed.rank, .veteran)
        XCTAssertEqual(Prize.army(renamed).id, Prize.army(row).id, "The same prize, so it is not handed over a second time")
        XCTAssertEqual(army.lastNews?.gameID, ledger.gameID)
        XCTAssertEqual(army.lastHero?.line, "Zed delivered checkmate.")

        // A name that is all spaces changes nothing, and another piece's name leaves this row alone.
        army.rename(.queen, to: "   ")
        army.rename(.king, to: "Rex")
        XCTAssertEqual(army.lastNews?.items.first?.headline, "Your queen earned a name: Zed")
        // The army keeps twenty characters.
        army.rename(.queen, to: "The Longest Name There Ever Was")
        XCTAssertEqual(army.lastNews?.items.first?.name, "The Longest Name The")
    }

    // MARK: Handing over

    func testPrizesHandedOverAreRememberedForTheNewestGameOnly() {
        let first = UUID()
        let second = UUID()
        XCTAssertEqual(PrizeGiving.given(in: first), [])
        PrizeGiving.give(["rating", "hero-queen"], in: first)
        XCTAssertEqual(PrizeGiving.given(in: first), ["rating", "hero-queen"])
        XCTAssertEqual(PrizeGiving.given(in: second), [], "Another game starts with nothing handed over")
        PrizeGiving.give(["rating"], in: second)
        XCTAssertEqual(PrizeGiving.given(in: second), ["rating"])
        XCTAssertEqual(PrizeGiving.given(in: first), [], "Only the newest game is kept")
    }

    func testTheRatingCountsNoLongerThanTheGapBetweenPrizes() {
        XCTAssertLessThan(PrizeGiving.count, PrizeGiving.gap, "The number has landed before the next prize arrives")
        XCTAssertGreaterThan(PrizeGiving.first, 0.7, "The summary's own numbers count up first")
    }

    func testBadNewsHasItsOwnTapInTheHand() {
        XCTAssertNotEqual(HandTap.warning, .success)
        XCTAssertNotEqual(HandTap.warning, .light)
        // Playing one never throws, with or without an engine to feel it (the simulator has none).
        HandTap.ready([.warning])
        HandTap.warning.play()
    }

    // MARK: The showcase's own game and army

    func testTheShowcaseReadsItsOwnMoves() throws {
        let name = "prize-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertNil(Showcase.line(defaults), "Without the argument, the usual fourteen moves")
        defaults.set("e2e4-e7e5-d1h5", forKey: "showcaseMoves")
        XCTAssertEqual(Showcase.line(defaults), ["e2e4", "e7e5", "d1h5"])
        defaults.set("e2e4, e7e5 d1h5", forKey: "showcaseMoves")
        XCTAssertEqual(Showcase.line(defaults), ["e2e4", "e7e5", "d1h5"])
        defaults.set(" - ", forKey: "showcaseMoves")
        XCTAssertNil(Showcase.line(defaults))
    }

    func testTheShowcaseArmyHasFoughtNoGame() throws {
        let name = "prize-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertNil(Showcase.army(defaults), "Without the argument, the player's own army")
        defaults.set("Fresh", forKey: "showcaseArmy")
        let army = try XCTUnwrap(Showcase.army(defaults))
        XCTAssertEqual(army.gamesPlayed, 0)
        XCTAssertNil(army.lastNews)
    }

    /// The tap test and CI's picture end the showcase's game with a mate against the Cub: these
    /// are the prizes they should then see (`PrizesTapTests`, `ScreenSnapshotTests`).
    func testTheShowcaseGameEndsWithFourPrizes() throws {
        let name = "prize-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("YES", forKey: "showcaseDNA")
        let vault = try XCTUnwrap(Showcase.vault(defaults))
        let army = ArmyStore()

        let match = MatchController(engine: nil, sounds: nil)
        match.start(MatchController.Setup(opponent: .computer, playerColor: .white, level: .beginner))
        for move in ["e2e4", "e7e5", "d1h5", "b8c6", "f1c4", "g8f6"] {
            XCTAssertTrue(match.game.playEngineMove(move), "\(move) should be legal")
        }
        match.tap(.h5)
        match.tap(.f7)
        XCTAssertTrue(match.isOver)
        XCTAssertEqual(match.winner, .white)

        // As the game screen does when a game ends: the army first, then the saved games.
        let ledger = try XCTUnwrap(match.game.ledger)
        let news = army.record(ledger, playerColor: .white, won: true, stakes: match.armyStakes)
        let saved = try XCTUnwrap(match.savedGame())
        vault.record(saved)
        let before = try XCTUnwrap(vault.rememberedBefore[match.gameID])

        let rating = try XCTUnwrap(RatingChange(after: saved, among: vault.games, start: 1_200, bestBefore: before.bestRating))
        XCTAssertEqual(rating, RatingChange(before: 1_391, now: 1_392, isBest: true))
        let coin = try XCTUnwrap(RivalCoinWon(by: saved, among: vault.games, remembered: before.beaten))
        XCTAssertEqual(coin, RivalCoinWon(level: .beginner, beaten: 1))
        let prizes = Prize.all(rating: rating, hero: army.lastHero, news: news, coin: coin)
        XCTAssertEqual(prizes.map(\.id), ["rating", "army-queen-VETERAN", "coin-0"],
                       "One card for the queen: it earned its name and was the Piece of the Match")
        XCTAssertEqual(news.first?.headline, "Your queen earned a name: Talon")
    }
}
