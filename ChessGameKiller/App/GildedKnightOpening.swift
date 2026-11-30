import AVFoundation
import SwiftUI

/// The opening as the app starts: "The Gilded Knight" (Alex's pick, 2026-11-30, on every open).
/// The black-and-gold knight from the last shot of the intro film (Road to the Throne) stands in
/// gold dust on dark marble; the camera pushes in slowly, light runs over the gold, BEAUTY OF
/// CHESS rises above him, and the picture dissolves into Home. About 2.8 seconds.
///
/// The launch screen is plain black (`LaunchDark`, `UILaunchScreen` in project.yml) and the film
/// fades up from black, so the hand-off from iOS is seamless. A tap skips it. With Reduce Motion
/// it is a short dissolve from black. The clip (opening-knight.mp4, 3 s, silent) is cut from
/// intro-film/clips/end-A-knight-take2.mp4 with a slow push-in and a fade from black baked in.
struct GildedKnightOpening: View {
    /// Called once the picture has faded away (or was tapped away).
    var finished: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var player: AVPlayer?
    /// 0 to 1 as the title rises.
    @State private var title = 0.0
    /// 1 while the opening covers Home, 0 once dissolved.
    @State private var cover = 1.0
    @State private var done = false

    /// The beats, in seconds from the start.
    enum Beat {
        static let titleRises = 0.9
        static let titleLength = 0.8
        static let dissolves = 2.3
        static let dissolveLength = 0.5
        /// With Reduce Motion: black, then a plain dissolve.
        static let stillDissolve = 0.4
        static let skipLength = 0.25
    }

    static var url: URL? { Bundle.main.url(forResource: "opening-knight", withExtension: "mp4") }

    private static let gold = Color(hex: 0xE8C27A)
    private static let paleGold = Color(hex: 0xF6E3B4)

    var body: some View {
        ZStack {
            Color.black
            if let player { RivalFilmLayer(player: player) }
            GeometryReader { geo in
                titleWords
                    .frame(width: geo.size.width)
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.2 + 10 * (1 - title))
                    .opacity(title)
            }
        }
        .ignoresSafeArea()
        .opacity(cover)
        .contentShape(Rectangle())
        .onTapGesture { finish(after: Beat.skipLength) }
        .accessibilityHidden(true)
        .task { await play() }
        .onDisappear { player?.pause() }
    }

    /// BEAUTY / OF CHESS in the carved face, gold, as on the intro film's last frame.
    private var titleWords: some View {
        VStack(spacing: 2) {
            Text("BEAUTY")
            Text("OF CHESS")
        }
        .font(.custom(HomeCarvingFont.plain, size: 34))
        .tracking(3)
        .foregroundStyle(LinearGradient(colors: [Self.paleGold, Self.gold], startPoint: .top, endPoint: .bottom))
        .shadow(color: .black.opacity(0.6), radius: 10, y: 2)
        .multilineTextAlignment(.center)
    }

    private func play() async {
        guard !reduceMotion, let url = Self.url else {
            try? await Task.sleep(for: .milliseconds(150))
            return finish(after: Beat.stillDissolve)
        }
        // Silent: the welcome chime (ContentView) is the opening's sound, and the player's own
        // music is never stopped.
        let made = AVPlayer(url: url)
        made.isMuted = true
        made.actionAtItemEnd = .pause
        player = made
        made.play()
        try? await Task.sleep(for: .seconds(Beat.titleRises))
        guard !done else { return }
        withAnimation(.easeOut(duration: Beat.titleLength)) { title = 1 }
        try? await Task.sleep(for: .seconds(Beat.dissolves - Beat.titleRises))
        guard !done else { return }
        finish(after: Beat.dissolveLength)
    }

    /// Dissolves into Home over `length` seconds, then hands over.
    private func finish(after length: Double) {
        guard !done else { return }
        done = true
        withAnimation(.easeInOut(duration: length)) { cover = 0 }
        Task {
            try? await Task.sleep(for: .seconds(length))
            player?.pause()
            finished()
        }
    }
}

#Preview {
    GildedKnightOpening()
}
