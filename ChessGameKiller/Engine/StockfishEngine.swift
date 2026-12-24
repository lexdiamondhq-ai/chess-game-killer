import ChessKit
import ChessKitEngine
import Foundation

/// What the game needs from a chess engine. A protocol so tests can use a fake.
protocol ChessEngine: AnyObject, Sendable {
    /// The best `lines` continuations from `fen`, best first. The search stops at
    /// `depth` or after `maxTimeMs`, whichever comes first; nil means no time cap.
    func analyze(fen: String, depth: Int, lines: Int, maxTimeMs: Int?) async -> [EngineLine]
    /// The same, telling `progress` the lines found so far each time the search reaches a new
    /// depth, so they can show at once and firm up as it looks deeper.
    func analyze(fen: String, depth: Int, lines: Int, maxTimeMs: Int?,
                 progress: @escaping @Sendable ([EngineLine], Int) -> Void) async -> [EngineLine]
    /// A move to play from `fen` at the given strength: Stockfish's skill level (0 = weakest,
    /// 20 = full strength), how deep to look (nil: as deep as the time allows) and the most
    /// time to take.
    func chooseMove(fen: String, skill: Int, depth: Int?, thinkTimeMs: Int) async -> String?
    /// The same move, with what the search weighed on its way to it: up to `lines` of its lines,
    /// best first. With its skill under 20 Stockfish weighs four moves anyway, so asking to see
    /// them changes nothing about the move it settles on (a rival's style chooses among them,
    /// see `RivalStyle`).
    func chooseMove(fen: String, skill: Int, depth: Int?, thinkTimeMs: Int, lines: Int) async -> EngineChoice?
    /// An analysis nobody is waiting on, like grading a finished game behind the scenes. It
    /// never stops another search or stands in its way: it waits until the engine is free, and
    /// answers nil if it had to give way to someone who asked for the engine while it ran.
    func analyzeQuietly(fen: String, depth: Int, lines: Int, maxTimeMs: Int) async -> [EngineLine]?
}

/// The move a search settled on, and the lines it weighed, best first.
struct EngineChoice: Equatable, Sendable {
    let move: String
    var lines: [EngineLine] = []
}

extension ChessEngine {
    /// Engines that keep their lines to themselves just name the move.
    func chooseMove(fen: String, skill: Int, depth: Int?, thinkTimeMs: Int, lines: Int) async -> EngineChoice? {
        guard let move = await chooseMove(fen: fen, skill: skill, depth: depth, thinkTimeMs: thinkTimeMs) else { return nil }
        return EngineChoice(move: move)
    }

    /// Engines with nobody else to give way to just answer.
    func analyzeQuietly(fen: String, depth: Int, lines: Int, maxTimeMs: Int) async -> [EngineLine]? {
        await analyze(fen: fen, depth: depth, lines: lines, maxTimeMs: maxTimeMs)
    }

    /// Engines that can't report midway just answer at the end.
    func analyze(fen: String, depth: Int, lines: Int, maxTimeMs: Int?,
                 progress: @escaping @Sendable ([EngineLine], Int) -> Void) async -> [EngineLine] {
        await analyze(fen: fen, depth: depth, lines: lines, maxTimeMs: maxTimeMs)
    }

    /// An analysis with no time cap: it runs until `depth`.
    func analyze(fen: String, depth: Int, lines: Int) async -> [EngineLine] {
        await analyze(fen: fen, depth: depth, lines: lines, maxTimeMs: nil)
    }
}

/// Stockfish 17 running on the device, through ChessKitEngine.
///
/// One engine is shared by the whole app. Searches run one at a time; a new
/// search waits for (and stops) the one before it.
actor StockfishEngine: ChessEngine {
    static let shared = StockfishEngine()

    private let engine = Engine(type: .stockfish)
    private var startTask: Task<Bool, Never>?
    /// Whether Stockfish was asked to start. It starts once a session: a second start would
    /// run a second engine on the same pipes.
    private var launched = false
    /// Reading the engine's replies and setting it up, once it runs.
    private var attachTask: Task<Bool, Never>?
    /// The first start stopped waiting before Stockfish reported in.
    private var startGaveUp = false
    private var readyCount = 0
    private var listener: Task<Void, Never>?
    private var setupListener: Task<Void, Never>?
    private var pending: PendingSearch?
    private var nextSearchID = 0
    /// Counts requests for the engine, so a waiting one can tell a newer one came.
    private var latestRequest = 0
    /// "go"s sent whose "bestmove" hasn't come yet. A search given up on can still get its
    /// "bestmove" later, so no new "go" is sent until it has (or is surely lost): a late
    /// answer can then never end the next search, where in the same position it would be legal.
    private var unansweredGos = 0
    /// How long to wait for a given-up search's "bestmove" before counting it lost.
    static let lostAnswer = Duration.seconds(2)
    /// Searches somebody is waiting on, from the moment they ask until they are answered.
    /// A quiet search starts only when there are none.
    private var asking = 0
    /// When somebody last asked for the engine, or was last answered.
    private var lastAsked: ContinuousClock.Instant?
    /// How long the engine must have been left alone before a quiet search starts, so quiet
    /// work keeps out of a game being played.
    static let usualCalm = Duration.seconds(6)
    private var calm = StockfishEngine.usualCalm
    /// Quiet searches that got as far as the engine, for tests.
    private(set) var quietSearches = 0
    /// The search threads wanted now, and the number the engine was last told. On a hot phone
    /// or in Low Power Mode one thread searches; see `PowerPolicy`.
    private var threadsWanted = StockfishEngine.searchThreads
    private var threadsApplied = 0
    private var powerObservers: [NSObjectProtocol] = []

    /// Sets the threads from the phone's state (one when it should hold back, else
    /// `searchThreads`) and keeps them set as heat and Low Power Mode come and go.
    private func watchPower() {
        readPower()
        guard powerObservers.isEmpty else { return }
        // Both notifications arrive on any thread.
        for name in [ProcessInfo.thermalStateDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange] {
            powerObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                Task { await self?.readPower() }
            })
        }
    }

    private func readPower() {
        setThreads(PowerPolicy.systemConstrained() ? 1 : Self.searchThreads)
    }

    /// How many threads the next search runs on. The engine is told before that search starts.
    func setThreads(_ count: Int) {
        threadsWanted = max(1, count)
    }

    /// The threads the engine is set to now, for tests.
    var threads: Int { threadsWanted }

    /// How long quiet searches wait after anyone else used the engine. Tests shorten it.
    func setCalm(_ calm: Duration) {
        self.calm = calm
    }

    private var isCalm: Bool {
        lastAsked.map { ContinuousClock.now - $0 >= calm } ?? true
    }

    private struct PendingSearch {
        let id: Int
        /// Engine output is checked against this, so late output from an
        /// earlier search can never leak into this one.
        let position: Position
        var lines: [Int: (depth: Int, line: EngineLine)] = [:]
        /// Whether the engine has been told to start, and told to stop.
        var goSent = false
        /// Whether its "go" is on its way. A shallow search can answer before the send of
        /// its "go" returns, so its "bestmove" is checked against this, not `goSent`.
        var goIssued = false
        var stopSent = false
        var stoppedAt: ContinuousClock.Instant?
        /// Stopped to make way for a newer request, so its lines aren't as deep as it was asked for.
        var cutShort = false
        let continuation: AsyncStream<SearchResult>.Continuation
        /// Told the lines so far as the search deepens, if anyone is listening.
        var progress: (@Sendable ([EngineLine], Int) -> Void)?
        /// How many lines it reports, and the depth last reported.
        var wanted = 1
        var reported = 0
    }

    private struct SearchResult: Sendable {
        var bestMove: String?
        var lines: [EngineLine]
        /// The search was stopped for a newer request (or never got to start).
        var cutShort = false
    }

    // MARK: ChessEngine

    func analyze(fen: String, depth: Int, lines: Int, maxTimeMs: Int?) async -> [EngineLine] {
        await self.lines(fen: fen, depth: depth, count: lines, maxTimeMs: maxTimeMs, progress: nil)
    }

    func analyze(fen: String, depth: Int, lines: Int, maxTimeMs: Int?,
                 progress: @escaping @Sendable ([EngineLine], Int) -> Void) async -> [EngineLine] {
        await self.lines(fen: fen, depth: depth, count: lines, maxTimeMs: maxTimeMs, progress: progress)
    }

    private func lines(fen: String, depth: Int, count lines: Int, maxTimeMs: Int?,
                       progress: (@Sendable ([EngineLine], Int) -> Void)?) async -> [EngineLine] {
        let result = await search(
            fen: fen,
            options: [("Skill Level", "20"), ("MultiPV", "\(max(1, lines))")],
            go: .go(depth: depth, movetime: maxTimeMs),
            timeout: maxTimeMs.map { .milliseconds($0 + 600) } ?? .seconds(20),
            progress: progress.map { report in
                { @Sendable found, depth in report(Array(found.prefix(lines)), depth) }
            },
            wanted: max(1, lines)
        )
        return Array(result.lines.prefix(lines))
    }

    func analyzeQuietly(fen: String, depth: Int, lines: Int, maxTimeMs: Int) async -> [EngineLine]? {
        let result = await search(
            fen: fen,
            options: [("Skill Level", "20"), ("MultiPV", "\(max(1, lines))")],
            go: .go(depth: depth, movetime: maxTimeMs),
            timeout: .milliseconds(maxTimeMs + 600),
            wanted: max(1, lines),
            quiet: true
        )
        return result.cutShort ? nil : Array(result.lines.prefix(lines))
    }

    /// Starts Stockfish and loads its networks ahead of the first search, so the
    /// first computer move of the session doesn't pay for it.
    func warmUp() async {
        _ = await startIfNeeded()
    }

    func chooseMove(fen: String, skill: Int, depth: Int?, thinkTimeMs: Int) async -> String? {
        // A depth cap ends the search long before its time: the weaker rivals look a few
        // moves ahead and no further, whatever the phone could manage.
        let go: EngineCommand = depth.map { .go(depth: $0, movetime: thinkTimeMs) } ?? .go(movetime: thinkTimeMs)
        let result = await search(
            fen: fen,
            options: Self.moveOptions(skill: skill, lines: 1),
            go: go,
            // Room for a search the engine is still winding down before this one runs.
            timeout: .milliseconds(thinkTimeMs + 1500)
        )
        return result.bestMove
    }

    func chooseMove(fen: String, skill: Int, depth: Int?, thinkTimeMs: Int, lines: Int) async -> EngineChoice? {
        let go: EngineCommand = depth.map { .go(depth: $0, movetime: thinkTimeMs) } ?? .go(movetime: thinkTimeMs)
        let result = await search(
            fen: fen,
            options: Self.moveOptions(skill: skill, lines: max(1, lines)),
            go: go,
            timeout: .milliseconds(thinkTimeMs + 1500),
            wanted: max(1, lines)
        )
        guard let move = result.bestMove else { return nil }
        return EngineChoice(move: move, lines: result.lines)
    }

    /// How the engine is set for a rival's move. Everyone shares one Stockfish, and what it learned
    /// while the coach looked at this very position would let a rival who sees five half moves play
    /// what the coach found at fourteen. So a rival below full strength starts from an empty memory
    /// (Alex, 2026-12-24). At skill 20, the Ashen King and the endgame drills, it keeps everything.
    static func moveOptions(skill: Int, lines: Int) -> [(name: String, value: String?)] {
        let level = max(0, min(20, skill))
        var settings: [(name: String, value: String?)] = [("Skill Level", "\(level)"), ("MultiPV", "\(lines)")]
        if level < 20 { settings.append((name: "Clear Hash", value: nil)) }
        return settings
    }

    // MARK: Searching

    private func search(
        fen: String,
        options: [(name: String, value: String?)],
        go: EngineCommand,
        timeout: Duration,
        progress: (@Sendable ([EngineLine], Int) -> Void)? = nil,
        wanted: Int = 1,
        quiet: Bool = false
    ) async -> SearchResult {
        // Every search goes through here, so a right without its rook can never reach Stockfish.
        let fen = CastlingRights.cleaned(fen)
        guard let position = Position(fen: fen), await startIfNeeded() else {
            return SearchResult(bestMove: nil, lines: [])
        }

        // A caller whose task was cancelled no longer wants an answer, and must
        // not stop a search someone else is waiting for.
        if Task.isCancelled { return SearchResult(bestMove: nil, lines: [], cutShort: quiet) }

        if quiet {
            // Nobody is waiting on a quiet search, so it never stops another one or stands in
            // its way: it starts only once the engine is free, nobody is asking for it, and it
            // has been left alone for a while. Nothing awaits between this check and the search
            // taking the engine below, so nobody can slip in between.
            var owedSince: ContinuousClock.Instant?
            while pending != nil || unansweredGos > 0 || asking > 0 || !isCalm {
                if Task.isCancelled { return SearchResult(bestMove: nil, lines: [], cutShort: true) }
                // An answer still owed long after its search was given up on is lost. The next
                // search somebody asks for would count it lost too; with nobody asking, quiet
                // work must not wait on it for ever.
                if pending == nil, asking == 0, unansweredGos > 0 {
                    let since = owedSince ?? .now
                    owedSince = since
                    if ContinuousClock.now - since > Self.lostAnswer {
                        Self.trace?("an ended search never answered; quiet work carries on")
                        unansweredGos = 0
                    }
                } else {
                    owedSince = nil
                }
                let pause: Duration
                if pending == nil, asking == 0, unansweredGos == 0, let lastAsked {
                    let elapsed = ContinuousClock.now - lastAsked
                    pause = elapsed < calm ? min(calm - elapsed, .milliseconds(250)) : .milliseconds(50)
                } else {
                    pause = .milliseconds(250)
                }
                try? await Task.sleep(for: pause)
            }
        } else {
            asking += 1
            lastAsked = .now
        }
        defer {
            if !quiet {
                asking -= 1
                lastAsked = .now
            }
        }

        // One search at a time, and the newest request goes next: stop the current
        // search and wait for it to report. A request that is still waiting when a
        // newer one arrives gives up, so the computer's move never queues behind
        // searches nobody is waiting for any more.
        latestRequest += 1
        let ticket = latestRequest
        while pending != nil {
            if Task.isCancelled || latestRequest != ticket {
                return SearchResult(bestMove: nil, lines: [], cutShort: true)
            }
            // Stop the search in progress, but only once its "go" is out: a stop sent
            // while it is still being set up reaches an idle engine and is lost, and
            // the search then runs its full time.
            if let current = pending, current.goSent, !current.stopSent {
                pending?.stopSent = true
                pending?.stoppedAt = .now
                pending?.cutShort = true
                Self.trace?("stop search \(current.id) for request \(ticket)")
                await engine.send(command: .stop)
                continue
            }
            // Should a stop's "bestmove" still never arrive, don't wait for it: past a
            // short grace the old search ends with what it found.
            if let current = pending, let stoppedAt = current.stoppedAt,
               ContinuousClock.now - stoppedAt > Self.stopGrace {
                Self.trace?("no answer to stop: ending search \(current.id)")
                finish(searchID: current.id, bestMove: nil)
                continue
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
        // The engine may still owe the answer to a search that was given up on.
        let waitStart = ContinuousClock.now
        while unansweredGos > 0 {
            if Task.isCancelled || latestRequest != ticket {
                return SearchResult(bestMove: nil, lines: [], cutShort: true)
            }
            if ContinuousClock.now - waitStart > Self.lostAnswer {
                Self.trace?("an ended search never answered; carrying on")
                unansweredGos = 0
                break
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
        if Task.isCancelled || latestRequest != ticket {
            return SearchResult(bestMove: nil, lines: [], cutShort: true)
        }

        let (stream, continuation) = AsyncStream<SearchResult>.makeStream()
        let id = nextSearchID
        nextSearchID += 1
        pending = PendingSearch(id: id, position: position, continuation: continuation)
        pending?.progress = progress
        pending?.wanted = wanted
        Self.trace?("start search \(id) for request \(ticket)")

        for (name, value) in options {
            if Task.isCancelled {
                pending?.cutShort = true
                finish(searchID: id, bestMove: nil)
                return SearchResult(bestMove: nil, lines: [], cutShort: true)
            }
            await engine.send(command: .setoption(id: name, value: value))
        }
        if threadsApplied != threadsWanted {
            if Task.isCancelled {
                pending?.cutShort = true
                finish(searchID: id, bestMove: nil)
                return SearchResult(bestMove: nil, lines: [], cutShort: true)
            }
            threadsApplied = threadsWanted
            await engine.send(command: .setoption(id: "Threads", value: "\(threadsWanted)"))
        }
        if Task.isCancelled {
            pending?.cutShort = true
            finish(searchID: id, bestMove: nil)
            return SearchResult(bestMove: nil, lines: [], cutShort: true)
        }
        await engine.send(command: .position(.fen(fen)))
        if Task.isCancelled {
            pending?.cutShort = true
            finish(searchID: id, bestMove: nil)
            return SearchResult(bestMove: nil, lines: [], cutShort: true)
        }
        // Counted before it is sent, so its answer can never find the count at zero.
        unansweredGos += 1
        if quiet { quietSearches += 1 }
        pending?.goIssued = true
        await engine.send(command: go)
        if pending?.id == id {
            pending?.goSent = true
            if Task.isCancelled || pending?.cutShort == true {
                await cancelSearch(searchID: id)
            }
        }

        // Safety net in case the engine never answers: ask it to stop, so its
        // bestmove still lands on this search rather than on the next one, and
        // give up on it a little after that.
        let safety = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled else { return }
            let stopped = await self?.stopIfPending(searchID: id) ?? false
            guard stopped else { return }
            try? await Task.sleep(for: Self.stopGrace)
            guard !Task.isCancelled else { return }
            await self?.finish(searchID: id, bestMove: nil)
        }
        defer { safety.cancel() }

        return await withTaskCancellationHandler {
            for await result in stream {
                return result
            }
            return SearchResult(bestMove: nil, lines: [], cutShort: true)
        } onCancel: {
            Task { await self.cancelSearch(searchID: id) }
        }
    }

    /// How long a stopped search gets to report before it is ended without its "bestmove".
    static let stopGrace = Duration.milliseconds(250)

    /// Tests set this to follow the engine's searches.
    nonisolated(unsafe) static var trace: ((String) -> Void)?

    /// Two search threads where the device has cores to spare; one otherwise.
    static var searchThreads: Int {
        ProcessInfo.processInfo.activeProcessorCount >= 4 ? 2 : 1
    }

    /// Stockfish's neural network files, copied into the app by scripts/fetch_nnue.sh.
    static let networkFiles = ["nn-1111cefa1111", "nn-37f18f62d772"]

    /// Whether the network files are in the app. Without them Stockfish would quit.
    static var hasNetworks: Bool {
        networkFiles.allSatisfy { Bundle.main.url(forResource: $0, withExtension: "nnue") != nil }
    }

    /// Starts the engine once. Searches that arrive meanwhile wait for the same start.
    private func startIfNeeded() async -> Bool {
        let task: Task<Bool, Never>
        if let startTask {
            task = startTask
        } else {
            task = Task { await self.startEngine() }
            startTask = task
        }
        if await task.value { return true }
        // That start gave up waiting for Stockfish to report in, but it can still come up:
        // until it runs, its replies are read on the main thread (by ChessKitEngine), which a
        // busy app (or a test run) can hold up for a while. Look again, so a slow start never
        // leaves it out for the session.
        return await attachWhenRunning(within: Self.lateStartWait)
    }

    /// How long a search waits for an engine that was slow to start, before going without.
    static let lateStartWait = Duration.seconds(2)

    private func startEngine() async -> Bool {
        guard Self.hasNetworks else { return false }

        launched = true
        watchPower()
        await engine.start()
        if await attachWhenRunning(within: .seconds(15)) { return true }
        startGaveUp = true
        NSLog("Stockfish: not running 15 s after starting; each search will look again")
        return false
    }

    /// Waits up to `limit` for Stockfish to run, then starts reading its replies and sets it
    /// up, the first time only. Says whether it is ready for searches. It never starts the
    /// engine itself.
    private func attachWhenRunning(within limit: Duration) async -> Bool {
        guard launched else { return false }
        if let attachTask { return await attachTask.value }
        let waitStart = ContinuousClock.now
        while !(await engine.isRunning) {
            if ContinuousClock.now - waitStart > limit { return false }
            try? await Task.sleep(for: .milliseconds(50))
        }
        // Another search may have attached it while this one waited.
        if let attachTask { return await attachTask.value }
        guard let libraryResponses = await engine.responseStream else { return false }
        if let attachTask { return await attachTask.value }
        if startGaveUp { NSLog("Stockfish: running after a slow start") }
        // Read the replies ourselves from here on (see EngineOutput): ChessKitEngine's reading
        // drops a reply now and then, most often the "bestmove" that answers a stop. Nothing
        // awaits between the check above and this, so it happens once.
        let ownResponses = EngineOutput.takeOver()
        if ownResponses == nil { NSLog("Stockfish: couldn't take over its output; reading it through ChessKitEngine") }
        let responses = ownResponses ?? libraryResponses
        let task = Task { await self.attach(to: responses, setup: ownResponses == nil ? nil : libraryResponses) }
        attachTask = task
        return await task.value
    }

    /// Reads `responses` from now on. `setup` is ChessKitEngine's own stream when they are
    /// read by our reader instead: it still brings the "readyok" that ends its setup.
    private func attach(to responses: AsyncStream<EngineResponse>, setup: AsyncStream<EngineResponse>?) async -> Bool {
        listener = Task { [weak self] in
            for await response in responses {
                await self?.handle(response)
            }
        }
        if let setup {
            setupListener = Task { [weak self] in
                for await response in setup {
                    if case .readyok = response { await self?.countReady() }
                }
            }
        }

        // The engine passes on its own "readyok" once its setup (which points
        // Stockfish at the network files and sets its threads) is done, so ours
        // are set after it.
        var attempts = 0
        while readyCount == 0, attempts < 50 {
            attempts += 1
            try? await Task.sleep(for: .milliseconds(20))
        }

        // Then ask again: this "readyok" comes once the networks are loaded.
        let seen = readyCount
        await engine.send(command: .setoption(id: "Hash", value: "64"))
        threadsApplied = threadsWanted
        await engine.send(command: .setoption(id: "Threads", value: "\(threadsWanted)"))
        await engine.send(command: .isready)
        attempts = 0
        while readyCount == seen, attempts < 400 {
            attempts += 1
            try? await Task.sleep(for: .milliseconds(20))
        }
        if readyCount == seen {
            // Slow to load its networks, but running: searches queue up behind the
            // load, so the engine is still usable. Giving up here would leave it
            // unavailable for the rest of the session.
            NSLog("Stockfish: no readyok after loading networks; carrying on")
        }
        return await engine.isRunning
    }

    private func countReady() {
        readyCount += 1
    }

    private func handle(_ response: EngineResponse) {
        if case .readyok = response {
            readyCount += 1
            return
        }
        if case .bestmove = response {
            unansweredGos = max(0, unansweredGos - 1)
            // An answer for a search already ended: no search has sent its "go" since, so drop
            // it. Not `goSent`: that is set once the send returns, and a shallow search (the
            // weaker rivals look 5 moves ahead) can answer while it is still returning. Its
            // answer was dropped, and the move came only when the safety net ended the search.
            guard pending?.goIssued == true else {
                Self.trace?("late bestmove from an ended search")
                return
            }
        }
        guard var search = pending else { return }

        switch response {
        case .info(let info):
            guard
                let moves = info.pv, let first = moves.first,
                let depth = info.depth,
                let score = info.score,
                score.lowerbound != true, score.upperbound != true,
                isLegal(first, in: search.position)
            else { return }

            let evaluation: Evaluation
            if let mate = score.mate {
                evaluation = .mate(mate)
            } else if let cp = score.cp {
                evaluation = .centipawns(Int(cp))
            } else {
                return
            }

            let index = info.multipv ?? 1
            if let existing = search.lines[index], existing.depth > depth { return }
            search.lines[index] = (depth, EngineLine(moves: moves, evaluation: evaluation))
            // Every line it was asked for has reached a new depth: say what it has so far.
            if let progress = search.progress {
                // A position with fewer moves than lines asked for never fills them all, so
                // the lines found so far count, as long as the best is among them.
                let depths = (1...search.wanted).compactMap { search.lines[$0]?.depth }
                let reached = search.lines[1] == nil ? 0 : depths.min() ?? 0
                if reached > search.reported {
                    search.reported = reached
                    progress(Self.distinct(search.lines), reached)
                }
            }
            pending = search

        case .bestmove(let move, _):
            guard unansweredGos == 0 else {
                Self.trace?("stale bestmove while \(unansweredGos) still owed")
                return
            }
            if move == "(none)" {
                finish(searchID: search.id, bestMove: nil)
            } else if isLegal(move, in: search.position) {
                finish(searchID: search.id, bestMove: move)
            } else {
                finish(searchID: search.id, bestMove: nil)
            }

        default:
            break
        }
    }

    /// Stops a search whose caller cancelled its task and unblocks it at once.
    private func cancelSearch(searchID: Int) async {
        guard let search = pending, search.id == searchID else { return }
        pending?.cutShort = true
        if search.goSent, !search.stopSent {
            pending?.stopSent = true
            pending?.stoppedAt = .now
            Self.trace?("cancel search \(searchID)")
            await engine.send(command: .stop)
            finish(searchID: searchID, bestMove: nil)
        } else if !search.goIssued {
            finish(searchID: searchID, bestMove: nil)
        }
    }

    /// Tells the engine to stop if `searchID` is still the search in progress,
    /// and says whether it was.
    private func stopIfPending(searchID: Int) async -> Bool {
        guard let search = pending, search.id == searchID else { return false }
        pending?.stopSent = true
        pending?.stoppedAt = .now
        Self.trace?("safety net: stop search \(searchID)")
        await engine.send(command: .stop)
        return true
    }

    private func finish(searchID: Int, bestMove: String?) {
        guard let search = pending, search.id == searchID else { return }
        Self.trace?("finish search \(searchID): \(bestMove ?? "no move")")
        let lines = Self.distinct(search.lines)
        search.continuation.yield(SearchResult(bestMove: bestMove ?? lines.first?.firstMove, lines: lines,
                                               cutShort: search.cutShort))
        search.continuation.finish()
        pending = nil
    }

    /// The lines best first. Each line is kept at its own deepest report, so a line left a depth
    /// behind can still name the move an earlier line has since taken: keep the first only.
    private static func distinct(_ lines: [Int: (depth: Int, line: EngineLine)]) -> [EngineLine] {
        var seen = Set<String>()
        return lines.sorted { $0.key < $1.key }.map { $0.value.line }
            .filter { line in line.firstMove.map { seen.insert($0).inserted } ?? true }
    }

    /// Whether `move` is legal in `position` for the side to move. ChessKit's parser
    /// checks the move itself but not whose turn it is.
    private func isLegal(_ move: String, in position: Position) -> Bool {
        guard let parsed = EngineLANParser.parse(move: move, for: position.sideToMove, in: position) else { return false }
        return parsed.piece.color == position.sideToMove
    }
}
