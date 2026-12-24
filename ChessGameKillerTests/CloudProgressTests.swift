import XCTest
@testable import ChessGameKiller

/// iCloud in the tests: a dictionary two "phones" can share.
@MainActor
private final class FakeCloud: CloudKeyValues {
    var values: [String: Data] = [:]
    var writes = 0

    func data(forKey key: String) -> Data? { values[key] }

    func set(_ data: Data, forKey key: String) {
        values[key] = data
        writes += 1
    }

    func synchronize() {}
}

/// The player's progress kept in their own iCloud (`CloudProgress`), and the rules that join a
/// phone's copy with iCloud's (`CloudMerge`): bests and counts take the larger, rivals beaten
/// and the army take both, settings take the newest, and a new install never writes over what
/// iCloud holds.
@MainActor
final class CloudProgressTests: XCTestCase {

    private var folders: [URL] = []
    private var suites: [String] = []

    override func tearDownWithError() throws {
        for folder in folders { try? FileManager.default.removeItem(at: folder) }
        for suite in suites { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        folders = []
        suites = []
    }

    /// A phone of its own: an empty folder for the stores' files and empty settings.
    private func phone(_ cloud: FakeCloud) throws -> (sync: CloudProgress, folder: URL, defaults: UserDefaults) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        folders.append(folder)
        let suite = "CloudProgressTests-\(UUID().uuidString)"
        suites.append(suite)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return (CloudProgress(cloud: cloud, defaults: defaults, folder: folder), folder, defaults)
    }

    private func save<Value: Encodable>(_ value: Value, _ name: String, in folder: URL) throws {
        try JSONEncoder().encode(value).write(to: folder.appendingPathComponent(name))
    }

    private func veteran(named name: String? = "Bruno", xp: Int = 500) -> PieceRecord {
        var piece = PieceRecord()
        piece.name = name
        piece.games = 60
        piece.wins = 30
        piece.xp = xp
        piece.trophies = [2]
        piece.takenBy = [3: 4]
        return piece
    }

    private let day1 = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let day2 = Date(timeIntervalSinceReferenceDate: 800_086_400)

    // MARK: A whole part

    func testWithNothingInICloudThePhonesCopyStands() {
        let device = CloudSection(epoch: 0, stamp: day1, value: 5)
        XCTAssertEqual(CloudMerge.settle(device: device, cloud: nil) { max($0, $1) }, device)
    }

    func testAPartStartedOverReplacesTheOtherWhole() {
        let erased = CloudSection(epoch: 1, stamp: day1, value: 0)
        let old = CloudSection(epoch: 0, stamp: day2, value: 900)
        XCTAssertEqual(CloudMerge.settle(device: erased, cloud: old) { max($0, $1) }, erased, "erased here stays erased")
        XCTAssertEqual(CloudMerge.settle(device: old, cloud: erased) { max($0, $1) }, erased, "erased on the other phone is erased here")
    }

    func testTheCopyChangedLastIsHandedOverAsTheNewer() {
        let device = CloudSection(epoch: 0, stamp: day2, value: "phone")
        let cloud = CloudSection(epoch: 0, stamp: day1, value: "icloud")
        let settled = CloudMerge.settle(device: device, cloud: cloud) { newer, _ in newer }
        XCTAssertEqual(settled.value, "phone")
        XCTAssertEqual(settled.stamp, day2)
        // Neither is newer (a phone that has changed nothing): iCloud's counts as the newer.
        let untouched = CloudSection(epoch: 0, stamp: Date.distantPast, value: "phone")
        let first = CloudSection(epoch: 0, stamp: Date.distantPast, value: "icloud")
        XCTAssertEqual(CloudMerge.settle(device: untouched, cloud: first) { newer, _ in newer }.value, "icloud")
    }

    // MARK: The streak

    func testTheBestStreakIsTheLarger() {
        let old = Streak(current: 3, best: 200, lastDay: "2026-11-01")
        let new = Streak(current: 12, best: 12, lastDay: "2026-12-18")
        XCTAssertEqual(CloudMerge.streak(old, new).best, 200)
        XCTAssertEqual(CloudMerge.streak(new, old).best, 200)
        XCTAssertEqual(CloudMerge.streak(old, new).current, 12, "a run long over doesn't add to today's")
        XCTAssertEqual(CloudMerge.streak(old, new).lastDay, "2026-12-18")
    }

    func testANewPhonesFirstDayCarriesOnTheOldPhonesStreak() {
        let old = Streak(current: 200, best: 200, lastDay: "2026-12-17")
        let new = Streak(current: 1, best: 1, lastDay: "2026-12-18")
        for merged in [CloudMerge.streak(old, new), CloudMerge.streak(new, old)] {
            XCTAssertEqual(merged.current, 201)
            XCTAssertEqual(merged.best, 201)
            XCTAssertEqual(merged.lastDay, "2026-12-18")
        }
    }

    /// One phone, a rest day inside its own run: the copy kept with iCloud (or on the phone, with
    /// iCloud off) must not count the day nobody played.
    func testARestDayInsideTheRunIsNotCounted() {
        let stored = Streak(current: 5, best: 5, lastDay: "2026-12-22")
        let phone = Streak(current: 6, best: 6, lastDay: "2026-12-24", restDay: "2026-12-23")
        for merged in [CloudMerge.streak(stored, phone), CloudMerge.streak(phone, stored)] {
            XCTAssertEqual(merged.current, 6)
            XCTAssertEqual(merged.best, 6)
            XCTAssertEqual(merged.restDay, "2026-12-23")
        }
    }

    /// An old phone opened a month later: the run went on elsewhere, with three rest days in it, of
    /// which only the last is still known. The count the newer phone kept is the right one.
    func testRestDaysNobodyRemembersAreNotCountedEither() {
        let old = Streak(current: 100, best: 100, lastDay: "2026-08-01")
        let new = Streak(current: 127, best: 127, lastDay: "2026-08-31", restDay: "2026-08-27")
        for merged in [CloudMerge.streak(old, new), CloudMerge.streak(new, old)] {
            XCTAssertEqual(merged.current, 127)
            XCTAssertEqual(merged.best, 127)
        }
    }

    func testOneMissedDayBetweenTwoPhonesIsTheRestDay() {
        let old = Streak(current: 40, best: 40, lastDay: "2026-12-16")
        let new = Streak(current: 1, best: 1, lastDay: "2026-12-18")
        let merged = CloudMerge.streak(old, new)
        XCTAssertEqual(merged.current, 41)
        XCTAssertEqual(merged.restDay, "2026-12-17")
        // The week's rest day was already spent: the run starts over.
        let rested = Streak(current: 40, best: 40, lastDay: "2026-12-16", restDay: "2026-12-14")
        XCTAssertEqual(CloudMerge.streak(rested, new).current, 1)
        XCTAssertEqual(CloudMerge.streak(rested, new).best, 40)
    }

    func testTheSameDayOnTwoPhonesKeepsTheLongerRun() {
        let a = Streak(current: 9, best: 9, lastDay: "2026-12-18")
        let b = Streak(current: 4, best: 30, lastDay: "2026-12-18", restDay: "2026-12-15")
        let merged = CloudMerge.streak(a, b)
        XCTAssertEqual(merged.current, 9)
        XCTAssertEqual(merged.best, 30)
        XCTAssertEqual(merged.restDay, "2026-12-15")
        XCTAssertEqual(CloudMerge.streak(b, a), merged)
    }

    func testAnEmptyStreakChangesNothing() {
        let kept = Streak(current: 7, best: 9, lastDay: "2026-12-18", restDay: "2026-12-10")
        XCTAssertEqual(CloudMerge.streak(kept, Streak()), kept)
        XCTAssertEqual(CloudMerge.streak(Streak(), kept), kept)
    }

    // MARK: The daily habit

    func testTheDailyRecordKeepsBothPhonesMarksAndMoves() {
        var old = DailyRecord()
        old.streak = Streak(current: 30, best: 30, lastDay: "2026-12-17")
        old.marks = [7, 30]
        old.moveResults = ["2026-12-16": .firstTry, "2026-12-17": .missed]
        old.hours = [19, 20]
        old.seeded = true
        old.reminderAsked = true
        var new = DailyRecord()
        new.streak = Streak(current: 1, best: 1, lastDay: "2026-12-18")
        new.moveResults = ["2026-12-18": .firstTry]
        new.day = "2026-12-18"
        new.puzzlesSolved = 2
        let merged = CloudMerge.daily(newer: new, older: old)
        XCTAssertEqual(merged.streak.current, 31)
        XCTAssertEqual(merged.marks, [7, 30])
        XCTAssertEqual(merged.moveResults.count, 3)
        XCTAssertEqual(merged.hours, [19, 20])
        XCTAssertEqual(merged.day, "2026-12-18")
        XCTAssertEqual(merged.puzzlesSolved, 2)
        XCTAssertTrue(merged.seeded)
        XCTAssertTrue(merged.reminderAsked)
        // Joined again with either side, nothing more changes.
        XCTAssertEqual(CloudMerge.daily(newer: merged, older: old), merged)
        XCTAssertEqual(CloudMerge.daily(newer: merged, older: new), merged)
    }

    // MARK: The army

    func testAPieceTakesTheLargerCountsAndBothSetsOfHonours() {
        var here = veteran(xp: 500)
        here.streakMarks = [7]
        var there = veteran(xp: 620)
        there.games = 75
        there.trophies = [4]
        there.takenBy = [3: 2, 5: 1]
        there.revenge = [3]
        let merged = CloudMerge.piece(newer: here, older: there)
        XCTAssertEqual(merged.xp, 620)
        XCTAssertEqual(merged.games, 75)
        XCTAssertEqual(merged.wins, 30)
        XCTAssertEqual(merged.trophies, [2, 4])
        XCTAssertEqual(merged.takenBy, [3: 4, 5: 1])
        XCTAssertEqual(merged.revenge, [3])
        XCTAssertEqual(merged.streakMarks, [7])
    }

    func testAPiecesNameIsTheOneGivenLastUnlessThatCopyHasFoughtLess() {
        let renamed = veteran(named: "Al", xp: 500)
        let before = veteran(named: "Bruno", xp: 500)
        XCTAssertEqual(CloudMerge.piece(newer: renamed, older: before).name, "Al", "a rename on this phone sticks")
        // A new phone's first game, with a name of its own, never renames the veteran.
        let recruit = veteran(named: "Pawn", xp: 4)
        XCTAssertEqual(CloudMerge.piece(newer: recruit, older: before).name, "Bruno")
        XCTAssertEqual(CloudMerge.piece(newer: veteran(named: nil, xp: 900), older: before).name, "Bruno")
    }

    func testTwoArmiesBecomeOneWithEveryPieceOfBoth() {
        let here = ArmyStore.Army(records: [.queen: veteran(xp: 10)], captives: [:])
        let there = ArmyStore.Army(records: [.queen: veteran(xp: 500), .king: veteran(named: "Rex", xp: 80)],
                                   captives: [.aPawn: 3])
        let merged = CloudMerge.army(newer: here, older: there)
        XCTAssertEqual(Set(merged.records.keys), [.queen, .king])
        XCTAssertEqual(merged.records[.queen]?.xp, 500)
        XCTAssertEqual(merged.records[.king]?.name, "Rex")
        XCTAssertEqual(merged.captives, [.aPawn: 3], "prisoners follow the army that has fought more")
        XCTAssertEqual(CloudMerge.army(newer: merged, older: there), merged)
        XCTAssertEqual(CloudMerge.army(newer: merged, older: here), merged)
        XCTAssertEqual(CloudMerge.army(newer: ArmyStore.Army(), older: there), there, "an empty army takes iCloud's whole")
    }

    // MARK: Training, puzzles, endgames

    func testTrainingKeepsEveryLessonAndTheLargerXP() {
        var here = TrainingCloud()
        here.lessonsDone = ["forks": day2, "pins": day2]
        here.xp = 120
        here.skills = ["forks": SkillRecord(rating: 900, attempts: 4)]
        here.days = ["2026-12-18": DayNote(xp: 20, highlights: ["Pins"])]
        var there = TrainingCloud()
        there.lessonsDone = ["forks": day1, "skewers": day1]
        there.xp = 900
        there.sessionsDone = 40
        there.placement = 1400
        there.skills = ["forks": SkillRecord(rating: 1300, attempts: 60), "pins": SkillRecord(rating: 1100, attempts: 9)]
        there.days = ["2026-12-01": DayNote(xp: 50, highlights: ["Forks"])]
        let merged = CloudMerge.training(newer: here, older: there)
        XCTAssertEqual(Set(merged.lessonsDone.keys), ["forks", "pins", "skewers"])
        XCTAssertEqual(merged.lessonsDone["forks"], day1, "done from the first time")
        XCTAssertEqual(merged.xp, 900)
        XCTAssertEqual(merged.sessionsDone, 40)
        XCTAssertEqual(merged.placement, 1400)
        XCTAssertEqual(merged.skills["forks"]?.attempts, 60)
        XCTAssertEqual(merged.skills["pins"]?.attempts, 9)
        XCTAssertEqual(merged.days.count, 2)
        XCTAssertEqual(CloudMerge.training(newer: merged, older: here), merged)
        XCTAssertEqual(CloudMerge.training(newer: merged, older: there), merged)
    }

    func testOnlyTheSmallPartOfTrainingTravelsAndTheRestStaysOnThePhone() {
        var progress = TrainingProgress()
        progress.xp = 10
        progress.items = ["drill-1": ItemRecord(box: 3, due: day2, lastSeen: day1)]
        var fromCloud = TrainingCloud(progress)
        XCTAssertEqual(fromCloud.xp, 10)
        fromCloud.xp = 700
        let applied = fromCloud.applied(to: progress)
        XCTAssertEqual(applied.xp, 700)
        XCTAssertEqual(applied.items, progress.items, "the drill boxes stay as they are on this phone")
        XCTAssertEqual(TrainingCloud(applied), fromCloud)
    }

    func testThePuzzleRatingGoesWithThePhoneThatPlayedMoreAndBestsAreTheLarger() {
        var here = PuzzleCloud()
        here.rating = 1050
        here.played = 6
        here.rushBest = 14
        var there = PuzzleCloud()
        there.rating = 1620
        there.played = 800
        there.solved = 500
        there.highestRating = 1700
        there.bestStreak = 21
        let merged = CloudMerge.puzzles(newer: here, older: there)
        XCTAssertEqual(merged.rating, 1620)
        XCTAssertEqual(merged.played, 800)
        XCTAssertEqual(merged.solved, 500)
        XCTAssertEqual(merged.highestRating, 1700)
        XCTAssertEqual(merged.bestStreak, 21)
        XCTAssertEqual(merged.rushBest, 14)
        XCTAssertEqual(CloudMerge.puzzles(newer: there, older: here).rating, 1620)
    }

    func testAnEndgameLearnedOnEitherPhoneIsLearned() {
        var here = EndgameRecord(date: day2, moves: 14, clean: false)
        here.completions = 2
        let there = EndgameRecord(date: day1, moves: 11, clean: true)
        let merged = CloudMerge.endgames(newer: ["lucena": here], older: ["lucena": there, "philidor": there])
        XCTAssertEqual(Set(merged.keys), ["lucena", "philidor"])
        XCTAssertEqual(merged["lucena"]?.firstDone, day1)
        XCTAssertEqual(merged["lucena"]?.lastDone, day2)
        XCTAssertEqual(merged["lucena"]?.completions, 2)
        XCTAssertEqual(merged["lucena"]?.clean, true)
        XCTAssertEqual(merged["lucena"]?.bestMoves, 11)
    }

    // MARK: Rivals and the rating

    func testRivalsBeatenAndTheirMarksAreKeptFromBothPhones() {
        var here = RivalsCloud()
        here.beaten = ["the cub"]
        here.marks = ["cub": ["staked"]]
        here.bestRating = 1250
        here.ratingStart = 1200
        var there = RivalsCloud()
        there.beaten = ["the cub", "the hunter"]
        there.marks = ["cub": ["alone"], "hunter": ["alone"]]
        there.bestRating = 1710
        there.startLevel = 3
        there.rating = RatingStanding(rating: 1688.4, games: 90, asOf: day1)
        let merged = CloudMerge.rivals(newer: here, older: there)
        XCTAssertEqual(merged.beaten, ["the cub", "the hunter"])
        XCTAssertEqual(merged.marks["cub"], ["alone", "staked"], "in the order the marks are kept")
        XCTAssertEqual(merged.marks["hunter"], ["alone"])
        XCTAssertEqual(merged.bestRating, 1710)
        XCTAssertEqual(merged.startLevel, 3)
        XCTAssertEqual(merged.ratingStart, 1200)
        XCTAssertEqual(merged.rating?.games, 90)
        XCTAssertEqual(CloudMerge.rivals(newer: there, older: here), merged, "the same whichever phone asks")
    }

    func testTheRatingThatStandsIsFromTheGamePlayedLast() {
        let old = RatingStanding(rating: 1500, games: 40, asOf: day1)
        let new = RatingStanding(rating: 1460, games: 12, asOf: day2)
        XCTAssertEqual(CloudMerge.rating(old, new), new)
        XCTAssertEqual(CloudMerge.rating(new, old), new)
        XCTAssertEqual(CloudMerge.rating(nil, old), old)
        XCTAssertNil(CloudMerge.rating(nil, nil))
    }

    func testAPhoneWithNoGamesGoesOnFromTheRatingICloudBrought() throws {
        let suite = "CloudProgressTests-rating-\(UUID().uuidString)"
        suites.append(suite)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let brought = RatingStanding(rating: 1600, games: 50, asOf: day1)
        RatingStanding.keep(brought, RatingStanding.offeredKey, defaults)
        RatingStanding.note([], defaults: defaults)
        XCTAssertEqual(RatingStanding.carried(defaults), brought)
        XCTAssertEqual(RatingStanding.saved(RatingStanding.ownKey, defaults), brought, "its standing is the one it took")

        let ladder = HomeLadder(games: [], start: 1200, carried: brought)
        XCTAssertEqual(ladder.yourRating, 1600, "shown at once: the 50 games behind it count")
        XCTAssertEqual(ladder.gamesCounted, 50)
        // The next game moves it as the 51st would (K 20), not as a first game (K 40).
        XCTAssertEqual(HomeLadder.elo([(1600, 1)], from: 1600, already: 50), 1610)
        XCTAssertEqual(HomeLadder.elo([(1600, 1)], from: 1600, already: 2), 1620)
        XCTAssertNil(HomeLadder.elo([(1600, 1)], from: 1600, already: 1), "too few games still shows none")
        XCTAssertNil(HomeLadder(games: [], start: 1200, carried: nil).yourRating)
    }

    func testTheBestsOfTheRoomsAreTheLarger() {
        var here = BestsCloud()
        here.calculation = 4
        here.guess = ["immortal": 60]
        var there = BestsCloud()
        there.calculation = 9
        there.guess = ["immortal": 45, "evergreen": 80]
        let merged = CloudMerge.bests(newer: here, older: there)
        XCTAssertEqual(merged.calculation, 9)
        XCTAssertEqual(merged.guess, ["immortal": 60, "evergreen": 80])
    }

    // MARK: Settings

    func testSettingsTakeTheNewest() {
        let newer: [String: CloudSetting] = ["haptics": .flag(false), "boardTheme": .text("noir")]
        let older: [String: CloudSetting] = ["haptics": .flag(true), "coach": .text("vera")]
        XCTAssertEqual(CloudMerge.settings(newer: newer, older: older),
                       ["haptics": .flag(false), "boardTheme": .text("noir"), "coach": .text("vera")])
    }

    func testASavedSettingKeepsItsKind() throws {
        let suite = "CloudProgressTests-kinds-\(UUID().uuidString)"
        suites.append(suite)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(true, forKey: "a")
        defaults.set(3, forKey: "b")
        defaults.set(0.5, forKey: "c")
        defaults.set("noir", forKey: "d")
        XCTAssertEqual(CloudProgress.setting(defaults.object(forKey: "a")), .flag(true))
        XCTAssertEqual(CloudProgress.setting(defaults.object(forKey: "b")), .number(3))
        XCTAssertEqual(CloudProgress.setting(defaults.object(forKey: "c")), .decimal(0.5))
        XCTAssertEqual(CloudProgress.setting(defaults.object(forKey: "d")), .text("noir"))
        XCTAssertNil(CloudProgress.setting(defaults.object(forKey: "missing")))
    }

    // MARK: Who the player is online

    private let keyA = String(repeating: "a", count: 32)
    private let keyB = String(repeating: "b", count: 32)

    func testAPhoneWithNoKeyTakesICloudsAndWithItTheUsername() {
        let cloud = CloudIdentity(playerKey: keyA, hasUsername: true, name: "Alex")
        let both = CloudMerge.identity(device: CloudIdentity(), cloud: cloud, deviceIsNewer: false)
        XCTAssertEqual(both.device, cloud)
        XCTAssertEqual(both.cloud, cloud)
    }

    func testAKeyWithNoUsernameGivesWayToICloudsKey() {
        let fresh = CloudIdentity(playerKey: keyB, hasUsername: false, name: "")
        let cloud = CloudIdentity(playerKey: keyA, hasUsername: true, name: "Alex")
        let both = CloudMerge.identity(device: fresh, cloud: cloud, deviceIsNewer: true)
        XCTAssertEqual(both.device.playerKey, keyA)
        XCTAssertEqual(both.device.name, "Alex")
        XCTAssertEqual(both.cloud, cloud, "a new install never replaces the key in iCloud")
    }

    func testAPhoneWithAUsernameFillsAnICloudThatHasNone() {
        let mine = CloudIdentity(playerKey: keyB, hasUsername: true, name: "Sam")
        for cloud in [CloudIdentity(), CloudIdentity(playerKey: keyA, hasUsername: false, name: "")] {
            let both = CloudMerge.identity(device: mine, cloud: cloud, deviceIsNewer: true)
            XCTAssertEqual(both.device, mine)
            XCTAssertEqual(both.cloud, mine)
        }
    }

    func testTwoUsernamesAreBothLeftAlone() {
        let mine = CloudIdentity(playerKey: keyB, hasUsername: true, name: "Sam")
        let cloud = CloudIdentity(playerKey: keyA, hasUsername: true, name: "Alex")
        let both = CloudMerge.identity(device: mine, cloud: cloud, deviceIsNewer: true)
        XCTAssertEqual(both.device, mine)
        XCTAssertEqual(both.cloud, cloud)
    }

    func testTheNameFriendsSeeIsTheOneTypedLast() {
        let mine = CloudIdentity(playerKey: keyA, hasUsername: true, name: "Alexander")
        let cloud = CloudIdentity(playerKey: keyA, hasUsername: true, name: "Alex")
        XCTAssertEqual(CloudMerge.identity(device: mine, cloud: cloud, deviceIsNewer: true).cloud.name, "Alexander")
        XCTAssertEqual(CloudMerge.identity(device: mine, cloud: cloud, deviceIsNewer: false).device.name, "Alex")
    }

    // MARK: Two phones and one iCloud

    func testANewInstallGetsItsProgressBackAndNeverWritesOverICloud() throws {
        let cloud = FakeCloud()
        let old = try phone(cloud)
        let army = ArmyStore.Army(records: [.queen: veteran()])
        try save(army, "army.json", in: old.folder)
        var daily = DailyRecord()
        daily.streak = Streak(current: 200, best: 200, lastDay: "2026-12-17")
        daily.seeded = true
        try save(daily, "daily.json", in: old.folder)
        old.defaults.set(["the cub", "the hunter"], forKey: RivalBoardsEarned.key)
        old.defaults.set(keyA, forKey: OnlinePlayerKey.key)
        old.defaults.set(Data("{}".utf8), forKey: FriendDirectory.youKey)
        old.defaults.set("Alex", forKey: ChallengeName.key)
        old.defaults.set(false, forKey: "haptics")
        old.sync.sync()
        XCTAssertEqual(old.sync.arrivals, 0, "nothing came back to the phone that had it all")
        let kept = cloud.values
        XCTAssertNotNil(kept[CloudProgress.cloudKey(.army)])
        XCTAssertNotNil(kept[CloudProgress.cloudKey(.identity)])
        XCTAssertNil(kept[CloudProgress.cloudKey(.puzzles)], "a part with nothing in it isn't sent")

        // The app deleted and installed again: empty files, empty settings, the same iCloud.
        let new = try phone(cloud)
        new.sync.sync()
        XCTAssertEqual(cloud.values, kept, "the empty install changed nothing in iCloud")
        XCTAssertEqual(new.sync.arrivals, 1)
        XCTAssertEqual(ProgressFile.read(ArmyStore.Army.self, at: new.folder.appendingPathComponent("army.json")), army)
        XCTAssertEqual(ProgressFile.read(DailyRecord.self, at: new.folder.appendingPathComponent("daily.json"))?.streak.current, 200)
        XCTAssertEqual(RivalBoardsEarned.names(new.defaults), ["the cub", "the hunter"])
        XCTAssertEqual(new.defaults.string(forKey: OnlinePlayerKey.key), keyA, "the username's key is back")
        XCTAssertEqual(new.defaults.string(forKey: ChallengeName.key), "Alex")
        XCTAssertEqual(new.defaults.object(forKey: "haptics") as? Bool, false)

        // Settled: opening either phone again writes nothing more.
        let writes = cloud.writes
        new.sync.sync()
        old.sync.sync()
        XCTAssertEqual(cloud.writes, writes)
        XCTAssertEqual(new.sync.arrivals, 1)
    }

    func testAnInstallWithNothingSendsNothing() throws {
        let cloud = FakeCloud()
        let new = try phone(cloud)
        new.sync.sync()
        XCTAssertTrue(cloud.values.isEmpty)
        XCTAssertEqual(new.sync.arrivals, 0)
    }

    func testAGamePlayedBeforeICloudArrivedIsJoinedNotLost() throws {
        let cloud = FakeCloud()
        let old = try phone(cloud)
        try save(ArmyStore.Army(records: [.queen: veteran(xp: 500)]), "army.json", in: old.folder)
        old.sync.sync()

        // The new phone played one game first: a pawn the old phone never used, and a queen with less.
        let new = try phone(FakeCloud())
        var pawn = PieceRecord()
        pawn.games = 1
        pawn.xp = 6
        try save(ArmyStore.Army(records: [.ePawn: pawn, .queen: veteran(named: nil, xp: 4)]), "army.json", in: new.folder)
        let late = CloudProgress(cloud: cloud, defaults: new.defaults, folder: new.folder)
        late.sync()
        let joined = try XCTUnwrap(ProgressFile.read(ArmyStore.Army.self, at: new.folder.appendingPathComponent("army.json")))
        XCTAssertEqual(joined.records[.queen]?.xp, 500)
        XCTAssertEqual(joined.records[.queen]?.name, "Bruno")
        XCTAssertEqual(joined.records[.ePawn]?.xp, 6)
        // And the old phone gets the pawn.
        old.sync.sync()
        XCTAssertEqual(ProgressFile.read(ArmyStore.Army.self, at: old.folder.appendingPathComponent("army.json")), joined)
    }

    func testAnArmyErasedOnOnePhoneStaysErasedOnTheOther() throws {
        let cloud = FakeCloud()
        let first = try phone(cloud)
        try save(ArmyStore.Army(records: [.queen: veteran()]), "army.json", in: first.folder)
        first.sync.sync()
        let second = try phone(cloud)
        second.sync.sync()

        // "Erase every piece's record" on the first phone.
        try save(ArmyStore.Army(), "army.json", in: first.folder)
        first.sync.startedOver(.army)
        second.sync.sync()
        XCTAssertEqual(ProgressFile.read(ArmyStore.Army.self, at: second.folder.appendingPathComponent("army.json")), ArmyStore.Army())
        first.sync.sync()
        XCTAssertEqual(ProgressFile.read(ArmyStore.Army.self, at: first.folder.appendingPathComponent("army.json")), ArmyStore.Army(),
                       "and it doesn't come back from the other phone")
    }

    func testDeletingTheAccountTakesTheKeyOutOfICloudAndOffTheOtherPhone() throws {
        let cloud = FakeCloud()
        let first = try phone(cloud)
        first.defaults.set(keyA, forKey: OnlinePlayerKey.key)
        first.defaults.set(Data("{}".utf8), forKey: FriendDirectory.youKey)
        first.sync.sync()
        let second = try phone(cloud)
        second.sync.sync()
        XCTAssertEqual(second.defaults.string(forKey: OnlinePlayerKey.key), keyA)

        // Delete my account on the first phone: it forgets the key, then tells iCloud.
        first.defaults.removeObject(forKey: OnlinePlayerKey.key)
        first.defaults.removeObject(forKey: FriendDirectory.youKey)
        first.sync.accountDeleted()
        let data = try XCTUnwrap(cloud.values[CloudProgress.cloudKey(.identity)])
        XCTAssertNil(try JSONDecoder().decode(CloudSection<CloudIdentity>.self, from: data).value.playerKey)
        second.sync.sync()
        XCTAssertNil(second.defaults.string(forKey: OnlinePlayerKey.key), "the other phone forgets the deleted key")
        first.sync.sync()
        XCTAssertNil(first.defaults.string(forKey: OnlinePlayerKey.key), "and it never comes back")
    }

    func testANewPhoneWaitsToHearFromICloudBeforeItSendsAnything() throws {
        let cloud = FakeCloud()
        let new = try phone(cloud)
        var time = day1
        new.sync.now = { time }
        new.sync.holdOff = 30
        try save(ArmyStore.Army(records: [.queen: veteran(xp: 4)]), "army.json", in: new.folder)
        new.sync.sync()
        XCTAssertTrue(cloud.values.isEmpty, "the first seconds: iCloud's copy may still be on its way")
        time = day1.addingTimeInterval(31)
        new.sync.sync()
        XCTAssertNotNil(cloud.values[CloudProgress.cloudKey(.army)], "nothing came: this phone's is the first copy")
    }

    func testAChangedSettingOnOnePhoneReachesTheOther() throws {
        let cloud = FakeCloud()
        let first = try phone(cloud)
        let second = try phone(cloud)
        var time = day1
        first.sync.now = { time }
        second.sync.now = { time }
        first.defaults.set("noir", forKey: "boardTheme")
        second.defaults.set("gilded", forKey: "boardTheme")
        first.sync.sync()
        second.sync.sync()
        XCTAssertEqual(second.defaults.string(forKey: "boardTheme"), "noir", "a phone joining takes iCloud's settings")
        time = day2
        second.defaults.set("midnight", forKey: "boardTheme")
        second.sync.sync()
        first.sync.sync()
        XCTAssertEqual(first.defaults.string(forKey: "boardTheme"), "midnight", "then the one changed last wins")
        XCTAssertEqual(second.defaults.string(forKey: "boardTheme"), "midnight")
    }
}
