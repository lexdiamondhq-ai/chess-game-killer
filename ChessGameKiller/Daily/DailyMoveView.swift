import SwiftUI

/// Today's Move: the day's puzzle, the same for every player, then how the world did, the streak
/// and what's next. Played once a day: opened again that day, it shows how it went and plays
/// the answer through, and the next one comes tomorrow. The calendar beside the streak holds
/// the past Moves, each one free to play again for practice.
struct DailyMoveView: View {
    let theme: BoardTheme
    /// Opens Puzzles, for more.
    var morePuzzles: (() -> Void)?
    var stats: DailyStatsAPI? = LiveDailyStatsAPI.shared

    @Environment(DailyStore.self) private var daily
    @Environment(PuzzleStore.self) private var puzzles
    @Environment(TrainingStore.self) private var training
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The day the Move on screen was loaded for. The screen can be left open overnight: by
    /// morning that Move is yesterday's.
    @State private var loadedDay = Date.now
    @State private var puzzle: DailyPuzzle?
    @State private var runner: DrillRunner?
    /// This try counts for the day (the first one today). Once played, the Move only shows its answer.
    @State private var counts = true
    @State private var outcome: Outcome?
    @State private var tally: DailyTally?
    @State private var tallyFailed = false
    /// A past day's Move, picked on the calendar and played for practice. Nil for today's.
    @State private var practiceDay: Date?
    @State private var showingCalendar = false

    init(theme: BoardTheme, morePuzzles: (() -> Void)? = nil, stats: DailyStatsAPI? = LiveDailyStatsAPI.shared,
         outcome: Outcome? = nil, tally: DailyTally? = nil) {
        self.theme = theme
        self.morePuzzles = morePuzzles
        self.stats = stats
        _outcome = State(initialValue: outcome)
        _tally = State(initialValue: tally)
    }

    /// The result card's name in the page, to scroll to.
    private static let resultID = "result"

    var body: some View {
        ZStack {
            TrainingBackdrop(theme: theme)
            GeometryReader { geo in
                let boardSide = max(200, min(geo.size.width - TrainingBoardView.sideRoom, geo.size.height * 0.52))
                ScrollViewReader { reader in
                ScrollView {
                        VStack(spacing: 14) {
                            if let runner {
                                DrillView(runner: runner, theme: theme, boardSide: boardSide)
                                    .id(ObjectIdentifier(runner))
                                    .padding(.top, 4)
                            } else if puzzle == nil {
                                Text("Today's Move couldn't be loaded.")
                                    .font(.app(.subheadline))
                                    .foregroundStyle(.quiet)
                                    .padding(.top, 60)
                            }
                            if let outcome {
                                resultCard(outcome)
                                    .padding(.horizontal, 16)
                                    .transition(.move(edge: .bottom).combined(with: .opacity))
                                    .id(Self.resultID)
                            }
                        }
                        .padding(.top, 12)
                        .padding(.bottom, 24)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    // The result arrives under the board: the page rolls up to show all of it,
                    // down to Done, before its coin turns over.
                    .onChange(of: outcome) { _, outcome in
                        guard outcome != nil else { return }
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(250))
                            withAnimation(.snappy(duration: 0.4)) { reader.scrollTo(Self.resultID, anchor: .bottom) }
                        }
                    }
                    // The title stays over the page, and the board fades out under it as the
                    // result scrolls up, as the home's top edge does.
                    .safeAreaInset(edge: .top, spacing: 0) {
                        header
                            .padding(.bottom, 10)
                            .background(alignment: .top) { topFade }
                    }
                    .frame(width: geo.size.width)
                }
            }
        }
        .screenScheme(theme)
        .tint(theme.trainingAccent)
        .animation(.snappy, value: outcome)
        .task { start() }
        .onChange(of: runner?.outcome) { _, finished in
            guard let finished, outcome == nil else { return }
            finish(finished)
        }
        .onChange(of: scenePhase) { _, phase in
            // Back in the app on a new day with yesterday's Move still up: today's takes its place.
            if phase == .active, practiceDay == nil, !Self.isStillToday(loadedDay) { open(.now) }
        }
        .onDisappear { runner?.cancel() }
        .sheet(isPresented: $showingCalendar) {
            DailyCalendarView(theme: theme, daily: daily) { day in open(day) }
        }
    }

    // MARK: Pieces of the screen

    /// The room's own color behind the title, fading out below it.
    private var topFade: some View {
        let room = theme.screenTone?.canvas ?? Color(.systemBackground)
        return LinearGradient(stops: [.init(color: room, location: 0),
                                      .init(color: room.opacity(0.97), location: 0.72),
                                      .init(color: room.opacity(0), location: 1)],
                              startPoint: .top, endPoint: .bottom)
            .padding(.bottom, -18)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                runner?.cancel()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 36, height: 36)
                    .glassPane(Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Today's Move")

            VStack(alignment: .leading, spacing: 1) {
                Text("Today's Move")
                    .font(.display(.headline, weight: .semibold))
                Text(dateline)
                    .font(.app(.caption))
                    .foregroundStyle(.quiet)
                    .lineLimit(typeSize > .large ? 2 : 1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                showingCalendar = true
            } label: {
                Image(systemName: "calendar")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.trainingAccent)
                    .frame(width: 36, height: 36)
                    .glassPane(Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Calendar of past Moves")

            StreakPill(streak: daily.streak, theme: theme)
        }
        // Past this the day was cut short between the round buttons.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    /// "No. 29 · Thursday · Tricky", or, once played, that the next one comes tomorrow.
    private var dateline: String {
        guard let puzzle else { return Date.now.formatted(.dateTime.weekday(.wide)) }
        if let practiceDay {
            return "No. \(puzzle.number) · \(practiceDay.formatted(.dateTime.month(.abbreviated).day())) · For practice"
        }
        if !counts { return "No. \(puzzle.number) · Done today" }
        return "No. \(puzzle.number) · \(Date.now.formatted(.dateTime.weekday(.wide))) · \(puzzle.difficulty)"
    }

    private func resultCard(_ outcome: Outcome) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Self.verdict(outcome))
                .font(.display(.title2, weight: .semibold))
            if practiceDay == nil {
                tallyLine
                Divider().opacity(0.5)
                streakBlock
            } else {
                Label("A past Move, for practice. It doesn't count toward the streak.", systemImage: "calendar")
                    .font(.app(.subheadline))
                    .foregroundStyle(.quiet)
            }
            HStack(spacing: 10) {
                if practiceDay != nil {
                    Button("Calendar") { showingCalendar = true }
                        .buttonStyle(TrainingButtonStyle(theme: theme, prominent: false))
                } else if !counts {
                    Button("Watch again") { runner?.review() }
                        .buttonStyle(TrainingButtonStyle(theme: theme, prominent: false))
                } else if let morePuzzles {
                    Button("More puzzles") {
                        runner?.cancel()
                        dismiss()
                        morePuzzles()
                    }
                    .buttonStyle(TrainingButtonStyle(theme: theme, prominent: false))
                }
                Button("Done") {
                    runner?.cancel()
                    dismiss()
                }
                .buttonStyle(TrainingButtonStyle(theme: theme))
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .trainingCard(theme, cornerRadius: 18)
    }

    @ViewBuilder
    private var tallyLine: some View {
        if let tally {
            Label(tally.line, systemImage: "globe")
                .font(.app(.subheadline))
                .foregroundStyle(.quiet)
        } else if tallyFailed || stats == nil {
            Label("Everyone gets this same puzzle today.", systemImage: "globe")
                .font(.app(.subheadline))
                .foregroundStyle(.quiet)
        } else {
            Label("Checking how everyone else did…", systemImage: "globe")
                .font(.app(.subheadline))
                .foregroundStyle(.quiet)
        }
    }

    private var streakBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(theme.trainingFill)
                    .symbolEffect(.bounce, value: daily.streak)
                Text(daily.streak == 1 ? "1-day streak" : "\(daily.streak)-day streak")
                    .font(.app(.headline).monospacedDigit())
                Spacer()
                Text(counts ? "Done for today" : "Next Move tomorrow")
                    .font(.app(.caption, weight: .semibold))
                    .foregroundStyle(theme.trainingAccent)
            }
            if daily.streak > 0 {
                StreakCoins(streak: daily.streak, accent: theme.trainingAccent, gilded: theme.screenTone != nil)
                    .padding(.vertical, 4)
            }
            if let mark = daily.markToday {
                Label("\(mark.piece) now carries your \(mark.days)\u{2011}day mark, for good.", systemImage: "seal.fill")
                    .font(.app(.subheadline))
                    .foregroundStyle(theme.trainingAccent)
            } else if let next = daily.nextMilestone {
                Text(next.toGo == 1 ? "Tomorrow earns a piece your \(next.days)\u{2011}day mark."
                     : "\(next.toGo) more days and a piece earns your \(next.days)\u{2011}day mark.")
                    .font(.app(.subheadline))
                    .foregroundStyle(.quiet)
            }
        }
    }

    static func verdict(_ outcome: Outcome) -> String {
        switch outcome {
        case .firstTry: return "Found it."
        case .withHint: return "Solved, with a hint."
        case .afterMistake: return "Solved on the second look."
        case .missed: return "Not this time."
        }
    }

    // MARK: Playing

    /// Whether the Move loaded on `loaded` is still the day's Move at `now`: no longer, once
    /// midnight has passed.
    static func isStillToday(_ loaded: Date, now: Date = .now, calendar: Calendar = .current) -> Bool {
        calendar.isDate(loaded, inSameDayAs: now)
    }

    private func start() {
        guard runner == nil else { return }
        loadedDay = practiceDay ?? .now
        guard let today = daily.puzzle(on: practiceDay ?? .now) else { puzzle = nil; return }
        puzzle = today
        counts = practiceDay == nil && !daily.playedTodaysMove
        // Played already today: open on how it went, not on a fresh try.
        if practiceDay == nil, !counts, outcome == nil { outcome = daily.moveResult() }
        let lichess = LichessPuzzle(id: today.id, fen: today.fen, moves: today.moves, rating: today.rating, themes: today.themes)
        let item = SessionItem(content: .drill(lichess.drill), role: .focus)
        let made = DrillRunner(item: item, library: training.library, engine: nil)
        runner = made
        if practiceDay != nil {
            made?.begin()
        } else if counts {
            // Already finished (a picture of the result): the position stays as it was set.
            if outcome == nil { made?.begin() }
        } else {
            made?.review()
            fetchTally(for: today, found: outcome == .firstTry)
        }
    }

    /// A day picked on the calendar: today's Move as today's, any other day's for practice.
    private func open(_ day: Date) {
        runner?.cancel()
        runner = nil
        outcome = nil
        tally = nil
        tallyFailed = false
        practiceDay = Calendar.current.isDateInToday(day) ? nil : day
        start()
    }

    private func finish(_ result: Outcome) {
        // Solved after midnight, with the screen open all along: it was yesterday's Move, so it
        // is a past Move played for practice. Counted as today's, it locked today's real puzzle
        // unseen and sent the world yesterday's answer under today's date.
        if practiceDay == nil, !Self.isStillToday(loadedDay) {
            practiceDay = loadedDay
            counts = false
        }
        withAnimation(.snappy) { outcome = result }
        guard counts, let puzzle else { return }
        let found = result == .firstTry
        daily.recordTodaysMove(result)
        puzzles.seen(LichessPuzzle(id: puzzle.id, fen: puzzle.fen, moves: puzzle.moves, rating: puzzle.rating, themes: puzzle.themes))
        training.recordPractice(xp: found ? 6 : 2)
        fetchTally(for: puzzle, found: found)
    }

    /// How everyone did. The server counts each player once a day, so asking again changes nothing.
    private func fetchTally(for puzzle: DailyPuzzle, found: Bool) {
        guard let stats, tally == nil else { return }
        let day = DailyMoves.dayKey(.now)
        Task { @MainActor in
            do {
                tally = try await stats.report(day: day, puzzle: puzzle.id, found: found, player: OnlinePlayerKey.current())
            } catch {
                tallyFailed = true
            }
        }
    }
}

/// This week of the streak as seven coins (S1 on the Tap Moments page): the days already kept
/// are gold, and today's flips over to gold as the result shows. The seventh wears a crown.
struct StreakCoins: View {
    let streak: Int
    let accent: Color
    /// On the home's pages a kept day is cut from the gold button's metal.
    var gilded = false

    @State private var flipped = false
    @AppStorage("haptics") private var hapticsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let size: CGFloat = 32

    /// Which day of its week today is, 1 to 7.
    private var today: Int { streak <= 0 ? 0 : ((streak - 1) % 7) + 1 }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(1...7, id: \.self) { day in
                coin(day)
                    .frame(maxWidth: .infinity)
            }
        }
        .task {
            guard !flipped else { return }
            // After the page has rolled up to show the card (DailyMoveView), so the flip is seen.
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(800)) }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.62)) { flipped = true }
        }
        .sensoryFeedback(.success, trigger: flipped) { _, now in now && hapticsOn }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Day \(today) of 7 this week")
    }

    private func coin(_ day: Int) -> some View {
        let isToday: Bool = day == today
        let lit: Bool = day < today || (isToday && flipped)
        let turn: Double = isToday && !flipped && !reduceMotion ? 180 : 0
        let number: Int = streak - today + day
        return VStack(spacing: 4) {
            ZStack {
                if lit && gilded {
                    PolishedFill(shape: Circle(), quiet: true)
                } else {
                    Circle()
                        .fill(lit ? accent : Color.primary.opacity(0.08))
                        .overlay {
                            Circle().strokeBorder(Color.white.opacity(lit ? 0.35 : 0.12), lineWidth: 0.75)
                        }
                }
                face(day, lit: lit)
            }
            .frame(width: Self.size, height: Self.size)
            .rotation3DEffect(.degrees(turn), axis: (x: 0, y: 1, z: 0))
            .scaleEffect(isToday && flipped && !reduceMotion ? 1.08 : 1)
            Text("\(number)")
                .font(.app(.caption2).monospacedDigit())
                .foregroundStyle(isToday ? AnyShapeStyle(accent) : AnyShapeStyle(.quiet))
        }
    }

    @ViewBuilder
    private func face(_ day: Int, lit: Bool) -> some View {
        let ink: Color = gilded ? Polish.onMetal : Color.black.opacity(0.8)
        if day == 7 {
            Image(systemName: "crown.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(lit ? ink : Color.quiet)
        } else if lit {
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(ink)
        }
    }
}
