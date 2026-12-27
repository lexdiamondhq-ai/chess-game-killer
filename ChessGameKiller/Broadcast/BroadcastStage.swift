import ChessKit
import Observation
import QuartzCore
import SwiftUI
import UIKit

/// Runs the King's hall while it is on screen: plays each figure's films one after another,
/// and follows the game. Your move sends the challenger's hand out; the King's move waits for
/// his own hand to reach the piece before it lands on the board; a capture of his brings the
/// storm; the end of the game plays the two endings. The script says which film; this plays it.
/// The Cub's forest and the other rivals' scenes run the same way with their own films
/// (`BroadcastHall`).
@MainActor
@Observable
final class BroadcastStage {
    /// One figure and the film it is playing.
    @MainActor
    final class Track {
        let figure: BroadcastClip.Figure
        let view: BroadcastFilmView
        private(set) var clip: BroadcastClip?
        private(set) var startedAt: CFTimeInterval = 0
        /// Plays when the current film ends, in place of an idle one.
        var upNext: BroadcastClip?

        init(figure: BroadcastClip.Figure, view: BroadcastFilmView) {
            self.figure = figure
            self.view = view
        }

        /// Seconds until the film on show hands over to the next: nothing for an idle film,
        /// which can be cut.
        var busyFor: Double {
            guard let clip, clip.isReach else { return 0 }
            return max(0, BroadcastScript.handover - (CACurrentMediaTime() - startedAt))
        }

        /// Seconds until his hand is home again, if it is out over the board: a film cut sooner makes
        /// it jump. Only a move taken back can ask for that.
        var handIsHomeIn: Double {
            guard let home = clip?.home else { return 0 }
            return max(0, home - (CACurrentMediaTime() - startedAt))
        }

        /// Whether the film played. A film missing from the bundle leaves the last one on show.
        /// - Parameter onShow: called as it comes up (`BroadcastFilmView.show`).
        @discardableResult
        func play(_ clip: BroadcastClip, onShow: (() -> Void)? = nil) -> Bool {
            guard let url = Bundle.main.url(forResource: clip.resource, withExtension: "mp4") else { return false }
            self.clip = clip
            startedAt = CACurrentMediaTime()
            view.show(url, clip: clip, fade: BroadcastScript.fade, handover: clip.holds ? nil : clip.handover, onShow: onShow)
            return true
        }
    }

    /// The figures' film views, once the scene is running. Nil before, and in the tests'
    /// pictures, where the still plate stands in.
    private(set) var king: Track?
    private(set) var knight: Track?
    /// The weather over the films, which follows the game (`BroadcastWeather`). Nil until it is
    /// ready, and for as long as iOS is asked to reduce motion: the scene is then as it was filmed.
    private(set) var weather: BroadcastWeatherPainter?
    /// The dragons' wing beats, laid over the top of the King's films when there is no weather: it
    /// draws them itself. Nil if its film or mask is missing: the dragons then hold still, as painted.
    private(set) var sky: BroadcastFilmView?
    /// How many hoofs have come down hard: the view gives the scene a small jolt with each.
    private(set) var stamps = 0
    /// The living painting, in the films' place, when it is switched on and the hall has its kit
    /// (`PuppetKit.isOn`). Nil until it is ready, and always while the films play.
    private(set) var puppet: PuppetPainter?
    /// Why this scene plays its films though the living painting was asked for: its kit could not
    /// be read. Only the tap tests read it, in the mark on the challenger's name plate.
    private(set) var puppetFailure: String?

    /// Whose scene this is, from the game's rival.
    @ObservationIgnored private(set) var hall: BroadcastHall = .ashenKing
    @ObservationIgnored private var script = BroadcastScript()
    @ObservationIgnored private weak var match: MatchController?
    /// Bumps whenever the scene starts, stops or a new game begins, so timers from before stop.
    @ObservationIgnored private var run = 0
    /// When the King may next put his hand out: after the challenger's move is down, and
    /// after the storm has had its moment.
    @ObservationIgnored private var kingFreeAt: CFTimeInterval = 0
    /// When the answer to your capture breaks, while it is still to come. A move taken back takes
    /// it along.
    @ObservationIgnored private var stormAt: CFTimeInterval?
    /// The endings are playing, or waiting on the last move's film.
    @ObservationIgnored private var ended = false
    /// Seconds from the end of the game until the result's words: the ending plays first. In a living
    /// painting they wait until the loser's hand has laid his king down.
    @ObservationIgnored private(set) var wordsAfter = BroadcastStage.ending
    private static let ending = 3.5
    /// The dragons' film is on show: not during a storm or an ending, where the sky is the King's.
    @ObservationIgnored private var skyShown = false
    /// Whether the scene should have its weather, and whether that may flash.
    @ObservationIgnored private var wantsWeather = false
    @ObservationIgnored private var flashes = true
    @ObservationIgnored private var paused = false
    /// The parts of the screen that nothing lands on (`BroadcastGlass`).
    @ObservationIgnored private var clear: [CGRect] = []
    /// Runs the living painting for this game, in place of everything the films do (`PuppetShow`).
    @ObservationIgnored private var show: PuppetShow?
    /// The living painting's kit could not be read: this scene plays its films after all.
    @ObservationIgnored private var puppetFailed = false

    /// The King's hall's still, shown until the films are playing.
    static var plate: UIImage? { still(for: .ashenKing) }

    /// The still both figures start from in a scene, read once.
    static func still(for hall: BroadcastHall) -> UIImage? { stills[hall] }

    private static let stills: [BroadcastHall: UIImage] = Dictionary(uniqueKeysWithValues:
        BroadcastHall.allCases.compactMap { hall in image(hall.plate, "jpg").map { (hall, $0) } })

    private static func image(_ name: String, _ type: String) -> UIImage? {
        Bundle.main.path(forResource: name, ofType: type).flatMap(UIImage.init(contentsOfFile:))
    }

    /// The challenger's shape, and the strips of table that can be added to it.
    private static func masks(_ hall: BroadcastHall) -> [UIImage] {
        hall.masks.compactMap { image($0, "png") }
    }

    private static let skyURL = Bundle.main.url(forResource: BroadcastScript.skyFilm, withExtension: "mp4")

    // MARK: On and off the screen

    /// Whether a hall that is on screen stays there in this phase of the app. The films' halls close as
    /// soon as the app is not in front, and open again on their still. A living painting has the real game
    /// on its table, and perhaps a hand in the middle of a move: it waits out a glance at the Control Center
    /// or at a notification just as it is (`setPaused`), and only goes when the app does.
    static func staysOpen(_ hall: BroadcastHall, while phase: ScenePhase, defaults: UserDefaults = .standard) -> Bool {
        phase == .active || (phase == .inactive && PuppetKit.isOn(for: hall, defaults: defaults))
    }

    /// The scene came on screen for this game.
    /// - Parameters:
    ///   - weather: whether what lies behind the players moves (`setWeather`).
    ///   - flashes: whether lightning may flash.
    func begin(_ match: MatchController, weather: Bool = true, flashes: Bool = true) {
        guard king == nil, show == nil, !Welcome.isUnderTest, let hall = BroadcastHall(match.setup.level) else { return }
        // Switched on, and with its kit in the app, the hall is a living painting, not films.
        if !puppetFailed, PuppetKit.isOn(for: hall) {
            beginLiving(match, in: hall, weather: weather, flashes: flashes)
            return
        }
        let masks = Self.masks(hall)
        // Without his mask the challenger's film would cover the King: better the King alone.
        guard masks.count == hall.masks.count else { return }
        self.hall = hall
        script = BroadcastScript(hall: hall)
        self.match = match
        run += 1
        ended = false
        kingFreeAt = 0
        let king = Track(figure: .king, view: BroadcastFilmView())
        let knight = Track(figure: .knight, view: BroadcastFilmView(masks: masks))
        king.view.onEnd = { [weak self, weak king] in
            guard let self, let king else { return }
            self.filmEnded(king)
        }
        knight.view.onEnd = { [weak self, weak knight] in
            guard let self, let knight else { return }
            self.filmEnded(knight)
        }
        king.view.onStamp = { [weak self] in self?.hoofFell() }
        self.king = king
        self.knight = knight
        skyShown = false
        setWeather(weather, flashes: flashes)
        if !wantsWeather { bringDragons() }
        // The King's move waits for his hand.
        match.rivalStage = { [weak self] uci in
            await self?.kingActs(uci)
        }
        // The challenger first: the King's film has an empty chair where he sits, so his own
        // film is up, over the still plate, before the King's fades in under it.
        if match.isOver {
            playEnding(after: 0, kingAfter: Self.kingFollows)
            return
        }
        knight.play(BroadcastScript.opening(.knight, in: hall))
        let run = self.run
        Task { @MainActor [weak self] in
            await BroadcastStage.pause(BroadcastStage.kingFollows)
            // Unless his hand is already out: a move he had chosen as the phone turned.
            guard let self, self.run == run, let king = self.king, king.clip == nil else { return }
            self.play(BroadcastScript.opening(.king, in: self.hall), onKing: king)
        }
    }

    /// How long after the challenger's first film the King's starts.
    private static let kingFollows: Double = 0.4

    /// The scene left the screen: the phone turned upright, or the game went away.
    func end() {
        run += 1
        match?.rivalStage = nil
        match = nil
        king?.view.stop()
        knight?.view.stop()
        king = nil
        knight = nil
        dropDragons()
        weather?.stop()
        weather = nil
        wantsWeather = false
        show?.end()
        show = nil
        puppet = nil
        puppetFailed = false
        puppetFailure = nil
    }

    /// The app left the screen or came back: the films wait with it.
    func setPaused(_ paused: Bool) {
        self.paused = paused
        show?.setPaused(paused)
        king?.view.setPaused(paused)
        knight?.view.setPaused(paused)
        sky?.setPaused(paused)
        weather?.isPaused = paused
    }

    // MARK: The weather

    /// Brings the weather over the films, or takes it away again (iOS's Reduce Motion).
    func setWeather(_ on: Bool, flashes: Bool) {
        self.flashes = flashes
        weather?.flashes = flashes
        if show != nil { return setLivingWeather(on) }
        guard let king, on != wantsWeather else { return }
        wantsWeather = on
        guard on else {
            weather?.stop()
            weather = nil
            bringDragons()
            return
        }
        let hall = self.hall
        Task { @MainActor [weak self, weak king] in
            let kit = await Task.detached(priority: .userInitiated) { try? BroadcastWeatherPainter.Kit(hall) }.value
            // Unless the scene is gone, or the weather unwanted, by now.
            guard let self, let king, self.king === king, self.wantsWeather, self.weather == nil else { return }
            guard let kit else {
                self.bringDragons()
                return
            }
            let weather = BroadcastWeatherPainter(kit: kit, flashes: self.flashes) { [weak self] in
                self?.films ?? BroadcastWeather.Films()
            }
            weather.isPaused = self.paused
            weather.clear = self.clear
            self.weather = weather
            self.dropDragons()
        }
    }

    /// The view says where the board, the words under it, the buttons, the names and the clocks
    /// lie: whatever lands on the glass (`BroadcastGlass`) keeps off them.
    func keepClear(_ boxes: [CGRect]) {
        clear = boxes
        weather?.clear = boxes
    }

    /// What the films show just now, for the weather.
    private var films: BroadcastWeather.Films {
        guard let king, let knight else { return BroadcastWeather.Films() }
        return BroadcastWeather.Films(hall: hall, knight: knight.view.shown, there: knight.view.presence, rival: king.view.shown)
    }

    /// A hoof came down, in the rival's film or in the living painting.
    private func hoofFell() {
        guard let weather else { return }
        weather.hoofFell()
        stamps += 1
    }

    /// The dragons' own film over the King's, for a scene without the weather.
    private func bringDragons() {
        guard hall.hasSky, sky == nil, let mask = Self.image("broadcast-sky-mask", "png"), Self.skyURL != nil else { return }
        let sky = BroadcastFilmView(masks: [mask])
        sky.onEnd = { [weak self] in self?.skyLoops() }
        sky.setPaused(paused)
        self.sky = sky
        skyShown = false
        if let clip = king?.clip { setSky(shown: !clip.ownsSky) }
    }

    private func dropDragons() {
        sky?.stop()
        sky = nil
        skyShown = false
    }

    // MARK: The living painting

    /// The scene came on screen as a living painting: no films. `PuppetShow` reads the kit, feeds
    /// the game's moves to the scene and lets the rival's move land with his hand.
    private func beginLiving(_ match: MatchController, in hall: BroadcastHall, weather: Bool, flashes: Bool) {
        self.hall = hall
        self.match = match
        run += 1
        let show = PuppetShow(match: match, hall: hall, handsMove: weather)
        show.onReady = { [weak self, weak show] painter in
            guard let self, let show, self.show === show else { return }
            self.puppet = painter
            self.joinWeather()
        }
        show.onFailure = { [weak self, weak show] in
            // The kit could not be read: the films, as ever.
            guard let self, let show, self.show === show, let match = self.match else { return }
            let weather = self.wantsWeather, flashes = self.flashes
            let reason = show.failure ?? "no reason given"
            self.end()
            self.puppetFailed = true
            self.puppetFailure = reason
            self.begin(match, weather: weather, flashes: flashes)
        }
        // Your capture: the hall's weather answers as the piece leaves the little table.
        show.onCapture = { [weak self] in self?.weather?.pieceFell(strikes: true) }
        // Where the rival's animal stamps in answer to it, the ground shakes as in his films.
        show.onHoof = { [weak self] in self?.hoofFell() }
        self.show = show
        setWeather(weather, flashes: flashes)
        show.begin()
    }

    /// How long the calm films ("think") are, in seconds.
    private static let calmFilm = 10.0

    /// The weather over the living painting, or none with iOS's Reduce Motion, which also stills
    /// the painting's hands. It keeps behind both players, wherever they lean and reach, and behind
    /// their animals (`PuppetShape`).
    private func setLivingWeather(_ on: Bool) {
        show?.setHandsMove(on)
        guard let show, on != wantsWeather else { return }
        wantsWeather = on
        guard on else {
            weather?.stop()
            weather = nil
            return
        }
        let hall = self.hall
        Task { @MainActor [weak self, weak show] in
            let kit = await Task.detached(priority: .userInitiated) { try? BroadcastWeatherPainter.Kit(hall, living: true) }.value
            // Unless the scene is gone, or the weather unwanted, by now. Without its kit the hall is still.
            guard let self, let show, self.show === show, self.wantsWeather, self.weather == nil, let kit else { return }
            let weather = BroadcastWeatherPainter(kit: kit, flashes: self.flashes) { [weak self] in
                var films = BroadcastWeather.Films(hall: hall, knight: [], there: 1, rival: [])
                // While nobody's hand is out they sit as in their calm films, and breathe in the cold as there.
                let calm = self?.puppet?.calmFor.map { $0.truncatingRemainder(dividingBy: Self.calmFilm) }
                films.calm = (calm, calm)
                return films
            }
            weather.isPaused = self.paused
            // What lands on the glass keeps off the board, the buttons and the names.
            weather.clear = self.clear
            self.weather = weather
            self.joinWeather()
        }
    }

    /// Once the painting and its weather are both there, they come up together, picture by picture.
    private func joinWeather() {
        guard let puppet, let weather else { return }
        Task { @MainActor [weak self] in
            await puppet.prepare(weather)
            // Unless the scene is gone, or the weather unwanted, by now.
            guard let self, self.puppet === puppet, self.weather === weather else { return }
            puppet.bring(weather)
        }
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
        if let show {
            if let seen = show.follow(from: old, to: new) { wordsAfter = max(Self.ending, seen + 0.3) }
            return
        }
        guard let match, king != nil else { return }
        if new.game != old.game {
            newGame()
        } else if new.ply > old.ply, let played = match.game.lastPlayed {
            moveLanded(played, in: match)
        } else if new.ply < old.ply {
            moveTakenBack()
        }
        if new.over, !old.over || new.game != old.game { gameEnded() }
    }

    private func newGame() {
        run += 1
        ended = false
        kingFreeAt = 0
        stormAt = nil
        king?.upNext = nil
        knight?.upNext = nil
        // Back from an ending that the rival's film played alone.
        knight?.view.setAside(false, over: 0)
        if let king { play(BroadcastScript.opening(.king, in: hall), onKing: king) }
        knight?.play(BroadcastScript.opening(.knight, in: hall))
    }

    private func moveLanded(_ played: PlayedMove, in match: MatchController) {
        guard !ended else { return }
        if match.game.humanColors.contains(played.color) {
            let taken = played.isCapture ? match.game.captureEvents.last?.piece.kind : nil
            let answer = taken != nil && !match.isOver && hall != .ashenKing ? script.answer() : nil
            let cue = BroadcastScript.playerMoved(uci: played.uci, color: played.color, captured: taken,
                                                  endsGame: match.isOver, in: hall, answer: answer)
            perform(cue)
        } else if played.isCapture {
            // His hand is already on the piece (`kingActs`); what follows is his satisfaction.
            king?.upNext = .king("pleased", in: hall)
            // The challenger feels it, unless that move ended the game: then the endings follow.
            guard !match.isOver, let knight else { return }
            let wince = BroadcastClip.knight("wince", in: hall)
            if knight.busyFor > 0 {
                knight.upNext = wince
            } else {
                knight.play(wince)
            }
        }
    }

    /// You took a move back. A hand that is out goes home and an animal that has begun finishes, so
    /// nothing is cut off in the middle, but nothing more comes of it.
    private func moveTakenBack() {
        knight?.upNext = nil
        guard let king else { return }
        king.upNext = nil
        if stormAt != nil {
            stormAt = nil
            kingFreeAt = 0
        }
        kingFreeAt = max(kingFreeAt, CACurrentMediaTime() + king.handIsHomeIn)
    }

    /// The challenger makes the player's move, and the storm answers a capture.
    private func perform(_ cue: BroadcastCue) {
        guard let knight else { return }
        let now = CACurrentMediaTime()
        let cue = cue.after(busy: kingFreeAt - now)
        knight.upNext = cue.then
        // Still out for a move that was taken back, his hand makes this one too.
        if knight.handIsHomeIn == 0 { knight.play(cue.reach) }
        kingFreeAt = now + cue.kingWaits
        guard let storm = cue.storm else { return }
        let run = self.run, breaks = now + cue.stormAfter
        stormAt = breaks
        Task { @MainActor [weak self] in
            await BroadcastStage.pause(cue.stormAfter)
            guard let self, self.run == run, self.stormAt == breaks, !self.ended, let king = self.king else { return }
            self.stormAt = nil
            king.upNext = cue.stormThen
            self.play(storm, onKing: king)
            self.weather?.pieceFell(strikes: !storm.strikesItself)
            // Lightning over both sides: the challenger's half of it, from the same moment.
            if let knightStorm = cue.knightStorm, let knight = self.knight {
                knight.upNext = nil
                knight.play(knightStorm)
            }
        }
    }

    /// The King has chosen his move. His hand goes out, once the challenger's is back and the
    /// sky has settled; this returns as his hand reaches the piece, and the move lands.
    private func kingActs(_ uci: String) async {
        guard let match, king != nil else { return }
        let run = self.run
        let side = match.game.activeColor
        let heldClock = match.clock?.running == side
        if heldClock { match.clock?.hold() }
        defer {
            if heldClock, !match.isSuspended, let clock = match.clock, clock.held {
                let next: Piece.Color? = (!match.game.isGameOver && match.game.plyCount > 0) ? match.game.activeColor : nil
                clock.release(next)
            }
        }
        let wait = kingFreeAt - CACurrentMediaTime()
        if wait > 0 { await BroadcastStage.pause(wait, while: { [weak self] in self?.run == run }) }
        guard self.run == run, !Task.isCancelled, !ended, let king else { return }
        let color = match.game.sideToMove
        let cue = BroadcastScript.kingMoves(uci: uci, color: color,
                                            captures: BroadcastScript.captures(uci: uci, in: match.game), in: hall)
        king.upNext = nil
        guard play(cue.reach, onKing: king), let touch = cue.reach.touch else { return }
        await BroadcastStage.pause(touch, while: { [weak self] in self?.run == run })
    }

    private func gameEnded() {
        guard !ended else { return }
        ended = true
        // The last move's film plays out first: the hand comes back, then the ending.
        playEnding(after: max(king?.busyFor ?? 0, knight?.busyFor ?? 0))
    }

    private func playEnding(after delay: Double, kingAfter: Double = 0) {
        ended = true
        guard let match else { return }
        let playerWon = match.winner.map { match.game.humanColors.contains($0) }
        guard let ending = BroadcastScript.ending(playerWon: playerWon, in: hall) else {
            // A draw: both sit on.
            ended = false
            if king?.clip == nil, let knight {
                knight.play(BroadcastScript.opening(.knight, in: hall))
                let run = self.run
                Task { @MainActor [weak self] in
                    await BroadcastStage.pause(kingAfter)
                    guard let self, self.run == run, let king = self.king, king.clip == nil else { return }
                    self.play(BroadcastScript.opening(.king, in: self.hall), onKing: king)
                }
            }
            return
        }
        king?.upNext = nil
        knight?.upNext = nil
        let run = self.run
        Task { @MainActor [weak self] in
            if delay > 0 { await BroadcastStage.pause(delay) }
            guard let self, self.run == run, let king = self.king, let knight = self.knight else { return }
            guard let knightEnding = ending.knight else {
                // The rival's ending holds both of them: it starts on the still pose, the same
                // picture the knight's film rests on, and his film fades away over it, but not
                // before it is there: the rival's other films know nothing of him.
                self.play(ending.king, onKing: king) { [weak knight] in
                    knight?.view.setAside(true, over: 0.5)
                }
                return
            }
            knight.play(knightEnding)
            if kingAfter > 0 { await BroadcastStage.pause(kingAfter) }
            guard self.run == run else { return }
            self.play(ending.king, onKing: king)
        }
    }

    // MARK: Playing

    private func filmEnded(_ track: Track) {
        guard let clip = track.clip, !clip.holds else { return }
        let next = track.upNext ?? script.idle(track.figure)
        track.upNext = nil
        if track.figure == .knight {
            track.play(next)
        } else {
            play(next, onKing: track)
        }
    }

    /// Plays one of the King's films. The dragons beat their wings over all of them but the
    /// ones where the sky is his own (the storms, the endings): for those they stand aside,
    /// and they come back with the film after, which starts as theirs does, on the still pose.
    @discardableResult
    private func play(_ clip: BroadcastClip, onKing king: Track, onShow: (() -> Void)? = nil) -> Bool {
        guard king.play(clip, onShow: onShow) else { return false }
        setSky(shown: !clip.ownsSky)
        return true
    }

    private func setSky(shown: Bool) {
        guard let sky, shown != skyShown else { return }
        skyShown = shown
        sky.setAside(!shown, over: 0.3)
        if shown { skyLoops() }
    }

    /// The dragons' film from its start: now, and again each time it comes round.
    private func skyLoops() {
        guard skyShown, let sky, let url = Self.skyURL else { return }
        sky.show(url, fade: BroadcastScript.fade, handover: BroadcastScript.handover)
    }

    /// Waits, in short steps, for as long as `going` holds.
    private static func pause(_ seconds: Double, while going: @MainActor () -> Bool = { true }) async {
        let until = CACurrentMediaTime() + seconds
        while going(), !Task.isCancelled {
            let left = until - CACurrentMediaTime()
            guard left > 0 else { return }
            try? await Task.sleep(for: .seconds(min(left, 0.1)))
        }
    }
}
