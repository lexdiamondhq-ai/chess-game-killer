import AVFoundation
import SwiftUI

/// "Road to the Throne": the 60-second film that plays once, right after the welcome (Alex,
/// 2026-11-24). Leo narrates: the Wolf Knight (you) rides past Cub, Hunter, Berserker and
/// Lionheart, sees Analyze, the rooms and Today's Move, and climbs to the Ashen King. It ends on
/// the Gilded knight under "Beauty of Chess", and Begin rises once Leo has said so.
/// Settings › How it works › Watch the intro plays it again.
enum IntroFilm {
    static let key = "introFilmSeen"
    /// When Begin rises: just after Leo's "This is the Beauty of Chess."
    static let beginAt: Double = 55.4

    static var url: URL? { Bundle.main.url(forResource: "intro-film", withExtension: "mp4") }

    /// Once, after the first welcome. Never in tests or CI's pictures, and not without the file.
    static func shouldShow(_ defaults: UserDefaults = .standard) -> Bool {
        guard !Welcome.isUnderTest, defaults.string(forKey: "showcase") == nil else { return false }
        return !defaults.bool(forKey: key) && url != nil
    }

    static func markSeen(_ defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: key)
    }
}

/// The intro film, full screen and with sound. Skip sits small in the corner; Begin rises at
/// the end over the film's last frame, which holds.
struct IntroFilmView: View {
    let done: () -> Void
    @AppStorage("haptics") private var hapticsOn = true
    @State private var player: AVPlayer?
    @State private var videoReady = false
    @State private var showsBegin = false
    @State private var finished = false
    @State private var timeWatch: Any?
    @State private var readyObserver: NSKeyValueObservation?
    /// The film has the phone's sound out loud and the music resting, to hand back once.
    @State private var soundHeld = false

    private static let gold = Color(hex: 0xE8C27A)
    private static let paleGold = Color(hex: 0xF6E3B4)

    var body: some View {
        Color.black
            .overlay {
                if let player {
                    RivalFilmLayer(player: player)
                        .opacity(videoReady ? 1 : 0)
                }
            }
            .ignoresSafeArea()
            .overlay(alignment: .topTrailing) {
                if !showsBegin {
                    // The pill sits where it always did: its touch frame adds 5 points above it.
                    FilmSkipButton(action: finish)
                        .padding(.top, 3)
                        .padding(.trailing, 20)
                        .transition(.opacity)
                        .accessibilityHint("Skips the intro film")
                }
            }
            .overlay(alignment: .bottom) {
                if showsBegin {
                    begin
                        .padding(.horizontal, 48)
                        .padding(.bottom, 56)
                        .transition(.opacity.combined(with: .offset(y: 14)))
                }
            }
            .preferredColorScheme(.dark)
            .statusBarHidden()
            .sensoryFeedback(.impact(weight: .medium), trigger: finished) { _, ended in ended && hapticsOn }
            .onAppear(perform: start)
            .onDisappear { stop() }
            .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)
                .receive(on: DispatchQueue.main)) { note in
                // The last frame holds; Begin is there in case the time watch missed its moment.
                if let item = note.object as? AVPlayerItem, item === player?.currentItem { raiseBegin() }
            }
            // Leaving the app pauses a film; coming back picks it up where it stopped, as the
            // Learn film does. Left frozen, Begin never rose (it waits for the film to get there).
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                if !finished { player?.play() }
            }
    }

    private var begin: some View {
        Button(action: finish) {
            Text("BEGIN")
                .font(.custom(HomeCarvingFont.plain, size: 18, relativeTo: .body))
                .tracking(4)
                .foregroundStyle(LinearGradient(colors: [Self.paleGold, Self.gold],
                                                startPoint: .top, endPoint: .bottom))
                .frame(maxWidth: .infinity, minHeight: 60)
                .glassPane(Capsule(), tint: Self.gold.opacity(0.14))
                .overlay { PolishedEdge(shape: Capsule(), edge: .lit, dark: true) }
        }
        .buttonStyle(HomeStagePress(ticks: false))
        .accessibilityLabel("Begin")
    }

    private func start() {
        guard player == nil, !finished else { return }
        guard let url = IntroFilm.url else {
            finish()
            return
        }
        // Home's strings rest under Leo's voice, as they do under the rival films.
        SoundBoss.shared.cover(.introFilm, true)
        // A film with Leo's voice: it plays with the ring switch off, like the rival films.
        SoundBoss.shared.claimAudio(.introFilm, mode: .playback)
        soundHeld = true
        let made = AVPlayer(url: url)
        made.actionAtItemEnd = .pause
        made.preventsDisplaySleepDuringVideoPlayback = true
        readyObserver = made.currentItem?.observe(\.status, options: [.initial, .new]) { item, _ in
            if item.status == .readyToPlay {
                Task { @MainActor in
                    withAnimation(.easeOut(duration: 0.35)) { videoReady = true }
                }
            } else if item.status == .failed {
                Task { @MainActor in finish() }
            }
        }
        timeWatch = made.addBoundaryTimeObserver(forTimes: [NSValue(time: CMTime(seconds: IntroFilm.beginAt,
                                                                                preferredTimescale: 600))],
                                                 queue: .main) { MainActor.assumeIsolated { raiseBegin() } }
        player = made
        made.play()
    }

    private func raiseBegin() {
        guard !showsBegin else { return }
        withAnimation(.easeOut(duration: 0.8)) { showsBegin = true }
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
        if let timeWatch { player?.removeTimeObserver(timeWatch) }
        timeWatch = nil
        player?.pause()
        if !keepingPicture { player = nil }
        guard soundHeld else { return }
        soundHeld = false
        // Everything after the film is quiet on silent again.
        SoundBoss.shared.releaseAudio(.introFilm)
        SoundBoss.shared.cover(.introFilm, false)
    }
}

#Preview {
    IntroFilmView(done: {})
}
