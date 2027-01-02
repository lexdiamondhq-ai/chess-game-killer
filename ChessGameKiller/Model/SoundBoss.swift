import AVFoundation
import SwiftUI

/// The one place that decides what music plays under the app: Home's strings, a rival's theme,
/// or nothing. Screens no longer start and stop the music themselves. Each tells the boss the
/// one thing it knows (Home is up, a screen opened over it, how the rival game stands, the
/// coach is talking) and the boss works out the rest from all of it together.
///
/// The rule (`SoundScore`): the music rests under anything that covers it; a rival's game on
/// the game screen plays that rival's theme, following the fight; Home plays its strings.
///
/// It ends a family of bugs that came from many hands on the same switches: Home's strings
/// under a game with a friend, a theme playing on under Leo, the music let out on a silenced
/// phone as a voice took the sound.
@MainActor
final class SoundBoss {
    static let shared = SoundBoss(home: HomeMusic.shared, rival: RivalTheme.shared)

    /// A theme takes this long to fall silent when its game ends or leaves the screen. Quick,
    /// so a mating move lands in the quiet, the king goes over in silence, and the ending's own
    /// sound has the room to itself (it used to fade for two seconds, under the ending).
    static let rest: TimeInterval = 0.5

    private let home: HomeBed
    private let rival: RivalBed
    /// Whether the microphone has the sound now (Leo is listening).
    private let listening: () -> Bool
    private let applyAudio: @MainActor (SoundAudioMode, Bool) -> Void
    private(set) var stage = SoundStage()
    private(set) var score = SoundScore.quiet
    private(set) var audioClaims: [SoundAudioOwner: SoundAudioMode] = [:]
    /// The longest a coach's hello is waited for (`hello`).
    var longestHello: TimeInterval = 15
    /// Counts hellos, so an old one's safety net never lifts a newer one's cover.
    private var hellos = 0

    init(home: HomeBed, rival: RivalBed,
         listening: @escaping () -> Bool = { AVAudioSession.sharedInstance().category == .playAndRecord },
         applyAudio: (@MainActor (SoundAudioMode, Bool) -> Void)? = nil) {
        self.home = home
        self.rival = rival
        self.listening = listening
        self.applyAudio = applyAudio ?? { mode, deactivate in
            SoundBoss.applyAudioSession(mode: mode, deactivateIfAmbient: deactivate)
        }
    }

    // MARK: Audio session coordination

    /// Highest-priority audio mode currently claimed, defaulting to `.ambient`.
    var activeAudioMode: SoundAudioMode {
        audioClaims.values.max { ($0.priority, $0.specificity) < ($1.priority, $1.specificity) } ?? .ambient
    }

    /// Registers or updates an audio session claim for `owner` and reconciles the active mode.
    func claimAudio(_ owner: SoundAudioOwner, mode: SoundAudioMode) {
        audioClaims[owner] = mode
        reconcileAudioSession()
    }

    /// Releases `owner`'s audio claim and reconciles the session back to the highest remaining claim.
    func releaseAudio(_ owner: SoundAudioOwner, notifyOthers: Bool = false) {
        audioClaims.removeValue(forKey: owner)
        reconcileAudioSession(deactivateIfAmbient: notifyOthers)
    }

    /// Applies `activeAudioMode` unless the microphone is actively recording (`.playAndRecord`).
    func reconcileAudioSession(deactivateIfAmbient: Bool = false) {
        guard !listening() else { return }
        applyAudio(activeAudioMode, deactivateIfAmbient)
    }

    private static func applyAudioSession(mode: SoundAudioMode, deactivateIfAmbient: Bool) {
        let session = AVAudioSession.sharedInstance()
        switch mode {
        case .ambient:
            if deactivateIfAmbient {
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
            }
            try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        case .playback:
            try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try? session.setActive(true)
        case .spoken(let speaksOnSilent):
            let wanted = CoachVoice.lessonAudio(speaksOnSilent: speaksOnSilent)
            do {
                try session.setCategory(wanted.category, mode: .spokenAudio, options: wanted.options)
            } catch {
                // Should the system refuse that pairing, mixing with other audio is the next best.
                try? session.setCategory(wanted.category, mode: .default, options: [.mixWithOthers])
            }
            try? session.setActive(true)
        }
    }

    // MARK: What the screens report

    /// Home came on screen, or left it.
    func homeIsUp(_ up: Bool) {
        stage.homeUp = up
        conduct()
    }

    /// Something opened over the music, or closed again. Each cover has one owner, so one
    /// closing never lets the music out from under another that is still up.
    func cover(_ cover: SoundCover, _ up: Bool) {
        if up { stage.covers.insert(cover) } else { stage.covers.remove(cover) }
        conduct()
    }

    /// How the rival game on the game screen stands now: it began, the fight turned, or (nil)
    /// it ended or left the screen.
    func fight(_ fight: SoundFight?) {
        stage.fight = fight
        conduct()
    }

    /// The coach's voice takes the sound for a lesson, a reel or Leo's reply, or hands it back.
    /// The music stops at once, before the sound changes hands: a voice allowed to speak on
    /// silent would otherwise let the music out loud on a silenced phone.
    func voice(_ speaking: Bool) {
        cover(.voice, speaking)
        if speaking { hush() }
    }

    /// A coach's hello, asked for in Settings, plays out loud for a moment (even on silent):
    /// the music rests at once and comes back after it. A hello is a few seconds long; should
    /// its end never be reported, the music still comes back.
    func hello(_ playing: Bool) {
        hellos += 1
        cover(.hello, playing)
        guard playing else { return }
        hush()
        let mine = hellos
        let limit = longestHello
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(limit))
            guard let self, self.hellos == mine else { return }
            self.cover(.hello, false)
        }
    }

    // MARK: What the sounds report

    /// A check's two knocks are about to land, `delay` seconds from now: a rival's theme steps
    /// back under them for half a second.
    func stepBack(after delay: TimeInterval) {
        guard case .rival = score else { return }
        rival.stepBack(after: delay)
    }

    /// The sound was handed back after the coach spoke or listened, which can silence music
    /// that should be playing: it starts again. Not while the microphone has the sound: taking
    /// it back then would cut the listening short, and the listen picks the music up when it ends.
    func pickUp() {
        guard !listening() else { return }
        rival.pickUp()
        home.pickUp()
    }

    // MARK: Private

    private func hush() {
        home.hush()
        rival.hush()
    }

    /// Works out what should play now and, when that has changed, moves the music to it.
    private func conduct() {
        let next = SoundScore(for: stage)
        guard next != score else { return }
        score = next
        switch next {
        case .quiet:
            home.play(false)
            rival.rest(fade: Self.rest)
        case .home:
            rival.rest(fade: Self.rest)
            home.play(true)
        case .rival(let fight):
            home.play(false)
            rival.play(fight)
        }
    }
}

/// One subsystem claiming an `AVAudioSession` mode from `SoundBoss`.
enum SoundAudioOwner: Hashable {
    case introFilm
    case learnFilm
    case rivalFilm
    case rivalWelcome
    case coachPreview
    case lessonVoice
    case victoryScene
}

/// Session behavior requested by an active `SoundAudioOwner`.
enum SoundAudioMode: Equatable {
    case ambient
    case playback
    case spoken(speaksOnSilent: Bool)

    var priority: Int {
        switch self {
        case .ambient: return 0
        case .playback: return 1
        case .spoken: return 2
        }
    }

    var specificity: Int {
        switch self {
        case .spoken(let speaksOnSilent): return speaksOnSilent ? 1 : 0
        default: return 0
        }
    }
}

/// Something the app's music rests under, named by who puts it there.
enum SoundCover: Hashable {
    /// A full screen over Home or the game (`ContentView.coversHome`): training, Today's Move,
    /// puzzles, Your games, the army, a lesson, a session, Leo, Analyze, a game with a person.
    case screen
    /// A full-screen room or road opened directly from Home (Castle rooms, Famous Games, Throne Road).
    case homeCover
    /// The rivals' hall and its films.
    case hall
    /// The intro film, Road to the Throne.
    case introFilm
    /// The coach's voice has the sound: a lesson, a highlight reel, Leo's reply.
    case voice
    /// A coach's hello, asked for in Settings.
    case hello
}

/// How strongly a rival's theme plays as its game goes (Alex picked "the music feels the
/// fight", 2026-11-28). Three levels and no more, so a turn in the fight is felt rather than
/// noticed. None is louder than the theme has always been (`RivalTheme.loudness(at:)`).
enum FightHeat: Equatable {
    /// Nothing much is happening: the theme sits back and leaves room to think.
    case calm
    /// It matters: pieces are coming off, a king is under fire, or the rival is on top. Also
    /// the rival's entrance, for the first two moves each.
    case full
    /// The rival is all but beaten: the theme holds its breath until the end.
    case breath

    /// A fight is on for this many plies after a capture or a check: two moves each. The
    /// rival's entrance lasts as long.
    static let memory = 4

    /// `mood` is how the game stands for the rival, the same reading its card and its words
    /// follow, so the music never says more than the screen does. `moves` are the game's moves
    /// so far in standard notation ("exd5", "Qh5+").
    init(mood: RivalMood, moves: [String]) {
        switch mood {
        case .doomed: self = .breath
        case .ahead: self = .full
        case .even, .behind: self = Self.fighting(moves) ? .full : .calm
        }
    }

    /// Pieces are coming off or a king is under fire (a capture or a check in the last few
    /// plies), or the game has only just begun.
    static func fighting(_ moves: [String]) -> Bool {
        moves.count < memory || moves.suffix(memory).contains { $0.contains("x") || $0.contains("+") }
    }
}

/// The rival game the music follows.
struct SoundFight: Equatable {
    /// The game's number (`MatchController.gameNumber`): a new game hears its theme from the
    /// top, the same game picks it up where it rested.
    var game: Int
    var level: MatchController.Level
    var heat: FightHeat
}

extension SoundFight {
    /// The rival game on the game screen, while it is being played. Nil for a game with people,
    /// a game not yet started or already over, and while Home is in front (`atBoard` false).
    @MainActor
    init?(_ match: MatchController, atBoard: Bool) {
        guard atBoard, match.hasStarted, !match.isOver, RivalTheme.hasTheme(match.setup) else { return nil }
        self.init(game: match.gameNumber, level: match.setup.level,
                  heat: FightHeat(mood: match.rivalMood, moves: match.game.moves))
    }
}

/// Everything the choice of music hangs on.
struct SoundStage: Equatable {
    /// Home is on screen.
    var homeUp = false
    /// What is over the music now.
    var covers: Set<SoundCover> = []
    /// The rival game on the game screen, while it is being played.
    var fight: SoundFight?
}

/// What plays under the app.
enum SoundScore: Equatable {
    case quiet
    /// Home's strings.
    case home
    /// A rival's theme, at the heat of its fight.
    case rival(SoundFight)

    /// Anything over the music rests it. Then a rival's game in front plays his theme (it wins
    /// over Home, which is still sliding away as a game begins), and Home plays its strings.
    init(for stage: SoundStage) {
        if !stage.covers.isEmpty {
            self = .quiet
        } else if let fight = stage.fight {
            self = .rival(fight)
        } else if stage.homeUp {
            self = .home
        } else {
            self = .quiet
        }
    }
}

/// Home's strings, as the sound boss drives them (`HomeMusic`).
@MainActor
protocol HomeBed: AnyObject {
    /// Plays the strings, or rests them.
    func play(_ wanted: Bool)
    /// Not a note more, and no fade: a voice is taking the sound.
    func hush()
    /// Starts the strings again after the sound was handed back, if they should be playing.
    func pickUp()
}

/// A rival's theme, as the sound boss drives it (`RivalTheme`).
@MainActor
protocol RivalBed: AnyObject {
    /// Plays this fight's theme: it comes in, or carries on at the fight's new heat.
    func play(_ fight: SoundFight)
    /// Fades the theme out over `fade` seconds. It keeps its place.
    func rest(fade: TimeInterval)
    /// Not a note more, and no fade: a voice is taking the sound.
    func hush()
    /// Steps back under a check's two knocks, landing `delay` seconds from now.
    func stepBack(after delay: TimeInterval)
    /// Starts the theme again after the sound was handed back, if it should be playing.
    func pickUp()
}

/// Tells the sound boss how the rival game on the game screen stands, as it changes: a game
/// begins or ends, the fight turns, Home comes in front or goes.
struct FollowsTheFight: ViewModifier {
    let match: MatchController
    /// The game screen is in front (Home is not).
    let atBoard: Bool

    func body(content: Content) -> some View {
        content.onChange(of: SoundFight(match, atBoard: atBoard), initial: true) { _, fight in
            SoundBoss.shared.fight(fight)
        }
    }
}
