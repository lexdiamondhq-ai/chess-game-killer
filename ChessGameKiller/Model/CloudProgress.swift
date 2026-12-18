import Foundation
import Observation

/// Where the progress is kept in the player's iCloud: Apple's key-value store in the app, a
/// plain dictionary in the tests.
@MainActor
protocol CloudKeyValues: AnyObject {
    func data(forKey key: String) -> Data?
    func set(_ data: Data, forKey key: String)
    /// Asks iCloud for anything new and hands over what is waiting.
    func synchronize()
}

/// iCloud's key-value store (1 MB for the whole app, kept under the player's own Apple ID).
/// With iCloud off or signed out it keeps what it is given on the phone and sends nothing.
@MainActor
final class ICloudKeyValues: CloudKeyValues {
    let store: NSUbiquitousKeyValueStore

    init(_ store: NSUbiquitousKeyValueStore = .default) {
        self.store = store
    }

    func data(forKey key: String) -> Data? { store.data(forKey: key) }

    func set(_ data: Data, forKey key: String) { store.set(data, forKey: key) }

    func synchronize() { _ = store.synchronize() }
}

/// Keeps the player's progress in their own iCloud, so deleting the app or moving to a new
/// iPhone with the same Apple ID brings it back (finding B4, 2026-12-18).
///
/// What travels is small: the streak and rest days, the army, training (lessons, XP, skills, the
/// diary), the puzzle record, endgames learned, rivals beaten and their marks, the Home rating as
/// it stands, a few bests, the settings that matter, and the player's place online (the private
/// player key and the name friends see). Saved games, deep reviews, the drill boxes, the puzzle
/// review queue, the opening repertoire, the portrait photo and running friend games stay on
/// the phone: they are too big for the key-value store, or belong to one phone.
///
/// It works on the files and settings the stores already keep, so no store has to know about
/// it: at launch, before any store is read, and each time the app leaves or returns, the phone's
/// copy and iCloud's are joined by the rules in `CloudMerge` and both are brought up to date.
/// When iCloud changes something while the app is open, `arrivals` goes up and the game screen
/// has the stores read their files again. A phone with nothing yet never writes over iCloud.
///
/// Without iCloud (signed out, or switched off for the app) nothing arrives and nothing is
/// sent: the app works as it did.
@MainActor
@Observable
final class CloudProgress {
    static let shared = CloudProgress()

    /// Goes up each time iCloud changed something saved on this phone.
    private(set) var arrivals = 0

    /// The parts, each under its own key in iCloud.
    enum Part: String, CaseIterable {
        case identity, daily, army, training, puzzles, endgames, rivals, bests, settings
    }

    /// The settings that travel. Reminders stay with the phone (each asks its own permission),
    /// and so do the 3D board (it follows what the phone can draw) and the portrait photo.
    static let settingKeys = [
        "boardTheme", "pieceSet", "boardTilt", "showCoordinates", "heirloomMarks", "matchRival", "rivalThemes",
        "homeTone", "homeMusic", "soundEffects", "haptics", "coachVoiceMuted", "coachSpeaksOnSilent",
        "voiceReactions", "rivalBanter", "coachVerdicts", "showBestMoves", "showSecondBest", "confirmMoves", "coach",
    ]

    /// The most one part may weigh. Nine parts of this size still fit iCloud's 1 MB.
    static let partLimit = 100_000
    /// The most writes to iCloud in a minute, so two phones can never keep each other busy.
    static let writesAMinute = 60

    @ObservationIgnored private var cloud: CloudKeyValues?
    @ObservationIgnored private let defaults: UserDefaults
    /// The folder the stores keep their files in.
    @ObservationIgnored private var folder: URL?
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var recentWrites: [Date] = []
    /// The time, for the tests to set.
    @ObservationIgnored var now: () -> Date = { .now }
    /// How long a phone that has heard nothing from iCloud yet waits before it sends anything.
    /// A new install first gets what iCloud holds (it arrives a few seconds after the first
    /// launch); until then, or until this long has passed, nothing of its own goes up. iOS
    /// itself also drops what an app writes before that first download.
    @ObservationIgnored var holdOff: TimeInterval = 0

    /// Set once iCloud has been heard from on this install.
    static let joinedKey = "cloud.joined"
    /// When this install first looked at iCloud.
    static let firstLookKey = "cloud.firstLook"

    /// `cloud` nil: nothing is kept in iCloud until `start()`.
    init(cloud: CloudKeyValues? = nil, defaults: UserDefaults = .standard, folder: URL? = nil) {
        self.cloud = cloud
        self.defaults = defaults
        self.folder = folder
    }

    /// Whether this launch keeps progress in iCloud. Not the unit tests' host, and not a launch
    /// with arguments (the tap tests and CI's pictures start from a state of their own).
    static var isAllowed: Bool {
        guard !ChessGameKillerApp.isUnitTestHost else { return false }
        #if DEBUG
        if !UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain).isEmpty { return false }
        #endif
        return true
    }

    /// Connects to iCloud and joins what it holds with this phone's, before any store reads its
    /// file. Called once, as the app starts.
    func start() {
        guard cloud == nil, Self.isAllowed else { return }
        let store = NSUbiquitousKeyValueStore.default
        cloud = ICloudKeyValues(store)
        folder = ProgressFile.url("army.json")?.deletingLastPathComponent()
        holdOff = 30
        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: store, queue: .main
        ) { _ in
            Task { @MainActor in CloudProgress.shared.heardFromCloud() }
        }
        sync()
    }

    /// iCloud says its copy changed (another phone wrote, or the first download finished).
    func heardFromCloud() {
        defaults.set(true, forKey: Self.joinedKey)
        sync()
    }

    /// Whether this phone may write to iCloud yet (`holdOff`).
    private var maySend: Bool {
        if defaults.bool(forKey: Self.joinedKey) { return true }
        guard let first = defaults.object(forKey: Self.firstLookKey) as? Date else { return holdOff <= 0 }
        return now().timeIntervalSince(first) >= holdOff
    }

    /// Joins this phone's progress with iCloud's and brings both up to date.
    func sync() {
        guard let cloud, folder != nil else { return }
        cloud.synchronize()
        if defaults.object(forKey: Self.firstLookKey) == nil { defaults.set(now(), forKey: Self.firstLookKey) }
        var changedHere = false
        if settleIdentity() { changedHere = true }
        if settleDaily() { changedHere = true }
        if settleArmy() { changedHere = true }
        if settleTraining() { changedHere = true }
        if settlePuzzles() { changedHere = true }
        if settleEndgames() { changedHere = true }
        if settleRivals() { changedHere = true }
        if settleBests() { changedHere = true }
        if settleSettings() { changedHere = true }
        if changedHere { arrivals += 1 }
    }

    /// The player started a part over (Erase every piece's record, Erase training progress):
    /// iCloud's copy is replaced by the empty one, and the other phones follow.
    func startedOver(_ part: Part) {
        guard cloud != nil else { return }
        defaults.set(defaults.integer(forKey: Self.epochKey(part)) + 1, forKey: Self.epochKey(part))
        sync()
    }

    /// Delete my account: the player key is gone from this phone, so it goes from iCloud too,
    /// and the player's other phones forget it.
    func accountDeleted() {
        startedOver(.identity)
    }

    // MARK: Keys

    static func cloudKey(_ part: Part) -> String { "progress.\(part.rawValue)" }
    static func epochKey(_ part: Part) -> String { "cloud.epoch.\(part.rawValue)" }
    static func stampKey(_ part: Part) -> String { "cloud.stamp.\(part.rawValue)" }

    /// The copy of a part as it was last settled, kept beside the stores' files to tell when the
    /// phone's has changed since.
    private func seenURL(_ part: Part) -> URL? { folder?.appendingPathComponent("cloud-seen-\(part.rawValue).json") }

    private func file(_ name: String) -> URL? { folder?.appendingPathComponent(name) }

    // MARK: One part

    /// iCloud's copy of a part. `unreadable` when something is there that this build can't read
    /// (a later build's): the part is then left alone on both sides.
    private func cloudCopy<Value: Codable & Equatable>(_ part: Part, _ type: Value.Type) -> (copy: CloudSection<Value>?, unreadable: Bool) {
        guard let data = cloud?.data(forKey: Self.cloudKey(part)) else { return (nil, false) }
        defaults.set(true, forKey: Self.joinedKey)
        guard let copy = try? JSONDecoder().decode(CloudSection<Value>.self, from: data) else {
            NSLog("iCloud's copy of %@ couldn't be read, so it was left alone", part.rawValue)
            return (nil, true)
        }
        return (copy, false)
    }

    /// When the phone's copy of a part last changed: now, if it differs from the one last
    /// settled; the time kept from then otherwise. A part never settled before has no time, so
    /// a phone joining gives way to iCloud.
    private func stamp<Value: Codable & Equatable>(_ part: Part, local: Value) -> Date {
        let kept = defaults.object(forKey: Self.stampKey(part)) as? Date ?? .distantPast
        guard let url = seenURL(part), let data = try? Data(contentsOf: url),
              let seen = try? JSONDecoder().decode(Value.self, from: data) else { return kept }
        return seen == local ? kept : now()
    }

    private func remember<Value: Codable & Equatable>(_ part: Part, epoch: Int, stamp: Date, seen: Value) {
        defaults.set(epoch, forKey: Self.epochKey(part))
        defaults.set(stamp, forKey: Self.stampKey(part))
        if let url = seenURL(part), let data = try? JSONEncoder().encode(seen) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func send<Value: Codable & Equatable>(_ section: CloudSection<Value>, _ part: Part) {
        guard maySend, let cloud, let data = try? JSONEncoder().encode(section) else { return }
        guard data.count <= Self.partLimit else {
            NSLog("%@ is too big for iCloud (%ld bytes), so it stays on this phone", part.rawValue, data.count)
            return
        }
        let time = now()
        recentWrites.removeAll { time.timeIntervalSince($0) >= 60 }
        guard recentWrites.count < Self.writesAMinute else {
            NSLog("Too many writes to iCloud in a minute: %@ waits for the next time", part.rawValue)
            return
        }
        recentWrites.append(time)
        cloud.set(data, forKey: Self.cloudKey(part))
    }

    /// Joins the phone's copy of a part with iCloud's and brings iCloud up to date. Answers with
    /// what the phone should now hold when that differs from `local`, for the caller to save.
    /// `pristine` is the part as a new install has it: that is never sent to an iCloud that has
    /// no copy yet.
    private func settle<Value: Codable & Equatable>(
        _ part: Part, local: Value, pristine: Value, merge: (_ newer: Value, _ older: Value) -> Value
    ) -> Value? {
        let remote = cloudCopy(part, Value.self)
        guard !remote.unreadable else { return nil }
        let mine = CloudSection(epoch: defaults.integer(forKey: Self.epochKey(part)),
                                stamp: stamp(part, local: local), value: local)
        let settled = CloudMerge.settle(device: mine, cloud: remote.copy, merge: merge)
        remember(part, epoch: settled.epoch, stamp: settled.stamp, seen: settled.value)
        let nothingToSay = remote.copy == nil && settled.epoch == 0 && settled.value == pristine
        if settled != remote.copy, !nothingToSay { send(settled, part) }
        return settled.value == local ? nil : settled.value
    }

    private func write<Value: Encodable>(_ value: Value, to name: String) {
        guard let url = file(name) else { return }
        do {
            try JSONEncoder().encode(value).write(to: url, options: .atomic)
        } catch {
            NSLog("Couldn't save %@ from iCloud: %@", name, "\(error)")
        }
    }

    // MARK: The parts kept in files

    private func settleDaily() -> Bool {
        var local = ProgressFile.read(DailyRecord.self, at: file("daily.json")) ?? DailyRecord()
        local.renameOldDays()
        guard let merged = settle(.daily, local: local, pristine: DailyRecord(), merge: CloudMerge.daily(newer:older:)) else { return false }
        write(merged, to: "daily.json")
        return true
    }

    private func settleArmy() -> Bool {
        let local = ProgressFile.read(ArmyStore.Army.self, at: file("army.json")) ?? ArmyStore.Army()
        guard let merged = settle(.army, local: local, pristine: ArmyStore.Army(), merge: CloudMerge.army(newer:older:)) else { return false }
        write(merged, to: "army.json")
        return true
    }

    private func settleTraining() -> Bool {
        var progress = ProgressFile.read(TrainingProgress.self, at: file("training-progress.json")) ?? TrainingProgress()
        progress.renameOldDays()
        guard let merged = settle(.training, local: TrainingCloud(progress), pristine: TrainingCloud(),
                                  merge: CloudMerge.training(newer:older:)) else { return false }
        // Started over on another phone: the drill boxes and saved mistakes go with the rest.
        write(merged == TrainingCloud() ? TrainingProgress() : merged.applied(to: progress), to: "training-progress.json")
        return true
    }

    private func settlePuzzles() -> Bool {
        let progress = ProgressFile.read(PuzzleProgress.self, at: file("puzzle-progress.json")) ?? PuzzleProgress()
        guard let merged = settle(.puzzles, local: PuzzleCloud(progress), pristine: PuzzleCloud(),
                                  merge: CloudMerge.puzzles(newer:older:)) else { return false }
        write(merged.applied(to: progress), to: "puzzle-progress.json")
        return true
    }

    private func settleEndgames() -> Bool {
        let url = file("endgame-progress.json")
        let local = EndgameProgress.savedRecords(at: url)
        guard let merged = settle(.endgames, local: local, pristine: [:], merge: CloudMerge.endgames(newer:older:)) else { return false }
        if let url { EndgameProgress.write(merged, to: url) }
        return true
    }

    // MARK: The parts kept in settings

    private func settleRivals() -> Bool {
        var local = RivalsCloud()
        local.beaten = Set(defaults.stringArray(forKey: RivalBoardsEarned.key) ?? []).sorted()
        local.marks = (defaults.dictionary(forKey: RivalMarks.key) as? [String: [String]] ?? [:]).mapValues(CloudMerge.marks)
        local.bestRating = defaults.integer(forKey: RivalRatingReached.key)
        local.startLevel = defaults.object(forKey: RivalLadder.startKey) as? Int
        local.ratingStart = defaults.integer(forKey: HomeLadder.startKey)
        // The newest this phone knows of: its own, or one iCloud already brought.
        local.rating = CloudMerge.rating(RatingStanding.saved(RatingStanding.ownKey, defaults),
                                         RatingStanding.saved(RatingStanding.offeredKey, defaults))
        guard let merged = settle(.rivals, local: local, pristine: RivalsCloud(), merge: CloudMerge.rivals(newer:older:)) else { return false }
        defaults.set(merged.beaten, forKey: RivalBoardsEarned.key)
        defaults.set(merged.marks, forKey: RivalMarks.key)
        defaults.set(merged.bestRating, forKey: RivalRatingReached.key)
        if let start = merged.startLevel { defaults.set(start, forKey: RivalLadder.startKey) }
        if merged.ratingStart > 0 { defaults.set(merged.ratingStart, forKey: HomeLadder.startKey) }
        // Another phone's rating is only offered: a phone with games of its own keeps its own
        // count (`RatingStanding.note`).
        if let rating = merged.rating, rating != local.rating { RatingStanding.keep(rating, RatingStanding.offeredKey, defaults) }
        return true
    }

    private static let calculationKey = "calc.bestStreak"
    private static let guessKey = "guess.best"

    private func settleBests() -> Bool {
        var local = BestsCloud()
        local.calculation = defaults.integer(forKey: Self.calculationKey)
        local.guess = defaults.dictionary(forKey: Self.guessKey) as? [String: Int] ?? [:]
        guard let merged = settle(.bests, local: local, pristine: BestsCloud(), merge: CloudMerge.bests(newer:older:)) else { return false }
        defaults.set(merged.calculation, forKey: Self.calculationKey)
        defaults.set(merged.guess, forKey: Self.guessKey)
        return true
    }

    private func settleSettings() -> Bool {
        var local: [String: CloudSetting] = [:]
        for key in Self.settingKeys {
            if let value = Self.setting(defaults.object(forKey: key)) { local[key] = value }
        }
        guard let merged = settle(.settings, local: local, pristine: [:], merge: CloudMerge.settings(newer:older:)) else { return false }
        for (key, value) in merged where Self.settingKeys.contains(key) && local[key] != value {
            switch value {
            case .flag(let on): defaults.set(on, forKey: key)
            case .number(let number): defaults.set(number, forKey: key)
            case .decimal(let number): defaults.set(number, forKey: key)
            case .text(let text): defaults.set(text, forKey: key)
            }
        }
        return true
    }

    /// A saved setting as its kind: a switch, a whole number, a decimal or a word.
    static func setting(_ saved: Any?) -> CloudSetting? {
        if let text = saved as? String { return .text(text) }
        guard let number = saved as? NSNumber else { return nil }
        if CFGetTypeID(number as CFTypeRef) == CFBooleanGetTypeID() { return .flag(number.boolValue) }
        return CFNumberIsFloatType(number as CFNumber) ? .decimal(number.doubleValue) : .number(number.intValue)
    }

    // MARK: Who the player is online

    private func localIdentity() -> CloudIdentity {
        var key = defaults.string(forKey: OnlinePlayerKey.key)
        if let saved = key, !(saved.count == 32 && saved.allSatisfy(\.isHexDigit)) { key = nil }
        return CloudIdentity(playerKey: key, hasUsername: defaults.data(forKey: FriendDirectory.youKey) != nil,
                             name: defaults.string(forKey: ChallengeName.key) ?? "")
    }

    /// The player key and the name friends see. A phone with no username of its own takes
    /// iCloud's key, and with it the username and online rating the server keeps under it.
    private func settleIdentity() -> Bool {
        let remote = cloudCopy(.identity, CloudIdentity.self)
        guard !remote.unreadable else { return false }
        let local = localIdentity()
        let epoch = defaults.integer(forKey: Self.epochKey(.identity))
        let localStamp = stamp(.identity, local: local)
        var device = local
        var settledEpoch = epoch
        var settledStamp = localStamp
        if let cloud = remote.copy, cloud.epoch > epoch {
            // The account was deleted on another phone since: this one forgets it too, and takes
            // the key made after, if there is one.
            device = cloud.value
            settledEpoch = cloud.epoch
            settledStamp = cloud.stamp
        } else if let cloud = remote.copy, cloud.epoch == epoch {
            let both = CloudMerge.identity(device: local, cloud: cloud.value, deviceIsNewer: localStamp > cloud.stamp)
            device = both.device
            settledStamp = max(localStamp, cloud.stamp)
            let section = CloudSection(epoch: epoch, stamp: settledStamp, value: both.cloud)
            if section != cloud { send(section, .identity) }
        } else if epoch > 0 || local != CloudIdentity() {
            // iCloud has none yet, or an older one from before the account was deleted here.
            send(CloudSection(epoch: epoch, stamp: localStamp, value: local), .identity)
        }
        let keyChanged = device.playerKey != local.playerKey
        if keyChanged {
            // Whatever hung on the old key on this phone goes with it; the server answers for the new one.
            for key in [FriendDirectory.youKey, FriendDirectory.peopleKey, FriendDirectory.addedKey, PhoneAlerts.sentKey] {
                defaults.removeObject(forKey: key)
            }
            if let key = device.playerKey {
                defaults.set(key, forKey: OnlinePlayerKey.key)
            } else {
                defaults.removeObject(forKey: OnlinePlayerKey.key)
            }
        }
        let nameChanged = device.name != local.name && !device.name.isEmpty
        if nameChanged { defaults.set(device.name, forKey: ChallengeName.key) }
        remember(.identity, epoch: settledEpoch, stamp: settledStamp, seen: localIdentity())
        return keyChanged || nameChanged
    }
}
