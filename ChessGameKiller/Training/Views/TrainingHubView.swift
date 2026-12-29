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
        // Two to a row; with very big letters one, or "Calculation" and "Chess DNA" are cut.
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2)
        return LazyVGrid(columns: columns, spacing: 12) {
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

    /// Learn's own page: today's card, the vine and the six doors.
    private var hub: some View {
        ScrollView {
            if store.library != nil {
                // Each block rises into place in turn, as on the board home's sheet.
                VStack(alignment: .leading, spacing: 16) {
                    coachLine
                        .homeRise(0)
                    TodayCard(plan: today, theme: theme, offersLevelCheck: offersLevelCheck) {
                        session = today ?? store.dailyPlan()
                    } levelCheck: {
                        showingLevelCheck = true
                    }
                    .homeRise(1)
                    // What's been learned, what's next, and what Premium opens (Alex, 2026-11-14).
                    VineCard(vine: vine, theme: theme)
                        .homeRise(2)
                    // No rank card under the doors (Alex, 2026-11-27: "Let's delete these"):
                    // the rank still shows on the vine and at the end of each lesson.
                    doors
                        .homeRise(3)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            } else {
                missingContent
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { TrainingBackdrop(theme: theme) }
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

/// Today's session as the Conservatory Macro Hero Stage: dramatic low-angle walnut & Nero Portoro
/// marble fork photograph above a frosted smoked-glass scrim with a brushed-champagne Start CTA.
struct TodayCard: View {
    let plan: SessionPlan?
    let theme: BoardTheme
    var offersLevelCheck = false
    let start: () -> Void
    var levelCheck: () -> Void = {}
    @Environment(TrainingStore.self) private var store
    /// The app-wide daily streak, when the app provides it.
    @Environment(DailyStore.self) private var daily: DailyStore?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arcPhase: CGFloat = 0

    private static let heroShape = RoundedRectangle(cornerRadius: 26, style: .continuous)
    private static let scrimShape = RoundedRectangle(cornerRadius: 20, style: .continuous)

    var body: some View {
        let done = store.trainedToday
        let rimColor: Color = theme.glows ? theme.trainingAccent.opacity(0.75) : Color(hex: 0xFFF2D6).opacity(0.24)

        VStack(spacing: -18) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 154)
                .overlay {
                    Image("LearnHeroStage")
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                }
                .overlay {
                    // Gentle traveling warm-gold shimmer hovering along the tactical fork arc.
                    if !reduceMotion {
                        GeometryReader { geo in
                            let w = geo.size.width
                            let h = geo.size.height
                            Circle()
                                .fill(RadialGradient(
                                    colors: [Color(hex: 0xFFF3CF).opacity(0.75), Color(hex: 0xE8C27A).opacity(0.28), .clear],
                                    center: .center, startRadius: 1, endRadius: 12
                                ))
                                .frame(width: 24, height: 24)
                                .position(forkArcPoint(t: arcPhase, width: w, height: h))
                                .blendMode(.plusLighter)
                        }
                        .allowsHitTesting(false)
                    }
                }
                .overlay {
                    LinearGradient(
                        stops: [
                            .init(color: Color(hex: 0x0D0E11).opacity(0.14), location: 0.0),
                            .init(color: .clear, location: 0.24),
                            .init(color: .clear, location: 0.68),
                            .init(color: Color(hex: 0x0E0F13).opacity(0.82), location: 1.0),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                }
                .clipped()
                .accessibilityHidden(true)

            scrim(done: done)
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity)
        .background(Color(hex: 0x0D0E11))
        .clipShape(Self.heroShape)
        .overlay {
            Self.heroShape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: rimColor, location: 0.0),
                            .init(color: Color.white.opacity(0.08), location: 0.48),
                            .init(color: Color(hex: 0xE8C27A).opacity(0.18), location: 1.0),
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
                .allowsHitTesting(false)
        }
        .shadow(color: theme.glows ? theme.trainingAccent.opacity(0.26) : Color.black.opacity(0.45), radius: 18, y: 10)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.4).repeatForever(autoreverses: false)) {
                arcPhase = 1
            }
        }
    }

    private func forkArcPoint(t: CGFloat, width w: CGFloat, height h: CGFloat) -> CGPoint {
        let p0 = CGPoint(x: w * 0.44, y: h * 0.60)
        let p1 = CGPoint(x: w * 0.59, y: h * 0.14)
        let p2 = CGPoint(x: w * 0.74, y: h * 0.58)
        let u = 1 - t
        let x = u * u * p0.x + 2 * u * t * p1.x + t * t * p2.x
        let y = u * u * p0.y + 2 * u * t * p1.y + t * t * p2.y
        return CGPoint(x: x, y: y)
    }

    private func scrim(done: Bool) -> some View {
        let stack = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return VStack(alignment: .leading, spacing: 10) {
            stack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(eyebrow(done: done))
                        .eyebrow()
                        .foregroundStyle(Color(hex: 0xE8C27A))
                    Text(title)
                        .font(.display(.title2, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xF5F0E6))
                        .lineLimit(2)
                        .minimumScaleFactor(0.78)
                    Text(reason)
                        .font(.app(.footnote))
                        .foregroundStyle(Color(hex: 0xC8C2B8))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: start) {
                    Label(done ? "Train more" : "Start", systemImage: "play.fill")
                        .font(.app(.subheadline, weight: .bold))
                        .lineLimit(1)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                        .foregroundStyle(done ? Color(hex: 0xF5F0E6) : Polish.onMetal)
                        .background {
                            if done {
                                Capsule()
                                    .fill(Color.white.opacity(0.10))
                                    .overlay { Capsule().strokeBorder(Color(hex: 0xE8C27A).opacity(0.45), lineWidth: 0.85) }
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
                .shadow(color: Color.black.opacity(done ? 0 : 0.35), radius: 8, y: 4)
            }

            if let plan {
                steps(plan)
            }

            if offersLevelCheck {
                Button(action: levelCheck) {
                    Text("Already a strong player? Find your level in 2 minutes")
                        .font(.app(.caption, weight: .medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color(hex: 0xE8C27A))
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 13)
        .background {
            Self.scrimShape
                .fill(Color(hex: 0x15161B).opacity(0.84))
                .background(.ultraThinMaterial, in: Self.scrimShape)
        }
        .overlay {
            Self.scrimShape
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.24), Color.white.opacity(0.06)],
                        startPoint: .top, endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
                .allowsHitTesting(false)
        }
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
