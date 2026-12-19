import Foundation

/// Something a player does off the board, posted to `/api/games/{code}/action`.
enum ChallengeAction: String, Sendable {
    /// Before both sides have moved the server aborts instead.
    case resign
    /// Stops a game before both sides have moved.
    case abort
    /// The creator withdraws a challenge nobody has joined.
    case cancel
    case offerDraw = "offer_draw"
    case acceptDraw = "accept_draw"
    case declineDraw = "decline_draw"
    case rematch
    /// Presence: the app went to the background, or came back.
    case away, back
    /// Reported to the other side: a screenshot was taken, or screen recording started.
    case screenshot, recording
    /// Reports about the friend. A name report hides their name at once.
    case reportName = "report_name"
    case reportCheating = "report_cheating"
    /// Offensive chat: the owner gets the recent messages along with the report.
    case reportChat = "report_chat"
    /// Blocks the other player: their chat stops arriving, and the server keeps the two apart
    /// (no challenges, not found in search, never paired online). `unblock` takes it back.
    case block, unblock
    /// A quick bubble for the other side (see FriendReaction).
    case reactNice = "react_nice"
    case reactWhoa = "react_whoa"
    case reactHmm = "react_hmm"
    case reactGG = "react_gg"
    /// A short message for the other side (Chat). Sent with its words, by `chat(_:in:token:)`.
    case chat
}

/// The game server, as the app uses it. The live one talks to play/; tests use a fake.
@MainActor
protocol ChallengeAPI: AnyObject {
    /// Makes a challenge. `side` is the creator's; `clock` nil for no clock, and then `days` per move for a daily game.
    func create(name: String, side: SideChoice, clock: FriendClock?, days: Int?) async throws -> CreatedChallenge
    /// The game as it stands. With a seat's `token` it comes with the two players' chat; without
    /// (someone looking at an invite) the server leaves the chat out.
    func game(_ code: String, token: String?) async throws -> FriendGameState
    /// Takes the open seat, or with a token that already holds one, gets that seat back.
    func join(_ code: String, name: String, token: String?) async throws -> SeatTicket
    /// `ply` is the number of half-moves already played: the index this move will have.
    func move(_ code: String, uci: String, ply: Int, token: String) async throws -> FriendGameState
    func act(_ action: ChallengeAction, in code: String, token: String) async throws -> FriendGameState
    /// Sends the other side a short message. The server tidies it, and may turn it away (`bad_chat`, `too_fast`).
    func chat(_ text: String, in code: String, token: String) async throws -> FriendGameState
    /// The live connection for a seat, or nil when there is none to be had.
    func live(_ code: String, token: String) -> ChallengeLive?

    // Play online: the lobby (play/PROTOCOL.md, "Play online").

    /// Who is waiting for a game right now.
    func lobby() async throws -> LobbyList
    /// The player's online rating, by their player key.
    func rating(player: String) async throws -> OnlineRating
    /// Waits for a game at `clock` (nil: no clock), or with `days` per move for a daily game, first taking on
    /// the closest-rated player already waiting at the same.
    func seek(name: String, clock: FriendClock?, days: Int?, player: String) async throws -> LobbyReply
    /// Checks in while waiting: still waiting, or the game someone started with you.
    func checkSeek(_ id: String, token: String) async throws -> LobbyReply
    /// Stops waiting, unless someone took you on first (then the reply holds the game).
    func cancelSeek(_ id: String, token: String) async throws -> LobbyReply
    /// Takes on one waiting player.
    func play(_ id: String, name: String, player: String) async throws -> LobbyReply
}

/// A live connection to one game: every change as it happens, and the moments worth a toast.
@MainActor
protocol ChallengeLive: AnyObject {
    var onMessage: (@MainActor (ChallengeLiveMessage) -> Void)? { get set }
    /// True once messages arrive; false when the connection drops (it keeps trying again on its own).
    var onConnectionChange: (@MainActor (Bool) -> Void)? { get set }
    /// The connection stopped for good and won't try again.
    var onEnd: (@MainActor (ChallengeLiveEnd) -> Void)? { get set }
    func start()
    func stop()
}

/// Why a live connection stopped for good.
enum ChallengeLiveEnd: Equatable, Sendable {
    /// This seat opened a newer connection somewhere else (close code 4001). Trying again would only
    /// take the game away from there, so it is left to the player.
    case openElsewhere
    /// The server won't have it: a token that isn't for this game (401 at the upgrade), a game that
    /// isn't there (404), a watcher's place taken by a player (close code 4002), or any other final close.
    case refused
}

// MARK: - The live server

/// The game server over HTTPS, as play/PROTOCOL.md describes it.
@MainActor
final class LiveChallengeAPI: ChallengeAPI {
    private let base: URL
    private let session: URLSession

    init(base: URL = ChallengeLink.serverURL, session: URLSession = .shared) {
        self.base = base
        self.session = session
    }

    func create(name: String, side: SideChoice, clock: FriendClock?, days: Int?) async throws -> CreatedChallenge {
        try await send("POST", "api/games", body: CreateBody(name: name, side: side.rawValue, clock: days == nil ? clock : nil,
                                                             days: days, look: Self.currentLook(),
                                                             portrait: PortraitStore.savedServerName(),
                                                             player: OnlinePlayerKey.current()))
    }

    func game(_ code: String, token: String?) async throws -> FriendGameState {
        let reply: FriendGameReply = try await send("GET", "api/games/\(code)", token: token)
        return reply.game
    }

    func join(_ code: String, name: String, token: String?) async throws -> SeatTicket {
        // The private player key lets the game send this phone alerts (PhoneAlerts); the server keeps only its hash.
        try await send("POST", "api/games/\(code)/join", body: NameBody(name: name, portrait: PortraitStore.savedServerName(), player: OnlinePlayerKey.current()), token: token)
    }

    func move(_ code: String, uci: String, ply: Int, token: String) async throws -> FriendGameState {
        let reply: FriendGameReply = try await send("POST", "api/games/\(code)/move", body: MoveBody(uci: uci, ply: ply), token: token)
        return reply.game
    }

    func act(_ action: ChallengeAction, in code: String, token: String) async throws -> FriendGameState {
        let reply: FriendGameReply = try await send("POST", "api/games/\(code)/action", body: ActionBody(type: action.rawValue), token: token)
        return reply.game
    }

    func chat(_ text: String, in code: String, token: String) async throws -> FriendGameState {
        let body = ActionBody(type: ChallengeAction.chat.rawValue, text: text)
        let reply: FriendGameReply = try await send("POST", "api/games/\(code)/action", body: body, token: token)
        return reply.game
    }

    func live(_ code: String, token: String) -> ChallengeLive? {
        guard let url = Self.liveURL(base: base, code: code, token: token) else { return nil }
        return ChallengeSocket(url: url, session: session)
    }

    func lobby() async throws -> LobbyList {
        // `untimed=1`, `daily=1`: this app can read players waiting with no clock, and for daily games.
        try await send("GET", "api/lobby", query: [URLQueryItem(name: "untimed", value: "1"), URLQueryItem(name: "daily", value: "1")])
    }

    func rating(player: String) async throws -> OnlineRating {
        let reply: LobbyReply = try await send("POST", "api/lobby/me", body: PlayerBody(player: player))
        guard let you = reply.you else { throw ChallengeError.badReply }
        return you
    }

    func seek(name: String, clock: FriendClock?, days: Int?, player: String) async throws -> LobbyReply {
        try await send("POST", "api/lobby/seeks", body: SeekBody(name: name, clock: days == nil ? clock : nil, days: days,
                                                                 look: Self.currentLook(), portrait: PortraitStore.savedServerName(),
                                                                 player: player))
    }

    func checkSeek(_ id: String, token: String) async throws -> LobbyReply {
        try await send("POST", "api/lobby/seeks/\(id)", body: EmptyBody(), token: token)
    }

    func cancelSeek(_ id: String, token: String) async throws -> LobbyReply {
        try await send("POST", "api/lobby/seeks/\(id)/cancel", body: EmptyBody(), token: token)
    }

    func play(_ id: String, name: String, player: String) async throws -> LobbyReply {
        try await send("POST", "api/lobby/seeks/\(id)/play", body: TakeBody(name: name, look: Self.currentLook(),
                                                                                 portrait: PortraitStore.savedServerName(), player: player))
    }

    /// Seconds to wait from a Retry-After header: a number of seconds, one second when it says nothing usable.
    nonisolated static func retryAfter(_ header: String?) -> Double {
        guard let header, let seconds = Double(header.trimmingCharacters(in: .whitespaces)), seconds.isFinite else { return 1 }
        return max(seconds, 0.25)
    }

    /// The longest Retry-After the app waits out by itself before saying so.
    nonisolated static var longestRetryWait: Double { 10 }

    /// `wss://…/api/games/{code}/live?token=…`
    nonisolated static func liveURL(base: URL, code: String, token: String) -> URL? {
        guard var components = URLComponents(url: base.appending(path: "api/games/\(code)/live"),
                                             resolvingAgainstBaseURL: false) else { return nil }
        components.scheme = components.scheme == "http" ? "ws" : "wss"
        components.queryItems = [URLQueryItem(name: "token", value: token)]
        return components.url
    }

    // MARK: Requests

    /// The board look the player picked in Settings, so a friend in the browser sees the same board.
    static func currentLook(_ defaults: UserDefaults = .standard) -> String {
        let saved = defaults.string(forKey: "boardTheme").flatMap(BoardTheme.ID.init(rawValue:))
        return (saved ?? BoardTheme.all[0].id).rawValue
    }

    private struct CreateBody: Encodable {
        let name: String
        let side: String
        let clock: FriendClock?
        let days: Int?
        let look: String
        /// A Vault portrait's name; sent as null for none.
        let portrait: String?
        let player: String

        enum CodingKeys: String, CodingKey {
            case name, side, clock, days, look, portrait, player
        }

        // No clock is sent as an explicit null, as the protocol spells it.
        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(name, forKey: .name)
            try container.encode(side, forKey: .side)
            try container.encode(clock, forKey: .clock)
            try container.encodeIfPresent(days, forKey: .days)
            try container.encode(look, forKey: .look)
            try container.encode(portrait, forKey: .portrait)
            try container.encode(player, forKey: .player)
        }
    }

    private struct PlayerBody: Encodable {
        let player: String
    }

    private struct SeekBody: Encodable {
        let name: String
        let clock: FriendClock?
        let days: Int?
        let look: String
        let portrait: String?
        let player: String

        // No clock is sent as null, not left out. Days go only with a daily game.
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(name, forKey: .name)
            try c.encode(clock, forKey: .clock)
            try c.encodeIfPresent(days, forKey: .days)
            try c.encode(look, forKey: .look)
            try c.encode(portrait, forKey: .portrait)
            try c.encode(player, forKey: .player)
        }

        enum CodingKeys: String, CodingKey { case name, clock, days, look, portrait, player }
    }

    private struct TakeBody: Encodable {
        let name: String
        let look: String
        let portrait: String?
        let player: String

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(name, forKey: .name)
            try c.encode(look, forKey: .look)
            try c.encode(portrait, forKey: .portrait)
            try c.encode(player, forKey: .player)
        }

        enum CodingKeys: String, CodingKey { case name, look, portrait, player }
    }

    private struct EmptyBody: Encodable {}

    private struct NameBody: Encodable {
        let name: String
        /// Sent as null for none, so a seat taken again with a token drops an old pick too.
        let portrait: String?
        let player: String

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(name, forKey: .name)
            try c.encode(portrait, forKey: .portrait)
            try c.encode(player, forKey: .player)
        }

        enum CodingKeys: String, CodingKey { case name, portrait, player }
    }

    private struct MoveBody: Encodable {
        let uci: String
        let ply: Int
    }

    private struct ActionBody: Encodable {
        let type: String
        /// Only for chat; left out of the body otherwise.
        var text: String?
    }

    private func send<Reply: Decodable>(_ method: String, _ path: String, query: [URLQueryItem] = [],
                                        body: (any Encodable)? = nil,
                                        token: String? = nil, retried: Bool = false) async throws -> Reply {
        var url = base.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        // The app's version and platform, so the server can ask an old app to update.
        AppIdentity.stamp(&request)
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }

        let result: (Data, URLResponse)
        do {
            result = try await session.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw ChallengeError.unreachable
        }
        let (data, response) = result
        guard let http = response as? HTTPURLResponse else { throw ChallengeError.badReply }
        guard (200..<300).contains(http.statusCode) else {
            // Too much at once: wait as long as the server asks (when that's short) and try once more.
            if http.statusCode == 429, !retried {
                let wait = Self.retryAfter(http.value(forHTTPHeaderField: "Retry-After"))
                if wait <= Self.longestRetryWait {
                    try await Task.sleep(for: .seconds(wait))
                    return try await send(method, path, query: query, body: body, token: token, retried: true)
                }
            }
            let reply = try? JSONDecoder().decode(ChallengeErrorReply.self, from: data)
            throw ChallengeError.server(status: http.statusCode, code: reply?.error ?? "http_\(http.statusCode)",
                                        message: reply?.message, game: reply?.game)
        }
        do {
            return try JSONDecoder().decode(Reply.self, from: data)
        } catch {
            throw ChallengeError.badReply
        }
    }
}

// MARK: - The live connection

/// One game's WebSocket: reads every message, says "ping" every 20 seconds as the server asks,
/// and when the connection drops, tries again a moment later (sooner at first, then up to every 15 seconds).
@MainActor
final class ChallengeSocket: ChallengeLive {
    var onMessage: (@MainActor (ChallengeLiveMessage) -> Void)?
    var onConnectionChange: (@MainActor (Bool) -> Void)?
    var onEnd: (@MainActor (ChallengeLiveEnd) -> Void)?

    private let url: URL
    private let session: URLSession
    private var task: URLSessionWebSocketTask?
    private var runner: Task<Void, Never>?
    private var pinger: Task<Void, Never>?
    private(set) var isConnected = false
    private var failures = 0
    /// When the server was last heard from. It answers every ping, so a long silence means a dead connection.
    private var lastHeard: ContinuousClock.Instant = .now

    static let pingInterval: Duration = .seconds(20)
    /// Two pings unanswered: the connection is dropped and opened again, even if it never reported an error.
    static let silenceLimit: Duration = .seconds(30)

    init(url: URL, session: URLSession = .shared) {
        self.url = url
        self.session = session
    }

    func start() {
        guard runner == nil else { return }
        runner = Task { [weak self] in
            await self?.run()
        }
    }

    func stop() {
        runner?.cancel()
        runner = nil
        pinger?.cancel()
        pinger = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        setConnected(false)
    }

    /// The delay before trying again after `failures` failures in a row: 0.5 s, 1 s, 2 s… up to 15 s.
    nonisolated static func retryDelay(after failures: Int) -> Double {
        min(0.5 * pow(2, Double(max(failures, 1) - 1)), 15)
    }

    /// A close the connection must not come back from: the server's close code (every one from 4000 to 4999
    /// is final), or the HTTP status of a refused upgrade.
    nonisolated static func end(closeCode: Int, httpStatus: Int?) -> ChallengeLiveEnd? {
        switch closeCode {
        case 4001: return .openElsewhere
        case 4000...4999: return .refused
        default: break
        }
        switch httpStatus {
        case 401?, 403?, 404?: return .refused
        default: return nil
        }
    }

    private func run() async {
        while !Task.isCancelled {
            let socket = session.webSocketTask(with: url)
            task = socket
            socket.resume()
            ping(socket)
            await read(socket)
            pinger?.cancel()
            pinger = nil
            // The server's close message is final as it arrives; there's no waiting for the connection to wind down.
            let status = (socket.response as? HTTPURLResponse)?.statusCode
            let end = Self.end(closeCode: socket.closeCode.rawValue, httpStatus: status)
            socket.cancel(with: .goingAway, reason: nil)
            if task === socket { task = nil }
            setConnected(false)
            guard !Task.isCancelled else { return }
            if let end {
                onEnd?(end)
                return
            }
            failures += 1
            // A refused upgrade for having too many connections waits longer before the next try.
            let delay = status == 429 ? 15 : Self.retryDelay(after: failures)
            try? await Task.sleep(for: .seconds(delay))
        }
    }

    /// Reads until the connection closes or fails.
    private func read(_ socket: URLSessionWebSocketTask) async {
        while !Task.isCancelled {
            let message: URLSessionWebSocketTask.Message
            do {
                message = try await socket.receive()
            } catch {
                return
            }
            failures = 0
            lastHeard = .now
            setConnected(true)
            let text: String?
            switch message {
            case .string(let string): text = string
            case .data(let data): text = String(data: data, encoding: .utf8)
            @unknown default: text = nil
            }
            if let text, let decoded = ChallengeLiveMessage.decode(text) {
                onMessage?(decoded)
            }
        }
    }

    private func ping(_ socket: URLSessionWebSocketTask) {
        pinger?.cancel()
        lastHeard = .now
        pinger = Task { [weak self, weak socket] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.pingInterval)
                guard !Task.isCancelled, let self, let socket else { return }
                // A connection can go dead without failing (a network change, say): no pong, no moves.
                // Cancelling it ends the read, and the run loop opens a new one.
                if ContinuousClock.now - self.lastHeard > Self.silenceLimit {
                    socket.cancel(with: .goingAway, reason: nil)
                    return
                }
                try? await socket.send(.string("ping"))
            }
        }
    }

    private func setConnected(_ connected: Bool) {
        guard connected != isConnected else { return }
        isConnected = connected
        onConnectionChange?(connected)
    }
}
