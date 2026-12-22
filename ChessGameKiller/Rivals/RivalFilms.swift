import AVFoundation
import Observation
import SwiftUI

/// Each rival's welcome film, its last frame as the card, and the theme that plays under the
/// game (Alex, 2026-11-07: "These are good, let's place in app"). Films and themes are bundled
/// in Rivals/Films: `rival-<slug>-film.mp4` (9:16, about ten seconds, sound mixed in),
/// `rival-<slug>-card.jpg` (the film's last frame) and `rival-<slug>-theme.mp3` (a one minute loop
/// of the same score, quieter, for the game).
struct RivalFilm {
    let rival: Rival
    /// Seconds into the film where the rival meets your eyes and the score hits: the title card
    /// rises just after.
    let beat: Double
    /// The film's name: "Out of the birches".
    let title: String
    /// One line on how the rival plays.
    let lore: String

    var level: MatchController.Level { rival.level }

    /// "I" to "VI", the Apprentice's first.
    var numeral: String {
        let numerals = ["I", "II", "III", "IV", "V", "VI"]
        return numerals[min(level.place, numerals.count - 1)]
    }

    var filmURL: URL? { Bundle.main.url(forResource: "rival-\(rival.slug)-film", withExtension: "mp4") }
    var themeURL: URL? { Bundle.main.url(forResource: "rival-\(rival.slug)-theme", withExtension: "mp3") }
    /// The film's still, read from the app once: the hall asks for it on every redraw, and
    /// reading a 900 by 1600 picture each time cost frames as the cards were swiped.
    var cardImage: UIImage? {
        let name = "rival-\(rival.slug)-card"
        if let kept = Self.stills.object(forKey: name as NSString) { return kept }
        guard let image = Bundle.main.path(forResource: name, ofType: "jpg").flatMap(UIImage.init(contentsOfFile:)) else { return nil }
        Self.stills.setObject(image, forKey: name as NSString)
        return image
    }
    /// The rival's cut-out, the same size and place as the still: clear where the rival is and
    /// solid everywhere else, so Home's weather can fall behind them (HomeRivalWeather).
    var cutImage: UIImage? {
        let name = "rival-\(rival.slug)-cut"
        if let kept = Self.stills.object(forKey: name as NSString) { return kept }
        guard let image = Bundle.main.path(forResource: name, ofType: "png").flatMap(UIImage.init(contentsOfFile:)) else { return nil }
        Self.stills.setObject(image, forKey: name as NSString)
        return image
    }
    private static let stills = NSCache<NSString, UIImage>()

    /// The rival before this one on the ladder, nil for the Apprentice.
    var previous: Rival? {
        MatchController.Level(rawValue: level.rawValue - 1)?.rival
    }

    static func of(_ level: MatchController.Level) -> RivalFilm {
        let rival = level.rival
        switch level {
        case .novice:
            return RivalFilm(rival: rival, beat: 7.0, title: "By lantern light",
                             lore: "Writes down every move. Runs before the fight begins.")
        case .beginner:
            return RivalFilm(rival: rival, beat: 3.9, title: "Out of the birches",
                             lore: "Wears the fox. Still learning the hunt.")
        case .casual:
            return RivalFilm(rival: rival, beat: 3.5, title: "Out of the snow",
                             lore: "Wears the wolf. Knows the trail, then loses the scent.")
        case .club:
            return RivalFilm(rival: rival, beat: 4.3, title: "Through the storm",
                             lore: "Wears the bear. Charges in, then slips when it counts.")
        case .expert:
            return RivalFilm(rival: rival, beat: 4.0, title: "Down from the throne",
                             lore: "Wears the lion. Rules by the hammer, and never yields a square.")
        case .grandmaster:
            return RivalFilm(rival: rival, beat: 4.6, title: "The storm throne",
                             lore: "Crowned in bone and ash. Plays the masters' moves, then the machine's.")
        }
    }

    static let all: [RivalFilm] = MatchController.Level.allCases.map(of)
}

/// The rivals whose welcome film you've seen. Home's Play shows the film every time now
/// (Alex, 2026-11-09); this only keeps the record.
enum RivalIntros {
    static let key = "rivals.introsSeen"

    static func seen(_ level: MatchController.Level, defaults: UserDefaults = .standard) -> Bool {
        (defaults.stringArray(forKey: key) ?? []).contains(level.rival.slug)
    }

    static func mark(_ level: MatchController.Level, defaults: UserDefaults = .standard) {
        var all = defaults.stringArray(forKey: key) ?? []
        guard !all.contains(level.rival.slug) else { return }
        all.append(level.rival.slug)
        defaults.set(all, forKey: key)
    }
}

/// The best Home rating (`HomeLadder.yourRating`) the player has ever reached, kept so a rival
/// it opened stays open when the rating later dips.
enum RivalRatingReached {
    static let key = "rivals.bestRating"

    static func best(_ defaults: UserDefaults = .standard) -> Int {
        defaults.integer(forKey: key)
    }

    /// Raises the saved best to the rating these games give, if it is higher.
    static func note(_ games: [SavedGame], defaults: UserDefaults = .standard) {
        let start = HomeLadder.savedStart(defaults)
        guard let rating = HomeLadder(games: games, start: start).yourRating,
              rating > best(defaults) else { return }
        defaults.set(rating, forKey: key)
    }
}

/// Who you may face. The Apprentice and the Cub are always open: the Apprentice came later (2026-12-06), in
/// front of a Cub everyone could already play, and nobody who played the Cub then should find him
/// locked now. Every other rival opens once you beat the one
/// before it (Alex, 2026-11-08), or once your best Home rating reaches its own (Alex, 2026-11-28);
/// a rating never opens the Ashen King, who still waits for a win over the Lionheart. The
/// welcome's pick opens every rival up to it, and Premium opens them all. A win is read from the
/// rivals you have beaten (`RivalBoardsEarned`), which keeps wins saved under a rival's former
/// name ("The 1600s").
struct RivalLadder {
    /// Lowercased names of every opponent beaten.
    let beatenNames: Set<String>
    /// The rival the welcome picked for the first game, from how much chess the player said
    /// they had played. Every rival up to it is open from the start, so the welcome's promise
    /// ("First rival: The Lionheart") holds past that first game, and a club player needn't
    /// beat three weaker rivals before meeting the one they were given. The Cub for a new
    /// player, and the climb above the start still goes one rival at a time.
    var start: MatchController.Level = .novice
    /// Every rival open, no climb: Premium players, and the app's own test builds (Alex,
    /// 2026-11-08: "should we open it all to premium users?").
    var allOpen = false
    /// The best Home rating the player has reached. A rival opens once it reaches that rival's
    /// rating, even if the one before was never beaten, so a player who got better needn't climb
    /// through every weaker rival (Alex, 2026-11-28: "Your rating opens rivals"). The Ashen King
    /// is never opened this way: he still waits for a win over the Lionheart.
    var bestRating: Int = 0

    init(beatenNames: Set<String>, start: MatchController.Level = .novice, allOpen: Bool = false,
         bestRating: Int = 0) {
        self.beatenNames = beatenNames
        self.start = start
        self.allOpen = allOpen
        self.bestRating = bestRating
    }

    init(defaults: UserDefaults = .standard) {
        self.init(beatenNames: RivalBoardsEarned.names(defaults), start: Self.savedStart(defaults),
                  allOpen: Self.opensEverything(defaults), bestRating: RivalRatingReached.best(defaults))
    }

    /// The rating that opens this rival without beating the one before: its own rating. Nil for
    /// the Cub (always open) and the Ashen King (only a win over the Lionheart opens him).
    static func ratingThatOpens(_ level: MatchController.Level) -> Int? {
        switch level {
        case .novice, .beginner, .grandmaster: return nil
        default: return level.rating
        }
    }

    /// What opens a locked rival, for its lock: "Beat the hunter or reach 1600", or just
    /// "Beat the lionheart" for the Ashen King. `name` is how the rival before is written there.
    static func lockWords(_ level: MatchController.Level, beat name: String) -> String {
        guard let rating = ratingThatOpens(level) else { return "Beat \(name)" }
        return "Beat \(name) or reach \(rating)"
    }

    /// The same, for the rival after `previous`.
    static func lockWords(after previous: Rival, beat name: String) -> String {
        let next = MatchController.Level(rawValue: previous.level.rawValue + 1) ?? .grandmaster
        return lockWords(next, beat: name)
    }

    /// Where the welcome's pick is kept.
    static let startKey = "rivals.startLevel"

    static func savedStart(_ defaults: UserDefaults) -> MatchController.Level {
        (defaults.object(forKey: startKey) as? Int).flatMap { MatchController.Level(rawValue: $0) } ?? .novice
    }

    /// Remembers the rival the welcome picked. A weaker pick on a replayed welcome never
    /// locks a rival again.
    static func noteStart(_ level: MatchController.Level, _ defaults: UserDefaults = .standard) {
        guard level.rawValue > savedStart(defaults).rawValue else { return }
        defaults.set(level.rawValue, forKey: startKey)
    }

    /// Reactive ladder for SwiftUI views: tracks `Premium.shared.isPremium` so buying or
    /// restoring Premium unlocks every rival on already-open screens immediately.
    @MainActor
    static func live(_ defaults: UserDefaults = .standard) -> RivalLadder {
        var ladder = RivalLadder(defaults: defaults)
        if defaults === UserDefaults.standard, Premium.shared.isPremium {
            ladder.allOpen = true
        }
        return ladder
    }

    /// Premium (remembered at launch, as Premium itself reads it) opens every rival. Debug
    /// builds put on the phone from the Mac do too, so every rival can be tried; tests don't
    /// (and UI tests that pass `-premium NO` keep the real ladder locks).
    static func opensEverything(_ defaults: UserDefaults) -> Bool {
        if defaults.bool(forKey: Premium.activeKey) { return true }
        #if DEBUG
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return false }
        return defaults.string(forKey: "premium") == nil
        #else
        return false
        #endif
    }

    /// The first rival that must be beaten before the next one opens: the Cub (the Apprentice before
    /// him is a first step, never a lock), so every rival
    /// waits until the one before it is beaten (Alex, 2026-11-08: "must beat the previous rival
    /// before moving on to the next").
    static let gate: MatchController.Level = .beginner

    func beaten(_ rival: Rival) -> Bool {
        beatenNames.contains(rival.name.lowercased())
            || rival.pastNames.contains { beatenNames.contains($0.lowercased()) }
    }

    func isOpen(_ level: MatchController.Level) -> Bool {
        if let rating = Self.ratingThatOpens(level), bestRating >= rating { return true }
        guard !allOpen, level.rawValue > max(Self.gate.rawValue, start.rawValue),
              let previous = MatchController.Level(rawValue: level.rawValue - 1) else { return true }
        return beaten(previous.rival)
    }

    /// The rival the hall opens on: the first open one not yet beaten, counting from where the
    /// climb started (the rivals below the welcome's pick were passed over, not lost to), or
    /// the strongest open one. Someone who has beaten a rival above the Apprentice is past him and is
    /// never sent back to him.
    var current: MatchController.Level {
        let open = MatchController.Level.allCases.filter(isOpen)
        let climbed = MatchController.Level.allCases.contains { $0 != .novice && beaten($0.rival) }
        let unbeaten = open.filter { !beaten($0.rival) && !($0 == .novice && climbed) }
        return unbeaten.first { $0.rawValue >= start.rawValue } ?? unbeaten.first ?? open.last ?? .novice
    }
}

/// The rival's theme under the game. The sound boss says when (`SoundBoss`): while a game
/// against a rival is on the game screen and being played, with nothing over it, its film first
/// or not, a rematch too, and when you come back to one under way (Alex, 2026-11-08: the music
/// must play when you return to the rivals). It loops quietly, follows the fight (`FightHeat`),
/// steps back under a check's two knocks, and falls silent as the game ends or leaves the
/// screen. Ambient, so it mixes with other audio and stays quiet on silent.
/// Settings > Sound & feel turns it off.
@MainActor
@Observable
final class RivalTheme: RivalBed {
    static let shared = RivalTheme()
    static let key = "rivalThemes"
    /// The theme at its fullest, as loud as it has always played. The fight only turns it down.
    static let volume: Float = 0.26

    /// How loud the theme plays at each heat of the fight. Nothing is louder than `volume`.
    static func loudness(at heat: FightHeat) -> Float {
        switch heat {
        case .full: return volume
        case .calm: return 0.17
        case .breath: return 0.1
        }
    }

    /// The theme comes in over this long as a game begins or comes back to the screen.
    static let entrance: TimeInterval = 3
    /// As the fight turns, the theme moves to its new level slowly, so the turn is felt rather
    /// than heard: quicker up than down.
    static let rise: TimeInterval = 2
    static let fall: TimeInterval = 4
    /// Under a check's two knocks the theme steps back to this much of its level: down in a
    /// blink, held while the knocks sound (half a second in all), then back.
    static let stepBackTo: Float = 0.45
    static let stepDown: TimeInterval = 0.05
    static let stepHold: TimeInterval = 0.45
    static let stepUp: TimeInterval = 0.5

    private(set) var on: Bool
    @ObservationIgnored private var player: AVAudioPlayer?
    /// The rival whose theme the player holds.
    @ObservationIgnored private var loaded: MatchController.Level?
    /// The fight whose theme the boss asks for now, whether or not themes are switched on.
    @ObservationIgnored private var wanted: SoundFight?
    /// The game the theme last played under: a new game hears it from the top.
    @ObservationIgnored private var heard: Int?
    /// The level the theme was last sent to, to tell a rise from a fall.
    @ObservationIgnored private var aimed: Float = 0
    /// Stepped back under a check.
    @ObservationIgnored private var steppedBack = false
    /// Counts step backs and fades, so an older one never finishes a newer one's work.
    @ObservationIgnored private var steps = 0
    @ObservationIgnored private var fades = 0
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private init() {
        on = UserDefaults.standard.object(forKey: Self.key) as? Bool ?? true
        watchTheSound()
    }

    /// The theme should be sounding now: it is asked for, and themes are on.
    private var sounding: Bool { on && wanted != nil }

    /// Switched in Settings: off fades the theme out, on brings a theme that is asked for
    /// straight in (it used to wait for the next game).
    func toggle() {
        on.toggle()
        UserDefaults.standard.set(on, forKey: Self.key)
        if on { sound() } else { fadeOut(1.2) }
    }

    /// A call, Siri or an alarm stops the theme without a word: it comes back when they end,
    /// as Home's strings do (`HomeMusic.watchTheSound`). Should the phone's sound restart under
    /// the app, the player is made again. With no theme asked for, `pickUp` does nothing.
    private func watchTheSound() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: session,
                                            queue: .main) { note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard raw == AVAudioSession.InterruptionType.ended.rawValue else { return }
            let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            guard AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume) else { return }
            MainActor.assumeIsolated { RivalTheme.shared.pickUp() }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: session,
                                            queue: .main) { _ in
            MainActor.assumeIsolated {
                RivalTheme.shared.player = nil
                RivalTheme.shared.loaded = nil
                RivalTheme.shared.pickUp()
            }
        })
    }

    /// Whether a game has a rival's theme: every game against the computer.
    static func hasTheme(_ setup: MatchController.Setup) -> Bool {
        setup.opponent == .computer
    }

    /// The boss asks for this fight's theme: it comes in, or carries on at the fight's new heat.
    func play(_ fight: SoundFight) {
        // The same game carrying on: only the heat of its fight has changed.
        let carriesOn = wanted?.game == fight.game && wanted?.level == fight.level && player?.isPlaying == true
        wanted = fight
        if carriesOn { settle() } else { sound() }
    }

    /// Fades the theme out, as the game ends or leaves the screen. It keeps its place, so the
    /// same game picks it up where it rested.
    func rest(fade: TimeInterval) {
        wanted = nil
        fadeOut(fade)
    }

    /// Not a note more, and no fade: a voice is taking the sound.
    func hush() {
        guard let player, player.isPlaying else { return }
        player.volume = 0
        aimed = 0
        player.pause()
    }

    /// The sound was handed back after Leo spoke or listened, which can stop a theme in the
    /// middle of its game: it picks up again.
    /// Handing the sound back silences it, though the player can go on saying it plays, so it
    /// is started again rather than asked (as Home's strings were, 2026-11-28).
    func pickUp() {
        guard sounding else { return }
        player?.pause()
        sound()
    }

    /// A check's two knocks land `delay` seconds from now: the theme steps back under them for
    /// half a second, then comes back to where the fight has it.
    func stepBack(after delay: TimeInterval) {
        guard sounding, player?.isPlaying == true else { return }
        steps += 1
        let mine = steps
        Task { @MainActor [weak self] in
            // Down just before the first knock, so it lands in the dip.
            let wait = delay - RivalTheme.stepDown
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard let self, self.steps == mine else { return }
            self.steppedBack = true
            self.settle(over: RivalTheme.stepDown)
            try? await Task.sleep(for: .seconds(RivalTheme.stepDown + RivalTheme.stepHold))
            // A newer check has taken over: it brings the theme back when its own knocks are done.
            guard self.steps == mine else { return }
            self.steppedBack = false
            self.settle(over: RivalTheme.stepUp)
        }
    }

    /// Starts the asked-for theme, or brings one that is fading out back up.
    private func sound() {
        guard on, !Welcome.isUnderTest, let fight = wanted, let url = RivalFilm.of(fight.level).themeURL else { return }
        if loaded != fight.level || player == nil {
            player?.stop()
            player = try? AVAudioPlayer(contentsOf: url)
            player?.numberOfLoops = -1
            player?.prepareToPlay()
            loaded = fight.level
            heard = nil
        }
        guard let player else { return }
        SoundBoss.shared.reconcileAudioSession()
        try? AVAudioSession.sharedInstance().setActive(true)
        // Already playing (or fading out): it only rises again, with no restart.
        let starts = !player.isPlaying
        if starts {
            // A new game hears it from the top; the same game picks it up where it rested.
            if heard != fight.game { player.currentTime = 0 }
            player.volume = 0
            aimed = 0
            player.play()
        }
        heard = fight.game
        settle(over: starts ? Self.entrance : nil)
    }

    /// Sends the playing theme to the level its fight asks for, over `fade` seconds (left out:
    /// the slow turn of a fight, quicker up than down).
    private func settle(over fade: TimeInterval? = nil) {
        guard on, let fight = wanted, let player, player.isPlaying else { return }
        let loudness = Self.loudness(at: fight.heat) * (steppedBack ? Self.stepBackTo : 1)
        player.setVolume(loudness, fadeDuration: fade ?? (loudness > aimed ? Self.rise : Self.fall))
        aimed = loudness
    }

    /// Fades the theme to silence and pauses it there, unless it is asked for again meanwhile.
    private func fadeOut(_ fade: TimeInterval) {
        guard let player, player.isPlaying else { return }
        player.setVolume(0, fadeDuration: fade)
        aimed = 0
        fades += 1
        let mine = fades
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(fade + 0.05))
            guard let self, self.fades == mine, !self.sounding else { return }
            self.player?.pause()
        }
    }
}

extension RivalFilm {
    /// How far down the 9:16 still a short wide band starts so it sits on the rival's face, as a
    /// share of the room the band can slide (0 is the top, 1 the bottom). The Ashen King sits low
    /// on his throne under the dragon, the Apprentice sits back in the dark; the riders' faces are near
    /// the top.
    var faceFocus: CGFloat {
        switch level {
        case .novice: return 0.33
        case .beginner: return 0.25
        case .casual: return 0.16
        case .club: return 0.2
        case .expert: return 0.22
        case .grandmaster: return 0.37
        }
    }
}

/// A wide band cut from the rival's film still, on his face (Alex picked A, 2026-11-30): the road's
/// framed gates and the New game card. Falls back to the coin if the still is missing. With
/// `weather`, his own weather moves behind him (Alex picked "living gates", 2026-11-30), drawn
/// through his cut-out so it never crosses his face.
struct RivalFaceBand: View {
    let film: RivalFilm
    let height: CGFloat
    var weather = false
    /// False holds the weather still: a card out of sight.
    var moves = true
    /// A moment to hold the weather at, for pictures in tests.
    var at: Double? = nil
    /// How much lower than usual his face sits, when something stands over the band's top.
    var drop: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            if let still = film.cardImage {
                let tall = width * still.size.height / max(still.size.width, 1)
                let lift = min(drop - film.faceFocus * max(tall - height, 0), 0)
                Image(uiImage: still)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: width, height: tall)
                    .offset(y: lift)
                    .frame(width: width, height: height, alignment: .top)
                    .clipped()
                    .overlay {
                        if weather, let cut = film.cutImage {
                            RivalBandWeather(level: film.level, cut: cut, width: width, height: height,
                                             tall: tall, lift: lift, moves: moves, at: at)
                        }
                    }
            } else {
                Image(film.rival.portraitName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height)
                    .clipped()
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Home's rival weather (HomeRivalWeatherPainter, made for a square) on a wide band: painted on
/// a square as wide as the band, centred on it, so flakes and drops keep their shape, and masked
/// by the rival's cut-out laid exactly as the band lays the still.
private struct RivalBandWeather: View {
    let level: MatchController.Level
    let cut: UIImage
    let width: CGFloat
    let height: CGFloat
    let tall: CGFloat
    let lift: CGFloat
    let moves: Bool
    let at: Double?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.weatherRests) private var rests

    private var sky: HomeRivalSky { HomeRivalSky(level) }
    private var paused: Bool { at != nil || reduceMotion || rests || !moves || scenePhase != .active }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { timeline in
            let time: Double = at ?? (reduceMotion ? HomeRivalWeatherPainter.restTime
                                                   : timeline.date.timeIntervalSinceReferenceDate)
            let square = CGSize(width: width, height: width)
            ZStack {
                Canvas { context, _ in
                    context.translateBy(x: 0, y: (height - width) / 2)
                    HomeRivalWeatherPainter(sky: sky, time: time, size: square).paintBehind(&context)
                }
                .mask {
                    Image(uiImage: cut)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: width, height: tall)
                        .offset(y: lift)
                        .frame(width: width, height: height, alignment: .top)
                        .clipped()
                }
                if sky.lightsTheRival {
                    Canvas { context, _ in
                        context.translateBy(x: 0, y: (height - width) / 2)
                        HomeRivalWeatherPainter(sky: sky, time: time, size: square).paintLight(&context)
                    }
                }
            }
        }
        .frame(width: width, height: height)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
