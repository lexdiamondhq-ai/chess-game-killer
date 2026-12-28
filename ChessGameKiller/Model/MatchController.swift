import ChessKit
import Foundation
import Observation

/// Runs a match: who plays which side, the computer's replies, the coach's
/// verdict on each move, the best-move hints and the clock.
@MainActor
@Observable
final class MatchController {
    /// Where a move of the person's waits for their OK (Confirm moves, in online games): it stands
    /// on the board, faint, until they tap ✓ on the gold Play bar, or ✕ or the board to take it back.
    var heldSquare: Square?
    /// Takes the waiting move back. Set by the online game while a move waits.
    @ObservationIgnored var takeBackHeld: (() -> Void)?

    /// Who the person plays. Every game here is against a computer rival.
    enum Opponent: String {
        case computer
    }

    enum Level: Int, CaseIterable, Identifiable {
        /// The Apprentice, the gentlest rival, before the Cub (Alex, 2026-12-06: "even the cub is a
        /// little bit hard"). Below zero so every saved game, win and key that stores a level's
        /// number keeps meaning the same rival: the Cub stays 0.
        case novice = -1
        case beginner, casual, club, expert, grandmaster

        var id: Self { self }

        var name: String {
            switch self {
            case .novice: return "First steps"
            case .beginner: return "Beginner"
            case .casual: return "Casual"
            case .club: return "Club"
            case .expert: return "Expert"
            case .grandmaster: return "Grandmaster"
            }
        }

        var blurb: String {
            switch self {
            case .novice: return "Just starting out"
            case .beginner: return "Learning the moves"
            case .casual: return "Plays for fun"
            case .club: return "A solid club player"
            case .expert: return "Tough and sharp"
            case .grandmaster: return "Full engine strength"
            }
        }

        // How each rival searches, after Lichess's Stockfish levels (its skill, depth and time
        // per move), which millions of games have calibrated: Spark is level 1, Drift level 2,
        // Pulse between 3 and 4, Vector level 5 and Singularity level 8. A shallow, noisy search
        // misses what a weaker player misses (a fork two moves off, a loose piece), where a
        // strong engine that now and then hands a piece away at random plays like nobody.

        /// Stockfish "Skill Level", 0 to 20: how much noise goes into picking among its best moves.
        var skill: Int {
            switch self {
            case .novice: return 0
            case .beginner: return 2
            case .casual: return 6
            case .club: return 10
            case .expert: return 14
            case .grandmaster: return 20
            }
        }

        /// How far ahead the rival looks. Nil: as far as its time allows.
        var depth: Int? {
            switch self {
            // The Apprentice looks one move ahead and the Cub three: deeper, they were too hard for
            // someone new (Alex, 2026-12-06).
            case .novice: return 1
            case .beginner: return 3
            // Each of these three looks one step further than the one before. All at 5, they were
            // nearly the same rival, whatever their skill (Alex, 2026-12-24; scripts/rival-bench).
            case .casual: return 5
            case .club: return 6
            case .expert: return 7
            case .grandmaster: return nil
            }
        }

        /// The most time the rival takes over a move. The shallow searches end long before it.
        var thinkTimeMs: Int {
            switch self {
            case .novice: return 30
            case .beginner: return 50
            case .casual: return 100
            case .club: return 150
            case .expert: return 200
            // The Ashen King thinks longest. With the faster engine a quarter of a second sees as
            // far as the second and a half he had (Alex, 2026-12-10: "make the Ashen King more
            // difficult").
            case .grandmaster: return 250
            }
        }

        /// Whether Undo, hints and the engine's lines are there during a game. The Ashen King
        /// allows none of them (Alex's pick B, 2026-12-10): "The King allows no takebacks."
        var allowsHelp: Bool { self != .grandmaster }

        /// How far ahead (in centipawns, from his own side) this rival may be and still take a
        /// draw. The Ashen King only takes one when the engine says he is not better at all.
        var drawAcceptMargin: Int { self == .grandmaster ? 0 : MatchController.drawAcceptMargin }

        /// The first move (counted as on a scoresheet) at which this rival will hear a draw
        /// offer at all. The Ashen King refuses every offer before move 30: he gives no easy
        /// draws. Nil: any time.
        var earliestDrawMove: Int? { self == .grandmaster ? 30 : nil }
    }

    struct Setup: Equatable {
        var opponent: Opponent = .computer
        var playerColor: Piece.Color = .white
        var level: Level = .club
        var timeControl: TimeControl = .unlimited
        /// The army piece put on the line for this game (On the line), if any.
        var stake: ArmySlot? = nil
        /// Who sits across the board.
        var rival: Rival { level.rival }

        /// The most time the rival's search takes. Its skill and depth are his level's too,
        /// as his style changes them (`Level.search(at:)`).
        var engineThinkTimeMs: Int { level.thinkTimeMs }
    }

    /// How the game ended when the board itself doesn't say (the clock, or a resignation).
    enum Outcome: Equatable {
        case timeout(loser: Piece.Color)
        /// The flag fell, but the other side has nothing that could ever give mate.
        case timeoutDraw(flagged: Piece.Color)
        /// One side gave up: the person, or a rival with no way back.
        case resigned(loser: Piece.Color)
        /// The person offered a draw and the rival took it.
        case agreedDraw

        /// Nil for a draw.
        var winner: Piece.Color? {
            switch self {
            case .timeout(let loser), .resigned(let loser): return loser.opposite
            case .timeoutDraw, .agreedDraw: return nil
            }
        }
    }

    let game: GameModel
    private(set) var setup = Setup()
    /// The two best moves for the player to move, best first. Empty when hidden.
    private(set) var hints: [MoveHint] = []
    /// The one move the board lights up: the coach's best, on the player's own turn.
    var bestHint: MoveHint? {
        guard !isOver, game.humanColors.contains(game.sideToMove) else { return nil }
        return hints.first { $0.rank == 0 }
    }
    /// The coach's verdict on the person's last graded move, while verdicts are on.
    private(set) var review: MoveReview?
    /// The person's newest move is still waiting for its grade: `review` is about the move
    /// before it, so the orb and the panel show that a grade is coming instead of the old one.
    private(set) var gradeIsPending = false
    /// The same verdict, written into the person's own line by the board for a few seconds.
    private(set) var verdictLine: MoveReview?
    /// The better move the person missed, shown on the board for a moment after they tap the
    /// verdict (Alex, 2026-11-24). Nil the rest of the time.
    private(set) var missedMove: MissedMove?
    /// How the position stands, from White's point of view. Drives the eval ring.
    private(set) var evaluation: Evaluation?
    private(set) var isComputerThinking = false
    /// Set once the first game has been set up from the new-game sheet.
    private(set) var hasStarted = false
    /// Counts up with every game started, so the screen can tell one game from the next.
    private(set) var gameNumber = 0
    /// Set when the engine couldn't answer, so the screen can say so.
    private(set) var engineFailed = false
    /// The clock, when the game is timed.
    private(set) var clock: ChessClock?
    /// Set when the game ended on the clock rather than on the board.
    private(set) var outcome: Outcome?
    /// Set while the board is out of sight: the app in the background, or another screen over it.
    /// The clock and the engine wait.
    private(set) var isSuspended = false
    /// The grade of each of the person's moves this game, by the ply count once the
    /// move was on the board, so a move that is taken back leaves the summary too.
    private var gradeLog: [Int: MoveReview.Grade] = [:]
    /// Every graded move of the person's, by ply, for the highlight reel.
    private(set) var reelLog: [Int: ReelMoment] = [:]
    /// Names this game in the player's saved games. A new one for every game.
    private(set) var gameID = UUID()
    /// When this game began.
    private(set) var startedAt = Date()
    /// Where this game began: the standard position, or one set up in Analyze. A rematch starts here too.
    private(set) var startPosition: Position = .standard
    /// Handed the game as it stood whenever a new one starts, so games left
    /// unfinished can still be rewound.
    @ObservationIgnored var onArchive: (@MainActor (SavedGame) -> Void)?
    /// Flipped by the Flip button, on top of the usual "your side at the bottom".
    private(set) var isFlippedByHand = false
    /// Set once the person takes a move back or lets the coach play one for them,
    /// so the army knows the game had help.
    private(set) var wasAssisted = false
    /// Called when a game against the computer is left for a new one: it counts as a loss.
    /// Short games (fewer than two moves each) don't count.
    @ObservationIgnored var onAbandon: ((_ ledger: PieceLedger, _ setup: Setup, _ assisted: Bool) -> Void)?
    /// Handed every grade of the person's moves, shown or not, so the coach can learn from it.
    /// `latest` is false for a move graded late, after the person had already moved again.
    /// Nil when the grades are cleared: an undo, a new game.
    @ObservationIgnored var onReview: (@MainActor (_ review: MoveReview?, _ latest: Bool) -> Void)?
    /// Seconds from a move being played until its piece touches down. The 3D board sets it, so
    /// the move is heard when it lands; the flat board's slide is quick enough to sound at once.
    @ObservationIgnored var landingDelay: @MainActor (PlayedMove) -> TimeInterval = { _ in 0 }
    /// Counts the times the person's clock crossed into its last ten seconds, for the buzz.
    private(set) var lowTimeWarnings = 0
    /// Seconds from the mating move until the end is seen: the king has fallen.
    @ObservationIgnored var finaleDelay: @MainActor (PlayedMove) -> TimeInterval = { _ in 0.4 }
    /// Seconds from a game ending off the board (a resignation, the clock, a draw agreed) until
    /// that ending has been seen: the losing king is down (`decisive`), or a draw's lights have
    /// settled. The board sets it, as it sets `landingDelay`.
    @ObservationIgnored var restDelay: @MainActor (_ decisive: Bool) -> TimeInterval = { _ in 0 }
    /// Whether the game's ending happened in front of the player. False for a game with a
    /// person that was already over when it was opened: its board shows how it ended without
    /// acting it out again, and nothing is heard or felt.
    private(set) var endingIsLive = true

    /// Set while the rival's move is acted out before it lands: the King's hall, where his hand
    /// reaches the piece first. Handed the move the rival chose (UCI), it returns when the
    /// move should land on the board, and how much later than his king a castled rook lands
    /// (`PlayedMove.rookWait`). Nil, as everywhere else, plays the move at once.
    @ObservationIgnored var rivalStage: (@MainActor (String) async -> TimeInterval)?
    /// The move he is acting out there just now, and the position he chose it in. When the game goes out of
    /// sight before it has landed, he makes this very move once it is back, and doesn't think again: his hand
    /// was on that piece already.
    @ObservationIgnored private var acting: (fen: String, uci: String, vote: CrowdVote?, way: RivalWay?)?

    /// The rival's latest remark, shown for a few seconds in its line by the board.
    private(set) var rivalLine: RivalLine?
    /// The vote behind the crowd's last move ("62% played Nf3"). Nil once Stockfish has taken over.
    private(set) var crowdVote: CrowdVote?
    /// Where the crowd's moves come from. Nil in tests and previews: Stockfish plays every move.
    @ObservationIgnored var crowdBook: CrowdBookSource?
    /// Set once the crowd has no answer for this game (a rare position, no connection):
    /// Stockfish plays the rest, and the crowd isn't asked again.
    @ObservationIgnored private var bookOver = false
    private var nextLineID = 0
    /// The ply of the rival's last remark, so it doesn't talk over every move.
    private var lastLinePly = -10
    /// One of the rival's own kind of moves, just played ("His way · He throws his pawns at
    /// your king"), while it is the person's turn to answer it. Nil the rest of the time.
    private(set) var rivalWay: RivalWay?
    /// The ply of the last such move pointed out, so they stay worth pointing out.
    private var lastWayPly = -100
    /// Plies between two of them: five of his moves.
    static let pliesBetweenWays = 10
    /// The name the player's piece that started the game on a square has earned (the army's),
    /// so a rival that takes it can say so. Nil in tests and previews: no piece has a name.
    @ObservationIgnored var pieceName: (@MainActor (Square) -> String?)?
    /// What the rival remembers of the last game against him, for his first line. Nil in
    /// tests and previews, and it answers nil when they have never played.
    @ObservationIgnored var lastMeeting: (@MainActor (Level) -> RivalMemory?)?
    /// A hopelessly lost rival asks to give up, and the person chooses: take the win, or play
    /// on and give mate themselves (Alex's pick B, 2026-11-28). Off, he resigns on his own, as
    /// he did before; the app turns it on (`live`).
    @ObservationIgnored var rivalAsksBeforeResigning = false
    /// The rival has asked to give up and waits for the answer.
    private(set) var rivalAsksToYield = false
    /// The person said play on: he doesn't ask twice in one game.
    @ObservationIgnored private var yieldRefused = false
    /// Hints were on the board at some point this game. Like Undo, that is help, though the
    /// army doesn't count it (`wasAssisted`): the "no help" mark does (`hadHelp`).
    private(set) var sawHints = false
    /// The person played a move they had been shown for the position (`shownMoves`), or had the
    /// coach play one. A win with such a move in it moves the rating half as far and doesn't open
    /// the next rival (`SavedGame.helped`). A move that was shown but not followed isn't this.
    private(set) var playedHint = false
    /// The engine's moves this game has shown, by the position they were for (`placement`): the one
    /// lit on the board, any read in the coach's open list, the better move a grade names, and what
    /// Analyze found. One looked at and put away was still seen.
    @ObservationIgnored private var shownMoves: [String: Set<String>] = [:]
    /// The game began from a set-up position ("Play from here"): it is practice, and counts
    /// for no rating and no rival beaten (`SavedGame.setUp`).
    var isFromSetUp: Bool { startPosition.fen != Position.standard.fen }

    /// The game had help of any kind: a move taken back, a move from the coach, the engine's
    /// lines looked at, or hints on the board.
    var hadHelp: Bool { wasAssisted || sawHints }

    /// This game's win counts as beating the rival: no move of the coach's in it, and not from a
    /// set-up position. The saved game's own rule (`SavedGame.countsAsBeatingRival`).
    var winBeatsRival: Bool { winner == setup.playerColor && !playedHint && !isFromSetUp }

    /// What this game is worth to the army.
    var armyStakes: GameStakes {
        GameStakes(level: setup.level, assisted: wasAssisted, staked: setup.stake)
    }

    var showBestMoves = true {
        didSet { refreshHints() }
    }

    /// Whether the runner-up is marked too.
    var showSecondBest = true {
        didSet { refreshHints() }
    }

    /// Whether moves are graded on screen. Checkmate is always announced.
    var showVerdicts = true {
        didSet {
            guard !showVerdicts else { return }
            if review?.grade != .checkmate { review = nil }
            clearVerdictLine()
        }
    }

    /// Black at the bottom when the player chose black, unless flipped by hand.
    var isBoardFlipped: Bool {
        (setup.playerColor == .black) != isFlippedByHand
    }

    /// Over on the board (mate, draw) or off it (the clock, a resignation).
    var isOver: Bool { game.isGameOver || outcome != nil }

    /// Who won, on the board or off it. Nil for a draw or a game still going.
    var winner: Piece.Color? {
        if let outcome { return outcome.winner }
        return game.winner
    }

    /// How the fight is going for the rival, the side the person doesn't play, from the pieces
    /// on the board and the coach's judgment of the position when there is one. Its card, its
    /// words and its music all follow this one reading, so they always agree.
    var rivalMood: RivalMood {
        let rival = setup.playerColor.opposite
        let chances = evaluation.map { rival == .white ? $0.winningChances : -$0.winningChances }
        return RivalMood(lead: game.materialLead(for: rival), chances: chances)
    }

    /// How the finished game is shown on its board: whose king goes over, or a draw. Nil while
    /// the game is still going.
    var ending: BoardEnding? {
        guard isOver else { return nil }
        if let winner { return .fallen(loser: winner.opposite) }
        return .drawn
    }

    /// A draw reached on the board is seen one short beat after its last move has landed.
    static let drawBeat: TimeInterval = 0.35

    /// The fallen king by torchlight (Alex's pick, 2026-12-06): every checkmate, won or lost,
    /// with a rival, a friend or on one phone, holds the board for a short finale before the
    /// summary (`TorchFinale`). Nil for any other ending, or a game already over when opened.
    var torchFinale: TorchFinale? {
        guard endingIsLive, outcome == nil, game.isCheckmate, let winner = game.winner else { return nil }
        let loser = winner.opposite
        guard let king = game.pieces.first(where: { $0.piece.kind == .king && $0.piece.color == loser }) else { return nil }
        return TorchFinale(king: king.square, yours: isPlayers(loser) && game.humanColors.count < 2)
    }

    /// Seconds from the game ending until the finale starts: as the mated king goes over.
    var finaleStart: TimeInterval {
        max(0, endingDelay - TorchFinale.lead)
    }

    /// Seconds the finale holds the board after the ending has been seen (the king is down):
    /// 0 without one, or once the person has tapped past it.
    var finaleLength: TimeInterval {
        guard torchFinale != nil, !finaleSkipped else { return 0 }
        return max(0, TorchFinale.length - (endingDelay - finaleStart))
    }

    /// The person tapped past the finale: the summary opens now.
    private(set) var finaleSkipped = false

    func skipFinale() {
        guard torchFinale != nil else { return }
        finaleSkipped = true
    }

    /// Seconds from the game ending until its ending has been seen in full: the mated king has
    /// fallen, a king laid down by a resignation or the clock is at rest, a draw's lights have
    /// settled. The end's sound and its tap in the hand wait this long, the summary a little
    /// longer. 0 while the game is going.
    var endingDelay: TimeInterval {
        guard isOver else { return 0 }
        // Decided off the board: no piece is in the air.
        guard outcome == nil, let last = game.lastPlayed else { return restDelay(winner != nil) }
        return game.isCheckmate ? finaleDelay(last) : landingDelay(last) + Self.drawBeat
    }

    /// How many of the person's moves got each grade this game, for the summary at the end.
    var gradeCounts: [MoveReview.Grade: Int] {
        gradeLog.values.reduce(into: [MoveReview.Grade: Int]()) { $0[$1, default: 0] += 1 }
    }

    /// A number in 0..<1 drawn whenever the rival has a choice to make off the board: whether
    /// it remarks on a move and which line it says, and which move it plays when the engine
    /// has nothing. Tests swap in a fixed value.
    @ObservationIgnored var chance: () -> Double = { Double.random(in: 0..<1) }
    /// How much engine work a turn may cost. The app reads it from `PowerPolicy`, which holds
    /// back on a hot phone or in Low Power Mode; tests set what they need.
    @ObservationIgnored var budget: @MainActor () -> EngineBudget = { .full }
    /// How long the rival seems to think over a reply (`firstReply`: its first move of the game).
    /// The app gives it a second or so (`naturalPause`); on its own a match doesn't dawdle, so
    /// tests run at full speed.
    @ObservationIgnored var thinkingPause: @MainActor (_ firstReply: Bool) -> Duration = { _ in .zero }

    private let engine: ChessEngine?
    private let sounds: SoundPlaying?
    @ObservationIgnored private var work: Task<Void, Never>?
    /// Bumps whenever the game changes under running work, so stale results are dropped.
    @ObservationIgnored private var generation = 0
    /// When the rival's last move has touched down and settled; the person's grade waits for it.
    @ObservationIgnored private var rivalLandsAt: ContinuousClock.Instant?
    /// Set from the moment work is owed for the position on the board until it has all been
    /// done, so work cut short while the board was out of sight is picked up again.
    @ObservationIgnored private var workPending = false
    @ObservationIgnored private var nextReviewID = 0
    /// The person's moves still to be graded, oldest first. The computer answers before the
    /// coach grades, so a quick player can have a move or two waiting.
    @ObservationIgnored private var pendingReviews: [PersonMove] = []
    /// Engine lines for recent positions, newest last, so a grade or an undo needn't search again.
    @ObservationIgnored private var analyses: [(fen: String, lines: [EngineLine])] = []
    /// Every evaluation shown this game, by position, so an undo puts the right one back.
    @ObservationIgnored private var evaluations: [String: Evaluation] = [:]
    private var cachedHints: [MoveHint] = []
    /// Plies on the board before the person's first move: 1 when the rival opens.
    @ObservationIgnored private var firstPersonPly = 0
    @ObservationIgnored private var lineExpiry: Task<Void, Never>?
    @ObservationIgnored private var verdictExpiry: Task<Void, Never>?

    init(game: GameModel = GameModel(), engine: ChessEngine?, sounds: SoundPlaying?) {
        self.game = game
        self.engine = engine
        self.sounds = sounds
    }

    /// The app's controller: on-device Stockfish and the bundled sounds, working as hard as
    /// the phone can afford.
    static func live() -> MatchController {
        let match = MatchController(engine: StockfishEngine.shared, sounds: SoundPlayer.shared)
        match.budget = { PowerPolicy.shared.engineBudget }
        match.thinkingPause = { [weak match] first in
            // The app's own tests play against it as fast as it can answer.
            guard !Welcome.isUnderTest else { return .zero }
            return MatchController.naturalPause(firstReply: first, timed: match?.clock != nil, roll: Double.random(in: 0..<1))
        }
        match.crowdBook = BundledCrowdBook.shared
        match.rivalAsksBeforeResigning = true
        return match
    }

    // MARK: Actions

    /// How many plies a game needs before leaving it for a new one counts as a loss.
    static let pliesToForfeit = 4

    /// Starting another game now would count this one as a loss. The screens that can start
    /// a game ask first.
    var newGameForfeits: Bool {
        hasStarted && !isOver && game.plyCount >= Self.pliesToForfeit
    }

    /// Starts a game. It begins quietly: the first sound is the first move.
    func start(_ setup: Setup, from position: Position = .standard) {
        // An ending still playing doesn't run into the new game.
        sounds?.stopAll(fade: 0.3)
        // A pawn waiting on the last rank never finished its move: it isn't part of the record.
        if game.pendingPromotion != nil { game.undo() }
        if newGameForfeits {
            if let ledger = game.ledger { onAbandon?(ledger, self.setup, wasAssisted) }
            // Recorded as a loss, quietly: the saved game and the army agree.
            outcome = .resigned(loser: self.setup.playerColor)
        }
        if hasStarted, isOver || game.plyCount >= Self.pliesWorthKeeping, let saved = savedGame() {
            onArchive?(saved)
        }
        gameID = UUID()
        startedAt = Date()
        self.setup = setup
        startPosition = position
        wasAssisted = false
        hasStarted = true
        gameNumber += 1
        resetWork()
        pendingReviews = []
        analyses = []
        evaluations = [:]
        game.newGame(from: position)
        game.humanColors = [setup.playerColor]
        firstPersonPly = game.sideToMove == setup.playerColor ? 0 : 1
        outcome = nil
        endingIsLive = true
        finaleSkipped = false
        hopelessTurns = 0
        rivalAsksToYield = false
        yieldRefused = false
        sawHints = false
        playedHint = false
        shownMoves = [:]
        drawDeclinedAtPly = nil
        gradeLog = [:]
        reelLog = [:]
        isFlippedByHand = false
        heldSquare = nil
        evaluation = nil
        engineFailed = false
        startClock()
        clearRivalLine()
        crowdVote = nil
        bookOver = false
        lastLinePly = -10
        lastWayPly = -100
        greet()
        restartWork()
    }

    /// The rival's first line: about the last game against him when there was one (he
    /// remembers), his plain greeting otherwise.
    private func greet() {
        if setup.opponent == .computer, let memory = lastMeeting?(setup.level),
           let text = RivalVoice.greeting(for: setup.level, after: memory, pick: chance()) {
            say(text)
        } else {
            rivalSays(.greeting)
        }
    }

    // MARK: The rival's voice

    /// Has the rival say something about `moment`: always for the big moments, and
    /// otherwise only now and then, never on two moves running. The remark stays a few
    /// seconds (longer ones a little longer), then the rival's line shows its status again.
    func rivalSays(_ moment: RivalMoment) {
        if !moment.isBig {
            guard game.plyCount - lastLinePly >= 3, chance() < 0.75 else { return }
        }
        guard let text = RivalVoice.line(for: moment, level: setup.level, pick: chance()) else { return }
        say(text, answer: moment == .drawDeclined)
    }

    /// Puts `text` in the rival's line for a few seconds, longer for a longer line. An `answer`
    /// to the player's own question is shown whatever the Rival banter switch says.
    func say(_ text: String, answer: Bool = false) {
        lastLinePly = game.plyCount
        let line = RivalLine(id: nextLineID, text: text, isAnswer: answer)
        nextLineID += 1
        rivalLine = line
        lineExpiry?.cancel()
        lineExpiry = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3.0 + Double(text.count) * 0.04))
            guard !Task.isCancelled, let self, self.rivalLine?.id == line.id else { return }
            self.rivalLine = nil
        }
    }

    private func clearRivalLine() {
        lineExpiry?.cancel()
        lineExpiry = nil
        rivalLine = nil
    }

    /// What the move just played means to the rival. `way` is set when it is one of his own
    /// kind of moves, and `fallen` when it took a piece of the person's that has earned a name.
    private func rivalReacts(to played: PlayedMove, way: RivalWay? = nil, fallen: String? = nil) {
        let byRival = !game.humanColors.contains(played.color)
        if game.isGameOver {
            if let winner = game.winner {
                rivalSays(game.humanColors.contains(winner) ? .playerWins : .rivalWins)
            } else {
                rivalSays(.draw)
            }
            return
        }
        // One of his own kind of moves: it is pointed out while the person answers it, and he
        // says so himself. Now and then only, so it stays worth pointing out.
        var spoke = false
        if byRival, let way, way.always || game.plyCount - lastWayPly >= Self.pliesBetweenWays {
            lastWayPly = game.plyCount
            rivalWay = way
            // A named piece falling is the bigger news: that is what he talks about. And his
            // first move never talks over his greeting, which may be about the last game.
            if fallen == nil, game.plyCount > 2 {
                say(way.line)
                spoke = true
            }
        }
        guard !spoke else { return }
        if played.isCapture, let taken = game.captureEvents.last?.piece.kind {
            if byRival, let fallen {
                rivalSays(.tookNamed(fallen, taken))
            } else {
                rivalSays(byRival ? .tookPiece(taken) : .lostPiece(taken))
            }
        } else if played.givesCheck {
            rivalSays(byRival ? .givesCheck : .inCheck)
        }
    }

    /// The name earned by the person's piece that `uci` would take, read before the move is
    /// played (afterwards the square is the capturer's). Nil when it takes nothing, or a piece
    /// with no name yet.
    private func namedVictim(of uci: String) -> String? {
        guard let pieceName, let ledger = game.ledger, let squares = Notation.squares(of: uci),
              let victim = game.piece(at: squares.to), game.humanColors.contains(victim.color),
              let start = ledger.origin(of: squares.to) else { return nil }
        return pieceName(start)
    }

    /// The same game again: same rival, same side, same clock, from the same position. No piece
    /// is on the line in it: every stake is chosen afresh, on the New Game sheet.
    func rematch() {
        var again = setup
        again.stake = nil
        start(again, from: startPosition)
    }

    func tap(_ square: Square) {
        guard outcome == nil else { return }
        // A move waiting for its ✓: a tap on the board takes it back, and the same tap
        // goes on to pick up a piece, so trying another move is one tap, not two.
        if heldSquare != nil, let takeBack = takeBackHeld {
            takeBack()
            game.tap(square)
            return
        }
        let movesBefore = game.moveCount
        game.tap(square)
        if game.moveCount != movesBefore {
            didPlayMove(byPerson: true)
        } else if game.selected != nil {
            // The person is on to their next move: the verdict on the last one has had its moment.
            clearVerdictLine()
        }
    }

    func promote(to kind: Piece.Kind) {
        guard outcome == nil else { return }
        let movesBefore = game.moveCount
        game.promote(to: kind)
        if game.moveCount != movesBefore {
            didPlayMove(byPerson: true)
        }
    }

    /// The person changed their mind about a pawn's last step: it goes back, as if never
    /// moved. Nothing was played, so it isn't help and the clock carries on as it was.
    func cancelPromotion() {
        guard game.pendingPromotion != nil, outcome == nil else { return }
        game.undo()
    }

    /// Plays one of the suggested moves for the person. The coach chose it, so it isn't graded:
    /// no grade, no praise, no place in the highlight reel.
    func play(_ hint: MoveHint) {
        guard outcome == nil, game.isHumanTurn, game.pendingPromotion == nil else { return }
        let movesBefore = game.moveCount
        game.playEngineMove(hint.uci)
        if game.moveCount != movesBefore {
            wasAssisted = true
            didPlayMove(byPerson: true, byCoach: true)
        }
    }

    /// Plays a move the person chose off the board, like Play in Talk it through: it is their
    /// own move, so it is graded the same as one made on the board. False when it can't be played.
    @discardableResult
    func playOwnMove(_ uci: String) -> Bool {
        guard outcome == nil, game.isHumanTurn, game.pendingPromotion == nil else { return false }
        let movesBefore = game.moveCount
        guard game.playEngineMove(uci), game.moveCount != movesBefore else { return false }
        didPlayMove(byPerson: true)
        return true
    }

    /// A finished game stays finished. Before the person's first move there is nothing of
    /// theirs to take back (playing Black, the rival's opening move stays).
    /// Never against the Ashen King, who allows no takebacks (`Level.allowsHelp`).
    var canUndo: Bool { setup.level.allowsHelp && game.canUndo && !isOver && game.plyCount > firstPersonPly }

    /// Takes back the last move. Against the computer, its reply is taken back too,
    /// so it is the player's turn again.
    func undo() {
        guard canUndo else { return }
        // A pawn waiting on the last rank never finished its move: putting it back isn't help.
        if game.pendingPromotion != nil {
            cancelPromotion()
            return
        }
        resetWork()
        wasAssisted = true
        takeBack()
        if !game.isHumanTurn, game.canUndo {
            takeBack()
        }
        // Grades of moves that are no longer on the board go with them.
        pendingReviews.removeAll { $0.ply > game.plyCount }
        gradeLog = gradeLog.filter { $0.key <= game.plyCount }
        reelLog = reelLog.filter { $0.key <= game.plyCount }
        hopelessTurns = 0
        rivalAsksToYield = false
        evaluation = evaluations[game.fen]
        clearRivalLine()
        if clockRuns { clock?.start(game.sideToMove) }
        restartWork()
    }

    /// Takes one move off the board and its increment off the clock. A pawn still
    /// waiting to be promoted never finished its move, so it earned no increment
    /// (and ChessKit already counts that as the other side's turn).
    private func takeBack() {
        if game.pendingPromotion == nil {
            clock?.tookBack(moveBy: game.sideToMove.opposite)
        }
        game.undo()
    }

    /// The board went out of sight: the app in the background, or a screen over the game.
    /// The clock stops, and so does the match's engine work: the engine is shared with the
    /// screens that open over the game, and the rival shouldn't move, or be heard, where
    /// nobody can see it. Everything carries on in `resume()`.
    func suspend() {
        guard !isSuspended else { return }
        isSuspended = true
        clock?.hold()
        if workPending { cancelWork() }
    }

    /// The board is back: the clock runs again if the game is under way, and the computer's
    /// reply, the grades and the hints pick up where they stopped.
    func resume() {
        guard isSuspended else { return }
        isSuspended = false
        clock?.release(clockRuns ? game.activeColor : nil)
        guard workPending else { return }
        if isOver {
            gradeWhatsLeft()
        } else {
            restartWork()
        }
    }

    /// Turns the board around.
    func flipBoard() {
        isFlippedByHand.toggle()
    }

    /// Whether the person can resign now: any game that isn't over, even before the first move,
    /// so Resign is always where they look for it (Alex, 2026-11-12).
    var canResign: Bool { hasStarted && !isOver }

    /// A game under way with at least one move on the board.
    var isUnderway: Bool { canResign && game.plyCount > 0 }

    /// The person looked at the engine's lines for the game in progress: like Undo, that is help.
    func markAssisted() {
        guard isUnderway else { return }
        wasAssisted = true
    }

    /// The person gives up.
    func resign() {
        guard canResign else { return }
        end(.resigned(loser: setup.playerColor))
    }

    /// The ply at which the rival last turned down a draw, so it isn't asked again right away.
    private var drawDeclinedAtPly: Int?
    /// Plies to wait after a refused draw before offering again: three of the person's moves.
    static let pliesBetweenDrawOffers = 6
    /// How far ahead (in centipawns, from its own side) a rival may be and still take a draw.
    static let drawAcceptMargin = 50

    /// Whether the person can offer a draw now: a game under way, and not right after a refusal.
    var canOfferDraw: Bool {
        guard isUnderway else { return false }
        guard let declined = drawDeclinedAtPly else { return true }
        return game.plyCount - declined >= Self.pliesBetweenDrawOffers || game.plyCount < declined
    }

    /// The move the game is on, as a scoresheet counts it: 1 until Black has answered.
    var moveNumber: Int { game.plyCount / 2 + 1 }

    /// Whether the rival will hear a draw offer yet. The Ashen King hears none before move 30.
    static func rivalHearsDraw(level: Level, moveNumber: Int) -> Bool {
        guard let earliest = level.earliestDrawMove else { return true }
        return moveNumber >= earliest
    }

    /// The person offers a draw. The rival takes it unless it judges itself more than half a
    /// pawn better; otherwise it says no and plays on. The Ashen King refuses every offer
    /// before move 30, and after that takes one only when he is not better at all.
    /// Returns whether the draw was agreed.
    @discardableResult
    func offerDraw() -> Bool {
        guard canOfferDraw else { return false }
        if Self.rivalHearsDraw(level: setup.level, moveNumber: moveNumber),
           Self.rivalTakesDraw(evaluation: evaluations[game.fen] ?? evaluation, rival: setup.playerColor.opposite,
                               margin: setup.level.drawAcceptMargin) {
            end(.agreedDraw)
            return true
        }
        drawDeclinedAtPly = game.plyCount
        rivalSays(.drawDeclined)
        return false
    }

    /// Whether a rival playing `rival` takes a draw, given the engine's look at the position
    /// from White's side. With no look yet, it plays on.
    static func rivalTakesDraw(evaluation whiteView: Evaluation?, rival: Piece.Color,
                               margin: Int = drawAcceptMargin) -> Bool {
        guard let whiteView else { return false }
        let rivalView = rival == .white ? whiteView : whiteView.flipped
        switch rivalView {
        case .centipawns(let cp): return cp <= margin
        case .mate(let n): return n <= 0
        }
    }

    /// Ends the game off the board: the engine stops, the clock stops, and the right sound plays.
    private func end(_ result: Outcome) {
        cancelWork()
        workPending = false
        hints = []
        cachedHints = []
        clearVerdictLine()
        if game.pendingPromotion != nil { game.undo() }
        game.clearSelection()
        outcome = result
        rivalAsksToYield = false
        rivalWay = nil
        clock?.pause()
        // Heard once it is seen: when the king laid down has come to rest.
        playEndSound(winner: result.winner, after: endingDelay)
        switch result {
        case .resigned(let loser) where game.humanColors.contains(loser):
            rivalSays(.playerResigned)
        case .resigned:
            rivalSays(.rivalResigns)
        case .timeout(let loser):
            rivalSays(game.humanColors.contains(loser) ? .rivalWins : .playerWins)
        case .timeoutDraw, .agreedDraw:
            rivalSays(.draw)
        }
        gradeWhatsLeft()
    }

    /// The victory theme when a person wins, a dark toll when they lose, a quiet chime for a draw.
    private func playEndSound(winner: Piece.Color?, after delay: TimeInterval = 0) {
        let sound: GameSound
        if let winner {
            sound = isPlayers(winner) ? .victory : .defeat
        } else {
            sound = .gameOver
        }
        // A checkmate: a war horn as the king lands in the torchlight, and the win or the toll
        // as the summary opens (Alex, 2026-12-06: "give me a new tone").
        if torchFinale != nil {
            sounds?.play(.checkmateHorn, after: delay)
            sounds?.play(sound, after: delay + finaleLength)
            return
        }
        sounds?.play(sound, after: delay)
    }

    /// Whether `color` is a side a person plays here. A game with a person far away locks its
    /// board once it is over (no piece answers a tap), so then the seat it was set up for is asked.
    private func isPlayers(_ color: Piece.Color) -> Bool {
        game.humanColors.isEmpty ? color == setup.playerColor : game.humanColors.contains(color)
    }

    /// A game with a person is over, as their server says. `result` is how it ended when the
    /// position can't say so itself (they resigned, a clock ran out, a draw was agreed), and nil
    /// when it can (a mate, a stalemate). The board then shows the ending as it shows a rival
    /// game's, and an ending the board couldn't play itself is heard once it has been seen.
    /// `live` is false for a game that was already over when it was opened: shown, not played.
    func endedByServer(_ result: Outcome?, live: Bool) {
        endingIsLive = live
        guard let result, outcome == nil else { return }
        hints = []
        cachedHints = []
        outcome = result
        clock?.pause()
        if live { playEndSound(winner: result.winner, after: endingDelay) }
    }

    /// How far ahead the person must be (in centipawns) for the rival to resign.
    static let resignThreshold = 1500
    /// The same for this match. The tap tests lower it (`-showcaseYield YES`), so he asks
    /// without a lost game having to be staged.
    @ObservationIgnored var hopelessAt = MatchController.resignThreshold
    /// The person's turns in a row the rival has been that far behind.
    @ObservationIgnored private var hopelessTurns = 0

    /// A rival gives up when it is hopelessly lost two turns running, like a real player
    /// would: he asks, and the person chooses (`rivalAsksBeforeResigning`), or he resigns on
    /// his own. A forced mate is left on the board for the person to finish.
    private func rivalConsidersResigning(_ evaluation: Evaluation) {
        guard !isOver, game.isHumanTurn else { return }
        if case .centipawns(let cp) = evaluation, cp >= hopelessAt {
            hopelessTurns += 1
        } else {
            hopelessTurns = 0
        }
        guard hopelessTurns >= 2 else { return }
        guard rivalAsksBeforeResigning else {
            end(.resigned(loser: setup.playerColor.opposite))
            return
        }
        guard !yieldRefused, !rivalAsksToYield else { return }
        rivalAsksToYield = true
        // His question is heard whatever the Rival banter switch says: the answer is wanted.
        if let text = RivalVoice.line(for: .asksToYield, level: setup.level, pick: chance()) {
            say(text, answer: true)
        }
    }

    /// The person takes the win the rival offered.
    func acceptYield() {
        guard rivalAsksToYield, !isOver else { return }
        rivalAsksToYield = false
        end(.resigned(loser: setup.playerColor.opposite))
    }

    /// The person plays on, to give mate themselves. He doesn't ask again this game.
    func refuseYield() {
        guard rivalAsksToYield else { return }
        rivalAsksToYield = false
        yieldRefused = true
        guard !isOver else { return }
        if let text = RivalVoice.line(for: .yieldRefused, level: setup.level, pick: chance()) {
            say(text, answer: true)
        }
    }

    /// The game's story for the highlight reel. `pieceName` names the player's
    /// piece that started on a square, and `hero` is the Piece of the Match line.
    func highlightReel(pieceName: (Square) -> String? = { _ in nil }, hero: String? = nil) -> GameReel {
        GameReel.make(log: reelLog, player: "You", opponent: opponentName, playerColor: setup.playerColor,
                      winner: winner, isOver: isOver, accuracy: accuracy,
                      moveCount: (game.plyCount + 1) / 2, finalFEN: game.fen,
                      pieceName: pieceName, hero: hero)
    }

    /// The opponent by name, for saved games and the highlight reel.
    var opponentName: String {
        setup.rival.name
    }

    /// An unfinished game this long is kept when a new one starts.
    static let pliesWorthKeeping = 10

    /// The game so far, for the player's saved games. Nil before the first move.
    func savedGame() -> SavedGame? {
        guard hasStarted, game.plyCount > 0 else { return nil }
        return SavedGame.make(
            id: gameID, date: startedAt, opponent: opponentName,
            level: setup.level.rawValue,
            playerColor: setup.playerColor,
            winner: winner, isOver: isOver, accuracy: accuracy,
            positions: game.positionFENs, moves: game.moves, moments: savedMoments,
            clock: setup.timeControl, helped: playedHint, setUp: isFromSetUp
        )
    }

    /// The coach's grades so far, in the order the moves were played.
    private var savedMoments: [SavedMoment] {
        reelLog.values.sorted { $0.ply < $1.ply }.map { SavedMoment($0) }
    }

    /// A rough quality score for the person's moves this game, 0 to 100.
    var accuracy: Int? {
        SavedGame.accuracy(of: gradeCounts)
    }

    // MARK: Kept while the app is away

    /// The game under way as it stands, to be written down and picked up after the app has been
    /// closed (`pickUp`). Nil when there is nothing to come back to: no move on the board yet,
    /// or the game is over.
    var kept: KeptGame? {
        guard hasStarted, !isOver, setup.opponent == .computer, !game.playedUCIs.isEmpty else { return nil }
        return KeptGame(
            id: gameID, startedAt: startedAt, level: setup.level.rawValue,
            playerIsWhite: setup.playerColor == .white, clock: setup.timeControl.rawValue, stake: setup.stake,
            start: startPosition.fen, moves: game.playedUCIs, assisted: wasAssisted,
            whiteSeconds: clock.map { Self.seconds($0.remaining(for: .white)) },
            blackSeconds: clock.map { Self.seconds($0.remaining(for: .black)) },
            moments: savedMoments, hinted: sawHints, playedHint: playedHint
        )
    }

    private static func seconds(_ time: Duration) -> Double {
        Double(time.components.seconds) + Double(time.components.attoseconds) / 1e18
    }

    /// Puts a kept game back on the board as it stood: the same rival, side, clock and moves,
    /// the time each side had left and the grades so far. Only into a controller with no game
    /// yet (the app has just opened). The game then waits out of sight, as under any screen,
    /// until `resume()`: the rival never moves behind the home. False, with nothing changed,
    /// when the game can't be played again.
    @discardableResult
    func pickUp(_ kept: KeptGame) -> Bool {
        guard !hasStarted, !kept.moves.isEmpty,
              let level = Level(rawValue: kept.level),
              let control = TimeControl(rawValue: kept.clock),
              let position = Position(fen: kept.start)
        else { return false }
        // Tried on a board of its own first, so a game that won't play leaves this one untouched.
        let trial = GameModel(position: position)
        guard trial.replay(kept.moves), !trial.isGameOver else { return false }

        var same = Setup()
        same.level = level
        same.playerColor = kept.playerIsWhite ? .white : .black
        same.timeControl = control
        same.stake = kept.stake
        suspend()
        start(same, from: position)
        // No greeting: the rival has been sitting here all along.
        clearRivalLine()
        // The grades so far go back on with their moves, each with the square its piece began
        // the game on, so the reel at the end can still name the piece.
        let grades = Dictionary(kept.moments.map { ($0.ply, $0) }, uniquingKeysWith: { first, _ in first })
        game.replay(kept.moves) { [self] uci in
            guard let moment = grades[game.plyCount] else { return }
            var reel = moment.reel
            reel.origin = game.ledger?.origin(of: Square(String(uci.dropFirst(2).prefix(2))))
            reelLog[moment.ply] = reel
            gradeLog[moment.ply] = moment.moveGrade
        }
        gameID = kept.id
        startedAt = kept.startedAt
        wasAssisted = kept.assisted
        sawHints = kept.hinted ?? false
        playedHint = kept.playedHint ?? false
        if let white = kept.whiteSeconds, let black = kept.blackSeconds,
           white.isFinite, black.isFinite {
            clock?.restore(white: .seconds(white), black: .seconds(black))
        }
        // The work owed for the position as it stands now starts once the board is in sight.
        restartWork()
        return true
    }

    // MARK: The clock

    /// The clock runs from the first move until the game ends, as on Lichess and Chess.com:
    /// nobody's time goes while the game is still being set up.
    private var clockRuns: Bool { !isOver && game.plyCount > 0 }

    private func startClock() {
        clock?.pause()
        guard setup.timeControl.isTimed else {
            clock = nil
            return
        }
        let clock = ChessClock(control: setup.timeControl)
        clock.onFlag = { [weak self] loser in self?.flagFell(loser) }
        clock.onLow = { [weak self] color in self?.clockRanLow(color) }
        if isSuspended { clock.hold() }
        self.clock = clock
    }

    /// The person's own clock has crossed into its last ten seconds: one soft tick, and a buzz
    /// from the screen (which watches `lowTimeWarnings`). The rival's clock passes quietly.
    private func clockRanLow(_ color: Piece.Color) {
        guard !isOver, color == setup.playerColor else { return }
        sounds?.play(.select)
        lowTimeWarnings += 1
    }

    /// The clock ran out for `loser`: a win for the other side if it has anything
    /// that could ever give mate, a draw otherwise, as on Lichess and Chess.com.
    func flagFell(_ loser: Piece.Color) {
        guard outcome == nil, !game.isGameOver else { return }
        // A pawn still waiting to be promoted never finished its move. Put it back,
        // so the picker goes away and the final position is the real one.
        if game.pendingPromotion != nil { game.undo() }
        if Self.hasMatingMaterial(game.board.position.pieces, for: loser.opposite) {
            end(.timeout(loser: loser))
        } else {
            end(.timeoutDraw(flagged: loser))
        }
    }

    /// Whether `color` has pieces that could ever deliver mate: any pawn, rook or
    /// queen can, and so can two or more minor pieces unless they are all bishops
    /// on one square colour. A lone king, or a king with one knight or one bishop, cannot.
    static func hasMatingMaterial(_ pieces: [Piece], for color: Piece.Color) -> Bool {
        let own = pieces.filter { $0.color == color && $0.kind != .king }
        if own.contains(where: { $0.kind == .pawn || $0.kind == .rook || $0.kind == .queen }) { return true }
        guard own.count >= 2 else { return false }
        if own.contains(where: { $0.kind == .knight }) { return true }
        return own.contains(where: { $0.square.color == .light }) && own.contains(where: { $0.square.color == .dark })
    }

    // MARK: The coach's verdict in the person's line

    /// How long a verdict stays in the person's line.
    static let verdictSeconds: Double = 4

    private func showVerdict(_ made: MoveReview) {
        verdictLine = made
        if made.namesBetterMove { noteShown(betterMoveOf: made) }
        verdictExpiry?.cancel()
        verdictExpiry = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(MatchController.verdictSeconds))
            guard !Task.isCancelled, let self, self.verdictLine?.id == made.id else { return }
            self.verdictLine = nil
        }
    }

    /// Shows on the board the better move a verdict names: the board goes back to before the move.
    func showMissedMove(_ review: MoveReview) {
        guard let missed = MissedMove(review) else { return }
        missedMove = missed
        noteShown(betterMoveOf: review)
    }

    /// Back to the game.
    func hideMissedMove() {
        guard missedMove != nil else { return }
        missedMove = nil
    }

    private func clearVerdictLine() {
        verdictExpiry?.cancel()
        verdictExpiry = nil
        verdictLine = nil
        missedMove = nil
    }

    // MARK: Running the match

    /// Cancels the engine work in flight; whatever it was about to report is dropped.
    private func cancelWork() {
        work?.cancel()
        work = nil
        generation += 1
        isComputerThinking = false
    }

    /// Forgets what the engine said about the position on the board: an undo or a new game changed it.
    private func resetWork() {
        cancelWork()
        workPending = false
        review = nil
        gradeIsPending = false
        rivalLandsAt = nil
        rivalWay = nil
        acting = nil
        clearVerdictLine()
        hints = []
        cachedHints = []
        onReview?(nil, true)
    }

    private func didPlayMove(byPerson: Bool, byCoach: Bool = false) {
        guard let played = game.lastPlayed else { return }
        if byPerson {
            // The move he was known by has been answered, and a move is an answer to his
            // question too: play on.
            rivalWay = nil
            if rivalAsksToYield { refuseYield() }
            clearVerdictLine()
            // The coach's move, or one the player was shown for this very position.
            if byCoach || shownMoves[Self.placement(played.fenBefore)]?.contains(played.uci) == true { playedHint = true }
            if !byCoach {
                pendingReviews.append(PersonMove(
                    move: played, fenAfter: game.fen,
                    mated: game.isGameOver && game.winner == played.color,
                    endedGame: game.isGameOver, ply: game.plyCount,
                    origin: game.ledger?.origin(of: Square(String(played.uci.dropFirst(2).prefix(2))))
                ))
                gradeIsPending = showVerdicts && engine != nil
            }
        }
        moveLanded(played)
        hints = []
        cachedHints = []
        restartWork()
    }

    /// What every move brings, the person's or the computer's: its sound, the rival's
    /// reaction, and the clock.
    private func moveLanded(_ played: PlayedMove, way: RivalWay? = nil, fallen: String? = nil) {
        playSound(for: played)
        // What the rival says about a move is said once the move is seen: when its piece is down.
        onceLanded(played) { [weak self] in self?.rivalReacts(to: played, way: way, fallen: fallen) }
        if game.isGameOver {
            clock?.pause()
            game.clearSelection()
        } else {
            clock?.moved(by: played.color)
        }
    }

    /// Runs `news` when `played`'s piece touches down: at once on the flat board, and never
    /// if the game has moved on by then (another move, an undo, a new game).
    private func onceLanded(_ played: PlayedMove, _ news: @escaping @MainActor () -> Void) {
        let wait = landingDelay(played)
        guard wait > 0.05 else { return news() }
        let number = gameNumber
        let ply = game.plyCount
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard let self, self.gameNumber == number, self.game.plyCount == ply else { return }
            news()
        }
    }

    /// Waits until the rival's piece has touched down and settled a moment, so a grade never
    /// competes with the move the person is watching. False when the game moved on meanwhile.
    private func rivalHasLanded(generation gen: Int) async -> Bool {
        if let landsAt = rivalLandsAt {
            let left = landsAt - ContinuousClock().now
            if left > .zero { try? await Task.sleep(for: left) }
        }
        return gen == generation && !Task.isCancelled
    }

    /// One of the person's moves, kept so it can be graded after the computer has already answered it.
    private struct PersonMove {
        let move: PlayedMove
        let fenAfter: String
        /// The move gave checkmate.
        let mated: Bool
        let endedGame: Bool
        /// The game's ply count once the move was on the board, for the grade log.
        let ply: Int
        /// Where the moving piece started the game, so the army can name it.
        let origin: Square?
    }

    private func refreshHints() {
        hints = showBestMoves && setup.level.allowsHelp ? Array(cachedHints.prefix(showSecondBest ? 2 : 1)) : []
        guard !hints.isEmpty, hasStarted, !isOver else { return }
        sawHints = true
        // Only the best move is lit on the board (`bestHint`).
        if let lit = hints.first(where: { $0.rank == 0 }) { noteShown(lit) }
    }

    /// The player has this move of the coach's in front of them: lit on the board, or read in his
    /// open list, where the runner-up stands too.
    func noteShown(_ hint: MoveHint) {
        noteShown([hint.uci], at: game.fen)
    }

    /// The player has the better move a grade names in front of them: in its line under the board,
    /// in the coach's panel, or played out on the board by the eye. Undo and play it, and it was help.
    func noteShown(betterMoveOf review: MoveReview) {
        guard review.best != nil, let fen = review.fenBefore, let uci = review.bestUCI else { return }
        noteShown([uci], at: fen)
    }

    /// Engine moves seen for a position while this game is under way, wherever they stood: Analyze
    /// shows them for this game, for a photo of it, and for the same pieces set up by hand. Looking
    /// isn't playing one, but playing one is help, as with a lit hint (Alex, 2026-12-24).
    func noteShown(_ moves: [String], at fen: String) {
        guard hasStarted, !isOver else { return }
        shownMoves[Self.placement(fen), default: []].formUnion(moves)
    }

    /// The pieces and whose move it is. A photo of the board, or the same pieces set up by hand,
    /// can't know the rest of a FEN: the castling rights and the move counters.
    private static func placement(_ fen: String) -> String {
        fen.split(separator: " ").prefix(2).joined(separator: " ")
    }

    /// Starts the work owed for the position on the board, or leaves it owed while the board is out of sight.
    private func restartWork() {
        cancelWork()
        workPending = true
        guard !isSuspended else { return }
        let gen = generation
        work = Task { [weak self] in
            await self?.runWork(generation: gen)
        }
    }

    /// The computer answers first, so its reply never waits on the coach. Then the person's
    /// moves still waiting are graded, oldest first (only the newest one is shown), and last
    /// come the hints for their next move.
    private func runWork(generation gen: Int) async {
        await computerMoveIfNeeded(generation: gen)
        while gen == generation, !Task.isCancelled, let next = pendingReviews.first {
            let latest = pendingReviews.count == 1
            // False when the game moved on under it: it stays queued for the next round.
            guard await review(next, generation: gen, latest: latest) else { return }
            if pendingReviews.first?.ply == next.ply { pendingReviews.removeFirst() }
        }
        guard gen == generation, !Task.isCancelled else { return }
        // Graded, or let go because the engine had nothing to grade it with.
        gradeIsPending = false
        await prepareHints(generation: gen)
        if gen == generation, !Task.isCancelled { workPending = false }
    }

    /// Grades the person's moves still waiting when the game ends off the board (a resignation,
    /// the clock), quietly: the summary and the saved game pick them up as they come in.
    private func gradeWhatsLeft() {
        cancelWork()
        guard engine != nil, !pendingReviews.isEmpty else {
            workPending = false
            gradeIsPending = false
            return
        }
        workPending = true
        guard !isSuspended else { return }
        let gen = generation
        work = Task { [weak self] in
            guard let self else { return }
            while gen == self.generation, !Task.isCancelled, let next = self.pendingReviews.first {
                guard await self.review(next, generation: gen, latest: false) else { return }
                if self.pendingReviews.first?.ply == next.ply { self.pendingReviews.removeFirst() }
            }
            if gen == self.generation {
                self.workPending = false
                self.gradeIsPending = false
            }
        }
    }

    /// Engine lines already found for a position, if any.
    private func knownLines(for fen: String) -> [EngineLine]? {
        analyses.last(where: { $0.fen == fen })?.lines
    }

    /// Keeps the lines for a position. Only searches that found something are kept.
    private func remember(_ lines: [EngineLine], for fen: String) {
        guard !lines.isEmpty else { return }
        analyses.removeAll { $0.fen == fen }
        analyses.append((fen: fen, lines: lines))
        if analyses.count > 8 { analyses.removeFirst(analyses.count - 8) }
    }

    /// Shows how the position stands (from White's side) and remembers it for undo.
    private func setEvaluation(_ whiteView: Evaluation, for fen: String) {
        evaluation = whiteView
        evaluations[fen] = whiteView
    }

    /// Grades one of the person's moves. Returns false when the game moved on before it was
    /// done (it stays queued), and true once it is graded, or when the engine had nothing to
    /// grade it with (it is let go, so it never holds up the hints).
    private func review(_ played: PersonMove, generation gen: Int, latest: Bool) async -> Bool {
        guard gen == generation, !Task.isCancelled else { return false }
        let move = played.move
        if played.mated {
            publishReview(.checkmate, move: move, ply: played.ply, fenAfter: played.fenAfter, best: nil, evaluation: nil,
                          origin: played.origin, latest: latest)
            return true
        }
        guard let engine else { return true }

        let allowance = budget()
        let before: [EngineLine]
        if let known = knownLines(for: move.fenBefore) {
            before = known
        } else {
            before = await engine.analyze(fen: move.fenBefore, depth: allowance.gradeDepth, lines: 2, maxTimeMs: allowance.gradeBeforeMs)
            guard gen == generation, !Task.isCancelled else { return false }
            remember(before, for: move.fenBefore)
        }
        guard let bestLine = before.first, let bestMove = bestLine.firstMove else { return true }

        let playedBest = bestMove == move.uci
        let after: Evaluation
        // The opponent's best answer, so the coach can say what the move allows.
        var reply: String?
        // The move played and the engine's line after it, to see what material it gives away.
        var playedLine: [String] = []
        if playedBest {
            after = bestLine.evaluation
            reply = bestLine.moves.dropFirst().first
        } else if before.count > 1, before[1].firstMove == move.uci {
            after = before[1].evaluation
            reply = before[1].moves.dropFirst().first
            playedLine = before[1].moves
        } else if played.endedGame {
            after = .centipawns(0)
        } else {
            let answer = await engine.analyze(fen: played.fenAfter, depth: allowance.gradeDepth, lines: 1, maxTimeMs: allowance.gradeAfterMs)
            guard gen == generation, !Task.isCancelled else { return false }
            guard let line = answer.first else { return true }
            after = line.evaluation.flipped
            reply = line.firstMove
            playedLine = [move.uci] + line.moves
        }

        let materialLoss = MoveReview.materialLoss(fen: move.fenBefore, best: bestLine.moves, played: playedLine)
        let grade = MoveReview.grade(before: bestLine.evaluation, after: after, playedBest: playedBest, materialLoss: materialLoss)
        let bestSAN = playedBest ? nil : Notation.san(of: bestMove, fen: move.fenBefore)
        // The grade the person will see is news: it waits its turn behind the rival's move.
        if latest {
            guard await rivalHasLanded(generation: gen) else { return false }
        }
        publishReview(grade, move: move, ply: played.ply, fenAfter: played.fenAfter, best: bestSAN, evaluation: after,
                      bestUCI: bestMove, before: bestLine.evaluation, reply: reply, origin: played.origin,
                      line: playedBest ? [] : bestLine.moves, latest: latest)
        // Only until the next hint search reports on the position as it stands now.
        if latest, outcome == nil, knownLines(for: game.fen) == nil {
            setEvaluation(move.color == .white ? after : after.flipped, for: played.fenAfter)
        }
        return true
    }

    private func publishReview(
        _ grade: MoveReview.Grade, move: PlayedMove, ply: Int, fenAfter: String, best: String?, evaluation: Evaluation?,
        bestUCI: String? = nil, before: Evaluation? = nil, reply: String? = nil, origin: Square? = nil,
        line: [String] = [], latest: Bool
    ) {
        gradeLog[ply] = grade
        reelLog[ply] = ReelMoment(
            ply: ply, grade: grade, san: move.san, uci: move.uci, color: move.color,
            fenBefore: move.fenBefore, fenAfter: fenAfter, best: best,
            before: before?.winningChances ?? evaluation?.winningChances ?? 0,
            after: grade == .checkmate ? 1 : (evaluation?.winningChances ?? 0),
            origin: origin,
            bestUCI: best == nil ? nil : bestUCI, bestLine: line, reply: reply,
            beforeEval: before, afterEval: evaluation
        )
        let made = MoveReview(
            id: nextReviewID, grade: grade, played: move.san, best: best, evaluation: evaluation,
            fenBefore: move.fenBefore, fenAfter: fenAfter, playedUCI: move.uci, bestUCI: bestUCI,
            before: before, reply: reply, origin: origin,
            fenEarlier: MoveReview.earlier(in: game.positionFENs, ply: ply, fenBefore: move.fenBefore)
        )
        nextReviewID += 1
        onReview?(made, latest)
        guard latest else { return }
        gradeIsPending = false
        // The rival notices a blunder, and now and then a best move in a game still in the balance.
        if !isOver {
            switch grade {
            case .blunder: rivalSays(.playerBlunder)
            case .best where (before?.winningChances ?? 0) < 0.85 && chance() < 0.4: rivalSays(.playerGreatMove)
            default: break
            }
        }
        guard showVerdicts || grade == .checkmate else { return }
        review = made
        // The end of a game is announced by the board and the summary, not by a verdict.
        if showVerdicts, !isOver { showVerdict(made) }
    }

    private func computerMoveIfNeeded(generation gen: Int) async {
        guard
            let engine, !isOver, !game.isHumanTurn, game.pendingPromotion == nil
        else { return }

        isComputerThinking = true
        let clock = ContinuousClock()
        let started = clock.now
        // How long the person's own move is still in the air.
        let ownLanding = game.lastPlayed.map { landingDelay($0) } ?? 0
        let fen = game.fen
        let current = self.setup
        // The crowd first: the move real players chose here, while the position is a common one.
        var chosen: String?
        var vote: CrowdVote?
        // One of his own kind of moves, when the search's move turns out to be one.
        var way: RivalWay?
        if let acting, acting.fen == fen {
            // The game was out of sight while his hand was out: he goes on with that move.
            chosen = acting.uci
            vote = acting.vote
            way = acting.way
        } else if let book = crowdBook, !bookOver, game.plyCount < Self.crowdBookPlies {
            let source = current.level.crowdSource
            let position = await book.position(fen: fen, source: source)
            guard gen == generation, !Task.isCancelled else { return }
            if let position {
                vote = CrowdBook.vote(from: position, source: source, pick: chance())
            }
            if vote == nil { bookOver = true }
            chosen = vote?.uci
        }
        // The engine can miss an answer (a search it was still finishing, a stop it
        // never acknowledged). Ask again before giving up, with a little more time.
        if chosen == nil {
            // His strength is in the search, and may change with the stage of the game.
            let search = current.level.search(at: fen)
            for attempt in 0..<Self.engineAttempts {
                let time = current.engineThinkTimeMs * (attempt + 1)
                if let style = current.level.style {
                    // The search settles on a move; of the moves it weighed that score close
                    // to it, he plays the one he likes best (`RivalStyle`).
                    let choice = await engine.chooseMove(fen: fen, skill: search.skill, depth: search.depth,
                                                         thinkTimeMs: time, lines: RivalStyle.lines)
                    guard gen == generation, !Task.isCancelled else { return }
                    if let choice {
                        let move = style.choose(pick: choice.move, lines: choice.lines, fen: fen)
                        let reply = choice.lines.first { $0.firstMove == move }?.moves.dropFirst().first
                        way = MoveTraits.of(move: move, reply: reply, fen: fen).flatMap { current.level.way(of: $0) }
                        chosen = move
                    }
                } else {
                    chosen = await engine.chooseMove(fen: fen, skill: search.skill, depth: search.depth,
                                                     thinkTimeMs: time)
                    guard gen == generation, !Task.isCancelled else { return }
                }
                if chosen != nil { break }
                NSLog("Computer move: engine gave no move (attempt %d)", attempt + 1)
            }
        }
        let engineAnswered = chosen != nil

        // A short pause so the reply never feels instant, and never comes while the person's
        // own piece is still in the air: two pieces moving at once read as a glitch, and a
        // recapture would knock over a piece that had not landed. On a stage (the King's hall)
        // the rival's reach is the pause.
        // And it takes a moment to think, as a person across the board would (the engine's
        // own answer comes in a blink).
        let minimum = rivalStage == nil
            ? max(Self.replyPause(afterLanding: ownLanding), thinkingPause(game.plyCount <= 1))
            : Self.shortestReply
        let elapsed = clock.now - started
        if elapsed < minimum {
            try? await Task.sleep(for: minimum - elapsed)
        }
        guard gen == generation, !Task.isCancelled else { return }
        // On a stage (the King's hall) the rival's hand goes out first, and the move lands
        // when it reaches the piece.
        var rookWait: TimeInterval = 0
        if let chosen, let rivalStage {
            acting = (fen, chosen, vote, way)
            rookWait = await rivalStage(chosen)
            guard gen == generation, !Task.isCancelled else { return }
        }
        acting = nil
        isComputerThinking = false

        // The rival plays what its search found: its level is in the search itself (see
        // `Level.skill` and `Level.depth`), never in a random move laid over it.
        // The name of the person's piece it takes, read while that piece still stands.
        let fallen = chosen.flatMap { namedVictim(of: $0) }
        var moved = false
        if let chosen { moved = game.playEngineMove(chosen, rookWait: rookWait) }
        // A move of the rival's own choosing: a fallback's is no part of how he plays.
        let ownMove = moved
        crowdVote = moved && vote?.uci == chosen ? vote : nil
        // The game must never freeze on the computer's turn: with no answer from the
        // engine at all, the rival still plays a sensible move of its own.
        if !moved, let fallback = fallbackMove() { moved = game.playEngineMove(fallback) }
        guard moved, let played = game.lastPlayed else {
            engineFailed = true
            return
        }
        engineFailed = !engineAnswered
        rivalLandsAt = ContinuousClock().now + .seconds(landingDelay(played) + played.rookWait + Self.settleSeconds)
        moveLanded(played, way: ownMove ? way : nil, fallen: ownMove ? fallen : nil)
    }

    /// The least time the rival takes over a reply.
    static let shortestReply = Duration.milliseconds(250)
    /// How long a piece takes to cross the flat board (`PieceGlide`, the flat board's slide).
    static let flatGlideSeconds: TimeInterval = 0.38
    /// A beat after a piece is down before the next thing happens.
    static let settleSeconds: TimeInterval = 0.3

    /// How long the rival waits before replying to a move whose piece touches down `landing`
    /// seconds after it was played: until that piece is down and has settled.
    static func replyPause(afterLanding landing: TimeInterval) -> Duration {
        max(shortestReply, .seconds(max(landing, flatGlideSeconds) + settleSeconds))
    }

    /// The rival's thinking time as the app plays it (Alex's pick, 2026-11-26): about a second,
    /// a little different each time (`roll`, 0..<1), and longer over its first move of a game.
    /// Against the clock it thinks half as long: the time is its own, but the game is a quick one.
    static func naturalPause(firstReply: Bool, timed: Bool, roll: Double) -> Duration {
        let seconds = (firstReply ? 1.4 : 0.8) + 0.5 * roll
        return .seconds(timed ? seconds / 2 : seconds)
    }

    /// How many times the computer asks the engine for its move before playing one of its own.
    static let engineAttempts = 3
    /// How deep into a game the crowd is asked; past this the positions are its own anyway.
    static let crowdBookPlies = 60

    /// A move for the side to move when the engine has nothing: mate if there is one,
    /// otherwise the most valuable safe-looking capture, otherwise any legal move.
    private func fallbackMove() -> String? {
        guard let position = Position(fen: game.fen) else { return nil }
        let value: (Piece.Kind) -> Int = { kind in
            switch kind {
            case .pawn: return 1
            case .knight, .bishop: return 3
            case .rook: return 5
            case .queen: return 9
            case .king: return 0
            }
        }
        var best: (move: String, score: Int)?
        for piece in position.pieces where piece.color == game.sideToMove {
            for target in game.legalMoves(forPieceAt: piece.square) {
                let uci = piece.square.notation + target.notation
                let probe = GameModel(position: position)
                guard probe.playEngineMove(uci) else { continue }
                var score = 0
                if probe.isGameOver, probe.winner == piece.color { score = 1000 }
                if let taken = position.pieces.first(where: { $0.square == target }) { score += value(taken.kind) * 10 - value(piece.kind) }
                if best == nil || score > best!.score { best = (uci, score) }
            }
        }
        if let best, best.score > 0 { return best.move }
        return randomLegalMove()
    }

    /// Any legal move for the side to move, in engine notation; `chance` picks which.
    /// A pawn reaching the last rank becomes a queen (the four-letter form does that).
    private func randomLegalMove() -> String? {
        let moves = game.pieces
            .map(\.piece)
            .filter { $0.color == game.sideToMove }
            .flatMap { piece in game.legalMoves(forPieceAt: piece.square).map { piece.square.notation + $0.notation } }
            .sorted()
        guard !moves.isEmpty else { return nil }
        let index = max(0, min(moves.count - 1, Int(chance() * Double(moves.count))))
        return moves[index]
    }

    private func prepareHints(generation gen: Int) async {
        guard gen == generation, !Task.isCancelled else { return }
        guard let engine, !isOver, game.isHumanTurn, game.pendingPromotion == nil else { return }
        let fen = game.fen
        let lines: [EngineLine]
        if let known = knownLines(for: fen), known.count > 1 {
            lines = known
        } else {
            let allowance = budget()
            lines = await engine.analyze(fen: fen, depth: allowance.lookaheadDepth, lines: 2, maxTimeMs: allowance.lookaheadMs)
            // Only a search that ran its course says anything about the engine; one cut
            // short by an undo or a new game doesn't.
            guard gen == generation, game.fen == fen, !Task.isCancelled else { return }
        }
        engineFailed = lines.isEmpty
        // Nothing found is nothing to keep: a grade for the next move asks the engine itself.
        guard let best = lines.first else { return }
        remember(lines, for: fen)
        setEvaluation(game.sideToMove == .white ? best.evaluation : best.evaluation.flipped, for: fen)
        rivalConsidersResigning(best.evaluation)
        if isOver { return }
        cachedHints = lines.prefix(2).enumerated().compactMap { index, line in
            guard
                let uci = line.firstMove,
                let squares = Notation.squares(of: uci),
                let san = Notation.san(of: uci, fen: fen)
            else { return nil }
            return MoveHint(rank: index, from: squares.from, to: squares.to, san: san, uci: uci, evaluation: line.evaluation)
        }
        refreshHints()
    }

    /// The move's sound as its piece touches down. Check is the bigger news, so it wins over
    /// a capture. The end of a game is heard once it is seen: when the mated king has fallen.
    private func playSound(for move: PlayedMove) {
        guard let sounds else { return }
        let landing = landingDelay(move)
        // The rival's moves are a quiet, soft knock: no clank, no clock (Alex, 2026-11-23).
        let byRival = !game.humanColors.contains(move.color)
        if move.givesCheck, !game.isGameOver {
            sounds.play(.check, after: landing)
        } else if move.isCastle {
            // Two soft tocks, king then rook, whoever castles: the rival's castling is two
            // pieces set down as well.
            if move.rookWait > 0 {
                // His hand goes back for the rook, so each is heard as it comes down.
                sounds.play(.rivalMove, after: landing)
                sounds.play(.rivalMove, after: landing + move.rookWait)
            } else {
                sounds.play(.castle, after: landing)
            }
        } else if byRival {
            sounds.play(move.isCapture ? .rivalCapture : .rivalMove, after: landing)
        } else if move.isCapture {
            sounds.play(.capture, after: landing)
        } else {
            // A timed game is heard with its clock: the piece lands, then the clock is pressed.
            sounds.play(clock == nil ? .move : .clockMove, after: landing)
        }
        if game.isGameOver {
            playEndSound(winner: game.winner, after: endingDelay)
        }
    }
}
