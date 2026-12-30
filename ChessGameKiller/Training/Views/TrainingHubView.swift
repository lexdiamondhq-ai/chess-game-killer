import ChessKit
import SwiftUI

/// The Train screen: one thing to do today, picked by the coach from the player's own
/// games and progress, and six doors to everything else. It fits on one screen; each
/// door opens its own short page.
struct TrainingHubView: View {
    /// The game screen's board look, so training looks like the game.
    let theme: BoardTheme
    @Environment(TrainingStore.self) private var store
    @Environment(PuzzleStore.self) private var puzzles
    @Environment(GameVault.self) private var vault
    /// The app-wide daily streak, when the app provides it.
    @Environment(DailyStore.self) private var daily: DailyStore?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var coachChoice = CoachChoice.shared
    @State private var repertoire = RepertoireStore.live()
    /// The endgame record the whole app shares, so a study finished anywhere shows here.
    private var endgames: EndgameProgress { .shared }
    @State private var think = ThinkStore.live()
    /// The pages open over Learn. A path of any kind of page, not of doors alone: the vine's
    /// page is not a door, and a list of doors dropped its tap without a word (2026-11-27).
    @State private var path: NavigationPath
    /// Today's session, made once so the card shows exactly what Start plays.
    @State private var today: SessionPlan?
    @State private var session: SessionPlan?
    @State private var greeting = ""
    @State private var confirmingReset = false
    @State private var showingLevelCheck = false
    /// Learn's film over the page: once, the first time Learn opens, and again from the menu.
    @State private var filmPlaying: Bool
    /// Chess DNA's film over the page: once, the first time Chess DNA opens, and again from its page.
    @State private var dnaFilmPlaying = false

    /// The door this screen was opened straight on (Home's Chess DNA card opens on Chess DNA).
    /// That door is the first page, with no Learn behind it, so Back goes home to where the
    /// player came from (Alex, 2026-12-19: Back from Chess DNA landed on Learn).
    private let startDoor: TrainDoor?

    init(theme: BoardTheme, door: TrainDoor? = nil) {
        self.theme = theme
        startDoor = door
        _path = State(initialValue: NavigationPath())
        // The film is for Learn's own page: a player sent straight to a door went there for the door.
        _filmPlaying = State(initialValue: door == nil && LearnFilm.shouldShow())
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let startDoor {
                    destination(startDoor)
                        .navigationBarBackButtonHidden(true)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button { dismiss() } label: {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 17, weight: .semibold))
                                }
                                .accessibilityLabel("Back")
                                .accessibilityIdentifier("door.back")
                            }
                        }
                } else {
                    hub
                }
            }
            .navigationDestination(for: TrainDoor.self) { door in
                destination(door)
            }
            .navigationDestination(for: VineRoute.self) { _ in
                LearningVinePage(vine: vine, theme: theme, rankTitle: store.rank?.title)
            }
        }
        .tint(theme.trainingAccent)
        .screenScheme(theme)
        // Under the film, Learn is out of VoiceOver's way.
        .accessibilityHidden(filmPlaying || dnaFilmPlaying)
        .overlay {
            if filmPlaying {
                LearnFilmView {
                    LearnFilm.markSeen()
                    withAnimation(.easeOut(duration: 0.5)) { filmPlaying = false }
                }
                .transition(.opacity)
            } else if dnaFilmPlaying {
                LearnFilmView(url: DNAFilm.url) {
                    DNAFilm.markSeen()
                    withAnimation(.easeOut(duration: 0.5)) { dnaFilmPlaying = false }
                }
                .transition(.opacity)
            }
        }
        .environment(repertoire)
        .environment(endgames)
        .environment(think)
        .onAppear {
            if greeting.isEmpty {
                greeting = store.library?.course.lines.greeting.randomElement() ?? "Ready when you are."
            }
            // On the course, today's plan is ready at once; past it, it waits for the puzzles.
            if today == nil, !isPastTheCourse {
                today = store.dailyPlan()
            }
        }
        .task { await planToday() }
        .onChange(of: Premium.shared.isPremium) { _, _ in
            Task { await planToday() }
        }
        .confirmationDialog("Start training over?", isPresented: $confirmingReset, titleVisibility: .visible) {
            Button("Erase training progress", role: .destructive) {
                store.reset()
                Task { await planToday() }
            }
        } message: {
            Text("Your XP, rank, lessons watched and saved mistakes will be erased. Your streak, games and puzzles aren't affected.")
        }
        .fullScreenCover(item: $session, onDismiss: { Task { await planToday() } }) { plan in
            SessionView(plan: plan, theme: theme, startsAtOnce: true)
                .environment(store)
                .environment(puzzles)
        }
        .fullScreenCover(isPresented: $showingLevelCheck, onDismiss: { Task { await planToday() } }) {
            LevelCheckView(theme: theme) { rating in
                if let rating {
                    store.applyLevel(rating)
                    puzzles.calibrate(rating: rating)
                }
                showingLevelCheck = false
            }
            .environment(puzzles)
            .environment(think)
        }
    }

    // MARK: Today

    /// The vine on Learn: each day trained, what's next, and the buds after it.
    private var vine: LearningVine {
        LearningVine.make(progress: store.progress, library: store.library, endgames: endgames,
                          today: today, trainedToday: store.trainedToday,
                          lessonsOpen: Premium.shared.opens(.lessons))
    }

    private var offersLevelCheck: Bool {
        store.offersLevelCheck && today?.headline == nil
    }

    private var isPastTheCourse: Bool {
        store.isPastTheCourse(puzzleRating: puzzles.progress.rating, puzzlesPlayed: puzzles.progress.played)
    }

    /// Builds today's session: the course while there's course left, then real puzzles at
    /// the player's level aimed at what their games say is weakest.
    private func planToday() async {
        today = await store.planToday(puzzles: puzzles, games: vault.games)
    }

    private var coachLine: some View {
        // With very big letters the streak goes under the words, which had room for one at a time.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return layout {
            HStack(alignment: .center, spacing: 12) {
                coachMenu
                Text(greeting)
                    .font(.app(.subheadline))
                    .foregroundStyle(Color.quietInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            StreakPill(streak: daily?.streak ?? store.streak, theme: theme)
        }
        .padding(.top, 2)
    }

    /// The coach's portrait; tap it to switch between Leo and Vera.
    private var coachMenu: some View {
        Menu {
            Picker("Your coach", selection: coachBinding) {
                ForEach(Coach.allCases) { coach in
                    Text(coach.title).tag(coach)
                }
            }
        } label: {
            CoachAvatar(theme: theme, size: 34)
        }
        .accessibilityLabel("Your coach: \(coachChoice.coach.title)")
        .accessibilityHint("Switch between Coach Leo and Coach Vera.")
    }

    private var coachBinding: Binding<Coach> {
        Binding {
            coachChoice.coach
        } set: { coach in
            coachChoice.coach = coach
            CoachReactions.shared.preview(coach)
        }
    }

    // MARK: Doors

    private var doors: some View {
        VStack(spacing: 0) {
            ForEach(TrainDoor.allCases) { door in
                NavigationLink(value: door) {
                    DoorTile(door: door, status: status(of: door), badge: badge(of: door), theme: theme)
                }
                .buttonStyle(TrainingPressStyle())
            }
        }
    }

    private func status(of door: TrainDoor) -> String {
        switch door {
        case .puzzles:
            return "Rating \(puzzles.progress.rating.formatted())"
        case .lessons:
            let total = store.library?.lessons.count ?? 0
            return "\(store.lessonsDoneCount) of \(total) watched"
        case .openings:
            if !repertoire.due.isEmpty { return "\(repertoire.due.count) to review" }
            if repertoire.entries.isEmpty { return "Build your repertoire" }
            return repertoire.entries.count == 1 ? "1 line learned" : "\(repertoire.entries.count) lines learned"
        case .endgames:
            if endgames.allDone { return "All \(endgames.total) learned" }
            return endgames.doneCount == 0 ? "\(endgames.total) must-know endings" : "\(endgames.doneCount) of \(endgames.total) learned"
        case .calculation:
            if think.progress.rounds > 0 { return "Candidates best \(think.progress.bestRound)" }
            let vision = VisionStore.live()
            if let scan = vision.bestScanPercent { return "Board scan best \(scan)%" }
            if vision.bestSquares > 0 { return "Coordinates best \(vision.bestSquares)" }
            return "See it before you play it"
        case .games:
            let open = store.openMistakes.count
            if open > 0 { return open == 1 ? "1 position to fix" : "\(open) positions to fix" }
            return vault.games.isEmpty ? "Play a game first" : "Your style and what to fix"
        }
    }

    /// Things due today get a count, so the player knows where to look.
    private func badge(of door: TrainDoor) -> Int {
        switch door {
        case .puzzles: return puzzles.reviewsDue
        case .openings: return repertoire.due.count
        case .games: return store.dueMistakeCount
        case .endgames: return endgames.dueForReview().count
        default: return 0
        }
    }

    /// Learn's own page: compact coach/streak header, full-bleed sweeping self-playing 3D board,
    /// gold horizon hairline, and the continuous hammered-gold Living Chessboard Corridor.
    private var hub: some View {
        let accent: Color = theme.glows ? theme.trainingAccent : Color(hex: 0xD8B97C)
        return ScrollView {
            if store.library != nil {
                VStack(alignment: .leading, spacing: 0) {
                    coachLine
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)
                        .homeRise(0)

                    TodayCard(plan: today, theme: theme, offersLevelCheck: offersLevelCheck,
                              heroPaused: filmPlaying || dnaFilmPlaying || session != nil || showingLevelCheck) {
                        session = today ?? store.dailyPlan()
                    } levelCheck: {
                        showingLevelCheck = true
                    }
                    .homeRise(1)

                    // Razor-thin champagne-gold horizon hairline separating live board and Living Corridor.
                    Rectangle()
                        .fill(LinearGradient(
                            stops: [
                                .init(color: accent.opacity(0.08), location: 0.0),
                                .init(color: accent.opacity(0.75), location: 0.25),
                                .init(color: accent.opacity(0.75), location: 0.75),
                                .init(color: accent.opacity(0.08), location: 1.0),
                            ],
                            startPoint: .leading, endPoint: .trailing
                        ))
                        .frame(height: 1)

                    // Continuous #0D0E11 obsidian Living Corridor with the hammered-gold spine + living sheen.
                    ZStack(alignment: .topLeading) {
                        let spineStack = VStack(spacing: -28) {
                            Image("LearnVineSpine")
                                .resizable()
                                .interpolation(.high)
                                .scaledToFill()
                                .frame(width: 44)
                            Image("LearnVineSpine")
                                .resizable()
                                .interpolation(.high)
                                .scaledToFill()
                                .frame(width: 44)
                                .scaleEffect(y: -1)
                            Image("LearnVineSpine")
                                .resizable()
                                .interpolation(.high)
                                .scaledToFill()
                                .frame(width: 44)
                        }
                        .frame(width: 44)
                        .clipped()

                        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
                            let t = context.date.timeIntervalSinceReferenceDate
                            let cycle = t.truncatingRemainder(dividingBy: 6.4)
                            let pulse = cycle < 2.4 ? CGFloat(cycle / 2.4) : CGFloat(-0.3)

                            spineStack
                                .overlay {
                                    if !reduceMotion, pulse >= 0 {
                                        GeometryReader { spineGeo in
                                            LinearGradient(
                                                colors: [.clear, Color(hex: 0xFFF2C6).opacity(0.55), .clear],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                            .frame(height: 110)
                                            .offset(y: spineGeo.size.height * pulse - 55)
                                            .blendMode(.plusLighter)
                                        }
                                        .mask { spineStack }
                                    }
                                }
                        }
                        .offset(x: -6)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 0) {
                            VineCard(vine: vine, theme: theme)
                            doors
                        }
                        .padding(.bottom, 34)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: 0x0D0E11))
                    .clipped()
                    .homeRise(2)
                }
            } else {
                missingContent
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { Color(hex: 0x0D0E11).ignoresSafeArea() }
        // The tab that opens it says Learn, so the page does too (Alex, 2026-11-08).
        .navigationTitle("Learn")
        .navigationBarTitleDisplayMode(.large)
        .toolbar { toolbar }
    }

    @ViewBuilder
    private func destination(_ door: TrainDoor) -> some View {
        switch door {
        case .puzzles: PuzzlesDoorView(theme: theme)
        case .lessons: LessonsDoorView(theme: theme)
        case .openings: OpeningsView(theme: theme)
        case .endgames: EndgamesDoorView(theme: theme)
        case .calculation: CalculationDoorView(theme: theme)
        case .games:
            GamesDoorView(theme: theme)
                // The first time Chess DNA opens, from Learn's door or Home's card, its film fades in.
                .onAppear {
                    if !dnaFilmPlaying, DNAFilm.shouldShow() {
                        withAnimation(.easeIn(duration: 0.6)) { dnaFilmPlaying = true }
                    }
                }
                .toolbar {
                    if DNAFilm.url != nil {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                withAnimation(.easeIn(duration: 0.3)) { dnaFilmPlaying = true }
                            } label: {
                                Label("Watch the film", systemImage: "play.circle")
                            }
                        }
                    }
                }
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            // The coach's voice switches live in Settings > Coach, once (Alex, 2026-11-08).
            Menu {
                if LearnFilm.url != nil {
                    Button {
                        withAnimation(.easeIn(duration: 0.3)) { filmPlaying = true }
                    } label: {
                        Label("Watch the film", systemImage: "play.fill")
                    }
                }
                Button {
                    showingLevelCheck = true
                } label: {
                    Label {
                        Text("Find my level")
                        if let level = think.levelStatus {
                            Text(level)
                        }
                    } icon: {
                        Image(systemName: "gauge.with.dots.needle.67percent")
                    }
                }
                Button(role: .destructive) {
                    confirmingReset = true
                } label: {
                    Label("Start training over", systemImage: "arrow.counterclockwise")
                }
            } label: {
                Label("Training settings", systemImage: "ellipsis.circle")
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }
        }
    }

    private var missingContent: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.app(.largeTitle))
                .foregroundStyle(theme.festive(.orange))
            Text("Training content is missing from this build.")
                .font(.app(.headline))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(40)
    }
}

/// Today's session as an unboxed full-bleed live 3D board stage: the real walnut-and-ivory
/// board gently sweeps back and forth while the sculpted pieces play a classic tactical game.
struct TodayCard: View {
    let plan: SessionPlan?
    let theme: BoardTheme
    var offersLevelCheck = false
    var heroPaused = false
    let start: () -> Void
    var levelCheck: () -> Void = {}
    @Environment(TrainingStore.self) private var store
    /// The app-wide daily streak, when the app provides it.
    @Environment(DailyStore.self) private var daily: DailyStore?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let done = store.trainedToday
        let accent: Color = theme.glows ? theme.trainingAccent : Color(hex: 0xE8C27A)

        ZStack(alignment: .bottomLeading) {
            LearnHeroBoard(paused: heroPaused)
                .frame(maxWidth: .infinity)
                .frame(height: 318)

            // Seamless atmospheric fade into #0D0E11 obsidian so open typography reads razor-sharp.
            LinearGradient(
                stops: [
                    .init(color: Color(hex: 0x0D0E11).opacity(0.22), location: 0.0),
                    .init(color: .clear, location: 0.28),
                    .init(color: Color(hex: 0x0D0E11).opacity(0.55), location: 0.56),
                    .init(color: Color(hex: 0x0D0E11).opacity(0.92), location: 0.80),
                    .init(color: Color(hex: 0x0D0E11), location: 1.0),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .allowsHitTesting(false)

            // Subtle left-edge vignette for effortless headline legibility with ZERO container box.
            LinearGradient(
                stops: [
                    .init(color: Color(hex: 0x0D0E11).opacity(0.68), location: 0.0),
                    .init(color: .clear, location: 0.68),
                ],
                startPoint: .leading, endPoint: .trailing
            )
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 8) {
                Text(eyebrow(done: done))
                    .font(.app(.caption2, weight: .semibold))
                    .tracking(1.9)
                    .foregroundStyle(accent)
                    .shadow(color: .black.opacity(0.75), radius: 6, y: 1)

                Text(title)
                    .font(.display(size: 32, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xF7F3EB))
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .shadow(color: .black.opacity(0.75), radius: 10, y: 2)

                Text(reason)
                    .font(.app(.footnote))
                    .foregroundStyle(Color(hex: 0xDCD5C8))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 300, alignment: .leading)
                    .shadow(color: .black.opacity(0.8), radius: 8, y: 1)

                HStack(spacing: 10) {
                    Button(action: start) {
                        Label(done ? "Train more" : "Start", systemImage: "play.fill")
                            .font(.app(.subheadline, weight: .bold))
                            .lineLimit(1)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .foregroundStyle(done ? Color(hex: 0xF5F0E6) : Polish.onMetal)
                            .background {
                                if done {
                                    Capsule()
                                        .fill(Color.white.opacity(0.12))
                                        .overlay { Capsule().strokeBorder(accent.opacity(0.55), lineWidth: 0.85) }
                                } else {
                                    Capsule()
                                        .fill(LinearGradient(
                                            colors: [Color(hex: 0xF7E2AA), Color(hex: 0xCAA054)],
                                            startPoint: .top, endPoint: .bottom
                                        ))
                                        .overlay { Capsule().strokeBorder(Color(hex: 0xFFF4D4).opacity(0.7), lineWidth: 0.7) }
                                }
                            }
                    }
                    .buttonStyle(TrainingTapStyle())
                    .disabled(plan == nil)
                    .shadow(color: Color.black.opacity(done ? 0 : 0.42), radius: 10, y: 4)
                }
                .padding(.top, 2)

                if let plan {
                    steps(plan)
                        .padding(.top, 2)
                }

                if offersLevelCheck {
                    Button(action: levelCheck) {
                        Text("Already a strong player? Find your level in 2 minutes")
                            .font(.app(.caption, weight: .medium))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(accent)
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 18)
            .padding(.top, 24)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 300)
        .clipped()
    }

    /// The card's words once some training is done today. The streak is only called safe when
    /// the day is really kept: one puzzle or one drill is training, but it takes a finished
    /// game, Today's Move, three solved puzzles or a finished lesson or session to keep the day.
    static func trainedWords(dayKept: Bool) -> String {
        dayKept ? "You've trained today and your streak is safe. Another round is always welcome."
                : "You've trained today. Another round is always welcome."
    }

    private func eyebrow(done: Bool) -> String {
        if done { return "TODAY · DONE" }
        return "TODAY · \(plan?.minutes ?? store.todaysMinutes) MIN"
    }

    private var title: String {
        if store.trainedToday, plan == nil { return "Nice work today" }
        if let lesson = plan?.lesson, lesson.id == store.library?.lessons.first?.id { return "Welcome to training" }
        return plan?.headline ?? plan?.focus?.title ?? store.todaysFocus?.title ?? "Today's training"
    }

    private var reason: String {
        if store.trainedToday { return Self.trainedWords(dayKept: daily?.doneToday ?? true) }
        if let reason = plan?.reason { return reason }
        switch store.todaysFocusReason {
        case .firstDay?:
            return "Meet \(Coach.current.title) and the one habit that wins more games than any opening."
        case .fromGames(let count)?:
            return "You missed this \(count == 2 ? "twice" : "\(count) times") in your games lately. Let's make it automatic."
        case .struggling?:
            return "This one's been tricky. A few friendlier positions to lock it in."
        case .nextOnPath?:
            if let lesson = plan?.lesson { return "New lesson: \(lesson.title), then practice at your level." }
            return plan?.focus?.blurb ?? "The next step on your path."
        case .polish?, nil:
            return plan?.focus?.blurb ?? "A short session at your level."
        }
    }

    private func steps(_ plan: SessionPlan) -> some View {
        let mistakes = plan.items.filter {
            if case .mistake = $0.content { return true } else { return false }
        }.count
        let drills = plan.items.count - mistakes
        return HStack(spacing: 6) {
            if plan.lesson != nil {
                TrainingChip(text: "Lesson", symbol: "play.rectangle.fill", color: Color(hex: 0xE8C27A))
            }
            if drills > 0 {
                TrainingChip(text: drills == 1 ? "1 puzzle" : "\(drills) puzzles", symbol: "puzzlepiece.fill",
                             color: Color(hex: 0xE8C27A))
            }
            if mistakes > 0 {
                TrainingChip(text: mistakes == 1 ? "1 from your games" : "\(mistakes) from your games",
                             symbol: "arrow.uturn.backward", color: Color(hex: 0xE8C27A))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }
}

/// A small, still picture of a position on the player's board, from the side to move.
struct BoardThumbnail: View {
    let fen: String
    let theme: BoardTheme

    var body: some View {
        // The same stone and cut-out pieces as the game's board seen flat, turned for Black to move.
        CutoutStillBoard(fen: fen, theme: theme, flipped: Position(fen: fen)?.sideToMove == .black)
            .allowsHitTesting(false)
    }
}
