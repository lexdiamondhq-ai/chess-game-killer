import ChessKit
import SwiftUI

/// The stage home (Alex's pick, 2026-11-07): the Aurora home is now the one Home screen.
enum HomeStageLayout {
    static let key = "homeStage"
    static let defaultOn = true

    static func isOn(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: key) as? Bool ?? defaultOn
    }
}

/// What the stage home shows, worked out by the home.
struct HomeStageInfo {
    var upNext: HomeUpNext
    var day: HomeDailyState
    var rating: Int?
    var rankNumber: Int
    var plan: SessionPlan?
    var trainedToday: Bool
    var masterpiece: HomeMasterpiece?
    var name: String
    /// The game on the board.
    var gameFEN: String
    var todayFEN: String?
    var todaySolver: Piece.Color?
    var pieceTheme: BoardTheme
}

/// Where the stage home's taps go.
struct HomeStageActions {
    var play: () -> Void
    var change: () -> Void
    var dailyMove: () -> Void
    var coach: () -> Void
    var learn: () -> Void
    var analyze: () -> Void
    var analyzePosition: (String) -> Void
    var you: () -> Void
    var rooms: () -> Void
    /// The game of the day, told as a story: the Famous Games player (Alex, 2026-11-28).
    var famousGame: (ClassicGame) -> Void = { _ in }
}

// MARK: - The board on its stage

/// The real 3D board on a faceted stone stage, the camera circling it slowly. `dive` swoops the
/// camera down and around into the board, on the way to a board.
struct HomeStageBoard: View, Animatable {
    let stage: SculptedStage
    let look: SculptedLook
    let pieces: [Piece]
    let black: Bool
    /// The rival's colored light hovering over the board. Nil for none: the board in its own
    /// even light, as on the Aurora home.
    let light: UIColor?
    let leaning: Bool
    let plinth: UIColor?
    let still: Bool
    var dive: CGFloat
    /// How much farther back the camera sits than usual, so the whole board, its corners swinging
    /// as it turns, stays inside the view (the Aurora home, where nothing may cut it off).
    var pullBack: Float = 0
    /// The board's own time: it stops with `still` and goes on from there, so the board holds
    /// its angle under Settings, Analyze or New game instead of snapping back to its start.
    @State private var clock: HomeOrbitClock

    init(stage: SculptedStage, look: SculptedLook, pieces: [Piece], black: Bool, light: UIColor?,
         leaning: Bool, plinth: UIColor?, still: Bool, dive: CGFloat, pullBack: Float = 0) {
        self.stage = stage
        self.look = look
        self.pieces = pieces
        self.black = black
        self.light = light
        self.leaning = leaning
        self.plinth = plinth
        self.still = still
        self.dive = dive
        self.pullBack = pullBack
        _clock = State(initialValue: HomeOrbitClock(startsStill: still))
    }

    var animatableData: CGFloat {
        get { dive }
        set { dive = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { context in
                let time: Double = clock.time(at: context.date.timeIntervalSinceReferenceDate)
                HomeHeroBoard(stage: stage, look: look, pieces: pieces,
                              camera: Self.camera(size: geo.size, time: time, dive: dive, black: black,
                                                  pullBack: pullBack),
                              presence: light.map { HomeWindowBoard.presence($0, arrival: 0, leaning: leaning) },
                              plinth: plinth)
            }
        }
        .onChange(of: still) { _, stops in
            let now: Double = Date.now.timeIntervalSinceReferenceDate
            if stops { clock.stop(at: now) } else { clock.go(at: now) }
        }
    }

    /// About two minutes a turn, high enough to see the whole board, the stage cut by the edges.
    static func camera(size: CGSize, time: Double, dive: CGFloat, black: Bool,
                       pullBack: Float = 0) -> SculptedCamera {
        let d = Float(min(max(dive, 0), 1))
        let ease: Float = d * d * (3 - 2 * d)
        let orbit = Float((time * 0.05).truncatingRemainder(dividingBy: 2 * Double.pi))
        var camera = SculptedCamera()
        camera.fieldOfView = 26 * .pi / 180
        camera.aspect = Float(size.width / max(size.height, 1))
        camera.azimuth = -0.35 + orbit + 1.8 * ease + (black ? Float.pi : 0)
        camera.elevation = (40 + 42 * ease) * .pi / 180
        camera.distance = 25 + pullBack - 13 * ease
        camera.focus = SIMD3<Float>(0, -1.2 * (1 - ease), 0)
        return camera
    }
}

/// A button sinks a little under the finger, and a light tick answers the touch.
struct HomeStagePress: ButtonStyle {
    /// Off for a button whose panel already answers with a thump of its own as it opens.
    var ticks = true

    func makeBody(configuration: Configuration) -> some View {
        HomeStagePressBody(label: configuration.label, pressed: configuration.isPressed, ticks: ticks)
    }
}

private struct HomeStagePressBody<Label: View>: View {
    let label: Label
    let pressed: Bool
    let ticks: Bool

    @AppStorage("haptics") private var hapticsOn = true

    var body: some View {
        label
            .scaleEffect(pressed ? 0.95 : 1)
            .animation(Motion.press, value: pressed)
            .onChange(of: pressed) { _, now in DNATapProbe.note("button pressed: \(now)") }
            .sensoryFeedback(.impact(weight: .light), trigger: pressed) { _, down in down && ticks && hapticsOn }
    }
}
