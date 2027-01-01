import AVFoundation
import SwiftUI
import UIKit

/// The way into Training (Alex picked The Forge, 2027-01-01, on every tap): in a dark forge a
/// hammer comes down on a white-hot gold knight resting on an anvil. A warm flash lands with the
/// blow and a fountain of golden sparks bursts at the camera. While the sparks fill the screen
/// the lesson is set up underneath, then the film fades away onto it.
///
/// The film (Training/Films/training-forge.mp4, 2.7 s, silent) was made on fal: a
/// nano-banana-pro still, then Kling v3 image-to-video, cut in ffmpeg with the flash baked in.
/// Its clang is `GameSound.trainingForge`, so the "Sound effects" switch covers it and the film
/// itself never stops the player's music. A tap anywhere skips to the lesson.
struct ForgeFilmOverlay: View {
    var onMidpoint: () -> Void
    var onComplete: () -> Void

    /// The beats, in seconds of film.
    enum Beat {
        /// The hammer meets the knight (the flash and the clang).
        static let strike = 0.50
        /// The sparks fill the screen: the lesson is put in place underneath.
        static let swap = 1.95
        /// The film starts to fade off the lesson.
        static let fadeFrom = 2.05
        static let fadeLength = 0.55
        /// A tap: the film fades this fast.
        static let skipFade = 0.25
    }

    static var filmURL: URL? {
        Bundle.main.url(forResource: "training-forge", withExtension: "mp4")
    }

    /// Whether the film plays at all. With Reduce Motion, in unit tests or without the file,
    /// Training opens straight away as before.
    @MainActor static var plays: Bool {
        filmURL != nil && !Welcome.isUnderTest && !UIAccessibility.isReduceMotionEnabled
    }

    @AppStorage("haptics") private var hapticsOn = true

    @State private var player: AVPlayer?
    @State private var opacity = 1.0
    @State private var swapped = false
    @State private var fading = false
    @State private var completed = false
    @State private var beats: [DispatchWorkItem] = []

    var body: some View {
        ZStack {
            Color.black
            if let player {
                RivalFilmLayer(player: player)
            }
        }
        .ignoresSafeArea()
        .opacity(opacity)
        .contentShape(Rectangle())
        .onTapGesture { skip() }
        .allowsHitTesting(!fading)
        // Like the other curtains, it is hidden from VoiceOver and the tap tests: it never
        // reads as a second "Training" button.
        .accessibilityHidden(true)
        .onAppear(perform: start)
        .onDisappear {
            beats.forEach { $0.cancel() }
            player?.pause()
        }
    }

    private func start() {
        guard let url = Self.filmURL else {
            swap()
            finish()
            return
        }
        let made = AVPlayer(url: url)
        // Silent film: the clang is a sound effect, so music the player has on keeps playing.
        made.isMuted = true
        made.preventsDisplaySleepDuringVideoPlayback = true
        made.actionAtItemEnd = .pause
        player = made
        made.play()
        SoundPlayer.shared.play(.trainingForge)
        schedule(at: Beat.strike) {
            if hapticsOn { UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 0.9) }
        }
        schedule(at: Beat.swap) { swap() }
        schedule(at: Beat.fadeFrom) { fadeAway(over: Beat.fadeLength) }
    }

    private func schedule(at time: TimeInterval, _ beat: @escaping () -> Void) {
        let item = DispatchWorkItem(block: beat)
        beats.append(item)
        DispatchQueue.main.asyncAfter(deadline: .now() + time, execute: item)
    }

    private func swap() {
        guard !swapped else { return }
        swapped = true
        onMidpoint()
    }

    private func skip() {
        beats.forEach { $0.cancel() }
        swap()
        fadeAway(over: Beat.skipFade)
    }

    private func fadeAway(over length: TimeInterval) {
        guard !fading else { return }
        fading = true
        withAnimation(.easeOut(duration: length)) { opacity = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + length) { finish() }
    }

    private func finish() {
        guard !completed else { return }
        completed = true
        player?.pause()
        onComplete()
    }
}
