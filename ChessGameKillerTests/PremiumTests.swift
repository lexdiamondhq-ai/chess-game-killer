import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// The free allowances, the locked features, lessons in sessions, rival boards, and pictures
/// of the Premium offer (premium-*.png).
@MainActor
final class PremiumTests: XCTestCase {

    private var defaults: UserDefaults!
    private let suite = "PremiumTests"

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    func testTheTrialIsNamedAsTheStoreNamesIt() {
        XCTAssertEqual(TrialLength.oneWeek.adjective, "1-week")
        XCTAssertEqual(TrialLength.oneWeek.span, "1 week")
        // The App Store may report a week as 7 days: the page still says one week.
        XCTAssertEqual(TrialLength(value: 7, unit: .day), .oneWeek)
        XCTAssertEqual(TrialLength(value: 14, unit: .day).span, "2 weeks")
        XCTAssertEqual(TrialLength(value: 3, unit: .day).adjective, "3-day")
        XCTAssertEqual(TrialLength(value: 3, unit: .day).span, "3 days")
        XCTAssertEqual(TrialLength(value: 1, unit: .month).span, "1 month")
        // Before the store answers, the planned week (Support/Premium.storekit).
        XCTAssertEqual(Premium(defaults: defaults).trialLength(.yearly), .oneWeek)
    }

    private func calendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        return calendar
    }

    private func date(_ text: String) -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(identifier: "America/Chicago")
        return formatter.date(from: text)!
    }

    // MARK: The plan

    func testThePlanAsAgreed() {
        XCTAssertEqual(PremiumFeature.talk.free, .perWeek(3))
        XCTAssertEqual(PremiumFeature.talk.premium, .perDay(50))
        XCTAssertEqual(PremiumFeature.scan.free, .perWeek(3))
        XCTAssertEqual(PremiumFeature.scan.premium, .perDay(30))
        XCTAssertEqual(PremiumFeature.ratedPuzzle.free, .perDay(15))
        XCTAssertEqual(PremiumFeature.puzzleRush.free, .perDay(1))
        XCTAssertEqual(PremiumFeature.fullRewind.free, .perDay(1))
        for locked in [PremiumFeature.lessons, .puzzleCycles, .puzzleReview, .trainingRooms, .allOpenings,
                       .masterGames, .boardLooks, .coachProfile] {
            XCTAssertTrue(locked.isLocked, locked.rawValue)
        }
        for feature in PremiumFeature.allCases {
            XCTAssertFalse(feature.limitLine.isEmpty)
            XCTAssertFalse(feature.title.isEmpty)
        }
    }

    func testTheYearlyLineIsWorkedOutFromTheStoresPrices() {
        let dollars = Decimal.FormatStyle.Currency(code: "USD", locale: Locale(identifier: "en_US"))
        XCTAssertEqual(PremiumPlan.yearlyDeal(yearly: Decimal(string: "59.99")!, monthly: Decimal(string: "9.99")!, style: dollars),
                       .planned, "The planned prices read as they always have")
        // Another country's prices: its own money, and its own saving.
        let pounds = Decimal.FormatStyle.Currency(code: "GBP", locale: Locale(identifier: "en_GB"))
        XCTAssertEqual(PremiumPlan.yearlyDeal(yearly: Decimal(string: "49.99")!, monthly: Decimal(string: "8.99")!, style: pounds),
                       PremiumPlan.YearlyDeal(aMonth: "Just £4.17 a month", saving: "Save 54%"))
        // A year that saves nothing says only what it comes to.
        XCTAssertEqual(PremiumPlan.yearlyDeal(yearly: 120, monthly: 10, style: dollars),
                       PremiumPlan.YearlyDeal(aMonth: "Just $10 a month"))
    }

    /// The gold button names what is billed, with or without a free week, and the free week stands
    /// under it (App Store guideline 3.1.2(c)).
    func testTheGoldButtonSaysThePrice() {
        let yearly = PremiumOfferView.buyWords("$59.99 a year", free: TrialLength.oneWeek.span)
        XCTAssertEqual(yearly.button, "Subscribe for $59.99 a year")
        XCTAssertEqual(yearly.under, "1 week free first, then $59.99 a year until you cancel.")
        let monthly = PremiumOfferView.buyWords("$9.99 a month", free: nil)
        XCTAssertEqual(monthly.button, "Subscribe for $9.99 a month")
        XCTAssertEqual(monthly.under, "Renews at $9.99 a month until you cancel.")
    }

    // MARK: Counting

    func testADayAllowanceRunsOutAndComesBackTomorrow() {
        let ledger = AllowanceLedger(defaults: defaults, calendar: calendar())
        let morning = date("2026-10-24T09:00:00-05:00")
        let allowance = PremiumFeature.Allowance.perDay(3)
        XCTAssertTrue(ledger.take(.ratedPuzzle, allowance: allowance, now: morning))
        XCTAssertTrue(ledger.take(.ratedPuzzle, allowance: allowance, now: morning))
        XCTAssertTrue(ledger.take(.ratedPuzzle, allowance: allowance, now: morning))
        XCTAssertFalse(ledger.take(.ratedPuzzle, allowance: allowance, now: morning))
        XCTAssertEqual(ledger.remaining(.ratedPuzzle, allowance: allowance, now: morning), 0)
        let lateNight = date("2026-10-24T23:59:00-05:00")
        XCTAssertFalse(ledger.take(.ratedPuzzle, allowance: allowance, now: lateNight))
        let tomorrow = date("2026-10-25T00:01:00-05:00")
        XCTAssertEqual(ledger.remaining(.ratedPuzzle, allowance: allowance, now: tomorrow), 3)
        XCTAssertTrue(ledger.take(.ratedPuzzle, allowance: allowance, now: tomorrow))
    }

    func testATalkThatNeverGotAnAnswerIsGivenBack() {
        let ledger = AllowanceLedger(defaults: defaults, calendar: calendar())
        let allowance = PremiumFeature.Allowance.perWeek(3)
        let monday = date("2026-10-19T10:00:00-05:00")
        for _ in 0..<3 { XCTAssertTrue(ledger.take(.talk, allowance: allowance, now: monday)) }
        XCTAssertEqual(ledger.remaining(.talk, allowance: allowance, now: monday), 0)
        // The third talk's answer never came (no connection): it doesn't count.
        ledger.giveBack(.talk, allowance: allowance, now: monday)
        XCTAssertEqual(ledger.remaining(.talk, allowance: allowance, now: monday), 1)
        // Nothing to give back never goes below zero used.
        ledger.giveBack(.scan, allowance: allowance, now: monday)
        XCTAssertEqual(ledger.remaining(.scan, allowance: allowance, now: monday), 3)
    }

    func testAWeekAllowanceLastsTheWeek() {
        let ledger = AllowanceLedger(defaults: defaults, calendar: calendar())
        let allowance = PremiumFeature.Allowance.perWeek(3)
        let monday = date("2026-10-19T10:00:00-05:00")
        for _ in 0..<3 { XCTAssertTrue(ledger.take(.talk, allowance: allowance, now: monday)) }
        let friday = date("2026-10-23T10:00:00-05:00")
        XCTAssertFalse(ledger.take(.talk, allowance: allowance, now: friday))
        let nextWeek = date("2026-10-27T10:00:00-05:00")
        XCTAssertTrue(ledger.take(.talk, allowance: allowance, now: nextWeek))
        XCTAssertEqual(ledger.remaining(.talk, allowance: allowance, now: nextWeek), 2)
    }

    func testTheSameKeyCountsOnce() {
        let ledger = AllowanceLedger(defaults: defaults, calendar: calendar())
        let now = date("2026-10-24T12:00:00-05:00")
        let allowance = PremiumFeature.Allowance.perDay(1)
        XCTAssertTrue(ledger.take(.fullRewind, key: "game-1", allowance: allowance, now: now))
        XCTAssertTrue(ledger.take(.fullRewind, key: "game-1", allowance: allowance, now: now))
        XCTAssertFalse(ledger.take(.fullRewind, key: "game-2", allowance: allowance, now: now))
        XCTAssertTrue(ledger.alreadyUsed(.fullRewind, key: "game-1", allowance: allowance, now: now))
    }

    func testFeaturesCountSeparately() {
        let ledger = AllowanceLedger(defaults: defaults, calendar: calendar())
        let now = date("2026-10-24T12:00:00-05:00")
        XCTAssertTrue(ledger.take(.puzzleRush, allowance: .perDay(1), now: now))
        XCTAssertTrue(ledger.take(.endgameDrill, allowance: .perDay(1), now: now))
        XCTAssertFalse(ledger.take(.puzzleRush, allowance: .perDay(1), now: now))
    }

    // MARK: Free, Premium and unlimited

    func testAFreePlayerRunsOutOfTalks() {
        let premium = Premium(defaults: defaults, isPremium: false)
        XCTAssertEqual(premium.remaining(.talk), 3)
        XCTAssertTrue(premium.use(.talk, key: "game-a"))
        XCTAssertTrue(premium.use(.talk, key: "game-a"), "the same key again is free")
        XCTAssertTrue(premium.use(.talk, key: "game-b"))
        XCTAssertTrue(premium.use(.talk, key: "game-c"))
        XCTAssertFalse(premium.canUse(.talk))
        XCTAssertTrue(premium.canUse(.talk, key: "game-b"))
        XCTAssertFalse(premium.use(.talk, key: "game-d"))
    }

    func testPremiumHasNoLimitWhereNothingIsSpent() {
        let premium = Premium(defaults: defaults, isPremium: true)
        for _ in 0..<50 { XCTAssertTrue(premium.use(.ratedPuzzle)) }
        XCTAssertNil(premium.remaining(.ratedPuzzle))
        XCTAssertTrue(premium.opens(.lessons))
        XCTAssertTrue(premium.opens(.boardLooks))
    }

    func testPremiumStillCapsTheFeaturesThatCostMoney() {
        let premium = Premium(defaults: defaults, isPremium: true)
        XCTAssertEqual(premium.remaining(.talk), 50)
        for _ in 0..<50 { XCTAssertTrue(premium.use(.talk)) }
        XCTAssertFalse(premium.use(.talk))
        for _ in 0..<30 { XCTAssertTrue(premium.use(.scan)) }
        XCTAssertFalse(premium.use(.scan))
    }

    func testPremiumPlayersHearTheirCapNotAnOffer() throws {
        let free = Premium(defaults: defaults, isPremium: false)
        let paid = Premium(defaults: defaults, isPremium: true)
        XCTAssertEqual(free.limitLine(.scan), PremiumFeature.scan.limitLine)
        XCTAssertEqual(paid.limitLine(.scan), PremiumFeature.scan.premiumLimitLine)
        XCTAssertEqual(paid.limitLine(.talk), PremiumFeature.talk.premiumLimitLine)
        for feature in PremiumFeature.allCases where feature.premium != nil {
            let line = try XCTUnwrap(feature.premiumLimitLine, "\(feature) has a Premium cap, so it needs its own line")
            XCTAssertFalse(line.contains("Premium"), "\(feature): don't sell Premium to a Premium player")
        }
    }

    /// At Premium's daily cap the line is about the coach the player picked: Vera's players
    /// read about Vera, and she is "she". The pick is put back afterwards.
    func testThePremiumTalkCapNamesThePickedCoach() {
        let choice = CoachChoice.shared
        let before = choice.coach
        defer { choice.coach = before }

        choice.coach = .leo
        XCTAssertEqual(PremiumFeature.talk.premiumLimitLine,
                       "That's a lot of talking for one day: Leo needs a rest. He's back tomorrow.")
        choice.coach = .vera
        XCTAssertEqual(PremiumFeature.talk.premiumLimitLine,
                       "That's a lot of talking for one day: Vera needs a rest. She's back tomorrow.")
    }

    func testLockedFeaturesStayShutForFreePlayers() {
        let premium = Premium(defaults: defaults, isPremium: false)
        XCTAssertFalse(premium.opens(.lessons))
        XCTAssertFalse(premium.use(.puzzleCycles))
        XCTAssertFalse(premium.canUse(.trainingRooms))
        XCTAssertEqual(premium.remaining(.masterGames), 0)
        XCTAssertTrue(premium.opens(.ratedPuzzle), "a counted feature isn't locked")
    }

    func testUnlimitedOpensEverything() {
        let premium = Premium(defaults: defaults, isPremium: false, unlimited: true)
        for _ in 0..<20 { XCTAssertTrue(premium.use(.talk)) }
        XCTAssertTrue(premium.opens(.coachProfile))
        XCTAssertNil(premium.remaining(.scan))
    }

    func testTheAppIsUnlimitedUnderTest() {
        XCTAssertTrue(Premium.shared.unlimited)
    }

    /// The pictures of both sides stand as a free player or a Premium one, and nothing is saved.
    func testAPoseStandsAsEitherPlayer() {
        let premium = Premium(defaults: defaults, isPremium: false, unlimited: true)
        premium.pose(premium: false)
        XCTAssertFalse(premium.opens(.lessons))
        XCTAssertEqual(premium.youLine, "Everything, with no limits")
        premium.pose(premium: true)
        XCTAssertTrue(premium.opens(.lessons))
        XCTAssertEqual(premium.youLine, "It's on. Everything is open")
        XCTAssertNil(defaults.object(forKey: Premium.activeKey))
        premium.pose(premium: nil)
        XCTAssertTrue(premium.unlimited)
        XCTAssertFalse(premium.isPremium)
    }

    /// Every set of pieces is free, so the Premium page promises the boards only.
    func testThePremiumPageCountsTheBoards() {
        XCTAssertEqual(BoardTheme.all.count - BoardTheme.rivals.count, 10)
        XCTAssertEqual(BoardTheme.freeLooks.count, 4)
    }

    func testPremiumIsRememberedForTheNextLaunch() {
        defaults.set(true, forKey: Premium.activeKey)
        XCTAssertTrue(Premium(defaults: defaults).isPremium)
    }

    // MARK: Lessons, looks

    func testFreePlayersGetTheFirstFiveLessons() throws {
        let library = try XCTUnwrap(TrainingLibrary.shared)
        let order = library.course.units.flatMap(\.lessons)
        XCTAssertEqual(library.freeLessonIDs, Array(order.prefix(5)))
        XCTAssertTrue(library.isFreeLesson(order[0]))
        if order.count > 5 { XCTAssertFalse(library.isFreeLesson(order[5])) }
    }

    func testSessionsLeaveOutLessonsAFreePlayerCantWatch() throws {
        let library = try XCTUnwrap(TrainingLibrary.shared)
        let skills = library.course.units.flatMap(\.skills).compactMap { library.skill($0) }
        let locked = try XCTUnwrap(skills.first { !library.isFreeLesson($0.lesson) && library.lesson($0.lesson) != nil })
        var open = TrainingPlanner(library: library, progress: TrainingProgress(), seed: 1)
        XCTAssertNotNil(open.practice(locked).lesson)
        var shut = TrainingPlanner(library: library, progress: TrainingProgress(), seed: 1)
        shut.lessonsOpen = false
        XCTAssertNil(shut.practice(locked).lesson)
        XCTAssertFalse(shut.practice(locked).items.isEmpty, "the drills still come")
        let free = try XCTUnwrap(skills.first { library.isFreeLesson($0.lesson) && library.lesson($0.lesson) != nil })
        XCTAssertNotNil(shut.practice(free).lesson)
    }

    func testRivalBoardsOpenOnceTheRivalIsBeaten() {
        let premium = Premium(defaults: defaults, isPremium: false)
        XCTAssertTrue(RivalBoardsEarned.opens(.gilded, premium: premium, defaults: defaults))
        XCTAssertTrue(RivalBoardsEarned.opens(.midnight, premium: premium, defaults: defaults))
        XCTAssertFalse(RivalBoardsEarned.opens(.faberge, premium: premium, defaults: defaults))
        XCTAssertFalse(RivalBoardsEarned.opens(.spark, premium: premium, defaults: defaults))
        RivalBoardsEarned.note([Self.game(against: "Spark", result: .win), Self.game(against: "Drift", result: .loss)],
                               defaults: defaults)
        XCTAssertTrue(RivalBoardsEarned.opens(.spark, premium: premium, defaults: defaults))
        XCTAssertFalse(RivalBoardsEarned.opens(.drift, premium: premium, defaults: defaults))
        XCTAssertTrue(RivalBoardsEarned.opens(.drift, premium: Premium(defaults: defaults, isPremium: true), defaults: defaults))
    }

    func testBeatingACrowdOpensTheRivalBoardAtItsLevel() {
        let premium = Premium(defaults: defaults, isPremium: false)
        XCTAssertEqual(BoardTheme.rivals.count, MatchController.Level.allCases.count - 1, "one rival board per crowd from the Cub up: the Apprentice has none")
        XCTAssertFalse(RivalBoardsEarned.opens(.spark, premium: premium, defaults: defaults))
        RivalBoardsEarned.note([Self.game(against: "The 1000s", result: .win), Self.game(against: "The Masters", result: .loss)],
                               defaults: defaults)
        XCTAssertTrue(RivalBoardsEarned.opens(.spark, premium: premium, defaults: defaults))
        XCTAssertFalse(RivalBoardsEarned.opens(.drift, premium: premium, defaults: defaults))
        XCTAssertFalse(RivalBoardsEarned.opens(.singularity, premium: premium, defaults: defaults))
        RivalBoardsEarned.note([Self.game(against: "The Masters", result: .win)], defaults: defaults)
        XCTAssertTrue(RivalBoardsEarned.opens(.singularity, premium: premium, defaults: defaults))
        // Since the rivals have faces, a win is saved under the new name and opens the same board.
        RivalBoardsEarned.note([Self.game(against: "The Hunter", result: .win)], defaults: defaults)
        XCTAssertTrue(RivalBoardsEarned.opens(.drift, premium: premium, defaults: defaults))
    }

    /// A friend (or a player on a chess site) can carry a rival's name: beating them beats no rival.
    func testBeatingAPersonNamedLikeARivalBeatsNoRival() {
        let premium = Premium(defaults: defaults, isPremium: false)
        let person = SavedGame(id: UUID(), date: .now, opponent: "The 1000s", level: nil, playerIsWhite: true,
                               result: .win, accuracy: nil, positions: [], moves: [], moments: [])
        RivalBoardsEarned.note([person], defaults: defaults)
        XCTAssertTrue(RivalBoardsEarned.names(defaults).isEmpty)
        XCTAssertFalse(RivalBoardsEarned.opens(.spark, premium: premium, defaults: defaults))
    }

    private static func game(against rival: String, result: SavedGame.Result) -> SavedGame {
        SavedGame(id: UUID(), date: .now, opponent: rival, level: 1, playerIsWhite: true, result: result,
                  accuracy: nil, positions: [], moves: [], moments: [])
    }

    // MARK: Pictures

    func testOfferPictures() throws {
        let saved = UserDefaults.standard.object(forKey: "boardTheme")
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: "boardTheme") } else { UserDefaults.standard.removeObject(forKey: "boardTheme") }
        }
        UserDefaults.standard.set("gilded", forKey: "boardTheme")
        try snapshot("premium-offer", PremiumOfferView(feature: nil))
        try snapshot("premium-offer-talk", PremiumOfferView(feature: .talk))
        UserDefaults.standard.set("midnight", forKey: "boardTheme")
        try snapshot("premium-offer-midnight", PremiumOfferView(feature: .ratedPuzzle))
        let card = ZStack {
            ThemeBackdrop(theme: .gilded).ignoresSafeArea()
            PremiumLimitCard(feature: .talk, accent: BoardTheme.gilded.accent ?? PremiumStyle.gold, gilded: true)
                .padding(20)
        }
        .preferredColorScheme(.dark)
        try snapshot("premium-limit-card", card)
    }

    private func snapshot(_ name: String, _ view: some View, wait: TimeInterval = 1.2) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        window.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let data = image.pngData() {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        window.isHidden = true
    }
}
