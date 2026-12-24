import ChessKit
import Foundation
import Observation
import UIKit

/// One friend game on screen. The server's state is the truth: the board follows it, the
/// player's own moves go to the server as they are made (and stay on the board while they
/// travel), the clocks are read from it, and leaving the app or taking a screenshot is reported.
@MainActor
@Observable
final class OnlineGame {
    enum Phase: Equatable {
        /// The game hasn't arrived yet.
        case loading
        /// Only the creator is seated: the lobby.
        case waiting
        case playing
        case over
    }

    enum Connection: Equatable {
        case connecting, live, offline
        /// The game was opened on a newer screen (another device, say). This one only watches until
        /// the player takes it back with `playHere()`.
        case elsewhere
    }

    enum RematchStage: Equatable {
        /// Nobody has asked.
        case none
        /// The player asked; the friend hasn't yet.
        case asked
        /// The friend asked.
        case offered
        /// Both asked: the new game is opening.
        case starting
        /// Both asked, but the new game didn't open. It can be tried again.
        case ready
    }

    struct Toast: Equatable, Identifiable {
        let id: Int
        let text: String
        let symbol: String
        var isWarning = false
    }

    /// One of the player's moves, on the board and on its way to the server.
    struct PendingMove: Equatable {
        let uci: String
        let san: String
        /// The number of half-moves before it: the index it will have.
        let ply: Int
        /// Server time when it was played. The player's clock stops there while the move travels.
        let at: Double
    }

    /// The board. The player taps it; the friend's moves are played on it as they arrive.
    let match: MatchController
    /// The player's entry in their list of friend games, kept up to date.
    private(set) var record: FriendGame
    private(set) var state: FriendGameState? = nil
    private(set) var phase: Phase = .loading
    private(set) var connection: Connection = .connecting
    private(set) var toast: Toast? = nil
    /// Why the game couldn't be opened, when it couldn't.
    private(set) var loadProblem: String? = nil
    /// The action under way, for its button.
    private(set) var sending: ChallengeAction? = nil
    private(set) var isSwitching = false
    /// The fair-play rules were put away on this game's first screen.
    private(set) var fairPlaySeen = false
    /// What the player has reported about the friend in this game.
    private(set) var reported: Set<ChallengeAction> = []
    /// The player blocked the other side of this game: their chat and bubbles are hidden.
    /// Remembered on this phone by the game's code (BlockedGames).
    private(set) var blockedOpponent = false
    private(set) var pending: PendingMove? = nil
    /// The place in the game of a pending move that has been on its way for a while (a weak signal):
    /// the screen says so, and the player's clock runs again, as it does on the server.
    private var slowPly: Int? = nil
    /// How long a move may travel before the screen says "Sending…".
    private static let slowAfter: Duration = .milliseconds(1500)
    var isSendingSlowly: Bool { pending != nil && pending?.ply == slowPly }
    /// The player's move on the board, waiting for their ✓ on the gold Play bar (Confirm moves).
    /// Nothing is sent until they confirm: their clock runs on meanwhile.
    private(set) var held: PendingMove? = nil

    /// The Settings switch for Confirm moves: on unless the player turned it off.
    static let confirmMovesKey = "confirmMoves"
    static var confirmsMoves: Bool {
        UserDefaults.standard.object(forKey: confirmMovesKey) as? Bool ?? true
    }

    /// Blitz and Bullet games play each move the moment it is tapped, even with Confirm moves on
    /// (Alex, 2026-11-28): with so little time, a second tap costs too much.
    var isQuickGame: Bool {
        guard days == nil, let kind = clock?.kind else { return false }
        return kind == "Blitz" || kind == "Bullet"
    }

    /// This game asks for a ✓ before a move is sent: the Settings switch is on and it is not a quick game.
    var confirmsMoves: Bool { Self.confirmsMoves && !isQuickGame }

    /// The record changed: a new state, or a rematch with its own code.
    @ObservationIgnored var onChange: (@MainActor (FriendGame) -> Void)?
    /// The game is over (also when a finished game is opened).
    @ObservationIgnored var onFinish: (@MainActor (FriendGame, FriendGameState) -> Void)?

    @ObservationIgnored private let api: ChallengeAPI
    @ObservationIgnored private let sounds: SoundPlaying?
    @ObservationIgnored private let seen: UserDefaults?
    /// Where the system says that the app left, came back or was pictured.
    @ObservationIgnored private let signals: NotificationCenter
    /// The moves the board shows, in engine notation: the server's, then the player's pending one.
    @ObservationIgnored private(set) var boardMoves: [String] = []
    /// How many of `boardMoves` the board started from, when it was set up from a position.
    @ObservationIgnored private var boardBase = 0
    @ObservationIgnored private var serverClock: ChallengeServerClock?
    @ObservationIgnored private var live: ChallengeLive?
    @ObservationIgnored private var moveTask: Task<Void, Never>?
    /// How often a move is tried again once its screen has closed: about 20 seconds with no signal at all.
    private static let triesOffScreen = 6
    /// A move that couldn't be sent after its screen closed: the app says so (`ChallengeCenter.makeGame`).
    @ObservationIgnored var onMoveLost: (@MainActor (FriendGame, String) -> Void)?
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var deadlineTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private(set) var isActive = false
    /// When the app last went to the background, in any game.
    @ObservationIgnored private var backgroundedAt: Date?
    /// The start of the player's own absence already answered with `back`, so it is said once.
    @ObservationIgnored private var reclaimedAway: Double?
    @ObservationIgnored private var nextToastID = 0
    /// The friend's move the player hasn't seen yet, waiting to be played out once the game is on
    /// screen: the board opened one move back, and these are the moves it will catch up to.
    @ObservationIgnored private var replayMoves: [String]? = nil
    @ObservationIgnored private var replayTask: Task<Void, Never>?
    /// A game that ended with that move: it is told once the move has been seen.
    @ObservationIgnored private var finishAfterReplay: FriendGameState? = nil
    /// How long the board rests before the friend's move plays out, so the eye is on it first.
    static let replayPause: Duration = .milliseconds(700)

    /// A bubble over a player's line for a few seconds: a new chat message, or a quick reaction
    /// from a friend on an older version of the app.
    struct Bubble: Equatable, Identifiable {
        let id: Int
        /// The words shown.
        let text: String
        /// Set when it is a quick reaction (shown with its emoji); nil for a chat message.
        var reaction: FriendReaction? = nil
    }

    /// The chat panel is open: new messages from the friend count as read, with no bubble.
    var chatOpen = false {
        didSet { if chatOpen { markChatRead() } }
    }
    /// The friend's messages the player hasn't seen yet (the dot on the Chat coin).
    private(set) var unreadChat = 0
    /// The newest friend message already seen, in server milliseconds.
    @ObservationIgnored private var chatReadUpTo: Double = 0
    /// The newest friend message already shown as a bubble, in server milliseconds.
    @ObservationIgnored private var chatBubbledUpTo: Double = 0

    deinit {
        for observer in observers { signals.removeObserver(observer) }
        if let live {
            Task { @MainActor in
                live.onMessage = nil
                live.onConnectionChange = nil
                live.onEnd = nil
                live.stop()
            }
        }
        pollTask?.cancel()
        moveTask?.cancel()
        deadlineTask?.cancel()
        toastTask?.cancel()
        replayTask?.cancel()
        for task in bubbleTasks.values { task.cancel() }
    }

    /// The bubble showing over each side's line, if any.
    private(set) var bubbles: [FriendSeat: Bubble] = [:]
    @ObservationIgnored private var bubbleTasks: [FriendSeat: Task<Void, Never>] = [:]
    @ObservationIgnored private var nextBubbleID = 0
    /// The friend's screenshots and recordings already told.
    @ObservationIgnored private var toldShots = 0
    @ObservationIgnored private var toldRecordings = 0

    /// How often the game is fetched while the live connection is down, as the protocol asks.
    static let pollInterval: Duration = .seconds(3)
    /// Back from the background after this long (seconds), the live connection is opened afresh.
    static let staleAfterBackground: TimeInterval = 10

    /// `seen` keeps which moves the player has seen, so a friend's move made while they were away
    /// plays out when the game opens. Without it the board just opens where the game stands.
    /// A test that plays the system hands over `signals` of its own: said to everybody, "the app went
    /// to the background" also stops SwiftUI from drawing.
    init(record: FriendGame, api: ChallengeAPI, sounds: SoundPlaying?, seen: UserDefaults? = nil,
         initial: FriendGameState? = nil, signals: NotificationCenter = .default) {
        self.record = record
        self.api = api
        self.sounds = sounds
        self.seen = seen
        self.signals = signals
        match = MatchController(engine: nil, sounds: sounds)
        // Without `seen` (tests) nothing is read from or kept on the phone.
        if let seen { blockedOpponent = BlockedGames.contains(record.code, seen) }
        startBoard()
        watchBoard()
        if let initial { apply(initial) }
    }

    // MARK: Reading the game

    var code: String { record.code }
    var seat: FriendSeat { record.seat }
    var opponentSeat: FriendSeat { record.seat.opposite }

    /// The friend's name, as they gave it.
    var opponentName: String {
        if let name = state?[opponentSeat].name.map(ChallengeName.clean), !name.isEmpty { return name }
        return record.opponentName ?? "Your friend"
    }

    var myName: String {
        state?[seat].name.map(ChallengeName.clean) ?? ""
    }

    var clock: FriendClock? { state?.clock ?? record.clock }

    /// A daily game's days per move; nil otherwise.
    var days: Int? { state?.days ?? record.days }

    /// "10+0", "2 days a move", or "No clock".
    var paceLabel: String {
        if let days { return DailyDays.phrase(days) }
        return clock?.label ?? "No clock"
    }

    /// "vs Sam · 10+0", "vs Sam · 2 days a move", or "vs Sam · No clock".
    var title: String {
        "vs \(opponentName) · \(paceLabel)"
    }

    /// In a daily game under way, milliseconds before the side to move runs out of days; nil otherwise.
    func daysLeft(at instant: ContinuousClock.Instant = .now) -> Double? {
        guard phase == .playing, let deadline = state?.deadline else { return nil }
        return max(0, deadline - serverNow(at: instant))
    }

    /// A timed game: closing it is leaving it.
    var isTimed: Bool { clock != nil }
    /// An online game with no clock (and no days per move) is just for fun: either side may end it with no result at any time.
    var endsAnyTime: Bool { !isTimed && days == nil && (state?.online ?? false) }
    /// Before both sides have moved, giving up aborts the game instead. A move still on its way counts.
    var canAbort: Bool {
        phase == .playing && (endsAnyTime || (state?.moves.count ?? 0) + (pending == nil ? 0 : 1) < 2)
    }
    var drawOfferedByMe: Bool { phase == .playing && state?.drawOffer == seat }
    var drawOfferedToMe: Bool { phase == .playing && state?.drawOffer == opponentSeat }
    var isMyTurn: Bool { phase == .playing && state?.turn == seat && pending == nil }

    /// `seat` has the game open right now.
    func isOnline(_ seat: FriendSeat) -> Bool {
        state?[seat].online ?? false
    }

    /// The moves so far in standard notation, the player's pending one last.
    var ribbon: [String] {
        (state?.san ?? []) + ((pending ?? held).map { [$0.san] } ?? [])
    }

    var rematchStage: RematchStage {
        guard let state, state.status == .over else { return .none }
        guard let rematch = state.rematch else { return isSwitching ? .starting : .none }
        if rematch.code != nil { return isSwitching ? .starting : .ready }
        if isSwitching { return .starting }
        guard let by = rematch.by else { return .none }
        return by == seat ? .asked : .offered
    }

    /// The server's time now, in milliseconds since 1970.
    func serverNow(at instant: ContinuousClock.Instant = .now) -> Double {
        serverClock?.now(at: instant) ?? Date().timeIntervalSince1970 * 1000
    }

    /// Milliseconds left on `seat`'s clock; nil with no clock.
    func timeLeft(for seat: FriendSeat, at instant: ContinuousClock.Instant = .now) -> Double? {
        guard let clocks = state?.clocks else { return nil }
        var now = serverNow(at: instant)
        // The player's clock stops when they move, not when the server hears of it. A move that is
        // slow to arrive starts it again from where it stopped: the server is still counting.
        if let pending, seat == self.seat, clocks.running == seat {
            now = isSendingSlowly ? max(pending.at, now - 1500) : min(now, pending.at)
        }
        return FriendClockMath.remaining(clocks, for: seat, serverNow: now)
    }

    func isClockRunning(for seat: FriendSeat) -> Bool {
        guard phase == .playing, state?.clocks?.running == seat else { return false }
        return !(seat == self.seat && pending != nil && !isSendingSlowly)
    }

    /// "Sam resigned. You win".
    var resultHeadline: String? {
        guard let state, let result = state.result else { return nil }
        return FriendResultWords.headline(result, me: seat, opponent: opponentName, flagged: flaggedSeat,
                                          creator: state.creator)
    }

    /// "Rapid · 10+0 · 34 moves", and in a rated game the new rating on a line of its own above it:
    /// "Rating 1220 (+20)", then "Blitz · 5+0 · 12 moves". On one line it broke after a dot.
    var resultDetail: String {
        guard let state else { return "" }
        let detail = FriendResultWords.detail(state)
        guard let rating = state.ratings?[seat], let after = rating.after, let change = rating.change else { return detail }
        let sign: String = change >= 0 ? "+" : "−"
        let magnitude: Int = abs(change)
        return "Rating \(after) (\(sign)\(magnitude))\n\(detail)"
    }

    /// A game paired online with someone from the lobby, not a friend's link.
    var isRated: Bool { state?.rated ?? false }

    /// The player won, lost (false), or neither (nil): a draw, or a game that never happened.
    var didWin: Bool? {
        guard let result = state?.result, result.reason.wasPlayed, let winner = result.winner else { return nil }
        return winner == seat
    }

    /// The side whose flag fell, for a game drawn on time.
    private var flaggedSeat: FriendSeat? {
        guard let state else { return nil }
        if let clocks = state.clocks {
            if clocks.white <= 0 { return .white }
            if clocks.black <= 0 { return .black }
        }
        return state.turn
    }

    /// What `color` has taken, counted against a full set of pieces.
    func captured(by color: Piece.Color) -> [CapturedCount] {
        ChallengeMaterial.captured(by: color, pieces: match.game.pieces.map(\.piece))
    }

    func materialLead(for color: Piece.Color) -> Int {
        ChallengeMaterial.lead(for: color, pieces: match.game.pieces.map(\.piece))
    }

    /// The finished game, for the player's saved games.
    func savedGame(date: Date = .now) -> SavedGame? {
        guard let state else { return nil }
        return FriendGameArchive.savedGame(state, seat: seat, id: record.id, date: date, opponent: opponentName)
    }

    // MARK: On screen

    /// The game is on screen: listen live, watch for leaving and screenshots, keep the screen awake.
    func activate() {
        guard !isActive else { return }
        isActive = true
        observe()
        connect()
        Task { [weak self] in await self?.refresh() }
        if phase == .playing {
            // Coming back to a game that was closed a moment ago ends the absence.
            report(.back)
            if screenIsCaptured { report(.recording) }
        }
        scheduleDeadline()
        refreshIdleTimer()
        if phase == .playing, let pending, moveTask == nil {
            dispatch(pending)
        }
        if replayMoves != nil { startReplay() } else { markSeen() }
    }

    /// Off screen: closing a game under way counts as leaving it.
    func deactivate() {
        guard isActive else { return }
        isActive = false
        for observer in observers { signals.removeObserver(observer) }
        observers = []
        // A move on its way isn't called back: `leave` lets it arrive first.
        if phase == .playing { leave() }
        disconnect()
        stopPolling()
        deadlineTask?.cancel()
        deadlineTask = nil
        toastTask?.cancel()
        toastTask = nil
        for task in bubbleTasks.values { task.cancel() }
        bubbleTasks = [:]
        // Closed before the friend's move played out: it plays the next time the game opens.
        replayTask?.cancel()
        replayTask = nil
        IdleTimerCoordinator.shared.set(.friendClock, active: false)
    }

    /// Fetches the game. While the live connection is down this runs every few seconds.
    func refresh() async {
        do {
            // With the seat's token, so the game comes with its chat (the server gives chat to the two players only).
            apply(try await api.game(code, token: record.token))
        } catch let error as ChallengeError {
            if state == nil {
                loadProblem = error.isNotFound ? "This game isn't on the server any more." : error.message
            }
        } catch {}
    }

    func dismissToast() {
        toast = nil
    }

    /// A word for the player from outside the game, such as a link that has to wait.
    func notify(_ text: String, symbol: String) {
        say(text, symbol: symbol)
    }

    /// The fair-play rules show on the first screen of a game under way, until the player's own
    /// first move (or a tap, or the few seconds the screen gives them: ChallengeGameView).
    var showsFairPlay: Bool {
        phase == .playing && !fairPlaySeen && (state?.moves.count ?? 0) <= (seat == .white ? 0 : 1)
    }

    func dismissFairPlay() {
        fairPlaySeen = true
    }

    // MARK: Actions

    func offerDraw() async { await act(.offerDraw) }
    func acceptDraw() async { await act(.acceptDraw) }
    func declineDraw() async { await act(.declineDraw) }
    /// Before both sides have moved, the server aborts instead.
    func resign() async { await act(.resign) }
    /// Stops the game before both sides have moved. Asked for any later (a move crossed the tap),
    /// the server refuses instead of counting it as a resignation.
    func abort() async { await act(.abort) }
    func cancelChallenge() async { await act(.cancel) }

    /// Waits until the action under way has been answered: two never run at once.
    private func whenFree() async {
        while sending != nil, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(80)) }
    }

    /// Reports the friend's name (hidden at once), cheating, or offensive chat. Each counts once.
    func reportOpponent(_ action: ChallengeAction) async {
        await whenFree()
        guard action == .reportName || action == .reportCheating || action == .reportChat,
              !reported.contains(action) else { return }
        guard await act(action) else { return }
        reported.insert(action)
        let thanks: String
        switch action {
        case .reportName: thanks = "Thanks. The name is hidden and we'll take a look."
        case .reportChat: thanks = "Thanks. We'll read the chat and take a look."
        default: thanks = "Thanks. We'll take a look at this game."
        }
        say(thanks, symbol: "checkmark.shield")
    }

    /// Blocks the other player. Their chat and bubbles are hidden here at once; the server stops
    /// them challenging this player, finding them, or being paired with them online.
    func blockOpponent() async {
        await whenFree()
        guard canReport, !blockedOpponent else { return }
        guard await act(.block) else { return }
        blockedOpponent = true
        if let seen { BlockedGames.set(true, for: record.code, seen) }
        chatOpen = false
        unreadChat = 0
        bubbleTasks[opponentSeat]?.cancel()
        bubbles[opponentSeat] = nil
        say("\(opponentName) is blocked.", symbol: "hand.raised.fill")
    }

    func unblockOpponent() async {
        guard blockedOpponent else { return }
        guard await act(.unblock) else { return }
        blockedOpponent = false
        if let seen { BlockedGames.set(false, for: record.code, seen) }
        // What they said while blocked never arrived; anything older counts as read.
        markChatRead()
        say("\(opponentName) is unblocked.", symbol: "hand.raised")
    }

    /// React is on offer: the friend has sat down, the game is on or just over, and the server
    /// keeps bubbles (an older one doesn't, and then the button is hidden).
    var canReact: Bool {
        guard let state, phase == .playing || phase == .over, !blockedOpponent else { return false }
        return state[opponentSeat].seated && state[seat].knowsReactions
    }

    /// Sends the friend a quick bubble. It shows over your own line at once; the friend sees it
    /// over yours too. Quiet if it doesn't get through: it is only a bubble.
    func react(_ reaction: FriendReaction) async {
        guard canReact else { return }
        showBubble(reaction, on: seat)
        let code = record.code
        let token = record.token
        guard let state = try? await api.act(reaction.action, in: code, token: token) else { return }
        apply(state)
    }

    private func showBubble(_ reaction: FriendReaction, on side: FriendSeat) {
        showBubble(Bubble(id: 0, text: reaction.words, reaction: reaction), on: side)
    }

    private func showBubble(_ bubble: Bubble, on side: FriendSeat) {
        nextBubbleID += 1
        let shown = Bubble(id: nextBubbleID, text: bubble.text, reaction: bubble.reaction)
        bubbles[side] = shown
        bubbleTasks[side]?.cancel()
        bubbleTasks[side] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled, let self, self.bubbles[side]?.id == shown.id else { return }
            self.bubbles[side] = nil
        }
    }

    /// The friend's newest bubble, when it is new since the last state.
    private func tellReaction(from previous: FriendGameState?, to new: FriendGameState) {
        guard !blockedOpponent, let previous, let sent = new[opponentSeat].reaction,
              sent != previous[opponentSeat].reaction,
              let reaction = FriendReaction(rawValue: sent.kind) else { return }
        showBubble(reaction, on: opponentSeat)
    }

    // MARK: Chat

    /// Chat is on offer: the friend has sat down, the game is on or just over, and the server
    /// keeps chat (an older one doesn't, and then the button is hidden).
    var canChat: Bool {
        guard let state, phase == .playing || phase == .over, !blockedOpponent else { return false }
        return state[opponentSeat].seated && state.knowsChat
    }

    /// Every message so far, oldest first.
    var chatLines: [FriendGameState.ChatLine] { state?.chat ?? [] }

    /// The longest message the server keeps.
    static let chatLimit = 200

    /// Sends the friend a message. True once the server has it; false (with a word why) when it
    /// was turned away, so the words stay in the box to fix.
    @discardableResult
    func sendChat(_ text: String) async -> Bool {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canChat, !words.isEmpty else { return false }
        let code = record.code
        let token = record.token
        do {
            apply(try await api.chat(String(words.prefix(Self.chatLimit)), in: code, token: token))
            return true
        } catch let error as ChallengeError {
            switch error {
            case .server(_, "bad_chat", _, _): say("Let's keep it friendly.", symbol: "hand.raised", warning: true)
            case .server(_, "too_fast", _, _): say("One moment, then send again.", symbol: "clock", warning: true)
            default: say(error.message, symbol: "exclamationmark.bubble", warning: true)
            }
        } catch {
            say("Your message didn't send. Try again.", symbol: "exclamationmark.bubble", warning: true)
        }
        return false
    }

    /// Everything the friend has said so far counts as seen.
    func markChatRead() {
        chatReadUpTo = max(chatReadUpTo, chatLines.last(where: { $0.seat == opponentSeat })?.at ?? 0)
        unreadChat = 0
    }

    /// The friend's new messages since the last state: a bubble over their line and the dot,
    /// unless the panel is open. The first state counts as already read.
    private func tellChat(from previous: FriendGameState?, to new: FriendGameState) {
        guard previous != nil, !blockedOpponent else {
            markChatRead()
            chatBubbledUpTo = max(chatBubbledUpTo, new.chat.last(where: { $0.seat == opponentSeat })?.at ?? 0)
            return
        }
        let fresh = new.chat.filter { $0.seat == opponentSeat && $0.at > chatReadUpTo }
        guard let newest = fresh.last else { return }
        if chatOpen {
            markChatRead()
            chatBubbledUpTo = max(chatBubbledUpTo, newest.at)
        } else {
            unreadChat = fresh.count
            if newest.at > chatBubbledUpTo {
                chatBubbledUpTo = newest.at
                showBubble(Bubble(id: 0, text: newest.text), on: opponentSeat)
            }
        }
    }

    /// The friend has sat down: there is someone to report.
    var canReport: Bool {
        guard let state, phase == .playing || phase == .over else { return false }
        return state[opponentSeat].seated
    }

    func askForRematch() async {
        if rematchStage == .ready, let code = state?.rematch?.code {
            switchToRematch(code)
            return
        }
        await act(.rematch)
    }

    @discardableResult
    private func act(_ action: ChallengeAction) async -> Bool {
        guard sending == nil else { return false }
        sending = action
        defer { sending = nil }
        do {
            apply(try await api.act(action, in: code, token: record.token))
            return true
        } catch is CancellationError {
        } catch let error as ChallengeError {
            if let game = error.game { apply(game) }
            if error.code != "game_over" {
                say(error.message, symbol: "exclamationmark.circle", warning: true)
            }
        } catch {
            say(ChallengeError.unreachable.message, symbol: "wifi.exclamationmark", warning: true)
        }
        return false
    }

    /// Fire and forget: presence and fair-play reports. The reply still brings the game up to date.
    private func report(_ action: ChallengeAction) {
        let code = record.code
        let token = record.token
        Task { [weak self, api] in
            guard let state = try? await api.act(action, in: code, token: token) else { return }
            self?.apply(state)
        }
    }

    // MARK: The server's state

    /// Takes a state from the server: a reply, the live connection or a fetch. Older ones are ignored.
    func apply(_ new: FriendGameState) {
        guard new.code == record.code else { return }
        if let old = state, Self.isOlder(new, than: old) { return }
        // A move the player has just made goes out before the board follows the server.
        noticeOwnMove()
        if new.now > 0 {
            if serverClock == nil {
                serverClock = ChallengeServerClock(serverNow: new.now)
            } else {
                serverClock?.note(serverNow: new.now)
            }
        }
        let previous = state
        state = new
        loadProblem = nil
        record.update(from: new)
        syncBoard(with: new, quietly: previous == nil)
        updatePhase(to: new)
        reclaimPresence(new)
        tellChanges(from: previous, to: new)
        tellReaction(from: previous, to: new)
        tellChat(from: previous, to: new)
        scheduleDeadline()
        refreshIdleTimer()
        onChange?(record)
        if new.status == .over, let next = new.rematch?.code {
            switchToRematch(next)
        }
    }

    /// The server can think the player left while they're looking right at the board: the live connection
    /// dropped and polling doesn't count as being there, or the report of leaving arrived after the one of
    /// coming back. The friend would see them as away, so the app says it's here, once per absence.
    private func reclaimPresence(_ new: FriendGameState) {
        guard isActive, connection != .elsewhere, new.status == .active,
              let away = new[seat].away, away != reclaimedAway,
              UIApplication.shared.applicationState == .active else { return }
        reclaimedAway = away
        report(.back)
    }

    /// Games only move forward: a state with fewer moves, an earlier status or an earlier time is old news.
    static func isOlder(_ new: FriendGameState, than old: FriendGameState) -> Bool {
        if new.status.rank != old.status.rank { return new.status.rank < old.status.rank }
        if new.moves.count != old.moves.count { return new.moves.count < old.moves.count }
        return new.now > 0 && old.now > 0 && new.now < old.now
    }

    private func updatePhase(to new: FriendGameState) {
        let next: Phase
        switch new.status {
        case .waiting: next = .waiting
        case .active: next = .playing
        case .over: next = .over
        }
        if next != .playing { lockBoard() }
        let colors: Set<Piece.Color> = next == .playing ? [seat.color] : []
        if match.game.humanColors != colors { match.game.humanColors = colors }
        let old = phase
        guard next != old else { return }
        phase = next
        if old == .waiting, next == .playing {
            say("\(opponentName) joined the game", symbol: "person.fill.checkmark")
        }
        // A recording already running when play begins is reported too: the game may have opened
        // before its state arrived, or started in the lobby, or as a rematch.
        if next == .playing, isActive, screenIsCaptured {
            report(.recording)
        }
        if next == .over {
            // The friend's last move plays out first: the ending is told once it has been seen.
            if replayMoves != nil {
                finishAfterReplay = new
            } else {
                finish(new, seenLive: old == .playing)
            }
        }
    }

    /// Nothing more can be done on the board: a pawn waiting to be promoted goes back, a selection lets go.
    private func lockBoard() {
        let game = match.game
        if game.pendingPromotion != nil { game.undo() }
        if game.selected != nil { game.clearSelection() }
    }

    private func finish(_ state: FriendGameState, seenLive: Bool) {
        deadlineTask?.cancel()
        deadlineTask = nil
        // The board shows how the game ended, whatever ended it. One decided on the board already
        // had its sound; one decided away from it (a resignation, a clock, a draw agreed) is handed
        // to the match, which lays the king down and plays the ending's sound once it is seen.
        // A game opened after it was over is only shown.
        match.endedByServer(Self.outcome(of: state.result, on: match.game), live: seenLive)
        onFinish?(record, state)
    }

    /// How a finished game ended, for its board, when the position can't say so itself: the
    /// loser resigned, left or ran out of time, or the two agreed a draw. Nil when the board
    /// already says the same (a mate, a stalemate), and for a game that never really happened.
    static func outcome(of result: FriendGameState.Result?, on game: GameModel) -> MatchController.Outcome? {
        guard let result, result.reason.wasPlayed else { return nil }
        let winner = result.winner?.color
        if game.isGameOver, game.winner == winner { return nil }
        guard let winner else { return .agreedDraw }
        return result.reason == .timeout ? .timeout(loser: winner.opposite) : .resigned(loser: winner.opposite)
    }

    /// Toasts for what changed on the friend's side. Every one of them is in the state, so they work
    /// the same over the live connection and when the game is fetched.
    private func tellChanges(from previous: FriendGameState?, to new: FriendGameState) {
        let them = new[opponentSeat]
        defer {
            toldShots = them.screenshots
            toldRecordings = them.recordings
        }
        guard let previous else { return }
        let before = previous[opponentSeat]
        if them.screenshots > toldShots {
            say("\(opponentName) took a screenshot", symbol: "camera.viewfinder", warning: true)
        } else if them.recordings > toldRecordings {
            say("\(opponentName) is recording the screen", symbol: "record.circle", warning: true)
        } else if before.away == nil, them.away != nil, previous.status == .over, new.status == .over {
            // After the game: a rematch asked of someone who has gone would wait for good.
            say("\(opponentName) has left", symbol: "figure.walk.departure")
        } else if before.away != nil, them.away == nil, previous.status == .over, new.status == .over {
            // They only looked at another app.
            say("\(opponentName) is back", symbol: "figure.walk.arrival")
        } else if previous.drawOffer == seat, new.drawOffer == nil, new.status == .active,
                  new.moves.count == previous.moves.count {
            say("\(opponentName) declined the draw", symbol: "equal.circle")
        }
    }

    private func say(_ text: String, symbol: String, warning: Bool = false) {
        nextToastID += 1
        let shown = Toast(id: nextToastID, text: text, symbol: symbol, isWarning: warning)
        toast = shown
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.2))
            guard !Task.isCancelled, let self, self.toast?.id == shown.id else { return }
            self.toast = nil
        }
    }

    // MARK: The board

    /// A fresh board from the player's side, with nothing to tap until the game is under way.
    private func startBoard() {
        match.start(MatchController.Setup(opponent: .computer, playerColor: seat.color, level: .club,
                                          timeControl: .unlimited))
        match.game.humanColors = []
        boardMoves = []
        boardBase = 0
    }

    /// Watches the board for the player's own moves.
    private func watchBoard() {
        withObservationTracking {
            _ = match.game.moveCount
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.boardChanged()
            }
        }
    }

    private func boardChanged() {
        noticeOwnMove()
        watchBoard()
    }

    /// The player moved on the board: the move goes to the server with its place in the game.
    private func noticeOwnMove() {
        let game = match.game
        guard phase == .playing, replayMoves == nil, pending == nil, held == nil, game.pendingPromotion == nil,
              boardBase + game.moves.count == boardMoves.count + 1,
              let played = game.lastPlayed, played.color == seat.color else { return }
        let move = PendingMove(uci: played.uci, san: played.san, ply: boardMoves.count, at: serverNow())
        boardMoves.append(played.uci)
        // A move that ends the game on the board (mate, stalemate) goes at once: nothing to weigh.
        if confirmsMoves, !game.isGameOver {
            hold(move, on: Square(String(played.uci.dropFirst(2).prefix(2))))
        } else {
            dispatch(move)
        }
    }

    private func dispatch(_ move: PendingMove) {
        pending = move
        slowPly = nil
        moveTask?.cancel()
        moveTask = Task { [weak self] in
            await self?.send(move)
        }
        Task { [weak self] in
            try? await Task.sleep(for: Self.slowAfter)
            guard let self, self.pending == move else { return }
            self.slowPly = move.ply
        }
    }

    // MARK: Confirm moves

    /// The move stands on the board, faint, until the player taps ✓ on the gold Play bar.
    private func hold(_ move: PendingMove, on square: Square) {
        held = move
        match.heldSquare = square
        match.takeBackHeld = { [weak self] in self?.takeBackHeld() }
    }

    /// The player tapped ✓: the waiting move is played, timed from now.
    func playHeld() {
        guard let move = held, phase == .playing else { return }
        releaseHeld()
        dispatch(PendingMove(uci: move.uci, san: move.san, ply: move.ply, at: serverNow()))
    }

    /// The player tapped ✕ or the board instead: the waiting move goes back, as if never made.
    func takeBackHeld() {
        guard let move = held else { return }
        releaseHeld()
        guard boardMoves.count == move.ply + 1, boardMoves.last == move.uci,
              match.game.lastPlayed?.uci == move.uci else { return }
        match.game.undo()
        boardMoves.removeLast()
    }

    private func releaseHeld() {
        held = nil
        match.heldSquare = nil
        match.takeBackHeld = nil
    }

    /// Sends a move, trying again while the connection is down. A refusal puts the board back as the server has it.
    private func send(_ move: PendingMove) async {
        var attempt = 0
        /// The tries that failed since the screen closed.
        var closedTries = 0
        while !Task.isCancelled {
            do {
                let new = try await api.move(code, uci: move.uci, ply: move.ply, token: record.token)
                if pending == move { pending = nil }
                apply(new)
                return
            } catch is CancellationError {
                return
            } catch let error as ChallengeError {
                // A newer state already settled it.
                guard pending == move else { return }
                if error.isRetryable, phase == .playing, isActive || closedTries < Self.triesOffScreen {
                    attempt += 1
                    closedTries = isActive ? 0 : closedTries + 1
                    try? await Task.sleep(for: .seconds(min(Double(attempt), 4)))
                    continue
                }
                pending = nil
                if let game = error.game { apply(game) } else { await refresh() }
                let stillOnBoard = boardMoves.indices.contains(move.ply) && boardMoves[move.ply] == move.uci
                if !isActive, error.isRetryable {
                    // The tries ran out with the screen closed. Said only while the game goes on without the move.
                    if phase == .playing, state?.moves.dropFirst(move.ply).first != move.uci { onMoveLost?(record, move.san) }
                } else if !stillOnBoard, error.code != "game_over" {
                    say(error.message, symbol: "arrow.uturn.backward.circle", warning: true)
                }
                return
            } catch {
                return
            }
        }
    }

    /// Brings the board to the server's moves, keeping the player's pending move while it is still on its way.
    private func syncBoard(with state: FriendGameState, quietly: Bool) {
        var target = state.moves
        if let held {
            let waiting = state.status == .active && state.turn == seat && state.moves.count == held.ply
                && boardMoves.count == held.ply + 1 && boardMoves.starts(with: state.moves)
            if waiting {
                target.append(held.uci)
            } else {
                // The game moved on without it (it ended, or the board was set again): it goes.
                releaseHeld()
            }
        }
        if let pending {
            let waiting = state.status != .over && state.moves.count == pending.ply
                && boardMoves.count == pending.ply + 1 && boardMoves.starts(with: state.moves)
            if waiting {
                target.append(pending.uci)
            } else {
                // The server has moved past it: it took the move, or the game went on (or ended) without it.
                self.pending = nil
                moveTask?.cancel()
                moveTask = nil
            }
        }
        if let replayMoves {
            // Still waiting for its moment, and nothing new since: the board stays one move back.
            if target == replayMoves {
                startReplay()
                return
            }
            replayTask?.cancel()
            replayTask = nil
            self.replayMoves = nil
        } else if quietly, holdBack(target) {
            return
        }
        reconcile(to: target, quietly: quietly)
        markSeen()
        if let over = finishAfterReplay {
            finishAfterReplay = nil
            finish(over, seenLive: false)
        }
        // ChessKit can call a draw (a repetition, say) the server doesn't. The server decides: play on.
        if self.pending == nil, held == nil, state.status == .active, match.game.isGameOver {
            rebuild(to: target, quietly: true)
        }
        // However the board was brought up to date, a waiting move no longer on it goes too.
        if let held, !(boardMoves.count == held.ply + 1 && boardMoves.last == held.uci) {
            releaseHeld()
        }
    }

    // MARK: The friend's move, seen

    /// The moves seen on the board, by game code, so a move is played out to the player only once.
    static let seenMovesKey = "online.seenMoves"

    private func seenMoves() -> Int? {
        (seen?.dictionary(forKey: Self.seenMovesKey) as? [String: Int])?[record.code]
    }

    /// The board on screen shows the server's moves: the player has seen them.
    private func markSeen() {
        guard isActive, replayMoves == nil, let seen, let state else { return }
        let count = state.moves.count
        guard seenMoves() != count else { return }
        var all = seen.dictionary(forKey: Self.seenMovesKey) as? [String: Int] ?? [:]
        all[record.code] = count
        seen.set(all, forKey: Self.seenMovesKey)
    }

    /// Opening a game the friend has moved in since the player last looked: the board is set one
    /// move back, and their move plays out with its sound a moment after the game is on screen
    /// (a take with the capture sound, a check with the check sound, a mate with the ending).
    /// False when there is nothing new to show: the board is set up as usual.
    private func holdBack(_ target: [String]) -> Bool {
        guard seen != nil, let last = target.last, target.count > (seenMoves() ?? 0) else { return false }
        let scratch = GameModel()
        guard target.dropLast().allSatisfy({ scratch.playEngineMove($0) }),
              let before = Position(fen: scratch.fen),
              scratch.playEngineMove(last), scratch.lastPlayed?.color == opponentSeat.color else { return false }
        let game = match.game
        if game.pendingPromotion != nil { game.undo() }
        game.newGame(from: before)
        boardMoves = Array(target.dropLast())
        boardBase = boardMoves.count
        replayMoves = target
        startReplay()
        return true
    }

    /// The Last move button on the desk (Alex's pick L2, 2026-12-03): the board steps one move
    /// back and the last move plays again, with its sound, either side's.
    var canReplayLastMove: Bool {
        guard phase == .playing || phase == .over, let state, !state.moves.isEmpty else { return false }
        return pending == nil && held == nil && boardMoves == state.moves
    }

    func replayLastMove() {
        guard isActive, replayMoves == nil, canReplayLastMove, let target = state?.moves else { return }
        let scratch = GameModel()
        guard target.dropLast().allSatisfy({ scratch.playEngineMove($0) }),
              let before = Position(fen: scratch.fen) else { return }
        let game = match.game
        if game.pendingPromotion != nil { game.undo() }
        game.newGame(from: before)
        boardMoves = Array(target.dropLast())
        boardBase = boardMoves.count
        replayMoves = target
        startReplay(after: Self.lastMovePause)
    }

    /// How long the board rests one move back before the Last move plays again.
    static let lastMovePause: Duration = .milliseconds(350)

    /// Plays the friend's move out once the game is on screen and the board has had a moment.
    private func startReplay(after pause: Duration = OnlineGame.replayPause) {
        guard isActive, replayTask == nil, replayMoves != nil else { return }
        replayTask = Task { [weak self] in
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled else { return }
            self?.playReplay()
        }
    }

    private func playReplay() {
        replayTask = nil
        guard isActive, let target = replayMoves else { return }
        replayMoves = nil
        reconcile(to: target, quietly: false)
        markSeen()
        if let over = finishAfterReplay {
            finishAfterReplay = nil
            finish(over, seenLive: false)
        }
    }

    /// The game is swapped for its rematch before the move played out: no replay, and the old
    /// game's ending is still told.
    private func dropReplay() {
        replayTask?.cancel()
        replayTask = nil
        replayMoves = nil
        if let over = finishAfterReplay {
            finishAfterReplay = nil
            finish(over, seenLive: false)
        }
    }

    private func reconcile(to target: [String], quietly: Bool) {
        let game = match.game
        let common = zip(boardMoves, target).prefix { $0.0 == $0.1 }.count
        let extra = boardMoves.count - common
        let fresh = Array(target[common...])
        guard extra > 0 || !fresh.isEmpty else { return }
        // The board is about to change: a pawn waiting for its promotion goes back first.
        if game.pendingPromotion != nil { game.undo() }
        if extra > 0 {
            guard extra <= 2, extra <= game.moves.count else { return rebuild(to: target, quietly: true) }
            for _ in 0..<extra { game.undo() }
            boardMoves.removeLast(extra)
        }
        guard fresh.count == 1, let uci = fresh.first else {
            if !fresh.isEmpty { rebuild(to: target, quietly: true) }
            return
        }
        guard game.playEngineMove(uci) else { return rebuild(to: target, quietly: true) }
        boardMoves.append(uci)
        if !quietly, let played = game.lastPlayed { playSound(for: played) }
    }

    /// Sets the board up afresh: from the position before the last move, then that move, so it is
    /// marked as the last one played without every capture of the game bursting again.
    /// When the moves can't be replayed, the board takes the server's position as it stands.
    private func rebuild(to target: [String], quietly: Bool) {
        let game = match.game
        guard let last = target.last else {
            game.newGame()
            boardMoves = []
            boardBase = 0
            return
        }
        let head = target.dropLast()
        let scratch = GameModel()
        let replayed = head.allSatisfy { scratch.playEngineMove($0) }
        let before: Position? = head.isEmpty ? .standard : Position(fen: scratch.fen)
        if replayed, let before {
            game.newGame(from: before)
            if game.playEngineMove(last) {
                boardMoves = target
                boardBase = target.count - 1
                // Opening a game whose last move took a piece shouldn't burst it again: start from the position.
                if quietly, game.lastPlayed?.isCapture == true, let state, state.moves == target,
                   let now = Position(fen: state.fen) {
                    game.newGame(from: now)
                    boardBase = target.count
                }
                return
            }
        }
        // The server's position as it stands. A move of the player's still on its way comes back with its answer.
        let server = state?.moves ?? target
        if let fen = state?.fen, let position = Position(fen: fen) {
            game.newGame(from: position)
        } else {
            game.newGame()
        }
        if target.count > server.count { pending = nil }
        boardMoves = server
        boardBase = server.count
    }

    /// The other player's move is heard when it is seen, as a rival's is: on the 3D board when
    /// the piece touches down, and the end of the game once the mated king has fallen. Check is
    /// the bigger news, so it wins over a capture.
    private func playSound(for played: PlayedMove) {
        guard let sounds else { return }
        let game = match.game
        let landing = match.landingDelay(played)
        if game.isGameOver {
            // Heard once it is seen, by the match's one clock for endings. A checkmate: the war
            // horn as the king lands in the torchlight first (`TorchFinale`).
            let ending: GameSound = game.winner == nil ? .gameOver : game.winner == seat.color ? .victory : .defeat
            if match.torchFinale != nil {
                sounds.play(.checkmateHorn, after: match.endingDelay)
                sounds.play(ending, after: match.endingDelay + match.finaleLength)
            } else {
                sounds.play(ending, after: match.endingDelay)
            }
        } else if played.givesCheck {
            sounds.play(.check, after: landing)
        } else if played.isCapture {
            sounds.play(.capture, after: landing)
        } else if played.isCastle {
            sounds.play(.castle, after: landing)
        } else {
            sounds.play(.move, after: landing)
        }
    }

    /// Tells the game which board it is drawn on, so its sounds land with its pieces: the 3D
    /// board's pieces take a moment to touch down, the flat board's slide is short.
    func timeSounds(threeD: Bool) {
        match.keepTime(threeD: threeD)
    }

    // MARK: Rematch

    private func switchToRematch(_ next: String) {
        guard !isSwitching, next != record.code else { return }
        isSwitching = true
        Task { [weak self] in
            await self?.joinRematch(next)
        }
    }

    /// Both asked: the server made the new game with the colors swapped, and the same token holds the new seat.
    private func joinRematch(_ next: String) async {
        let name = myName
        for attempt in 0..<4 {
            do {
                let ticket = try await api.join(next, name: name, token: record.token)
                begin(next, seat: ticket.seat, token: ticket.token, game: ticket.game)
                return
            } catch let error as ChallengeError where error.isRetryable {
                try? await Task.sleep(for: .seconds(Double(attempt + 1)))
            } catch {
                break
            }
        }
        if let game = try? await api.game(next, token: record.token) {
            begin(next, seat: seat.opposite, token: record.token, game: game)
            return
        }
        isSwitching = false
        say("The rematch didn't open. Try again.", symbol: "exclamationmark.circle", warning: true)
    }

    private func begin(_ next: String, seat newSeat: FriendSeat, token: String, game: FriendGameState) {
        let wasActive = isActive
        disconnect()
        stopPolling()
        moveTask?.cancel()
        moveTask = nil
        pending = nil
        releaseHeld()
        deadlineTask?.cancel()
        for task in bubbleTasks.values { task.cancel() }
        bubbleTasks = [:]
        bubbles = [:]
        chatReadUpTo = 0
        chatBubbledUpTo = 0
        unreadChat = 0
        reclaimedAway = nil
        dropReplay()
        var fresh = FriendGame(code: next, token: token, seat: newSeat, state: game)
        if fresh.opponentName == nil { fresh.opponentName = record.opponentName }
        record = fresh
        state = nil
        phase = .loading
        serverClock = nil
        toldShots = 0
        toldRecordings = 0
        startBoard()
        isSwitching = false
        apply(game)
        if wasActive { connect() }
        say("New game · you play \(newSeat.name)", symbol: "arrow.triangle.2.circlepath")
    }

    // MARK: Deadlines

    /// When a clock runs out, the server ends the game. Look again just after, so the end shows at once
    /// even when the live connection is quiet. Leaving never ends a game: the clock just keeps running.
    private func scheduleDeadline() {
        deadlineTask?.cancel()
        deadlineTask = nil
        guard isActive, let state, state.status == .active else { return }
        var deadlines: [Double] = []
        if let clocks = state.clocks, let running = clocks.running, let since = clocks.since {
            deadlines.append(since + clocks[running])
        }
        // A daily game: the side to move runs out of days. Waits longer than a task should are
        // left to the next refresh (the screen reopens, the app comes back).
        if let deadline = state.deadline, deadline - serverNow() < 6 * 3_600_000 { deadlines.append(deadline) }
        // A game paired online: the server calls it off when a first move doesn't come in time.
        if let first = state.firstMoveBy, first - serverNow() < 6 * 3_600_000 { deadlines.append(first) }
        guard let first = deadlines.min() else { return }
        let now = serverNow()
        let overdue = now - first
        // Just after the deadline, then less and less often if the server is slow to call it.
        let wait = overdue < 0 ? -overdue / 1000 + 0.6 : min(0.6 + overdue / 2000, 5)
        deadlineTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }

    // MARK: Live connection

    private func connect() {
        disconnect()
        guard isActive else { return }
        connection = .connecting
        startPolling()
        guard let live = api.live(code, token: record.token) else {
            connection = .offline
            return
        }
        live.onMessage = { [weak self] message in
            self?.receive(message)
        }
        live.onConnectionChange = { [weak self] connected in
            self?.connectionChanged(connected)
        }
        live.onEnd = { [weak self] end in
            self?.liveEnded(end)
        }
        self.live = live
        live.start()
    }

    private func disconnect() {
        live?.onMessage = nil
        live?.onConnectionChange = nil
        live?.onEnd = nil
        live?.stop()
        live = nil
    }

    /// The live connection won't come back by itself. The game is still fetched every few seconds.
    private func liveEnded(_ end: ChallengeLiveEnd) {
        disconnect()
        connection = end == .openElsewhere ? .elsewhere : .offline
        startPolling()
    }

    /// Takes the game back here after it was opened somewhere newer.
    func playHere() {
        guard isActive else { return }
        connect()
        if phase == .playing { report(.back) }
    }

    private func connectionChanged(_ connected: Bool) {
        connection = connected ? .live : .offline
        if connected { stopPolling() } else { startPolling() }
    }

    private func receive(_ message: ChallengeLiveMessage) {
        switch message {
        case .state(let state):
            apply(state)
        case .notice:
            // Everything a notice says is in the state as well; the toasts come from there.
            break
        }
    }

    private func startPolling() {
        guard pollTask == nil, isActive else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.pollInterval)
                guard !Task.isCancelled, let self else { return }
                await self.refresh()
            }
        }
    }

    private func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    // MARK: Leaving, screenshots and recordings

    private enum AppEvent: Sendable {
        case background, foreground, screenshot, capture
    }

    private func observe() {
        let events: [(Notification.Name, AppEvent)] = [
            (UIApplication.didEnterBackgroundNotification, .background),
            (UIApplication.willEnterForegroundNotification, .foreground),
            (UIApplication.userDidTakeScreenshotNotification, .screenshot),
            (UIScreen.capturedDidChangeNotification, .capture),
        ]
        for (name, event) in events {
            let observer = signals.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handle(event)
                }
            }
            observers.append(observer)
        }
    }

    private func handle(_ event: AppEvent) {
        switch event {
        case .background:
            backgroundedAt = .now
            wentToBackground()
        case .foreground: cameToForeground()
        case .screenshot:
            if phase == .playing { report(.screenshot) }
        case .capture:
            if phase == .playing, screenIsCaptured { report(.recording) }
        }
    }

    private var screenIsCaptured: Bool {
        UIApplication.shared.connectedScenes.contains { ($0 as? UIWindowScene)?.screen.isCaptured == true }
    }

    /// The app went to the background: the server hears it at once, with a little time granted to say so. Also
    /// while waiting for a friend, and after a game (a rematch may be asked): that is when their alert is due.
    private func wentToBackground() {
        guard phase != .loading else { return }
        leave()
    }

    /// The player is leaving: the screen closed, or the app went to the background. The move they just made
    /// goes first, then the server hears they are away. iOS grants the app a little time for both.
    private func leave() {
        let app = UIApplication.shared
        var backgroundTask: UIBackgroundTaskIdentifier = .invalid
        let finishBackground: @MainActor () -> Void = {
            guard backgroundTask != .invalid else { return }
            let id = backgroundTask
            backgroundTask = .invalid
            app.endBackgroundTask(id)
        }
        backgroundTask = app.beginBackgroundTask(withName: "Friend game away") {
            // Ended before this returns: iOS closes an app whose time ran out with a task still open.
            MainActor.assumeIsolated { finishBackground() }
        }
        let code = record.code
        let token = record.token
        let move = pending == nil ? nil : moveTask
        Task { [weak self, api] in
            await move?.value
            // Back on the game before the signal was: there is nothing to say any more.
            if self?.isActive != true || app.applicationState != .active {
                _ = try? await api.act(.away, in: code, token: token)
            }
            finishBackground()
        }
    }

    private func cameToForeground() {
        // A connection that sat through a while in the background may look live and be dead.
        let wasAwayAWhile = backgroundedAt.map { Date.now.timeIntervalSince($0) >= Self.staleAfterBackground } ?? false
        defer { backgroundedAt = nil }
        guard isActive, phase != .loading else { return }
        report(.back)
        // A game taken up somewhere newer stays there until the player says otherwise.
        if connection != .elsewhere, connection != .live || wasAwayAWhile { connect() }
        Task { [weak self] in await self?.refresh() }
    }

    /// The screen stays awake in a timed game under way: the clock keeps running while it's locked.
    /// The game screen says it again as it appears, after whatever was on screen before let go.
    func refreshIdleTimer() {
        guard isActive else { return }
        IdleTimerCoordinator.shared.set(.friendClock, active: phase == .playing && isTimed)
    }
}

/// Material counted against a full set of pieces, since the board may start from a position.
enum ChallengeMaterial {
    static let fullSet: [Piece.Kind: Int] = [.queen: 1, .rook: 2, .bishop: 2, .knight: 2, .pawn: 8]
    private static let values: [Piece.Kind: Int] = [.pawn: 1, .knight: 3, .bishop: 3, .rook: 5, .queen: 9]

    /// The other side's pieces `color` has taken, biggest first. Extra queens and the like are promoted pawns.
    static func captured(by color: Piece.Color, pieces: [Piece]) -> [CapturedCount] {
        var onBoard: [Piece.Kind: Int] = [:]
        for piece in pieces where piece.color == color.opposite && piece.kind != .king {
            onBoard[piece.kind, default: 0] += 1
        }
        let promoted = onBoard.reduce(0) { $0 + max(0, $1.value - (fullSet[$1.key] ?? 0)) }
        let order: [Piece.Kind] = [.queen, .rook, .bishop, .knight, .pawn]
        return order.compactMap { kind in
            var count = (fullSet[kind] ?? 0) - (onBoard[kind] ?? 0)
            if kind == .pawn { count -= promoted }
            return count > 0 ? CapturedCount(kind: kind, count: count) : nil
        }
    }

    /// How far ahead `color` is, in pawns.
    static func lead(for color: Piece.Color, pieces: [Piece]) -> Int {
        pieces.reduce(0) { $0 + (values[$1.kind] ?? 0) * ($1.color == color ? 1 : -1) }
    }
}

/// The online games in which the player blocked the other side, by game code, kept on this phone
/// so the other side's chat stays hidden when the game is opened again. The block itself lives on
/// the server (play/PROTOCOL.md, "Block").
enum BlockedGames {
    static let key = "challenge.blockedGames"
    /// Old games drop off the end: a game is deleted from the server 30 days after it ends.
    static let limit = 200

    static func contains(_ code: String, _ defaults: UserDefaults = .standard) -> Bool {
        (defaults.stringArray(forKey: key) ?? []).contains(code)
    }

    static func set(_ blocked: Bool, for code: String, _ defaults: UserDefaults = .standard) {
        var codes = (defaults.stringArray(forKey: key) ?? []).filter { $0 != code }
        if blocked { codes.insert(code, at: 0) }
        defaults.set(Array(codes.prefix(limit)), forKey: key)
    }
}
