import AVFoundation
import SwiftUI

/// "The Maze That Remembers": Learn's 42-second film (Alex, 2026-11-28). Leo tells it: the Wolf
/// Knight is lost in a maze of rings, loses to the Berserker, goes back to study the game he
/// lost, and wins the same board the second time. It plays once, the first time Learn opens on
/// its own page, and Learn's menu plays it again (Watch the film).
enum LearnFilm {
    static let key = "learnFilmSeen"

    static var url: URL? { Bundle.main.url(forResource: "learn-film", withExtension: "mp4") }

    /// Once, the first time Learn opens. Never in tests or CI's pictures, and not without the file.
    static func shouldShow(_ defaults: UserDefaults = .standard, underTest: Bool = Welcome.isUnderTest) -> Bool {
        guard !underTest, defaults.string(forKey: "showcase") == nil,
              defaults.string(forKey: "showcaseOpen") == nil else { return false }
        return !defaults.bool(forKey: key) && url != nil
    }

    static func markSeen(_ defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: key)
    }
}

/// "The Forge": Chess DNA's 31-second film (Alex, 2026-11-28). Leo tells it: the Wolf Knight
/// walks into a forge whose walls are carved with chess pieces; his armor, made of every game
/// he played, shines gold on one side (his weapon) and has a glowing crack on the other (his
/// leak); he seals the crack in gold, and every carved piece lights him up. It fades in once,
/// the first time Chess DNA opens, and the Chess DNA page plays it again (Watch the film).
enum DNAFilm {
    static let key = "dnaFilmSeen"

    static var url: URL? { Bundle.main.url(forResource: "dna-film", withExtension: "mp4") }

    /// Once, the first time Chess DNA opens. Never in tests or CI's pictures, and not without the file.
    static func shouldShow(_ defaults: UserDefaults = .standard, underTest: Bool = Welcome.isUnderTest) -> Bool {
        guard !underTest, defaults.string(forKey: "showcase") == nil,
              defaults.string(forKey: "showcaseOpen") == nil else { return false }
        return !defaults.bool(forKey: key) && url != nil
    }

    static func markSeen(_ defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: key)
    }
}

/// A Learn film (Learn's own or Chess DNA's), full screen and with sound, over Learn. Skip sits
/// small in the corner; at its end the film gives way to the page under it.
struct LearnFilmView: View {
    var url: URL? = LearnFilm.url
    /// Who holds the phone's sound while it plays, and what VoiceOver calls Skip: Learn's film by
    /// default; the victory films pass their own.
    var soundOwner: SoundAudioOwner = .learnFilm
    var skipLabel = "Skip the film"
    let done: () -> Void
    @State private var player: AVPlayer?
    @State private var finished = false
    @State private var readyObserver: NSKeyValueObservation?
    /// The film has the phone's sound out loud, to hand back once.
    @State private var soundHeld = false

    /// The tap tests hold a film on its last picture until Skip (`-filmHolds YES`). On a slow
    /// test Mac the robot can need longer than Chess DNA's 31 seconds to reach Skip; the film
    /// had then gone by itself and the test failed with nothing wrong in the app (2026-12-13:
    /// both tries, in two runs out of four on main). A normal launch never passes it.
    static var holdsAtItsEnd: Bool { UserDefaults.standard.bool(forKey: "filmHolds") }

    var body: some View {
        Color.black
            .overlay {
                if let player { RivalFilmLayer(player: player) }
            }
            .ignoresSafeArea()
            .overlay(alignment: .topTrailing) {
                FilmSkipButton(action: finish)
                    .padding(.top, 3)
                    .padding(.trailing, 20)
                    .accessibilityLabel(skipLabel)
            }
            .statusBarHidden()
            .onAppear(perform: start)
            .onDisappear { stop() }
            .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)
                .receive(on: DispatchQueue.main)) { note in
                guard let item = note.object as? AVPlayerItem, item === player?.currentItem else { return }
                if !Self.holdsAtItsEnd { finish() }
            }
            // Leaving the app pauses a film; coming back picks it up where it stopped.
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                if !finished { player?.play() }
            }
    }

    private func start() {
        guard player == nil, !finished else { return }
        guard let url else {
            finish()
            return
        }
        // Learn already rests Home's strings. The film has Leo's voice, so it plays with the ring
        // switch off, like the intro and the rival films.
        SoundBoss.shared.claimAudio(soundOwner, mode: .playback)
        soundHeld = true
        let made = AVPlayer(url: url)
        made.actionAtItemEnd = .pause
        made.preventsDisplaySleepDuringVideoPlayback = true
        readyObserver = made.currentItem?.observe(\.status, options: [.initial, .new]) { item, _ in
            if item.status == .failed {
                Task { @MainActor in finish() }
            }
        }
        player = made
        made.play()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        stop(keepingPicture: true)
        done()
    }

    /// `keepingPicture`: the film is over but its last picture stays up while the screen fades
    /// out; the player is let go when the view goes away.
    private func stop(keepingPicture: Bool = false) {
        readyObserver?.invalidate()
        readyObserver = nil
        player?.pause()
        if !keepingPicture { player = nil }
        guard soundHeld else { return }
        soundHeld = false
        // Everything after the film is quiet on silent again.
        SoundBoss.shared.releaseAudio(soundOwner)
    }
}

/// Skip, small in a film's corner: the intro film's and Learn's. The whole pill takes the tap,
/// and a little air around it, so a thumb doesn't have to find the word.
struct FilmSkipButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Skip")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Capsule().fill(.black.opacity(0.35)))
                .overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 0.5))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    LearnFilmView(done: {})
}
