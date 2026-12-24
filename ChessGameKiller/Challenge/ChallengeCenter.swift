import Foundation
import Observation

/// Challenge a friend, for the whole app: the friend games on this phone, the links that open
/// them, and which of its screens is up (the composer, an invite, or a game).
/// The app owns one and puts it in the environment; `challengeHost()` shows its screens.
@MainActor
@Observable
final class ChallengeCenter {
    enum Screen {
        /// Making a challenge, and sending it.
        case composer(ChallengeComposer)
        /// A friend's challenge, opened from its link.
        case invite(ChallengeInvite)
        /// A game: the lobby while nobody has joined, then the board.
        case game(OnlineGame)
        /// Play online: players waiting now, and finding a game.
        case online(OnlineLobby)

        /// Tells the screens apart, so moving between them is animated and each starts fresh.
        var key: String {
            switch self {
            case .composer: return "composer"
            case .invite(let invite): return "invite-\(invite.code)"
            case .game(let game): return "game-\(ObjectIdentifier(game).hashValue)"
            case .online: return "online"
            }
        }
    }

    private(set) var screen: Screen? = nil
    /// One of the screens is up (or about to be).
    var isPresenting: Bool { screen != nil }

    let store: ChallengeStore
    /// Friends by @username: the player's username, their people, and challenges sent to them.
    let friends: FriendDirectory
    @ObservationIgnored let api: ChallengeAPI
    @ObservationIgnored private let sounds: SoundPlaying?
    @ObservationIgnored private let defaults: UserDefaults
    /// A finished friend game, to keep with the player's games. ContentView keeps it in its vault,
    /// the only place games.json is written from.
    @ObservationIgnored var onGameFinished: (@MainActor (SavedGame) -> Void)?
    /// A finished game the player asked to review from its end card: ContentView opens it in
    /// Rewind once this screen has gone, and sets this back to nil.
    var reviewing: UUID? = nil
    /// The player's games, so a friend, online or daily game can be saved for analysis from its
    /// own screen (☆ Save, Alex 2026-11-29). ContentView hands it over; this screen sits outside it.
    var vault: GameVault?
    @ObservationIgnored private var lastRefresh: Date?
    /// Never asks the server about the listed games: CI's pictures list games the server doesn't have.
    @ObservationIgnored var holdsStill = false
    /// A link opened during a timed game: it opens once that game is closed.
    @ObservationIgnored private(set) var heldCode: String?
    /// A game just closed whose move is still on its way. Opened again, it is this same game: a new one
    /// would show the move taken back while this one still sends it. It keeps itself alive while it sends.
    @ObservationIgnored private weak var closing: OnlineGame?

    /// The list is fetched again at most this often, unless asked.
    static let refreshInterval: TimeInterval = 15
    /// The player said yes to the rules for playing people (App Store guideline 1.2). Asked once, before
    /// the first screen that meets anyone (`OnlineRulesView`); nothing reaches another person before it.
    static let rulesAgreedKey = "online.rulesAgreed"

    init(api: ChallengeAPI, store: ChallengeStore, sounds: SoundPlaying?, defaults: UserDefaults = .standard,
         friendsAPI: FriendDirectoryAPI? = nil) {
        self.api = api
        self.store = store
        self.friends = FriendDirectory(api: friendsAPI, defaults: defaults)
        self.sounds = sounds
        self.defaults = defaults
    }

    /// The app's: the real server, the friend games saved on this phone and the bundled sounds.
    static func live() -> ChallengeCenter {
        ChallengeCenter(api: LiveChallengeAPI(), store: .live(), sounds: SoundPlayer.shared,
                        friendsAPI: LiveFriendDirectoryAPI())
    }

    // MARK: The player's name

    /// The name friends see, remembered from the last challenge.
    var playerName: String {
        defaults.string(forKey: ChallengeName.key) ?? ""
    }

    func rememberName(_ name: String) {
        let clean = ChallengeName.clean(name)
        guard !clean.isEmpty else { return }
        defaults.set(clean, forKey: ChallengeName.key)
    }

    // MARK: Screens

    /// Opens the composer: pick a clock and a side, then send the link.
    func compose() {
        leaveScreen(keeping: nil)
        screen = .composer(ChallengeComposer(center: self))
    }

    /// Sends one of the player's people a game straight away (a face on Home's Play a friend
    /// row): the composer opens on them and makes the challenge with the clock, days and side
    /// picked last time, so it lands on "Sent". Without a username of the player's own yet, the
    /// composer waits with the friend picked, and its button asks for one first.
    func challenge(_ person: FriendPerson) {
        let composer = ChallengeComposer(center: self)
        composer.recipient = person
        // The challenge is made at once: the composer opens on "Sending to Sam…", not on a
        // form the person never asked to fill in.
        // Nothing goes out before the yes to the rules: the composer waits with the friend picked.
        let agreed = defaults.bool(forKey: Self.rulesAgreedKey)
        if friends.you != nil, agreed { composer.sendStraight() }
        leaveScreen(keeping: nil)
        screen = .composer(composer)
        guard agreed, let you = friends.you else { return }
        let pick = Self.lastPick(defaults)
        let name: String = playerName.isEmpty ? you.name : playerName
        Task { await composer.create(name: name, clock: pick.clock, days: pick.days, side: pick.side) }
    }

    /// The clock, days per move and side last picked in the composer (its own defaults when none).
    static func lastPick(_ defaults: UserDefaults) -> (clock: FriendClock?, days: Int?, side: SideChoice) {
        let clock = OnlineLobby.clock(id: defaults.string(forKey: "challenge.clock") ?? TimeControl.rapid10.rawValue)
        let saved = defaults.integer(forKey: "challenge.days")
        let days: Int? = clock == nil && DailyDays.options.contains(saved) ? saved : nil
        let side = SideChoice(rawValue: defaults.string(forKey: "challenge.side") ?? "") ?? .white
        return (clock, days, side)
    }

    /// Opens Play online: players waiting now, and finding a game with one.
    func playOnline() {
        if case .online? = screen { return }
        leaveScreen(keeping: nil)
        // The screen starts it checking the lobby once it shows.
        screen = .online(OnlineLobby(center: self, defaults: defaults))
    }

    /// Opens a challenge link: `https://play.chess-game-killer.workers.dev/c/CODE` or `chessgamekiller://c/CODE`.
    /// False for a link that isn't one.
    @discardableResult
    func open(_ url: URL) -> Bool {
        guard let code = ChallengeLink.code(from: url) else { return false }
        open(code: code)
        return true
    }

    /// Opens a game by its code: one of the player's own straight away, anyone else's as an invite.
    func open(code text: String) {
        guard let code = ChallengeLink.code(fromText: text) else { return }
        if case .game(let game)? = screen, game.code == code { return }
        // Leaving a timed game under way runs your clock down, so the link waits for it to close.
        if case .game(let game)? = screen, game.phase == .playing, game.isTimed {
            heldCode = code
            game.notify("Finish this game first. The other challenge opens after it.", symbol: "hourglass")
            return
        }
        if let record = store.game(code: code) {
            play(record)
            return
        }
        if case .invite(let invite)? = screen, invite.code == code { return }
        leaveScreen(keeping: nil)
        let invite = ChallengeInvite(code: code, center: self)
        screen = .invite(invite)
        Task { await invite.load() }
    }

    /// Opens one of the player's friend games.
    func play(_ record: FriendGame, initial: FriendGameState? = nil) {
        if case .game(let game)? = screen, game.code == record.code { return }
        if let closing, closing.code == record.code, closing.pending != nil { return show(closing) }
        show(makeGame(record, initial: initial))
    }

    /// Puts a game on screen: live, watched for leaving and screenshots.
    func show(_ game: OnlineGame) {
        if case .game(let current)? = screen, current === game { return }
        leaveScreen(keeping: game)
        screen = .game(game)
        game.activate()
    }

    /// A game wired to the list: every change is saved, and a finished game is kept with the player's games.
    func makeGame(_ record: FriendGame, initial: FriendGameState? = nil) -> OnlineGame {
        // With sounds on, a friend's move made while the player was away plays out when the game opens.
        let game = OnlineGame(record: record, api: api, sounds: sounds, seen: sounds == nil ? nil : defaults)
        game.onChange = { [weak self, weak game] record in
            guard let self else { return }
            self.store.add(record)
            // The friend opened the link while the player was still sending it: on to the board.
            if let game, case .composer(let composer)? = self.screen, composer.game === game, game.phase != .waiting {
                self.show(game)
            }
        }
        game.onFinish = { [weak self] record, state in
            self?.keep(record, state)
        }
        game.onMoveLost = { [weak self] record, san in
            self?.announce(GameAlertNote(code: record.code, title: "\(san) may not have been sent",
                                         detail: "No connection in your game with \(record.opponentName ?? "your friend"). Tap to look.",
                                         symbol: "wifi.exclamationmark"))
        }
        if let initial { game.apply(initial) }
        return game
    }

    /// Closes the screens. A game under way is left (in a timed game, the clock keeps running).
    func dismiss() {
        leaveScreen(keeping: nil)
        screen = nil
        if let held = heldCode {
            heldCode = nil
            open(code: held)
        }
    }

    /// Review game, on a finished game's end card (Alex, 2026-11-11, audit pick O1): the game
    /// is kept with the player's games now, not at the next refresh, its screen closes, and
    /// it opens in Rewind.
    func review(_ game: OnlineGame) {
        guard let state = game.state, let onGameFinished else { return }
        let date = state.updatedAt > 0 ? Date(timeIntervalSince1970: state.updatedAt / 1000) : Date.now
        guard let saved = game.savedGame(date: date) else { return }
        if store.game(code: game.code)?.recorded != true {
            onGameFinished(saved)
            store.markRecorded(code: game.code)
        }
        dismiss()
        reviewing = saved.id
    }

    /// Takes a finished game off the list. Games still going stay.
    func remove(_ record: FriendGame) {
        guard record.isOver || store.game(code: record.code)?.isOver == true else { return }
        store.remove(code: record.code)
    }

    private func leaveScreen(keeping kept: OnlineGame?) {
        switch screen {
        case .game(let game)? where game !== kept:
            if game.pending != nil { closing = game }
            game.deactivate()
        case .composer(let composer)?:
            if let waiting = composer.game, waiting !== kept { waiting.deactivate() }
        case .online(let lobby)?:
            lobby.stop()
        default:
            break
        }
    }

    // MARK: The list

    /// How many players wait in the online lobby, for the home card; nil until asked (or offline).
    private(set) var onlineWaiting: Int? = nil
    @ObservationIgnored private var lastLobbyCount: Date?

    /// Asks the lobby how many players are waiting, at most every 20 seconds.
    func refreshOnlineCount() async {
        if let lastLobbyCount, Date.now.timeIntervalSince(lastLobbyCount) < 20 { return }
        lastLobbyCount = .now
        onlineWaiting = (try? await api.lobby())?.waiting
    }

    /// Brings the unfinished games up to date: whose move it is, and which ended meanwhile.
    /// At most every 15 seconds unless `force`d.
    func refreshGames(force: Bool = false) async {
        if holdsStill { return }
        if !force, let lastRefresh, Date.now.timeIntervalSince(lastRefresh) < Self.refreshInterval { return }
        lastRefresh = .now
        // A daily game someone started while the app was closed joins the list first.
        if case .online? = screen {} else { await PendingDailySeek.collect(api: api, store: store, defaults: defaults) }
        // Games still going, finished ones not yet kept with the player's games, and finished ones
        // the player asked a rematch of: the friend may accept long after this phone closed the game.
        let due = store.games.filter { !$0.isOver || !$0.recorded || $0.isWatchedForRematch() }
        for record in due {
            if case .game(let game)? = screen, game.code == record.code { continue }
            do {
                let state = try await api.game(record.code, token: record.token)
                if let updated = store.update(code: record.code, from: state), updated.isOver {
                    keep(updated, state)
                }
                // The friend took the rematch while this game was closed: the new game joins the
                // list, and a banner says so.
                if record.awaitsRematch, state.status == .over, let next = state.rematch?.code {
                    if store.game(code: next) != nil {
                        store.stopAwaitingRematch(code: record.code)
                    } else if let rematch = await adoptRematch(next, from: record) {
                        store.stopAwaitingRematch(code: record.code)
                        announce(GameAlertNote.rematch(rematch.record))
                    }
                }
            } catch let error as ChallengeError where error.isNotFound {
                if record.isOver {
                    store.markRecorded(code: record.code)
                    store.stopAwaitingRematch(code: record.code)
                } else {
                    // The server no longer has it: a challenge nobody took, long expired.
                    var expired = record
                    expired.status = .over
                    expired.result = FriendGameState.Result(winner: nil, reason: .expired)
                    expired.updatedAt = .now
                    expired.recorded = true
                    store.add(expired)
                }
            } catch {
                return
            }
        }
    }

    // MARK: Rematches made while the old game was closed

    /// Takes the player's seat in a rematch the server made from one of their finished games: the
    /// old game's token holds the new seat (play/PROTOCOL.md). Nil when it couldn't be taken now.
    private func adoptRematch(_ next: String, from old: FriendGame) async -> (record: FriendGame, state: FriendGameState)? {
        guard let ticket = try? await api.join(next, name: playerName, token: old.token) else { return nil }
        let record = FriendGame(code: next, token: ticket.token, seat: ticket.seat, state: ticket.game)
        store.add(record)
        return (record, ticket.game)
    }

    /// A game opened by its code turned out to be the rematch of one of the player's own games
    /// (its alert was tapped, say): takes the seat and opens the board. False when it isn't one,
    /// and the invite screen carries on.
    func openRematch(_ state: FriendGameState) async -> Bool {
        guard let before = state.rematchOf, let old = store.game(code: before), store.game(code: state.code) == nil,
              let rematch = await adoptRematch(state.code, from: old) else { return false }
        // Still on that invite: on to the board. Otherwise the game waits in the list.
        if case .invite(let invite)? = screen, invite.code == rematch.record.code {
            play(rematch.record, initial: rematch.state)
        }
        return true
    }

    /// A code that isn't in the list can still be the player's own game: the one someone started with the daily
    /// seek left up while the app was closed (its alert was tapped, say). Picks it up from the lobby and opens
    /// the board. False when it isn't that, and the invite screen carries on.
    func openDailyMatch(_ code: String) async -> Bool {
        await PendingDailySeek.collect(api: api, store: store, defaults: defaults)
        guard let record = store.game(code: code) else { return false }
        // Still on that invite: on to the board. Otherwise the game waits in the list.
        if case .invite(let invite)? = screen, invite.code == code { play(record) }
        return true
    }

    // MARK: Alerts while the app is open

    /// A word about one of the player's games while the app is open: a small banner at the top,
    /// where the phone's own alert would have been. Tapping it opens the game.
    private(set) var gameAlert: GameAlertNote? = nil

    /// Shows the banner, unless that game is the one on screen.
    func announce(_ note: GameAlertNote?) {
        guard let note, !holdsStill else { return }
        if case .game(let game)? = screen, game.code == note.code { return }
        if case .composer(let composer)? = screen, composer.game?.code == note.code { return }
        gameAlert = note
    }

    /// Puts the banner away: this one, or whichever is up.
    func dismissGameAlert(_ note: GameAlertNote? = nil) {
        if let note, gameAlert?.id != note.id { return }
        gameAlert = nil
    }

    /// A phone alert arrived while the app was open (DailyNotificationDelegate): the banner shows
    /// in its place and the list is brought up to date at once.
    func alertArrived(kind: String?, code: String, title: String, body: String) async {
        let note = GameAlertNote.make(kind: kind, code: code, title: title, body: body,
                                      opponent: store.game(code: code)?.opponentName)
        announce(note)
        // A challenge shows as the invite banner instead, once the inbox has it.
        await friends.checkInbox(force: true)
        await refreshGames(force: true)
    }

    /// Keeps a finished game with the player's games, once.
    private func keep(_ record: FriendGame, _ state: FriendGameState) {
        guard store.game(code: record.code)?.recorded != true else { return }
        let date = state.updatedAt > 0 ? Date(timeIntervalSince1970: state.updatedAt / 1000) : Date.now
        let opponent = state[record.seat.opposite].name.map(ChallengeName.clean).flatMap { $0.isEmpty ? nil : $0 }
            ?? record.opponentName ?? "Friend"
        guard let saved = FriendGameArchive.savedGame(state, seat: record.seat, id: record.id, date: date, opponent: opponent) else {
            // Nothing to keep: aborted, cancelled, or expired.
            store.markRecorded(code: record.code)
            return
        }
        // Until the game screen has hooked up its vault, the game waits to be kept next time.
        guard let onGameFinished else { return }
        onGameFinished(saved)
        store.markRecorded(code: record.code)
    }
}

/// The composer's work: making the challenge, and the lobby game that starts the moment it exists.
@MainActor
@Observable
final class ChallengeComposer {
    private(set) var created: FriendGame? = nil
    private(set) var link: URL? = nil
    private(set) var isCreating = false
    private(set) var problem: String? = nil
    /// Opened from a friend's face to send a game at once: the form stays out of sight while
    /// the challenge is made. If it can't be made, the form comes back with the reason.
    private(set) var sendsStraight = false

    func sendStraight() {
        sendsStraight = true
    }
    /// The friend picked by username, if any: the challenge goes straight to them.
    var recipient: FriendPerson? = nil
    /// Where sending to `recipient` stands once the challenge exists.
    private(set) var delivery: Delivery? = nil
    /// The new challenge, live from the start, so a friend joining is seen at once.
    private(set) var game: OnlineGame? = nil

    @ObservationIgnored private weak var center: ChallengeCenter?

    init(center: ChallengeCenter) {
        self.center = center
    }

    enum Delivery: Equatable {
        case sending(FriendPerson)
        case sent(FriendPerson)
        case failed(FriendPerson, String)
    }

    /// The side the friend plays.
    var friendSeat: FriendSeat? { created?.seat.opposite }

    /// Sends the challenge to the picked friend (again, after a failure).
    func deliver() async {
        guard let center, let created, let person = recipient else { return }
        if case .sending? = delivery { return }
        delivery = .sending(person)
        if let problem = await center.friends.send(code: created.code, to: person) {
            delivery = .failed(person, problem)
        } else {
            delivery = .sent(person)
        }
    }

    func create(name: String, clock: FriendClock?, days: Int? = nil, side: SideChoice) async {
        guard !isCreating, created == nil, let center else { return }
        isCreating = true
        problem = nil
        defer {
            isCreating = false
            if created == nil { sendsStraight = false }
        }
        center.rememberName(name)
        do {
            let reply = try await center.api.create(name: ChallengeName.clean(name), side: side, clock: clock, days: clock == nil ? days : nil)
            let record = FriendGame(code: reply.code, token: reply.token, seat: reply.seat, state: reply.game)
            center.store.add(record)
            // Sent or accepted a challenge: the iPhone asks once to allow alerts for it.
            PhoneAlerts.askIfNeeded()
            // Closed while the challenge was being made: it waits in Friend games, with nothing left running.
            guard case .composer(let shown)? = center.screen, shown === self else { return }
            let game = center.makeGame(record, initial: reply.game)
            game.activate()
            self.game = game
            link = reply.inviteURL
            created = record
            if recipient != nil { await deliver() }
        } catch is CancellationError {
        } catch let error as ChallengeError {
            problem = error.message
        } catch {
            problem = ChallengeError.unreachable.message
        }
    }

    /// On to the lobby: the board, waiting for the friend.
    func goToBoard() {
        guard let game else { return }
        center?.show(game)
    }
}

/// A friend's challenge, opened from its link: what it is, and taking the seat.
@MainActor
@Observable
final class ChallengeInvite {
    enum Stage: Equatable {
        case loading
        case ready(FriendGameState)
        /// Taken, cancelled, expired, over, or no such game.
        case unavailable(title: String, detail: String)
        /// The server couldn't be reached.
        case failed(String)
    }

    let code: String
    private(set) var stage: Stage = .loading
    private(set) var isJoining = false
    private(set) var joinProblem: String? = nil

    @ObservationIgnored private weak var center: ChallengeCenter?

    init(code: String, center: ChallengeCenter) {
        self.code = code
        self.center = center
    }

    /// The challenger's name.
    var host: String {
        guard case .ready(let state) = stage else { return "Your friend" }
        return Self.name(of: state.creator, in: state)
    }

    func load() async {
        guard let center else { return }
        stage = .loading
        if await center.openDailyMatch(code) { return }
        do {
            // No seat yet: the invite shows the game without its chat.
            let state = try await center.api.game(code, token: nil)
            // The rematch of one of the player's own games, made after they closed it: theirs to play, not an invite.
            if state.status != .waiting, await center.openRematch(state) { return }
            stage = Self.stage(for: state)
        } catch let error as ChallengeError {
            stage = error.isNotFound
                ? .unavailable(title: "No game with this code",
                               detail: "Check the code and try again. A challenge nobody takes expires after 7 days.")
                : .failed(error.message)
        } catch {
            stage = .failed(ChallengeError.unreachable.message)
        }
    }

    func accept(name: String) async {
        guard let center, !isJoining, case .ready = stage else { return }
        isJoining = true
        joinProblem = nil
        defer { isJoining = false }
        center.rememberName(name)
        do {
            let ticket = try await center.api.join(code, name: ChallengeName.clean(name), token: nil)
            let record = FriendGame(code: code, token: ticket.token, seat: ticket.seat, state: ticket.game)
            center.store.add(record)
            // Sent or accepted a challenge: the iPhone asks once to allow alerts for it.
            PhoneAlerts.askIfNeeded()
            guard case .invite(let shown)? = center.screen, shown === self else { return }
            center.play(record, initial: ticket.game)
        } catch is CancellationError {
        } catch let error as ChallengeError {
            if error.code == "seat_taken" {
                stage = .unavailable(title: "This challenge was taken", detail: "Someone else accepted it first.")
            } else if let game = error.game, game.status != .waiting {
                stage = Self.stage(for: game)
            } else if error.code == "game_over" {
                stage = .unavailable(title: "This game is over", detail: "Ask \(host) for a new link to play again.")
            } else if error.isNotFound {
                stage = .unavailable(title: "No game with this code", detail: "The challenge isn't on the server any more.")
            } else {
                joinProblem = error.message
            }
        } catch {
            joinProblem = ChallengeError.unreachable.message
        }
    }

    /// What the invite screen shows for a game as it stands.
    static func stage(for state: FriendGameState) -> Stage {
        let host = name(of: state.creator, in: state)
        switch state.status {
        case .waiting:
            return .ready(state)
        case .active:
            return .unavailable(title: "This challenge was taken",
                                detail: "Someone already accepted it. Ask \(host) for a new link.")
        case .over:
            switch state.result?.reason {
            case .cancelled?:
                return .unavailable(title: "\(host) cancelled this challenge", detail: "Ask \(host) for a new link.")
            case .expired?:
                return .unavailable(title: "This challenge expired",
                                    detail: "Nobody took it within 7 days. Ask \(host) for a new link.")
            default:
                return .unavailable(title: "This game is over", detail: "Ask \(host) for a new link to play again.")
            }
        }
    }

    private static func name(of seat: FriendSeat, in state: FriendGameState) -> String {
        let clean = state[seat].name.map(ChallengeName.clean) ?? ""
        return clean.isEmpty ? "Your friend" : clean
    }
}
