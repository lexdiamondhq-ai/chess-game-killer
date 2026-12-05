import AVFoundation
import SwiftUI

/// The opening as the app starts, on every open: "Eclipse" (Alex's pick of six, 2026-12-03, after
/// the lava opening was dropped). Out of the dark, a thin ring of gold light opens behind the
/// black-and-gold knight of the intro film (Road to the Throne) and grows around him like the
/// corona of an eclipse; its light spills over him so his gold gleams, "Beauty of Chess" rises above
/// him in Royal script (Cormorant Garamond, Alex's pick), and the picture dissolves into Home.
/// 4 seconds, under one soft warm tone like a singing bowl.
///
/// The launch screen is plain black (`LaunchDark`, `UILaunchScreen` in project.yml) and the film
/// fades up from black, so the hand-off from iOS is seamless. A tap skips it. With Reduce Motion
/// it is a short dissolve from black. The clip (opening-knight.mp4, 4 s, its tone baked in) is a
/// Kling film between two stills of our knight (ring off, ring lit), sped up, with a fade from
/// black; the sources are in the project files under opening-animation/eclipse.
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
        /// Once the ring has opened to its full size.
        static let titleRises = 2.3
        static let titleLength = 0.7
        static let dissolves = 3.5
        static let dissolveLength = 0.5
        /// With Reduce Motion: black, then a plain dissolve.
        static let stillDissolve = 0.4
        static let skipLength = 0.25
    }

    static var url: URL? { Bundle.main.url(forResource: "opening-knight", withExtension: "mp4") }

    /// The title's faces: Cormorant Garamond (OFL, App/Fonts), "of" in its italic.
    static let titleFont = "CormorantGaramond-SemiBold"
    static let titleItalicFont = "CormorantGaramond-MediumItalic"

    /// Whether the opening covers the app as it starts. Tests and screenshots start on the app
    /// itself; the tap tests pass `-openingOff YES`, so their first tap reaches Home.
    static var showsOnLaunch: Bool {
        !Welcome.isUnderTest && !UserDefaults.standard.bool(forKey: "openingOff")
    }

    /// Whether the film (and its tone) plays as the app starts, in place of the welcome chime.
    @MainActor static var playsFilm: Bool {
        showsOnLaunch && !UIAccessibility.isReduceMotionEnabled && url != nil
    }

    private static let gold = Color(hex: 0xE8C27A)
    private static let paleGold = Color(hex: 0xFBEFCB)
    private static let deepGold = Color(hex: 0xB8893F)

    var body: some View {
        ZStack {
            Color.black
            if let player { RivalFilmLayer(player: player) }
            GeometryReader { geo in
                titleWords
                    .frame(width: geo.size.width)
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.17 + 10 * (1 - title))
                    .opacity(title)
            }
        }
        .ignoresSafeArea()
        .opacity(cover)
        .contentShape(Rectangle())
        .allowsHitTesting(!done)
        .onTapGesture { finish(after: Beat.skipLength) }
        .accessibilityHidden(true)
        .task { await play() }
        .onDisappear { player?.pause() }
    }

    /// "Beauty / of Chess" in Royal script: Cormorant Garamond, "of" in its italic, as the
    /// "Beauty of Chess" at the top of Home, in gold over a thin gold line.
    private var titleWords: some View {
        VStack(spacing: 10) {
            VStack(spacing: -6) {
                Text("Beauty")
                (Text("of ").font(.custom(Self.titleItalicFont, size: 40)) + Text("Chess"))
            }
            .font(.custom(Self.titleFont, size: 50))
            .tracking(0.5)
            .foregroundStyle(LinearGradient(colors: [Self.paleGold, Self.gold, Self.deepGold],
                                            startPoint: .top, endPoint: .bottom))
            LinearGradient(colors: [.clear, Self.gold, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: 120, height: 1)
        }
        .shadow(color: .black.opacity(0.7), radius: 10, y: 2)
        .multilineTextAlignment(.center)
    }

    private func play() async {
        guard !reduceMotion, let url = Self.url else {
            try? await Task.sleep(for: .milliseconds(150))
            return finish(after: Beat.stillDissolve)
        }
        // The soft tone in the film is the opening's sound (the welcome chime waits it out,
        // ContentView). The app's ambient sound session (SoundPlayer) mixes it with the player's
        // own music and keeps it quiet under the silent switch; with sound off it is muted.
        let made = AVPlayer(url: url)
        made.isMuted = !SoundPlayer.shared.isEnabled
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
