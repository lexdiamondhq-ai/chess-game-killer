import SwiftUI

/// Coach Leo's story for each famous game: a line before the first move, and lines that show
/// as the key moves are played, keyed by the move's index in `ClassicGame.moves` (0 is White's
/// first move). Checked against the games' moves by FamousGameStoryTests.
enum FamousGameStory {
    struct Story {
        let opening: String
        let moments: [Int: String]
    }

    static let stories: [String: Story] = [
        "opera": Story(
            opening: "Paris, 1858. Paul Morphy plays in a box at the opera, against two noblemen thinking together.",
            moments: [18: "Morphy gives a knight away to open lines to the black king.",
                      24: "Now a rook. Every white piece is joining the attack.",
                      30: "The queen sacrifice! Black has to take it.",
                      32: "Mate with the last two pieces. Seventeen moves, and still the most loved game ever."]),
        "immortal": Story(
            opening: "London, 1851. A friendly game between Anderssen and Kieseritzky, soon called the Immortal Game.",
            moments: [20: "Anderssen leaves his bishop to be taken. He wants time, not material.",
                      35: "Black takes a rook. Anderssen does not even look at it.",
                      37: "And the second rook, with check.",
                      42: "And now the queen is given away.",
                      44: "Three small pieces mate the king. White gave up almost everything to win."]),
        "evergreen": Story(
            opening: "Berlin, 1852. Anderssen again, against Dufresne.",
            moments: [6: "The Evans Gambit: a pawn given for a fast attack.",
                      38: "A rook sacrifice rips open the king.",
                      40: "Then the queen goes too.",
                      46: "Two bishops finish it. An attack that never let go."]),
        "century": Story(
            opening: "New York, 1956. Bobby Fischer is 13 years old. His opponent, Donald Byrne, is a strong master.",
            moments: [21: "A knight jumps to the edge. It looks odd, but it is the start of a trap.",
                      33: "Fischer leaves his queen hanging, on purpose.",
                      35: "Byrne took the queen. Now Fischer's pieces start a windmill of checks.",
                      81: "Mate. A boy beat a master, and they called it the Game of the Century."]),
        "kasparov-topalov": Story(
            opening: "Wijk aan Zee, 1999. Garry Kasparov, the world champion, against Veselin Topalov.",
            moments: [46: "Kasparov gives up a whole rook to drag the king out.",
                      51: "The black king is pulled out of its home.",
                      61: "It runs across the board, but there is nowhere safe.",
                      86: "Topalov resigned. One of the greatest attacks ever played."]),
        "reti-tartakower": Story(
            opening: "Vienna, 1910. A short game every player should know.",
            moments: [16: "Réti gives his queen with check. The king must take it.",
                      18: "Double check! Two pieces give check at once, so the king can only run.",
                      20: "Mate, with the bishop on the very square where the queen died."]),
        "lasker-thomas": Story(
            opening: "London, 1912. Edward Lasker against George Thomas.",
            moments: [20: "Lasker gives his queen with check.",
                      21: "The king takes it, and now it has to walk.",
                      33: "Checked all the way down the board, the king lands on g1.",
                      34: "A quiet king move gives mate. The longest king hunt you'll ever see."]),
        "fischer-spassky-6": Story(
            opening: "Reykjavik, 1972, the world title match. Fischer almost always opens with the king's pawn.",
            moments: [0: "Not today. 1.c4, a surprise for everyone in the hall.",
                      74: "A rook for a knight breaks the wall around the king.",
                      80: "Spassky resigned, and then stood and clapped for his opponent."]),
        "rotlewi-rubinstein": Story(
            opening: "Łódź, 1907. Akiba Rubinstein has Black.",
            moments: [41: "Rubinstein puts his queen where a pawn can take it.",
                      43: "He lets the queen go and takes a knight instead.",
                      45: "Another piece offered. His bishops rake the white king.",
                      49: "Mate can't be stopped, and White resigned."]),
        "deepblue-kasparov-6": Story(
            opening: "New York, 1997. The last game of the match: Deep Blue, a computer, against the world champion.",
            moments: [14: "The machine gives a knight to break open the king.",
                      36: "Kasparov resigned after 19 moves. A computer had beaten the world champion in a match."]),
        "short-timman": Story(
            opening: "Tilburg, 1991. Nigel Short against Jan Timman.",
            moments: [61: "With queens on the board, White's king starts walking forward.",
                      66: "The king reaches g5 to help with mate. Timman resigned."]),
    ]

    static func line(for game: ClassicGame, at index: Int) -> String? {
        stories[game.id]?.moments[index]
    }

    static func opening(for game: ClassicGame) -> String {
        stories[game.id]?.opening ?? game.blurb
    }
}

/// Famous Games (Alex's pick, 2026-11-14): the great games of chess, each played out on the
/// board by itself while Coach Leo tells the story.
struct FamousGamesView: View {
    let theme: BoardTheme
    @State private var watching: ClassicGame?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var games: [ClassicGame] { GrandmasterContent.shared.games.sorted { $0.year < $1.year } }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text("Pick a game and watch it play out while \(Coach.current.name) tells the story.")
                    .font(.app(.subheadline, weight: .medium))
                    .foregroundStyle(CastleStyle.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                CastleCard(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(games.enumerated()), id: \.element.id) { index, game in
                            Button { watching = game } label: { row(game) }
                                .buttonStyle(.plain)
                            if index < games.count - 1 {
                                Rectangle().fill(CastleStyle.edge).frame(height: 0.5)
                                    .padding(.leading, typeSize.isAccessibilitySize ? 14 : 70)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .fullScreenCover(item: $watching) { game in
            FamousGameTheater(game: game, theme: theme)
        }
    }

    private func row(_ game: ClassicGame) -> some View {
        // With very big letters the year goes over the names: in its column it broke ("185" over
        // "1"), and it took the room the names need.
        let big: Bool = typeSize.isAccessibilitySize
        let lines: Int? = big ? nil : 3
        let layout = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3)) : AnyLayout(HStackLayout(spacing: 14))
        return HStack(spacing: 14) {
            layout {
                Text(game.year > 0 ? String(game.year) : "")
                    .font(.custom(CastleStyle.titleFont, size: 14, relativeTo: .subheadline))
                    .foregroundStyle(CastleStyle.gold)
                    .frame(width: big ? nil : 42, alignment: .leading)
                VStack(alignment: .leading, spacing: 3) {
                    // Every name in one size, White over Black: the pair used to shrink (three sizes
                    // down the list) and still lose its end, and left to wrap by itself it broke
                    // in the middle of a name.
                    Text(verbatim: "\(game.white) –\n\(game.black)")
                        .font(.app(.body, weight: .semibold))
                        .foregroundStyle(CastleStyle.ink)
                        .lineLimit(lines)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(game.title)
                    Text(game.blurb)
                        .font(.app(.caption))
                        .foregroundStyle(CastleStyle.ink2)
                        .lineLimit(lines)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "play.circle.fill")
                .font(.system(size: 24))
                .foregroundStyle(CastleStyle.gold)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Watch the game")
    }
}

/// Plays a famous game by itself, a move every little while, with Leo's story under the board.
/// Pause, step back and forward, or start again.
@MainActor
@Observable
final class FamousGamePlayer {
    let game: ClassicGame
    private(set) var board = FamousGamePlayer.freshBoard()
    /// How many moves are on the board.
    private(set) var index = 0
    private(set) var playing = false
    private(set) var story: String
    @ObservationIgnored private var task: Task<Void, Never>?

    /// Time between moves; longer after a story line, so it can be read.
    static let pace: Duration = .milliseconds(1100)
    static let storyPause: Duration = .milliseconds(3200)

    init(game: ClassicGame) {
        self.game = game
        story = FamousGameStory.opening(for: game)
    }

    deinit {
        task?.cancel()
    }

    var finished: Bool { index >= game.moves.count }

    private static func freshBoard() -> GameModel {
        let model = GameModel()
        model.humanColors = []
        return model
    }

    func play() {
        if finished { restart() }
        playing = true
        task?.cancel()
        // A game whose first move has a story line of its own: the opening words stay up
        // long enough to read before that line takes their place.
        let opensWithStory = index == 0 && FamousGameStory.line(for: game, at: 0) != nil
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Spoken.pace(opensWithStory ? FamousGamePlayer.storyPause : .milliseconds(700),
                                                   after: self?.story ?? ""))
            while let self, !Task.isCancelled, !self.finished {
                let told = self.stepForward(sound: true)
                // VoiceOver says the move, and then the story it brought.
                try? await Task.sleep(for: told
                    ? Spoken.pace(FamousGamePlayer.storyPause, after: self.story) + Spoken.pace(.zero)
                    : Spoken.pace(FamousGamePlayer.pace))
            }
            guard !Task.isCancelled else { return }
            self?.playing = false
        }
    }

    func pause() {
        task?.cancel()
        task = nil
        playing = false
    }

    func restart() {
        pause()
        board = Self.freshBoard()
        index = 0
        story = FamousGameStory.opening(for: game)
    }

    /// Plays the next move; true when it brought a story line.
    @discardableResult
    func stepForward(sound: Bool = true) -> Bool {
        guard !finished else { return false }
        board.playEngineMove(game.moves[index])
        if sound { MoveSound.play(in: board) }
        let played = index
        index += 1
        if let line = FamousGameStory.line(for: game, at: played) {
            story = line
            return true
        }
        if finished { story = ending }
        return false
    }

    /// Takes back one move by playing the game again up to the move before.
    func stepBack() {
        guard index > 0 else { return }
        pause()
        let target = index - 1
        board = Self.freshBoard()
        index = 0
        story = FamousGameStory.opening(for: game)
        while index < target { stepForward(sound: false) }
    }

    private var ending: String {
        switch game.result {
        case "1-0": return "\(game.white) wins."
        case "0-1": return "\(game.black) wins."
        default: return "A draw."
        }
    }

    func cancel() {
        pause()
    }
}

struct FamousGameTheater: View {
    let game: ClassicGame
    let theme: BoardTheme
    /// Opens the position on the board in Analyze. Set from Home's game of the day.
    var explore: ((String) -> Void)?
    @State private var player: FamousGamePlayer
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    init(game: ClassicGame, theme: BoardTheme, explore: ((String) -> Void)? = nil) {
        self.game = game
        self.theme = theme
        self.explore = explore
        _player = State(initialValue: FamousGamePlayer(game: game))
    }

    var body: some View {
        GeometryReader { geo in
            let side = max(200, min(geo.size.width - TrainingBoardView.sideRoom, geo.size.height - 330))
            VStack(spacing: 0) {
                RoomHeader(title: game.title, subtitle: game.playedAt) { dismiss() }
                ScrollView {
                    VStack(spacing: 12) {
                        TrainerBoard(game: player.board, theme: theme, side: side, flipped: game.hero == .black)
                        RoomMessage(text: player.story, tone: .coach, theme: theme)
                            .padding(.horizontal, 16)
                        controls
                            .padding(.horizontal, 16)
                        Text(player.index == 0 ? "Start" : "Move \((player.index + 1) / 2) of \((game.moves.count + 1) / 2)")
                            .font(.app(.caption).monospacedDigit())
                            .foregroundStyle(.quiet)
                        if let explore {
                            Button {
                                player.pause()
                                explore(player.board.fen)
                            } label: {
                                Label("Explore in Analyze", systemImage: "magnifyingglass").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(TrainingButtonStyle(theme: theme, prominent: false))
                            .padding(.horizontal, 16)
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .frame(width: geo.size.width)
        }
        .background { TrainingBackdrop(theme: theme) }
        // Its own scheme, so the title reads on the board's backdrop (it opens from a dark room).
        .screenScheme(theme)
        .onAppear { player.play() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { player.pause() }
        }
        .onDisappear { player.cancel() }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Button { player.stepBack() } label: {
                Image(systemName: "backward.frame.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(TrainingButtonStyle(theme: theme, prominent: false))
            .disabled(player.index == 0)
            .accessibilityLabel("Back one move")
            Button {
                player.playing ? player.pause() : player.play()
            } label: {
                Label(player.playing ? "Pause" : player.finished ? "Watch again" : "Play",
                      systemImage: player.playing ? "pause.fill" : player.finished ? "arrow.counterclockwise" : "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(TrainingButtonStyle(theme: theme))
            Button {
                player.pause()
                player.stepForward()
            } label: {
                Image(systemName: "forward.frame.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(TrainingButtonStyle(theme: theme, prominent: false))
            .disabled(player.finished)
            .accessibilityLabel("Next move")
        }
    }
}
