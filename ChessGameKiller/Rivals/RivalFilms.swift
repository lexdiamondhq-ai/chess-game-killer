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

    /// "I" to "V".
    var numeral: String { ["I", "II", "III", "IV", "V"][min(level.rawValue, 4)] }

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

    /// The rival before this one on the ladder, nil for the Cub.
    var previous: Rival? {
        MatchController.Level(rawValue: level.rawValue - 1)?.rival
    }

    static func of(_ level: MatchController.Level) -> RivalFilm {
        let rival = level.rival
        switch level {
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

/// Who you may face. Only the Cub is always open. Every other rival opens once you beat the one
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
    var start: MatchController.Level = RivalLadder.gate
    /// Every rival open, no climb: Premium players, and the app's own test builds (Alex,
    /// 2026-11-08: "should we open it all to premium users?").
    var allOpen = false
    /// The best Home rating the player has reached. A rival opens once it reaches that rival's
    /// rating, even if the one before was never beaten, so a player who got better needn't climb
    /// through every weaker rival (Alex, 2026-11-28: "Your rating opens rivals"). The Ashen King
    /// is never opened this way: he still waits for a win over the Lionheart.
    var bestRating: Int = 0

    init(beatenNames: Set<String>, start: MatchController.Level = RivalLadder.gate, allOpen: Bool = false,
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
        case .beginner, .grandmaster: return nil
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
        (defaults.object(forKey: startKey) as? Int).flatMap { MatchController.Level(rawValue: $0) } ?? gate
    }

    /// Remembers the rival the welcome picked. A weaker pick on a replayed welcome never
    /// locks a rival again.
    static func noteStart(_ level: MatchController.Level, _ defaults: UserDefaults = .standard) {
        guard level.rawValue > savedStart(defaults).rawValue else { return }
        defaults.set(level.rawValue, forKey: startKey)
    }

    /// Premium (remembered at launch, as Premium itself reads it) opens every rival. Debug
    /// builds put on the phone from the Mac do too, so every rival can be tried; tests don't.
    static func opensEverything(_ defaults: UserDefaults) -> Bool {
        if defaults.bool(forKey: Premium.activeKey) { return true }
        #if DEBUG
        return ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
        #else
        return false
        #endif
    }

    /// The first rival that must be beaten before the next one opens: the Cub, so every rival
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
    /// the strongest open one.
    var current: MatchController.Level {
        let open = MatchController.Level.allCases.filter(isOpen)
        let unbeaten = open.filter { !beaten($0.rival) }
        return unbeaten.first { $0.rawValue >= start.rawValue } ?? unbeaten.first ?? open.last ?? .beginner
    }
}

/// The rival's theme under the game: it starts whenever a game against a rival begins (its
/// film first or not, a rematch too) and when you come back to one under way, loops quietly,
/// and fades when the game ends or you go home (Alex, 2026-11-08: the music must play when you
/// return to the rivals). Ambient, so it mixes with other audio and
/// stays quiet on silent. Settings > Sound & feel turns it off.
@MainActor
@Observable
final class RivalTheme {
    static let shared = RivalTheme()
    static let key = "rivalThemes"
    static let volume: Float = 0.26

    private(set) var on: Bool
    @ObservationIgnored private var player: AVAudioPlayer?
    /// The rival whose theme the player holds.
    @ObservationIgnored private var loaded: MatchController.Level?
    @ObservationIgnored private var playing: MatchController.Level?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private init() {
        on = UserDefaults.standard.object(forKey: Self.key) as? Bool ?? true
        watchTheSound()
    }

    func toggle() {
        on.toggle()
        UserDefaults.standard.set(on, forKey: Self.key)
        if !on { stop() }
    }

    /// A call, Siri or an alarm stops the theme without a word: it comes back when they end,
    /// as Home's strings do (`HomeMusic.watchTheSound`). Should the phone's sound restart under
    /// the app, the player is made again. With no rival game under way, `pickUp` does nothing.
    private func watchTheSound() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: session,
                                            queue: .main) { note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard raw == AVAudioSession.InterruptionType.ended.rawValue else { return }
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

    /// A new game started: a rival game plays its rival's theme, any other game is quiet.
    func gameStarted(_ setup: MatchController.Setup) {
        if Self.hasTheme(setup) { play(setup.level) } else { stop() }
    }

    /// The game screen came back over a game under way (from Home): its theme picks up again.
    func resume(_ setup: MatchController.Setup) {
        guard Self.hasTheme(setup) else { return }
        play(setup.level)
    }

    private func play(_ level: MatchController.Level) {
        guard on, !Welcome.isUnderTest, let url = RivalFilm.of(level).themeURL else { return }
        if loaded != level || player == nil {
            player?.stop()
            player = try? AVAudioPlayer(contentsOf: url)
            player?.numberOfLoops = -1
            player?.prepareToPlay()
            loaded = level
        }
        guard let player else { return }
        playing = level
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        // Already playing (or fading out): it only rises again, with no restart.
        if !player.isPlaying {
            player.volume = 0
            player.play()
        }
        player.setVolume(Self.volume, fadeDuration: 3)
    }

    /// The sound was handed back after Leo spoke or listened, which can stop a theme in the
    /// middle of its game: it picks up again.
    /// Handing the sound back silences it, though the player can go on saying it plays, so it
    /// is started again rather than asked (as Home's strings were, 2026-11-28).
    func pickUp() {
        guard let level = playing else { return }
        player?.pause()
        play(level)
    }

    /// Fades the theme out, as the game ends or leaves the screen.
    func stop(fade: TimeInterval = 1.2) {
        playing = nil
        guard let player, player.isPlaying else { return }
        player.setVolume(0, fadeDuration: fade)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(fade + 0.05))
            guard let self, self.playing == nil else { return }
            self.player?.stop()
            // The next game hears it from the top.
            self.player?.currentTime = 0
        }
    }
}
