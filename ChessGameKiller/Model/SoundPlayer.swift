import AVFoundation
import Foundation

/// Every sound the game can make. File names match ChessGameKiller/Sounds/*.mp3,
/// which are generated with ElevenLabs by scripts/make_sounds.py.
enum GameSound: String, CaseIterable {
    /// A piece set down: the same wooden tock as a rival's move (move-soft.mp3, ...), in
    /// every piece set and on every screen, so no move ever squeaks or clanks (Alex, 2026-11-26).
    case move
    /// A timed game's move: the piece set down, then the chess clock pressed.
    case clockMove = "move-clock"
    /// A rival's move: a clean, soft wooden "tock" like other chess apps use, the same in every
    /// piece set and with no clock press, so the computer's moves never clank (Alex, 2026-11-23).
    /// It has takes like a move (move-soft.mp3, move-soft-2.mp3, ...). Since 2026-11-27 they are
    /// real recordings of wooden pieces set down on a wooden board (Alex: the code-made tones
    /// sounded like beeps). Source: "chess pieces" by simone_ds, from Pixabay (Pixabay Content License).
    case rivalMove = "move-soft"
    /// A rival's capture, as quiet and soft as its move.
    case rivalCapture = "capture-soft"
    /// Training's soft click: a piece picked up, a square found. In a game, picking up a
    /// piece is felt (a haptic), not heard.
    case select
    /// A capture: the soft tock of a rival's capture (capture-soft.mp3), for everyone.
    case capture
    /// Check: two wooden knocks, the second lower ("tok-tok"), cut from the same real recording
    /// as the moves. Alex picked it over clicks and bells, 2026-11-27.
    case check
    /// Castling: two soft tocks, king then rook (castle.mp3, made from the move-soft takes).
    case castle
    case win
    /// A game that ends with nobody winning: a draw.
    case gameOver = "game-over"
    /// A low, ominous toll when the person loses: mated, resigned or out of time.
    case defeat
    /// When a person wins: one deep cathedral bell, then a low choir swells into a warm chord
    /// (Alex's pick, 2026-12-09, in place of a bright video-game fanfare).
    case victory
    /// One long, low war horn as a mated king lands in the torchlight, on every checkmate
    /// (`TorchFinale`, Alex 2026-12-06: "give me a new tone"). Made in code (a horn's
    /// overtones on a low D with a stone hall's echo, see /mnt/project-files/checkmate-ending/
    /// tones-synth.py). Its own overtones from 600 Hz to 2.5 kHz were drawn out and mixed in
    /// (scripts/rebalance_sounds.py, 2026-12-18), so a phone's own speaker plays it too.
    case checkmateHorn = "checkmate-horn"
    /// The chime as the app opens.
    case welcome
    /// Tapping Training: one heavy hammer blow on the anvil with a burst of crackling sparks,
    /// timed to The Forge film (`ForgeFilmOverlay`, Alex's pick 2027-01-01). Made with
    /// ElevenLabs sound effects; the file starts with 0.48 s of quiet so the clang lands on the
    /// film's strike.
    case trainingForge = "training-forge"

    /// Sets how the sounds sit against each other. The soft tocks of a move, capture or castle
    /// sit well under full volume, and check's two knocks a little above them. The files carry the
    /// rest of the balance (scripts/rebalance_sounds.py, 2026-12-18): the endings' files were
    /// brought down so that, at these volumes, each ending is heard about 6 dB over a plain
    /// move, so the end of a game is never a jolt, and the clock move's file so that it sits
    /// between a soft move and a capture. Change a volume here and that balance moves with it.
    var volume: Float {
        switch self {
        case .clockMove: return 0.75
        case .move, .capture, .castle, .rivalMove, .rivalCapture: return 0.6
        case .select: return 0.3
        case .check: return 0.7
        case .win: return 0.7
        case .gameOver: return 0.6
        case .defeat: return 0.6
        case .victory: return 0.7
        case .checkmateHorn: return 0.8
        case .welcome: return 0.4
        case .trainingForge: return 0.7
        }
    }

    /// The longer cues: the endings and the welcome. They fade out when something new begins.
    var isLong: Bool {
        switch self {
        case .win, .gameOver, .defeat, .victory, .checkmateHorn, .welcome, .trainingForge: return true
        case .move, .clockMove, .rivalMove, .rivalCapture, .select, .capture, .check, .castle: return false
        }
    }
}

@MainActor
protocol SoundPlaying: AnyObject {
    func play(_ sound: GameSound)
    /// Plays `sound` `delay` seconds from now, such as when a piece touches down on the 3D board.
    func play(_ sound: GameSound, after delay: TimeInterval)
    /// Fades out and stops the longer cues still playing, like a victory theme running into a new game.
    func stopAll(fade: TimeInterval)
}

@MainActor
extension SoundPlaying {
    func play(_ sound: GameSound, after delay: TimeInterval) {
        play(sound)
    }

    func stopAll(fade: TimeInterval) {}
}

/// Plays the bundled sound effects. Missing files are skipped quietly.
@MainActor
final class SoundPlayer: SoundPlaying {
    static let shared = SoundPlayer()

    /// Mirrors the "Sound effects" switch in the menu.
    var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: "soundEffects") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "soundEffects") }
    }

    /// Each sound's takes (a knock may have several: move.mp3, move-2.mp3, ...), and for each
    /// take two players for a knock, used in turn, so a piece landing never cuts off the one
    /// before it; one for each longer cue.
    private var players: [GameSound: [[AVAudioPlayer]]] = [:]
    private var nextPlayer: [GameSound: Int] = [:]
    /// The take each knock played last, so the next one is a different take.
    private var lastTake: [GameSound: Int] = [:]
    /// Longer cues fading out, keyed by generation so a re-triggered sound isn't stopped by an older fade.
    private var fading: [GameSound: Int] = [:]
    private var fadeGeneration = 0

    /// Told when the phone's sound has restarted under the app.
    private var resetObserver: NSObjectProtocol?

    private init() {
        // Reconcile to the coordinator's active mode (ambient by default).
        SoundBoss.shared.reconcileAudioSession()
        loadPlayers()
        // Should the phone's sound restart under the app, every player made before it is dead:
        // they are made again, as the music's are (`HomeMusic.watchTheSound`). Before, the
        // pieces stayed silent until the app was opened afresh.
        resetObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification, object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                SoundBoss.shared.reconcileAudioSession()
                SoundPlayer.shared.loadPlayers()
            }
        }
    }

    private func loadPlayers() {
        players = [:]
        fading = [:]
        // A move and a capture play the soft tocks (`takes(of:)`), so their own older takes
        // are never heard: leaving them out spares two dozen players at launch.
        for sound in GameSound.allCases where sound != .move && sound != .capture {
            if let takes = Self.load(sound, named: sound.rawValue) { players[sound] = takes }
        }
    }

    /// The takes of `sound` in the bundle as `name`.mp3, then `name`-2.mp3 to `name`-6.mp3 for
    /// a knock: two players each for a knock, one for a longer cue.
    private static func load(_ sound: GameSound, named base: String) -> [[AVAudioPlayer]]? {
        let names = [base] + (sound.isLong ? [] : (2...6).map { "\(base)-\($0)" })
        let takes: [[AVAudioPlayer]] = names.compactMap { name in
            guard let url = Bundle.main.url(forResource: name, withExtension: "mp3") else { return nil }
            let pool = (0..<(sound.isLong ? 1 : 2)).compactMap { _ in try? AVAudioPlayer(contentsOf: url) }
            for player in pool {
                player.volume = sound.volume
                player.prepareToPlay()
            }
            return pool.isEmpty ? nil : pool
        }
        return takes.isEmpty ? nil : takes
    }

    /// The sound whose takes `sound` plays. A move and a capture share the rival's soft tocks, so
    /// every piece set sounds the same, quiet way (the per-set takes squeaked and rang).
    static func voice(of sound: GameSound) -> GameSound {
        switch sound {
        case .move: return .rivalMove
        case .capture: return .rivalCapture
        default: return sound
        }
    }

    /// The welcome chime, once per launch.
    private var welcomed = false

    func playWelcome() {
        guard !welcomed else { return }
        welcomed = true
        play(.welcome)
    }

    func play(_ sound: GameSound) {
        play(sound, after: 0)
    }

    func play(_ sound: GameSound, after delay: TimeInterval) {
        // The victory theme stands in for the short win chime until its file is in the app.
        if sound == .victory, players[.victory] == nil {
            return play(.win, after: delay)
        }
        // The player's move and the rival's reply are the same takes, so they are remembered
        // together: the reply is never the very knock just heard, and never cuts it short.
        let voice = Self.voice(of: sound)
        guard isEnabled, let takes = players[voice], !takes.isEmpty else { return }
        var take = Int.random(in: 0..<takes.count)
        if takes.count > 1, take == lastTake[voice] { take = (take + 1) % takes.count }
        lastTake[voice] = take
        let pool = takes[take]
        let index = (nextPlayer[voice] ?? 0) % pool.count
        nextPlayer[voice] = index + 1
        let player = pool[index]
        fading.removeValue(forKey: voice)
        fading.removeValue(forKey: sound)
        if player.isPlaying { player.stop() }
        player.setVolume(sound.volume, fadeDuration: 0)
        player.currentTime = 0
        if delay > 0 {
            // Timed by the audio clock, so it lands with the animation it follows.
            player.play(atTime: player.deviceCurrentTime + delay)
        } else {
            player.play()
        }
        // A rival's theme steps back under a check's two knocks, so they are heard clean.
        if sound == .check { SoundBoss.shared.stepBack(after: delay) }
    }

    func stopAll(fade: TimeInterval) {
        var faded: [(sound: GameSound, gen: Int)] = []
        for sound in GameSound.allCases where sound.isLong {
            let active = (players[sound] ?? []).joined().filter(\.isPlaying)
            guard !active.isEmpty else { continue }
            fadeGeneration += 1
            let gen = fadeGeneration
            fading[sound] = gen
            faded.append((sound, gen))
            for player in active {
                player.setVolume(0, fadeDuration: fade)
            }
        }
        guard !faded.isEmpty else { return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(fade))
            guard let self else { return }
            // A cue played again meanwhile has a newer generation or no entry and keeps playing.
            for entry in faded where self.fading[entry.sound] == entry.gen {
                for player in (self.players[entry.sound] ?? []).joined() {
                    player.stop()
                    player.currentTime = 0
                    player.setVolume(entry.sound.volume, fadeDuration: 0)
                }
                self.fading.removeValue(forKey: entry.sound)
            }
        }
    }
}
