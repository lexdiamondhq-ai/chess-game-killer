import ChessKit
import SwiftUI

/// Puzzles from real games, from the Lichess database. Rated: endless puzzles
/// at the player's level in any theme, with a puzzle rating. Rush: three
/// minutes, puzzles that keep getting harder, three mistakes and you're out.
struct PuzzlesView: View {
    let theme: BoardTheme
    @Environment(PuzzleStore.self) private var store
    @Environment(TrainingStore.self) private var training
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    enum Mode: String, CaseIterable, Identifiable {
        case rated = "Rated"
        case rush = "Puzzle Rush"
        var id: String { rawValue }
    }

    @State private var mode: Mode
    @State private var puzzle: LichessPuzzle?
    @State private var runner: DrillRunner?
    @State private var change: Int?
    @State private var rush: RushRound?
    @State private var rushTask: Task<Void, Never>?
    @State private var rushAdvanceTask: Task<Void, Never>?
    /// Asking before a Rush under way is thrown away: by End, or by closing.
    @State private var confirmingEnd: EndChoice?
    /// Today's free puzzles (or Rush) are used up.
    @State private var limit: PremiumFeature?
    @State private var sheet: ActiveSheet?

    enum ActiveSheet: Identifiable {
        case themes
        case offer(PremiumFeature)

        var id: String {
            switch self {
            case .themes: return "themes"
            case .offer(let feature): return "offer.\(feature.id)"
            }
        }
    }

    enum EndChoice: Identifiable {
        case end, close
        var id: Self { self }
    }

    private var rushUnderWay: Bool { mode == .rush && rush != nil && rush?.isOver == false }

    init(theme: BoardTheme, startMode: Mode = .rated) {
        self.theme = theme
        _mode = State(initialValue: startMode)
    }

    var body: some View {
        ZStack {
            TrainingBackdrop(theme: theme)
            GeometryReader { geo in
                let boardSide = max(200, min(geo.size.width - TrainingBoardView.sideRoom, geo.size.height * 0.56))
                VStack(spacing: 12) {
                    header
                    if store.library == nil {
                        Spacer()
                        KnightWaitPage(title: "Loading puzzles…")
                        Spacer()
                    } else if let limit {
                        Spacer()
                        PremiumLimitCard(feature: limit, accent: theme.trainingAccent,
                                         gilded: theme.screenTone != nil, onOffer: { sheet = .offer(limit) })
                            .padding(.horizontal, 16)
                        Spacer()
                    } else if mode == .rush, rush == nil || rush?.isOver == true {
                        RushCard(theme: theme, best: store.progress.rushBest, last: rush) { startRush() }
                            .padding(.horizontal, 16)
                        Spacer(minLength: 0)
                    } else if let runner {
                        if mode == .rated { themeRow.padding(.horizontal, 16) }
                        if mode == .rush, let rush { RushBar(round: rush, theme: theme) { confirmingEnd = .end }.padding(.horizontal, 16) }
                        ScrollView {
                            DrillView(runner: runner, theme: theme, boardSide: boardSide, talks: true)
                                .padding(.top, 4)
                                .padding(.bottom, 8)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .id(puzzle?.id)
                        // The next puzzle slides in; with Reduce Motion it fades.
                        .transition(reduceMotion ? AnyTransition.opacity
                                    : AnyTransition.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                               removal: .move(edge: .leading).combined(with: .opacity)))
                        Spacer(minLength: 0)
                        if mode == .rated, runner.isDone { ratedFooter }
                    } else {
                        themeRow.padding(.horizontal, 16)
                        Spacer()
                        VStack(spacing: 12) {
                            Text("No puzzles in this theme at your level yet.")
                                .font(.app(.subheadline))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                            Button("Pick another theme") { sheet = .themes }
                                .buttonStyle(TrainingButtonStyle(theme: theme, prominent: false))
                                .frame(maxWidth: 240)
                        }
                        .padding(.horizontal, 24)
                        Spacer()
                    }
                }
                .frame(width: geo.size.width)
            }
        }
        .screenScheme(theme)
        .tint(theme.trainingAccent)
        .animation(.snappy, value: runner?.isDone)
        .animation(.snappy, value: mode)
        .task {
            await store.load()
            guard !Task.isCancelled else { return }
            if puzzle == nil, mode == .rated { nextRated() }
        }
        .onChange(of: runner?.outcome) { _, outcome in
            guard let outcome, let puzzle else { return }
            finished(puzzle, outcome: outcome)
        }
        // Premium bought from the limit card: the card gives way to the next puzzle at once.
        .onChange(of: Premium.shared.isPremium) { _, premium in
            if premium, limit != nil, mode == .rated { nextRated() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, let round = rush, !round.isOver {
                scheduleRushEnd(for: round)
            }
        }
        .onChange(of: mode) { _, newMode in
            if newMode == .rated, rush?.isOver == false { endRush() }
            rushTask?.cancel()
            rushTask = nil
            rushAdvanceTask?.cancel()
            rushAdvanceTask = nil
            runner?.cancel()
            runner = nil
            puzzle = nil
            change = nil
            limit = nil
            if newMode == .rated { rush = nil; nextRated() }
        }
        .onDisappear {
            rushTask?.cancel()
            rushTask = nil
            rushAdvanceTask?.cancel()
            rushAdvanceTask = nil
            runner?.cancel()
        }
        .confirmationDialog("End this Rush?", isPresented: Binding(get: { confirmingEnd != nil },
                                                                   set: { if !$0 { confirmingEnd = nil } }),
                            titleVisibility: .visible, presenting: confirmingEnd) { choice in
            Button(choice == .close ? "End and close" : "End the Rush", role: .destructive) {
                endRush()
                if choice == .close {
                    runner?.cancel()
                    dismiss()
                }
            }
            Button("Keep going", role: .cancel) {}
        } message: { _ in
            Text("Your score so far counts toward your best.")
        }
        .sheet(item: $sheet) { active in
            switch active {
            case .themes:
                ThemePicker(theme: theme, selected: store.theme, library: store.library) { picked in
                    store.theme = picked
                    sheet = nil
                    nextRated()
                }
                .presentationDetents([.large])
            case .offer(let feature):
                PremiumOfferView(feature: feature)
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                if rushUnderWay {
                    confirmingEnd = .close
                } else {
                    runner?.cancel()
                    dismiss()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 36, height: 36)
                    .glassPane(Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close puzzles")

            GildedSegments(title: "Mode", selection: $mode,
                           options: Mode.allCases.map { (value: $0, label: $0.rawValue) }, theme: theme)

            VStack(alignment: .trailing, spacing: 0) {
                Text("\(store.progress.rating)")
                    .font(.app(.headline, weight: .bold).monospacedDigit())
                    .foregroundStyle(theme.trainingAccent)
                    .contentTransition(.numericText(value: Double(store.progress.rating)))
                Text("rating")
                    .font(.app(.caption2))
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Puzzle rating \(store.progress.rating)")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .animation(.snappy, value: store.progress.rating)
    }

    /// The theme in use, one tap from the picker.
    private var themeRow: some View {
        Button {
            sheet = .themes
        } label: {
            HStack(spacing: 10) {
                Image(systemName: store.theme.symbol)
                    .foregroundStyle(theme.trainingAccent)
                    .frame(width: 22)
                Text(store.theme.name)
                    .font(.app(.subheadline, weight: .semibold))
                Spacer()
                if store.progress.streak > 1 {
                    // The flame is lit in the fill's gold; the words keep the gold ink.
                    Label {
                        Text("\(store.progress.streak) in a row")
                    } icon: {
                        Image(systemName: "flame.fill").foregroundStyle(theme.streakFlame)
                    }
                    .font(.app(.caption, weight: .bold).monospacedDigit())
                    .foregroundStyle(theme.festive(.orange))
                }
                Text("Theme")
                    .font(.app(.caption))
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.app(.caption, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .trainingCard(theme, cornerRadius: 14)
            // The glass takes no touches, so the whole row is named as the target.
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Theme: \(store.theme.name). Change theme")
    }

    // MARK: Rated

    private var ratedFooter: some View {
        VStack(spacing: 10) {
            if let outcome = runner?.outcome, outcome != .firstTry {
                // Anything short of a clean solve joins the review queue (PuzzleStore.record).
                TrainingChip(text: "Back for review tomorrow", symbol: "arrow.triangle.2.circlepath",
                             color: theme.trainingAccent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
            }
            if let puzzle {
                HStack(spacing: 8) {
                    if let change {
                        Text(change >= 0 ? "+\(change)" : "\(change)")
                            .font(.app(.subheadline, weight: .bold).monospacedDigit())
                            .foregroundStyle(change >= 0 ? TrainingColor.green.color(on: theme) : TrainingColor.red.color(on: theme))
                    }
                    Text("Puzzle \(puzzle.rating)")
                        .font(.app(.caption, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text(puzzle.themeNames.prefix(3).joined(separator: " · "))
                        .font(.app(.caption))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
            }
            Button {
                withAnimation(.snappy) { nextRated() }
            } label: {
                Text("Next puzzle")
            }
            .buttonStyle(TrainingButtonStyle(theme: theme))
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func nextRated() {
        change = nil
        // Free players get 15 rated puzzles a day; each counts once it's played.
        guard Premium.shared.canUse(.ratedPuzzle) else {
            runner?.cancel()
            runner = nil
            puzzle = nil
            limit = .ratedPuzzle
            return
        }
        limit = nil
        show(store.nextRated(), strict: false)
    }

    private func show(_ next: LichessPuzzle?, strict: Bool) {
        runner?.cancel()
        puzzle = next
        guard let next else { runner = nil; return }
        let item = SessionItem(content: .drill(next.drill), role: .focus)
        let made = DrillRunner(item: item, library: training.library, engine: nil)
        made?.strict = strict
        // Only Rush is strict here, and Rush is against the clock.
        made?.hurried = strict
        runner = made
        made?.begin()
    }

    private func finished(_ puzzle: LichessPuzzle, outcome: Outcome) {
        switch mode {
        case .rated:
            Premium.shared.use(.ratedPuzzle, key: puzzle.id)
            change = store.record(puzzle, outcome: outcome)
            training.recordPractice(xp: outcome == .firstTry ? 6 : 2)
        case .rush:
            guard var round = rush, !round.isOver else { return }
            store.seen(puzzle)
            if outcome == .firstTry { round.score += 1 } else { round.strikes += 1 }
            round.played.insert(puzzle.id)
            rush = round
            if round.strikes >= RushRound.lives || round.endsAt <= .now {
                endRush()
                return
            }
            let solvedSoFar = round.score
            let expectedEndsAt = round.endsAt
            rushAdvanceTask?.cancel()
            rushAdvanceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(outcome == .firstTry ? 350 : 550))
                guard !Task.isCancelled, mode == .rush,
                      let current = rush, !current.isOver, current.endsAt == expectedEndsAt else { return }
                if current.endsAt <= .now {
                    endRush()
                    return
                }
                withAnimation(.snappy) {
                    show(store.nextRush(solvedSoFar: solvedSoFar, avoid: current.played), strict: true)
                }
            }
        }
    }

    // MARK: Rush

    private func startRush() {
        // One free Rush a day.
        guard Premium.shared.use(.puzzleRush) else {
            sheet = .offer(.puzzleRush)
            return
        }
        let round = RushRound(endsAt: .now.addingTimeInterval(RushRound.duration))
        rush = round
        withAnimation(.snappy) {
            show(store.nextRush(solvedSoFar: 0, avoid: []), strict: true)
        }
        scheduleRushEnd(for: round)
    }

    private func scheduleRushEnd(for round: RushRound) {
        rushTask?.cancel()
        let left = round.endsAt.timeIntervalSince(.now)
        if left <= 0 {
            endRush()
            return
        }
        rushTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(left))
            guard !Task.isCancelled, rush?.endsAt == round.endsAt else { return }
            endRush()
        }
    }

    private func endRush() {
        rushTask?.cancel()
        rushTask = nil
        rushAdvanceTask?.cancel()
        rushAdvanceTask = nil
        guard var round = rush, !round.isOver else { return }
        runner?.cancel()
        round.isOver = true
        round.newBest = store.finishRush(score: round.score)
        if round.score > 0 {
            training.recordPractice(xp: 2 * round.score)
        }
        withAnimation(.snappy) {
            rush = round
            runner = nil
            puzzle = nil
        }
    }
}

/// One Puzzle Rush run.
struct RushRound: Equatable {
    static let duration: TimeInterval = 180
    static let lives = 3

    let endsAt: Date
    var score = 0
    var strikes = 0
    var played: Set<String> = []
    var isOver = false
    var newBest = false
}

/// The clock, the score and the lives left, above the board during a Rush.
private struct RushBar: View {
    let round: RushRound
    let theme: BoardTheme
    let onStop: () -> Void

    private var livesLeft: Int { max(0, RushRound.lives - round.strikes) }

    var body: some View {
        HStack(spacing: 14) {
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                let left = max(0, round.endsAt.timeIntervalSince(context.date))
                Label(String(format: "%d:%02d", Int(left) / 60, Int(left) % 60), systemImage: "timer")
                    .font(.app(.headline).monospacedDigit())
                    .foregroundStyle(left < 20 ? TrainingColor.red.color(on: theme) : Color.primary)
            }
            Spacer()
            Text("\(round.score)")
                .font(.app(.title2, weight: .heavy).monospacedDigit())
                .foregroundStyle(theme.trainingAccent)
                .contentTransition(.numericText(value: Double(round.score)))
            Spacer()
            HStack(spacing: 4) {
                ForEach(0..<RushRound.lives, id: \.self) { index in
                    Image(systemName: index < round.strikes ? "xmark.circle.fill" : "circle")
                        .foregroundStyle(index < round.strikes ? TrainingColor.red.color(on: theme) : Color.secondary)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(livesLeft == 1 ? "1 life left" : "\(livesLeft) lives left")
            Button(action: onStop) {
                Text("End")
                    .font(.app(.subheadline, weight: .semibold))
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Capsule().strokeBorder(Color.secondary.opacity(0.5), lineWidth: 1))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("End the Rush")
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .trainingCard(theme, cornerRadius: 14)
        .animation(.snappy, value: round)
    }
}

/// Before a Rush and after one: the rules, the best score and the start button.
private struct RushCard: View {
    let theme: BoardTheme
    let best: Int
    let last: RushRound?
    let onStart: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            if theme.screenTone != nil {
                // The Puzzles door's own stone, so the rush reads as a room behind that door.
                JewelIcon(symbol: "bolt.fill", stone: TrainDoor.puzzles.stone, size: 64)
            } else {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundStyle(theme.trainingAccent)
                    .shadow(color: theme.glows ? theme.trainingAccent.opacity(0.7) : .clear, radius: 14)
            }
            if let last, last.isOver {
                Text(last.newBest ? "New best!" : last.strikes >= RushRound.lives ? "Three strikes" : "Time!")
                    .font(.display(.title, weight: .medium))
                Text("\(last.score) solved")
                    .font(.app(.title3, weight: .semibold).monospacedDigit())
                    .foregroundStyle(theme.trainingAccent)
            } else {
                Text("Puzzle Rush")
                    .font(.display(.title, weight: .medium))
                Text("Three minutes. The puzzles start easy and get harder with every one you solve. Three mistakes and you're out.")
                    .font(.app(.subheadline))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Text("Best: \(best)")
                .font(.app(.headline).monospacedDigit())
                .foregroundStyle(.secondary)
            Button(action: onStart) {
                Text(last?.isOver == true ? "Play again" : "Start")
            }
            .buttonStyle(TrainingButtonStyle(theme: theme))
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .trainingCard(theme)
        .padding(.top, 24)
    }
}

/// Every theme, grouped, with how many puzzles each has.
private struct ThemePicker: View {
    let theme: BoardTheme
    let selected: PuzzleTheme
    let library: PuzzleLibrary?
    let onPick: (PuzzleTheme) -> Void

    @State private var counts: [String: Int] = [:]
    @Environment(\.dismiss) private var dismiss
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    tile(.all)
                    ForEach(PuzzleTheme.Group.allCases, id: \.self) { group in
                        Text(group.rawValue)
                            .font(.app(.headline))
                            .padding(.leading, 4)
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(PuzzleTheme.choices.filter { $0.group == group }) { tile($0) }
                        }
                    }
                }
                .padding(16)
            }
            .background { TrainingBackdrop(theme: theme) }
            .navigationTitle("Puzzle themes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // A way out that keeps the theme already chosen; before, only a swipe down did.
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(.app(.body, weight: .semibold))
                }
            }
        }
        .tint(theme.trainingAccent)
        .screenScheme(theme)
        .task {
            guard let library, counts.isEmpty else { return }
            var found: [String: Int] = [:]
            for choice in [PuzzleTheme.all] + PuzzleTheme.choices {
                found[choice.id] = library.count(of: choice)
            }
            counts = found
        }
    }

    private func tile(_ option: PuzzleTheme) -> some View {
        let isSelected = option.id == selected.id
        let accent = theme.trainingAccent
        return Button {
            onPick(option)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: option.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.name)
                        .font(.app(.subheadline, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let count = counts[option.id] {
                        Text("\(count) puzzles")
                            .font(.app(.caption2).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(accent)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .trainingCard(theme, cornerRadius: 18)
            .trainingChosen(isSelected, theme: theme, cornerRadius: 18)
            // The glass takes no touches, so the whole tile is named as the target.
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(TrainingPressStyle())
        .disabled(counts[option.id] == 0)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
