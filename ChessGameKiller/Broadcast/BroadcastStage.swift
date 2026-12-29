import Observation
import SwiftUI
import UIKit

/// Runs a rival's scene while it is on screen: the living painting of him and your challenger at
/// their table, in which every piece that moves in the game is moved by hand (`PuppetShow`), and
/// the weather over it, which follows the game (`BroadcastWeatherPainter`). Until the painting is
/// ready its still shows, and the game goes on as it does off the stage.
@MainActor
@Observable
final class BroadcastStage {
    /// The living painting. Nil until it is ready, and in the tests' pictures, where the still
    /// stands in.
    private(set) var puppet: PuppetPainter?
    /// Why the still is all there is: the painting's kit could not be read. Only the tap tests read
    /// it, in the mark on the challenger's name plate.
    private(set) var puppetFailure: String?
    /// The weather over the scene. Nil until it is ready, and for as long as iOS is asked to reduce
    /// motion: the scene is then as it was painted.
    private(set) var weather: BroadcastWeatherPainter?
    /// How many hoofs have come down hard: the view gives the scene a small jolt with each.
    private(set) var stamps = 0
    /// What has become of what the rival feels about the end of the game: nil while it goes on. Only the tap tests
    /// read it, in the mark on his name plate.
    private(set) var rivalsFate: PuppetProjector.Fate?

    /// Runs the living painting for this game. Nil while no scene is on.
    @ObservationIgnored private var show: PuppetShow?
    /// Seconds from the end of the game until the result's words: they wait until the ending has been
    /// seen, the loser's hand has laid his king down and he shows how he feels about it.
    @ObservationIgnored private(set) var wordsAfter = BroadcastStage.ending
    private static let ending = 3.5
    /// Whether the scene should have its weather, and whether that may flash.
    @ObservationIgnored private var wantsWeather = false
    @ObservationIgnored private var flashes = true
    @ObservationIgnored private var paused = false
    /// The parts of the screen that nothing lands on (`BroadcastGlass`).
    @ObservationIgnored private var clear: [CGRect] = []

    /// A scene's still, read once: both players at rest, shown until the living painting is ready.
    static func still(for hall: BroadcastHall) -> UIImage? { stills[hall] }

    private static let stills: [BroadcastHall: UIImage] = Dictionary(uniqueKeysWithValues: BroadcastHall.allCases.compactMap { hall in
        Bundle.main.path(forResource: hall.plate, ofType: "jpg").flatMap(UIImage.init(contentsOfFile:)).map { (hall, $0) }
    })

    // MARK: On and off the screen

    /// Whether a scene that is on screen stays there in this phase of the app. It has the real game on
    /// its table, and perhaps a hand in the middle of a move: it waits out a glance at the Control Center
    /// or at a notification just as it is (`setPaused`), and only goes when the app does.
    static func staysOpen(while phase: ScenePhase) -> Bool {
        phase == .active || phase == .inactive
    }

    /// The scene came on screen for this game.
    /// - Parameters:
    ///   - weather: whether anything moves (`setWeather`).
    ///   - flashes: whether lightning may flash.
    func begin(_ match: MatchController, weather: Bool = true, flashes: Bool = true) {
        guard show == nil, !Welcome.isUnderTest, let hall = BroadcastHall(match.setup.level) else { return }
        let show = PuppetShow(match: match, hall: hall, handsMove: weather)
        show.onReady = { [weak self, weak show] painter in
            guard let self, let show, self.show === show else { return }
            self.puppet = painter
            painter.onRival = { [weak self, weak painter] fate in
                guard let self, let painter, self.puppet === painter else { return }
                self.rivalTakesIt(fate)
            }
            self.joinWeather()
        }
        show.onFailure = { [weak self, weak show] in
            // The still stays, with its weather. Nobody's hand is waited for, so the game goes on.
            guard let self, let show, self.show === show else { return }
            self.puppetFailure = show.failure ?? "no reason given"
        }
        // Your capture: the hall's weather answers as the piece leaves the little table.
        show.onCapture = { [weak self] in self?.weather?.pieceFell() }
        // Where the rival's animal stamps in answer to it, the ground shakes.
        show.onHoof = { [weak self] in self?.hoofFell() }
        self.show = show
        show.setPaused(paused)
        setWeather(weather, flashes: flashes)
        show.begin()
    }

    /// The scene left the screen: the phone turned upright, or the game went away.
    func end() {
        show?.end()
        show = nil
        puppet = nil
        puppetFailure = nil
        rivalsFate = nil
        weather?.stop()
        weather = nil
        wantsWeather = false
    }

    /// The app left the screen or came back: the scene waits with it.
    func setPaused(_ paused: Bool) {
        self.paused = paused
        show?.setPaused(paused)
        weather?.isPaused = paused
    }

    // MARK: The weather

    /// Brings the weather over the scene, or takes it away again with iOS's Reduce Motion, which also
    /// stills the painting's hands. It keeps behind both players, wherever they lean and reach, and
    /// behind their animals (`PuppetShape`).
    func setWeather(_ on: Bool, flashes: Bool) {
        self.flashes = flashes
        weather?.flashes = flashes
        show?.setHandsMove(on)
        guard let show, on != wantsWeather else { return }
        wantsWeather = on
        guard on else {
            weather?.stop()
            weather = nil
            return
        }
        let hall = show.hall
        Task { @MainActor [weak self, weak show] in
            let kit = await Task.detached(priority: .userInitiated) { try? BroadcastWeatherPainter.Kit(hall) }.value
            // Unless the scene is gone, or the weather unwanted, by now. Without its kit the air is still.
            guard let self, let show, self.show === show, self.wantsWeather, self.weather == nil, let kit else { return }
            let weather = BroadcastWeatherPainter(kit: kit, flashes: self.flashes) { [weak self] in
                // Whose hand is not out sits still, and breathes in the cold.
                self?.puppet.map(Self.calm(of:)) ?? (nil, nil, nil)
            }
            weather.isPaused = self.paused
            // What lands on the glass keeps off the board, the buttons and the names.
            weather.clear = self.clear
            self.weather = weather
            self.joinWeather()
        }
    }

    /// How long the two of a painting, and the rival's animal, have been sitting still. One who shows what he
    /// feels does not: his mouth is no longer where it was painted. His animal stays as calm as it was.
    private static func calm(of puppet: PuppetPainter) -> BroadcastWeather.Calm {
        let rival = puppet.calmFor(.rival)
        return (puppet.isAsPainted(.player) ? puppet.calmFor(.player) : nil, puppet.isAsPainted(.rival) ? rival : nil, rival)
    }

    /// The view says where the board, the words under it, the buttons, the names and the clocks
    /// lie: whatever lands on the glass (`BroadcastGlass`) keeps off them.
    func keepClear(_ boxes: [CGRect]) {
        clear = boxes
        weather?.clear = boxes
    }

    /// Once the painting and its weather are both there, they come up together, picture by picture.
    private func joinWeather() {
        guard let puppet, let weather else { return }
        Task { @MainActor [weak self] in
            await puppet.prepare(weather)
            // Unless the scene is gone, or the weather unwanted, by now.
            guard let self, self.puppet === puppet, self.weather === weather else { return }
            puppet.bring(weather)
            self.feelWithHim()
        }
    }

    /// The hall feels with its rival. Where he has won, the King's dragons breathe fire; where he is beaten,
    /// lightning lights the Berserker's bowed head. While he waits for his film, so do they.
    private func feelWithHim() {
        switch show?.rivalFeels {
        case nil: weather?.gameGoesOn()
        case _ where rivalsFate == .late: weather?.rivalWaits()
        case let feels? where feels.glad: weather?.rivalWins(in: max(0, feels.after))
        case let feels?: weather?.rivalLoses(in: feels.after)
        }
    }

    /// Something new has become of what the rival feels.
    private func rivalTakesIt(_ fate: PuppetProjector.Fate?) {
        let waited = rivalsFate == .late
        rivalsFate = fate
        if waited || fate == .late { feelWithHim() }
    }

    /// A hoof came down.
    private func hoofFell() {
        guard let weather else { return }
        weather.hoofFell()
        stamps += 1
    }

    // MARK: Following the game

    /// What of the game the scene follows.
    struct Beat: Equatable {
        var game: Int
        /// How many moves are made. The game counts a pawn on the last rank at once; here it has moved
        /// when you have picked what it becomes, and a pawn that steps back never did.
        var ply: Int
        var over: Bool

        @MainActor
        init(_ match: MatchController) {
            game = match.gameNumber
            ply = match.game.plyCount - (match.game.pendingPromotion == nil ? 0 : 1)
            over = match.isOver
        }
    }

    /// The game moved on from `old` to `new`.
    func follow(from old: Beat, to new: Beat) {
        wordsAfter = Self.ending
        if let seen = show?.follow(from: old, to: new) { wordsAfter = max(Self.ending, seen + 0.3) }
        if new.over != old.over || new.game != old.game { feelWithHim() }
    }
}
