import ChessKit
import SwiftUI

/// Guess the Move: play through a famous game from the winner's side. At every
/// move the player guesses what the grandmaster played. A match scores 10;
/// anything else is checked by Stockfish and scores by how close it came.
@MainActor
@Observable
final class GuessRunner {
    enum Phase: Equatable { case watching, guessing, checking, finished }

    let game: ClassicGame
    let hero: Piece.Color
    private(set) var board: GameModel
    private(set) var phase: Phase = .watching
    private(set) var message: String
    private(set) var tone: DrillRunner.Tone = .coach
    private(set) var arrows: [BoardArrow] = []
    private(set) var points = 0
    private(set) var guesses = 0
    private(set) var exact = 0
    private var index = 0
    private let engine: ChessEngine?
    @ObservationIgnored private var pending: Task<Void, Never>?

    init(game: ClassicGame, engine: ChessEngine?) {
        self.game = game
        self.engine = engine
        hero = game.hero
        let model = GameModel()
        model.humanColors = []
        board = model
        message = "You're \(game.heroName). Guess each of your moves."
        previousBest = Self.best(for: game.id)
    }

    var maxPoints: Int { guesses * 10 }
    var percent: Int { maxPoints == 0 ? 0 : Int((Double(points) / Double(maxPoints) * 100).rounded()) }
    /// The hero's moves still to guess. The other side's moves play by themselves.
    var movesLeft: Int {
        let first = hero == .white ? 0 : 1
        return (index..<max(index, game.moves.count)).filter { $0 % 2 == first }.count
    }
    /// The best score kept from earlier tries at this game, before this one.
    let previousBest: Int?

    // MARK: Best scores

    private static let bestKey = "guess.best"

    /// The best score, in percent, the player has had at a game.
    static func best(for gameID: String, defaults: UserDefaults = .standard) -> Int? {
        (defaults.dictionary(forKey: bestKey) as? [String: Int])?[gameID]
    }

    static func saveBest(_ percent: Int, for gameID: String, defaults: UserDefaults = .standard) {
        var all = defaults.dictionary(forKey: bestKey) as? [String: Int] ?? [:]
        guard percent > all[gameID] ?? -1 else { return }
        all[gameID] = percent
        defaults.set(all, forKey: bestKey)
    }

    func start() {
        advance()
    }

    func cancel() { pending?.cancel() }

    func tap(_ square: Square) {
        guard phase == .guessing else { return }
        let before = board.moveCount
        board.tap(square)
        // A pawn on the last rank waits for the player to choose its piece on the board.
        if board.pendingPromotion != nil { return }
        if board.moveCount != before, let played = board.lastPlayed {
            judge(played)
        }
    }

    /// Finishes a promotion with the piece the player chose, and judges the guess.
    func promote(to kind: Piece.Kind) {
        guard phase == .guessing, board.pendingPromotion != nil else { return }
        let before = board.moveCount
        board.promote(to: kind)
        if board.moveCount != before, let played = board.lastPlayed { judge(played) }
    }

    /// The opponent's moves play by themselves; then it's the player's turn.
    private func advance() {
        pending?.cancel()
        pending = Task { [weak self] in
            guard let self else { return }
            while self.index < self.game.moves.count, self.board.sideToMove != self.hero {
                try? await Task.sleep(for: .milliseconds(550))
                guard !Task.isCancelled else { return }
                guard self.board.playEngineMove(self.game.moves[self.index]) else {
                    self.finish()
                    return
                }
                MoveSound.play(in: self.board)
                self.index += 1
            }
            if self.index >= self.game.moves.count {
                self.finish()
            } else {
                self.phase = .guessing
                self.board.humanColors = [self.hero]
            }
        }
    }

    private func judge(_ played: PlayedMove) {
        MoveSound.play(played, in: board)
        board.humanColors = []
        let gm = game.moves[index]
        guesses += 1
        if played.uci == gm {
            points += 10
            exact += 1
            tone = .success
            message = "\(played.san)! That's exactly what \(game.heroName) played. +10"
            arrows = []
            index += 1
            advance()
            return
        }
        phase = .checking
        tone = .coach
        message = "\(played.san)? Let's see what Stockfish thinks…"
        let fen = played.fenBefore
        let mine = played.uci
        pending = Task { [weak self] in
            guard let self else { return }
            let checked = await self.score(mine, against: gm, fen: fen)
            guard !Task.isCancelled else { return }
            self.board.undo()
            let gmSAN = Notation.san(of: gm, fen: fen) ?? gm
            if let score = checked {
                self.points += score
                switch score {
                case 8...: self.tone = .success; self.message = "Just as strong as the grandmaster's \(gmSAN). +\(score)"
                case 4...: self.tone = .hint; self.message = "Decent. \(self.game.heroName) played \(gmSAN). +\(score)"
                case 1...: self.tone = .hint; self.message = "Playable, but \(gmSAN) was much stronger. +\(score)"
                default: self.tone = .wrong; self.message = "That one hurts. The grandmaster played \(gmSAN)."
                }
            } else {
                // Unchecked guesses don't count either way.
                self.guesses -= 1
                self.tone = .coach
                self.message = "I couldn't check that one, so it doesn't count. \(self.game.heroName) played \(gmSAN)."
            }
            if let squares = Notation.squares(of: gm) {
                self.arrows = [BoardArrow(from: squares.from.notation, to: squares.to.notation, color: .green, dashed: nil)]
            }
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            guard self.board.playEngineMove(gm) else {
                self.finish()
                return
            }
            MoveSound.play(in: self.board)
            self.index += 1
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self.arrows = []
            self.advance()
        }
    }

    /// 0 to 9 by how much winning chance the guess gives up compared with the grandmaster's
    /// move. Nil when the engine couldn't check it.
    private func score(_ mine: String, against gm: String, fen: String) async -> Int? {
        guard let engine, let position = Position(fen: fen) else { return nil }
        guard let m = await winningChances(after: mine, from: position, engine: engine),
              !Task.isCancelled,
              let g = await winningChances(after: gm, from: position, engine: engine),
              !Task.isCancelled else { return nil }
        let loss = g - m
        switch loss {
        case ..<0.03: return 9
        case ..<0.08: return 6
        case ..<0.15: return 4
        case ..<0.3: return 2
        default: return 0
        }
    }

    private func winningChances(after uci: String, from position: Position, engine: ChessEngine) async -> Double? {
        let probe = GameModel(position: position)
        guard probe.playEngineMove(uci) else { return nil }
        switch probe.state {
        case .checkmate:
            return 1.0
        case .draw:
            return 0.0
        default:
            let lines = await engine.analyze(fen: probe.fen, depth: 14, lines: 1, maxTimeMs: 700)
            return lines.first?.evaluation.flipped.winningChances
        }
    }

    private func finish() {
        phase = .finished
        board.humanColors = []
        tone = .success
        message = "Game over: \(game.result). You found \(exact) of \(guesses) moves exactly."
        if guesses > 0 {
            Self.saveBest(percent, for: game.id)
        }
    }
}

struct GuessTheMoveView: View {
    let game: ClassicGame
    let theme: BoardTheme
    @State private var runner: GuessRunner?
    @Environment(TrainingStore.self) private var training: TrainingStore?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GeometryReader { geo in
            let side = max(200, min(geo.size.width - TrainingBoardView.sideRoom, geo.size.height * 0.58))
            VStack(spacing: 12) {
                RoomHeader(title: game.title, subtitle: game.playedAt) { dismiss() }
                // Scrolls only when it must, so "Play again" and "Done" are never cut off on a
                // small phone or with larger text.
                ScrollView {
                    VStack(spacing: 12) {
                        if let runner {
                            HStack {
                                Label(runner.guesses == 0 ? "No guesses yet" : "\(runner.points) / \(runner.maxPoints)",
                                      systemImage: "star.fill")
                                Spacer()
                                if runner.guesses > 0 {
                                    Text("\(runner.percent)%")
                                    Spacer()
                                }
                                Text(runner.movesLeft == 1 ? "1 move left" : "\(runner.movesLeft) moves left")
                                    .foregroundStyle(.quiet)
                            }
                            .font(.app(.subheadline, weight: .semibold).monospacedDigit())
                            .padding(.horizontal, 20)
                            TrainerBoard(game: runner.board, theme: theme, side: side, flipped: runner.hero == .black,
                                         arrows: runner.arrows,
                                         onTap: runner.phase == .guessing ? { (square: Square) in runner.tap(square) } : nil,
                                         onPromote: { kind in runner.promote(to: kind) })
                            RoomMessage(text: runner.message, tone: runner.tone, theme: theme)
                                .padding(.horizontal, 16)
                            if runner.phase == .finished {
                                VStack(spacing: 6) {
                                    Text("You scored \(runner.percent)%")
                                        .font(.app(.title3, weight: .bold).monospacedDigit())
                                        .foregroundStyle(theme.trainingAccent)
                                        .multilineTextAlignment(.center)
                                    if let best = runner.previousBest {
                                        Text(runner.percent > best ? "A new best. Your last best was \(best)%." : "Your best here is \(best)%.")
                                            .font(.app(.subheadline, weight: .medium))
                                            .foregroundStyle(.quiet)
                                    }
                                    Text(game.blurb)
                                        .font(.app(.footnote))
                                        .foregroundStyle(.quiet)
                                        .multilineTextAlignment(.center)
                                }
                                .padding(.horizontal, 24)
                                HStack(spacing: 10) {
                                    Button {
                                        restart()
                                    } label: {
                                        Label("Play again", systemImage: "arrow.counterclockwise")
                                    }
                                    .buttonStyle(TrainingButtonStyle(theme: theme, prominent: false))
                                    Button("Done") { dismiss() }
                                        .buttonStyle(TrainingButtonStyle(theme: theme))
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                    .padding(.bottom, 12)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .frame(width: geo.size.width)
        }
        .background { TrainingBackdrop(theme: theme) }
        .screenScheme(theme)
        .animation(.snappy, value: runner?.phase)
        .onAppear {
            guard runner == nil else { return }
            restart()
        }
        .onChange(of: runner?.phase) { _, phase in
            // A finished game counts as a day's training.
            if phase == .finished, let runner, runner.guesses > 0 {
                training?.recordPractice(xp: max(10, runner.percent / 3))
            }
        }
        .onDisappear { runner?.cancel() }
    }

    private func restart() {
        runner?.cancel()
        let made = GuessRunner(game: game, engine: StockfishEngine.shared)
        runner = made
        made.start()
    }
}

// MARK: Shared pieces of the room

/// A close button, a title and a line under it.
struct RoomHeader: View {
    let title: String
    var subtitle: String?
    let close: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 36, height: 36)
                    .glassPane(Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.display(.headline, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let subtitle {
                    Text(subtitle)
                        .font(.app(.caption))
                        .foregroundStyle(.quiet)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

/// Coach Leo's line under the board.
struct RoomMessage: View {
    let text: String
    let tone: DrillRunner.Tone
    let theme: BoardTheme

    var body: some View {
        let tint = tone == .coach ? nil : theme.trainingTone(tone)
        HStack(alignment: .top, spacing: 12) {
            CoachAvatar(theme: theme, size: 36, tint: tint)
            Text(text)
                .font(.app(.subheadline, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
                // As tall as the portrait at least: one line sits level with its middle, and a
                // longer one starts at its top.
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .id(text)
                .transition(.opacity)
        }
        .padding(14)
        .trainingCard(theme, tint: tint, cornerRadius: 18)
        .animation(.easeInOut(duration: 0.2), value: text)
        .accessibilityElement(children: .combine)
        .onChange(of: text, initial: true) { _, line in Spoken.next(line) }
    }
}
