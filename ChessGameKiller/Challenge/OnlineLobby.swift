import Foundation
import Observation

// Play online: games with players waiting right now, not only friends with a link. Timed games are
// rated; games with no clock are just for fun. Daily games (days per move, no clock) are rated too,
// and their waiting player may close the app: the seek stays up and the game is picked up later.
// The server keeps a lobby (play/PROTOCOL.md, "Play online"): a player waits there with a clock,
// and anyone can take them on by name, or find a game and be paired with the closest rating.
// A paired game is an ordinary friend game on the server (rated when it has a clock), so OnlineGame plays it.

/// One player waiting in the lobby.
struct LobbyPlayer: Decodable, Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var rating: Int
    var provisional = false
    /// Nil: waiting for a game with no clock (or a daily one).
    var clock: FriendClock?
    /// Waiting for a daily game with this many days per move.
    var days: Int?
    /// How long they have waited, in milliseconds.
    var waitingFor: Double = 0

    /// "1250", or "1200?" while their rating is still settling.
    var ratingLabel: String { "\(rating)\(provisional ? "?" : "")" }

    /// "Blitz · 5+0", "Daily · 2 days", or "No clock".
    var clockLine: String {
        if let days { return "Daily · \(DailyDays.label(days))" }
        return clock.map { "\($0.kind) · \($0.label)" } ?? "No clock"
    }
    /// "5 minutes each", "2 days a move", or "no clock".
    var clockPhrase: String {
        if let days { return DailyDays.phrase(days) }
        return clock?.phrase ?? "no clock"
    }

    /// Waiting at this clock, or these days per move.
    func plays(_ clock: FriendClock?, days: Int?) -> Bool {
        self.days == days && (days != nil || self.clock == clock)
    }

    enum CodingKeys: String, CodingKey {
        case id, name, rating, provisional, clock, days, waitingFor
    }

    init(id: String, name: String, rating: Int, provisional: Bool = false, clock: FriendClock?, days: Int? = nil, waitingFor: Double = 0) {
        self.id = id
        self.name = name
        self.rating = rating
        self.provisional = provisional
        self.clock = clock
        self.days = days
        self.waitingFor = waitingFor
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        let raw = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        let clean = ChallengeName.clean(raw)
        name = clean.isEmpty ? "Player" : clean
        rating = try c.decodeIfPresent(Int.self, forKey: .rating) ?? 1200
        provisional = try c.decodeIfPresent(Bool.self, forKey: .provisional) ?? false
        // The clock is always said: null for no clock. A player without one at all is broken.
        guard c.contains(.clock) else {
            throw DecodingError.keyNotFound(CodingKeys.clock, .init(codingPath: c.codingPath, debugDescription: "No clock"))
        }
        clock = try c.decodeIfPresent(FriendClock.self, forKey: .clock)
        days = try c.decodeIfPresent(Int.self, forKey: .days)
        waitingFor = try c.decodeIfPresent(Double.self, forKey: .waitingFor) ?? 0
    }
}

struct LobbyList: Decodable, Equatable, Sendable {
    var players: [LobbyPlayer] = []
    var waiting = 0

    enum CodingKeys: String, CodingKey {
        case players, waiting
    }

    init(players: [LobbyPlayer] = [], waiting: Int? = nil) {
        self.players = players
        self.waiting = waiting ?? players.count
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // One entry the app can't read never hides the others.
        let entries = try c.decodeIfPresent([Lossy<LobbyPlayer>].self, forKey: .players) ?? []
        players = entries.compactMap(\.value)
        waiting = try c.decodeIfPresent(Int.self, forKey: .waiting) ?? players.count
    }
}

/// The player's online rating.
struct OnlineRating: Codable, Equatable, Sendable {
    var rating: Int
    var games: Int
    var provisional: Bool

    var label: String { "\(rating)\(provisional ? "?" : "")" }
}

/// A game the lobby started: the seat and token that prove it is ours.
struct LobbyMatch: Decodable, Equatable, Sendable {
    var code: String
    var seat: FriendSeat
    var token: String
    /// Sent to the player who took the other on; the one who waited fetches it.
    var game: FriendGameState?
}

/// Every lobby reply: still waiting (`seek`, `token` the first time), a game (`match`), or cancelled.
struct LobbyReply: Decodable, Equatable, Sendable {
    var seek: LobbyPlayer?
    var token: String?
    var you: OnlineRating?
    var match: LobbyMatch?
    var cancelled: Bool?
    /// How many wait in the lobby, the player included.
    var waiting: Int?
}

/// The app's private id for its player online. Ratings are kept by it on the server, which only
/// ever stores its hash. Made once, kept on this phone, never shown.
enum OnlinePlayerKey {
    static let key = "online.playerKey"

    static func current(_ defaults: UserDefaults = .standard) -> String {
        if let saved = defaults.string(forKey: key), saved.count == 32, saved.allSatisfy(\.isHexDigit) {
            return saved
        }
        var bytes = [UInt8](repeating: 0, count: 16)
        for index in bytes.indices { bytes[index] = UInt8.random(in: 0...255) }
        let made = bytes.map { String(format: "%02x", $0) }.joined()
        defaults.set(made, forKey: key)
        return made
    }
}

/// A daily seek left up while the app is closed: the lobby keeps it a week, and the game someone
/// starts with it waits there until this phone picks it up.
struct PendingDailySeek: Codable, Equatable, Sendable {
    var id: String
    var token: String
    var days: Int
    var since: Date

    static let key = "online.dailySeek"

    static func load(_ defaults: UserDefaults = .standard) -> PendingDailySeek? {
        guard let data = defaults.data(forKey: key), let seek = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        // The lobby lets a daily seek go after a week.
        return Date.now.timeIntervalSince(seek.since) < 7 * 86_400 ? seek : nil
    }

    static func save(_ seek: PendingDailySeek?, _ defaults: UserDefaults = .standard) {
        if let seek, let data = try? JSONEncoder().encode(seek) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    /// Checks a daily seek left up, and adds the game to the player's games once someone took it on.
    /// Called with the games refresh, so a game started while the app was closed appears on Home.
    @MainActor
    static func collect(api: ChallengeAPI, store: ChallengeStore, defaults: UserDefaults = .standard) async {
        guard let pending = load(defaults) else {
            save(nil, defaults)
            return
        }
        do {
            let reply = try await api.checkSeek(pending.id, token: pending.token)
            guard let match = reply.match else { return }
            // The seat is kept before anything else is asked or forgotten: this token is the only way to it.
            if store.game(code: match.code) == nil {
                store.add(FriendGame(code: match.code, token: match.token, seat: match.seat, isCreator: false, status: .active))
            }
            save(nil, defaults)
            if let state = try? await api.game(match.code, token: match.token) {
                store.update(code: match.code, from: state)
            }
        } catch let error as ChallengeError where error.isNotFound {
            // The lobby let it go (a week passed, or it was cancelled).
            save(nil, defaults)
        } catch {}
    }
}

/// The Play online screen's work: who is waiting, taking one of them on, and finding a game.
@MainActor
@Observable
final class OnlineLobby {
    /// Who the lobby paired the person with, shown in the filled seat for a moment before the
    /// game opens: without it the game opened with no word on who it was or which side you play.
    struct FoundOpponent: Equatable {
        var name: String
        /// "1250", in a rated game.
        var rating: String?
        var youPlay: FriendSeat
    }

    private(set) var found: FoundOpponent?

    /// How long "Found" holds before the board opens. Nothing under test, so tests don't wait.
    static var foundHold: Duration { Welcome.isUnderTest ? .zero : .milliseconds(1000) }

    enum Phase: Equatable {
        /// Looking at who is waiting.
        case browsing
        /// Waiting in the lobby at a clock (nil: no clock), or with days per move for a daily game, since a moment.
        case searching(FriendClock?, days: Int?, since: Date)
        /// A game was found: opening it.
        case starting
    }

    /// The quick picks always in view: no clock first (just for fun, not rated), then the rated ones.
    static let quickPicks: [FriendClock?] = [nil, .init(initial: 180, increment: 2), .init(initial: 300, increment: 0),
                                             .init(initial: 600, increment: 0), .init(initial: 900, increment: 10)]

    /// One family of clocks under More times.
    struct ClockGroup: Identifiable, Equatable {
        let name: String
        let clocks: [FriendClock]
        var id: String { name }
    }

    /// Every clock Play online offers past the quick picks, by family. Each lands in the family
    /// `FriendClock.kind` gives it, so the line under the chips agrees with its group.
    static let moreClocks: [ClockGroup] = [
        ClockGroup(name: "Bullet", clocks: [minutes(1, 0), minutes(1, 1), minutes(2, 1)]),
        ClockGroup(name: "Blitz", clocks: [minutes(3, 0), minutes(3, 2), minutes(5, 0), minutes(5, 3)]),
        ClockGroup(name: "Rapid", clocks: [minutes(10, 0), minutes(10, 5), minutes(15, 10), minutes(20, 0)]),
        ClockGroup(name: "Classical", clocks: [minutes(30, 0), minutes(30, 20), minutes(45, 15), minutes(60, 0)]),
    ]

    private static func minutes(_ minutes: Int, _ increment: Int) -> FriendClock {
        FriendClock(initial: minutes * 60, increment: increment)
    }

    /// How the picked clock is kept: "5+0", or "none" for no clock (the same as TimeControl's raw values).
    static func clockID(_ clock: FriendClock?) -> String {
        guard let clock else { return TimeControl.unlimited.rawValue }
        return "\(clock.initial / 60)+\(clock.increment)"
    }

    /// The clock kept as `id`; nil for no clock. Anything unreadable is 5+0.
    static func clock(id: String) -> FriendClock? {
        if id == TimeControl.unlimited.rawValue { return nil }
        let parts = id.split(separator: "+").compactMap { Int($0) }
        guard parts.count == 2, parts[0] >= 1, parts[0] <= 60, parts[1] >= 0, parts[1] <= 60 else {
            return minutes(5, 0)
        }
        return minutes(parts[0], parts[1])
    }

    /// The line under the chips: "Blitz · 3 minutes each plus 2 seconds a move". No clock says it isn't rated.
    static func detail(_ clock: FriendClock?, days: Int? = nil) -> String {
        if clock == nil, let days {
            return "\(DailyDays.phrase(days)) · rated · play over days, close the app between moves"
        }
        guard let clock else { return "No clock · take all the time you like, not rated" }
        // The app's own time controls keep the words they have everywhere else.
        return clock.timeControl?.detail ?? "\(clock.kind) · \(clock.phrase)"
    }

    private(set) var players: [LobbyPlayer] = []
    private(set) var waiting = 0
    private(set) var you: OnlineRating?
    private(set) var phase: Phase = .browsing
    private(set) var problem: String?
    /// Loaded the list at least once.
    private(set) var hasLoaded = false
    /// Checks of the lobby that failed in a row. Two, and the screen says the connection is lost
    /// rather than counting up as if it were still looking.
    private(set) var misses = 0
    var isOffline: Bool { misses >= 2 }
    /// The player being taken on, while that is under way.
    private(set) var challenging: String?

    @ObservationIgnored private weak var center: ChallengeCenter?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var seekID: String?
    @ObservationIgnored private var seekToken: String?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var isStopped = false
    @ObservationIgnored private var isCreatingSeek = false

    /// How often the list and a waiting seek are checked.
    static let interval: Duration = .seconds(2)

    init(center: ChallengeCenter, defaults: UserDefaults = .standard) {
        self.center = center
        self.defaults = defaults
    }

    private var player: String { OnlinePlayerKey.current(defaults) }

    var isSearching: Bool {
        if case .searching = phase { return true }
        return false
    }

    /// Players waiting at `clock` (nil: no clock) or `days` first, then the rest; never the player's own seek.
    func sorted(for clock: FriendClock?, days: Int? = nil) -> [LobbyPlayer] {
        let others = players.filter { $0.id != seekID }
        return others.filter { $0.plays(clock, days: days) } + others.filter { !$0.plays(clock, days: days) }
    }

    /// Waiting for a daily game, which stays up when the screen closes.
    var isWaitingDaily: Bool {
        if case .searching(_, let days?, _) = phase { return days > 0 }
        return false
    }

    // MARK: Running

    /// Keeps the list fresh (and a waiting seek checked in) while the screen is up.
    func start() {
        isStopped = false
        guard loop == nil else { return }
        // A daily seek left up earlier: still waiting for it.
        if phase == .browsing, seekID == nil, let pending = PendingDailySeek.load(defaults) {
            seekID = pending.id
            seekToken = pending.token
            phase = .searching(nil, days: pending.days, since: pending.since)
        }
        loop = Task { [weak self] in
            if let self, self.you == nil {
                self.you = try? await self.center?.api.rating(player: self.player)
            }
            while !Task.isCancelled {
                await self?.tick()
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    /// The screen closed: stop checking, and leave the lobby. A daily seek stays up: its game is picked
    /// up with the player's games once someone takes it on.
    func stop() {
        isStopped = true
        loop?.cancel()
        loop = nil
        if isWaitingDaily {
            seekID = nil
            seekToken = nil
            phase = .browsing
            return
        }
        guard let id = seekID, let token = seekToken, let api = center?.api else { return }
        seekID = nil
        seekToken = nil
        if isSearching { phase = .browsing }
        Task { _ = try? await api.cancelSeek(id, token: token) }
    }

    func tick() async {
        guard !isStopped, !Task.isCancelled, let api = center?.api else { return }
        if let id = seekID, let token = seekToken {
            do {
                let reply = try await api.checkSeek(id, token: token)
                if let match = reply.match {
                    await open(match)
                    return
                }
                guard !isStopped, !Task.isCancelled else { return }
            } catch let error as ChallengeError where error.isNotFound {
                guard !isStopped, !Task.isCancelled else { return }
                // The lobby lost the seek (the server restarted, say): wait again.
                if case .searching(let clock, let days, _) = phase {
                    seekID = nil
                    seekToken = nil
                    forgetDaily(id)
                    await find(clock: clock, days: days, name: center?.playerName ?? "")
                }
            } catch {}
        }
        guard !isStopped, !Task.isCancelled else { return }
        do {
            let list = try await api.lobby()
            guard !isStopped, !Task.isCancelled else { return }
            players = list.players
            waiting = list.waiting
            hasLoaded = true
            misses = 0
            if problem == ChallengeError.unreachable.message { problem = nil }
        } catch let error as ChallengeError {
            guard !isStopped, !Task.isCancelled else { return }
            misses += 1
            if !hasLoaded { problem = error.message }
        } catch {}
    }

    // MARK: Playing

    /// Waits for a game at `clock` (nil: no clock), or with `days` per move, taking on the closest-rated player
    /// already waiting at the same.
    func find(clock: FriendClock?, days: Int? = nil, name: String) async {
        guard !isStopped, !isCreatingSeek, let center, phase == .browsing || isSearching, seekID == nil else { return }
        isCreatingSeek = true
        defer { isCreatingSeek = false }
        center.rememberName(name)
        problem = nil
        let days = clock == nil ? days : nil
        phase = .searching(clock, days: days, since: .now)
        do {
            let reply = try await center.api.seek(name: ChallengeName.clean(name), clock: clock, days: days, player: player)
            if let you = reply.you { self.you = you }
            if let match = reply.match {
                await open(match)
            } else if let seek = reply.seek, let token = reply.token {
                // Closed while the seek was being made: leave at once.
                guard isSearching, !isStopped, !Task.isCancelled else {
                    _ = try? await center.api.cancelSeek(seek.id, token: token)
                    return
                }
                seekID = seek.id
                seekToken = token
                if let days {
                    PendingDailySeek.save(PendingDailySeek(id: seek.id, token: token, days: days, since: .now), defaults)
                    // The app will usually be closed when someone takes it on: the iPhone asks once to allow alerts.
                    PhoneAlerts.askIfNeeded()
                }
                if let waiting = reply.waiting { self.waiting = waiting }
            } else {
                phase = .browsing
                problem = ChallengeError.badReply.message
            }
        } catch is CancellationError {
            phase = .browsing
        } catch let error as ChallengeError {
            phase = .browsing
            problem = error.message
        } catch {
            phase = .browsing
            problem = ChallengeError.unreachable.message
        }
    }

    /// Stops waiting. If someone took the player on just then, their game opens instead.
    func cancel() async {
        guard let center, let id = seekID, let token = seekToken else {
            phase = .browsing
            return
        }
        seekID = nil
        seekToken = nil
        phase = .browsing
        do {
            let reply = try await center.api.cancelSeek(id, token: token)
            if let match = reply.match { await open(match) }
            forgetDaily(id)
        } catch let error as ChallengeError {
            // Not heard, or taken in this very moment: the token is kept, the only way to its game.
            if error.isNotFound { forgetDaily(id) } else { problem = error.message }
        } catch {}
    }

    /// Lets go of the daily seek `id`, and of no other.
    private func forgetDaily(_ id: String) {
        if PendingDailySeek.load(defaults)?.id == id { PendingDailySeek.save(nil, defaults) }
    }

    /// Takes on one waiting player: challenging the online player.
    func challenge(_ opponent: LobbyPlayer, name: String) async {
        guard let center, challenging == nil, phase != .starting else { return }
        center.rememberName(name)
        challenging = opponent.id
        problem = nil
        defer { challenging = nil }
        // Waiting meanwhile? Leave the lobby first, so nobody else pairs with this player too.
        // A daily seek can stay up: it is a game for later.
        if seekID != nil {
            if isWaitingDaily {
                seekID = nil
                seekToken = nil
                phase = .browsing
            } else {
                await cancel()
            }
        }
        guard phase == .browsing else { return }
        do {
            let reply = try await center.api.play(opponent.id, name: ChallengeName.clean(name), player: player)
            if let you = reply.you { self.you = you }
            if let match = reply.match { await open(match) }
        } catch let error as ChallengeError {
            if error.isNotFound {
                players.removeAll { $0.id == opponent.id }
                problem = "\(opponent.name) isn't waiting any more. Pick someone else, or find a game."
            } else {
                problem = error.message
            }
        } catch {
            problem = ChallengeError.unreachable.message
        }
    }

    /// Opens the game the lobby started.
    private func open(_ match: LobbyMatch) async {
        guard let center else { return }
        // The seat is kept before anything else is asked or forgotten, as in `PendingDailySeek.collect`:
        // if the page has closed meanwhile, the game waits with the player's games.
        if center.store.game(code: match.code) == nil {
            center.store.add(FriendGame(code: match.code, token: match.token, seat: match.seat, isCreator: false, status: .active))
        }
        guard !isStopped, phase != .starting else { return }
        found = nil
        phase = .starting
        if let pending = PendingDailySeek.load(defaults), pending.id == seekID { PendingDailySeek.save(nil, defaults) }
        seekID = nil
        seekToken = nil
        var state = match.game
        if state == nil {
            for _ in 0..<3 where state == nil {
                state = try? await center.api.game(match.code, token: match.token)
            }
        }
        guard let state else {
            // The friend games list opens it once the server answers.
            phase = .browsing
            problem = "Your game started, but couldn't be opened yet. It's in your games with friends."
            return
        }
        let record = FriendGame(code: match.code, token: match.token, seat: match.seat, state: state)
        center.store.add(record)
        // The seat fills with who it is, and holds about a second so it can be read.
        let them = match.seat.opposite
        found = FoundOpponent(name: state[them].name ?? "Your opponent", rating: state.ratings?[them].label,
                              youPlay: match.seat)
        if Self.foundHold > .zero { try? await Task.sleep(for: Self.foundHold) }
        // A daily game online can wait days for a move: the iPhone asks once to allow alerts for it.
        if record.days != nil { PhoneAlerts.askIfNeeded() }
        center.play(record, initial: state)
    }
}
