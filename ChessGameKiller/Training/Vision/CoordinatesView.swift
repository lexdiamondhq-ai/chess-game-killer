import ChessKit
import SwiftUI

/// Coordinates: a square is named and the player taps it on a board with no letters or
/// numbers on it. Thirty seconds, as many as they can, from White's side or Black's.
struct CoordinatesView: View {
    let theme: BoardTheme
    @State private var drill: CoordinatesDrill
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("haptics") private var hapticsOn = true
    @AppStorage("sculpted3D") private var sculpted3D = true
    @AppStorage(BoardTilt.storageKey) private var tilt = BoardTilt.tilted

    init(theme: BoardTheme) {
        self.init(theme: theme, drill: CoordinatesDrill(store: .live()))
    }

    /// A drill already set up, for tests and pictures.
    init(theme: BoardTheme, drill: CoordinatesDrill) {
        self.theme = theme
        _drill = State(initialValue: drill)
    }

    var body: some View {
        felt
            .background { TrainingBackdrop(theme: theme) }
            .screenScheme(theme)
            .tint(theme.trainingAccent)
            .animation(.snappy(duration: 0.25), value: drill.phase)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    drill.syncClock()
                } else {
                    drill.pauseForBackground()
                }
            }
            .onDisappear { drill.stop() }
    }

    // MARK: Pieces of the screen

    /// The page with its ticks and thumps. Kept from the rest of the modifiers, and the closures'
    /// types written out: in one chain Swift took a second to work the types out.
    private var felt: some View {
        page
            .sensoryFeedback(.selection, trigger: drill.round.score) { (old: Int, new: Int) -> Bool in
                hapticsOn && new > old
            }
            .sensoryFeedback(.impact(weight: .heavy, intensity: 0.7), trigger: drill.round.misses) { (old: Int, new: Int) -> Bool in
                hapticsOn && new > old
            }
            .sensoryFeedback(.impact(weight: .light), trigger: drill.phase) { _, new in hapticsOn && new != .ready }
    }

    /// The header, the coach's words, the board and the buttons.
    private var page: some View {
        GeometryReader { geo in
            // After a round the board gives some of its height to Leo's note, which sits above it,
            // so the note is read whole and not cut at the buttons.
            let boardShare: CGFloat = drill.phase == .finished ? 0.36 : 0.47
            let boardSide: CGFloat = max(200, min(geo.size.width - TrainingBoardView.sideRoom, geo.size.height * boardShare, 560))
            VStack(spacing: 0) {
                RoomHeader(title: "Coordinates", subtitle: subtitle) { close() }
                ScrollView {
                    VStack(spacing: 14) {
                        stage
                        if drill.phase == .finished {
                            RoomMessage(text: drill.message(sideName: sideName), tone: tone, theme: theme)
                                .padding(.horizontal, 16)
                        }
                        board(side: boardSide)
                        if drill.phase != .finished {
                            orientation
                        }
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                if drill.phase == .ready || drill.phase == .finished {
                    footer
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    /// The board as everywhere else in the app: the real 3D board's stone, tilted or flat from
    /// above, with the 3D | Flat switch under it, when the look has one and 3D pieces are on;
    /// otherwise the flat board. No letters or numbers on its frame either way, and each tap
    /// lights its square, green when right and red when wrong.
    @ViewBuilder
    private func board(side: CGFloat) -> some View {
        let flipped = drill.side == .black
        let onTap: ((Square) -> Void)? = drill.phase == .playing ? { (square: Square) in drill.tap(square) } : nil
        VStack(spacing: 6) {
            if BoardView.playsIn3D(theme, setting: sculpted3D) {
                let width = DrillBoard.width3D(side: side)
                let framing = tilt.framing
                SculptedPositionBoard(
                    pieces: [],
                    theme: theme,
                    flipped: flipped,
                    marks: drill.flashes.map {
                        SculptedCoachMark(square: $0.square, color: ($0.right ? TrainingColor.green : .red).hex(on: theme))
                    },
                    onTap: onTap,
                    framing: framing,
                    showsCoordinates: false
                )
                .frame(width: width, height: DrillBoard.height3D(side: width, framing: framing))
            } else {
                VisionBoard(theme: theme, flipped: flipped, flashes: drill.flashes, onTap: onTap)
                    .frame(width: side, height: side)
            }
            HStack {
                Spacer(minLength: 0)
                BoardViewSwitch(theme: theme)
            }
            .frame(width: side)
        }
    }

    /// White or Black, as notation says, whatever the look calls its sides.
    private var sideName: String { drill.side.displayName }

    private var subtitle: String {
        switch drill.phase {
        case .ready, .finished: return "Know every square at a glance"
        case .countdown, .playing: return "Playing as \(sideName)"
        }
    }

    private var tone: DrillRunner.Tone {
        drill.phase == .finished && drill.newBest ? .success : .coach
    }

    /// Above the board: Coach Leo before a round, then the countdown, the square to find,
    /// and the score. Always the same height, so the board stays put.
    private var stage: some View {
        Group {
            switch drill.phase {
            case .ready:
                RoomMessage(text: drill.message(sideName: sideName), tone: .coach, theme: theme)
            case .countdown(let count):
                Text("\(count)")
                    .font(.app(size: 64, weight: .bold).monospacedDigit())
                    .foregroundStyle(theme.trainingAccent)
                    .id(count)
                    .transition(.scale(scale: 1.4).combined(with: .opacity))
                    .accessibilityLabel("Starting in \(count)")
            case .playing:
                playing
            case .finished:
                result
            }
        }
        .frame(maxWidth: .infinity, minHeight: 104)
        .padding(.horizontal, 16)
    }

    /// During a round: the clock, the score, the square to find and, smaller, the one after it.
    private var playing: some View {
        let round = drill.round
        return VStack(spacing: 6) {
            HStack {
                TimelineView(.periodic(from: .now, by: 0.1)) { context in
                    let left = round.timeLeft(at: context.date)
                    Label("\(Int(left.rounded(.up)))", systemImage: "timer")
                        .foregroundStyle(left <= 5 ? TrainingColor.red.color(on: theme) : Color.quiet)
                        .accessibilityLabel("\(Int(left.rounded(.up))) seconds left")
                }
                Spacer()
                Label("\(round.score)", systemImage: "checkmark")
                    .foregroundStyle(theme.trainingAccent)
                    .contentTransition(.numericText(value: Double(round.score)))
                    .accessibilityLabel("\(round.score) found")
            }
            .font(.app(.headline).monospacedDigit())
            // A found square lifts away, and the one waiting slides up into its place and grows,
            // as the next one arrives behind it: the eye is led to the new target, never jumped.
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(round.target.notation)
                    .font(.app(size: 64, weight: .bold).monospacedDigit())
                    .id(round.target)
                    .transition(promote)
                Text(round.upcoming.notation)
                    .font(.app(size: 26, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .opacity(0.7)
                    .id(round.upcoming)
                    .transition(arrive)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .animation(.snappy(duration: 0.26), value: round.target)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Find \(round.target.notation). Next, \(round.upcoming.notation).")
        }
    }

    /// The big square: it comes in from where the small one waited, growing, and leaves upward.
    private var promote: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .scale(scale: 0.42, anchor: .trailing).combined(with: .offset(x: 26)).combined(with: .opacity),
            removal: .offset(y: -22).combined(with: .scale(scale: 0.9)).combined(with: .opacity)
        )
    }

    /// The small square: it drifts in from the right as the last one is promoted.
    private var arrive: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(insertion: .offset(x: 18).combined(with: .opacity), removal: .opacity)
    }

    /// After a round: the score, and a new best when it is one.
    private var result: some View {
        let round = drill.round
        return VStack(spacing: 6) {
            Text("\(round.score)")
                .font(.app(size: 64, weight: .bold).monospacedDigit())
                .foregroundStyle(theme.trainingAccent)
            HStack(spacing: 8) {
                Text(round.score == 1 ? "square in 30 seconds" : "squares in 30 seconds")
                    .font(.app(.subheadline))
                    .foregroundStyle(.quiet)
                if drill.newBest {
                    TrainingChip(text: "New best", symbol: "star.fill", color: theme.trainingAccent)
                }
            }
            if round.misses > 0, let accuracy = round.accuracy {
                Text("\(accuracy)% of your taps were right")
                    .font(.app(.footnote))
                    .foregroundStyle(.quiet)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Which side is at the bottom: on a board with no letters, the only clue.
    private var orientation: some View {
        HStack(spacing: 6) {
            PieceImage(piece: Piece(.king, color: drill.side, square: .e1), theme: theme, size: 20)
                .accessibilityHidden(true)
            Text("\(sideName) at the bottom")
                .font(.app(.footnote, weight: .medium))
                .foregroundStyle(.quiet)
        }
        .accessibilityElement(children: .combine)
    }

    /// Before and after a round: which side to play, and Start.
    private var footer: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                sideButton(.white)
                sideButton(.black)
            }
            Button {
                drill.start()
            } label: {
                Label(drill.phase == .finished ? "Again" : "Start",
                      systemImage: drill.phase == .finished ? "arrow.counterclockwise" : "play.fill")
            }
            .buttonStyle(TrainingButtonStyle(theme: theme))
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private func sideButton(_ side: Piece.Color) -> some View {
        let selected = drill.side == side
        let best = drill.store.coordinatesBest(as: side)
        let record = best > 0 ? "Best \(best)" : "No score yet"
        let accent = theme.trainingAccent
        return Button {
            drill.choose(side)
        } label: {
            HStack(spacing: 10) {
                PieceImage(piece: Piece(.king, color: side, square: side == .white ? .e1 : .e8), theme: theme, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(side.displayName)
                        .font(.app(.subheadline, weight: .semibold))
                        .lineLimit(1)
                    Text(record)
                        .font(.app(.caption).monospacedDigit())
                        .foregroundStyle(.quiet)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? accent : Polish.track(dark: theme.screenIsDark, strong: true))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .trainingCard(theme, cornerRadius: 18)
            .trainingChosen(selected, theme: theme, cornerRadius: 18)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(TrainingPressStyle())
        .accessibilityLabel("Play as \(side.displayName). \(record)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func close() {
        drill.stop()
        dismiss()
    }
}
