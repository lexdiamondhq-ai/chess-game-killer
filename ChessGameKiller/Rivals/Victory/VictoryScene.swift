import SwiftUI
import UIKit

/// The victory scene itself (see `VictoryStory`): a road at night seen from low down, the
/// beaten rival's coin lying on it, cracking and turning to ash as Beatrice speaks; the road
/// climbs through mist to a stone gate, and behind the gate, huge in the smoke, the next rival
/// looks back at you. Everything is drawn here each frame from the rivals' own pictures (the
/// card with its sky cut away, the coin), so the rivals look as they do in the game.
struct VictorySceneView: View {
    let story: VictoryStory
    let done: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var director: VictoryDirector

    init(beaten: MatchController.Level, done: @escaping () -> Void) {
        let story = VictoryStory.after(beaten)
        self.story = story
        self.done = done
        _director = State(initialValue: VictoryDirector(story: story))
    }

    var body: some View {
        TimelineView(.animation(paused: director.finished)) { frame in
            VictoryFrame(story: story, art: director.art, time: director.time(at: frame.date))
        }
        .background(Color.black)
        .ignoresSafeArea()
        .overlay(alignment: .topTrailing) {
            FilmSkipButton(action: finish)
                .padding(.top, 3)
                .padding(.trailing, 20)
                .accessibilityLabel("Skip the scene")
        }
        .statusBarHidden()
        .onAppear { director.begin(finished: finish) }
        .onDisappear { director.end() }
        .onChange(of: scenePhase) { _, phase in
            director.hold(phase != .active)
        }
    }

    private func finish() {
        guard !director.finished else { return }
        director.end()
        done()
    }
}

/// One picture of a victory scene, `time` seconds in: the painting and the words over it. The
/// scene shows it on its clock; the film tests draw it picture by picture.
struct VictoryFrame: View {
    let story: VictoryStory
    let art: VictoryArt
    let time: Double

    var body: some View {
        ZStack {
            Canvas(rendersAsynchronously: false) { context, size in
                VictoryPainter(story: story, art: art, size: size, time: time).paint(context)
            }
            words(at: time)
        }
    }

    // MARK: Words over the picture

    @ViewBuilder
    private func words(at time: Double) -> some View {
        let spoken = time - VictoryStory.voiceDelay
        VStack(spacing: 0) {
            title(at: spoken)
                .padding(.top, 86)
            Spacer()
            subtitle(at: spoken)
                .padding(.horizontal, 30)
                .padding(.bottom, 64)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(1 - VictoryPainter.curtain(at: time, length: story.length))
        .allowsHitTesting(false)
    }

    /// The next rival's numeral and name, carved in gold over the gate; after the King, the
    /// game's own name.
    @ViewBuilder
    private func title(at spoken: Double) -> some View {
        let shown = VictoryPainter.ease((spoken - story.nameAt) / 1.6)
        VStack(spacing: 6) {
            if let next = story.next {
                Text(RivalFilm.of(next).numeral)
                    .font(.custom("Cinzel-Bold", size: 15))
                    .tracking(6)
                    .foregroundStyle(CastleStyle.gold.opacity(0.8))
                Text(next.rival.name.uppercased())
                    .font(.custom("Cinzel-Bold", size: 32))
                    .tracking(3)
                    .foregroundStyle(CastleStyle.gold)
            } else {
                Text("BEAUTY OF CHESS")
                    .font(.custom("Cinzel-Bold", size: 30))
                    .tracking(4)
                    .foregroundStyle(CastleStyle.gold)
            }
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.6)
        .lineLimit(1)
        .shadow(color: .black.opacity(0.9), radius: 10)
        .shadow(color: Color(hex: story.gateLight).opacity(0.5 * shown), radius: 18)
        .opacity(shown)
        .offset(y: (1 - shown) * 10)
        .accessibilityElement(children: .combine)
        .accessibilityHidden(shown < 0.5)
    }

    /// Her line, as she says it, in the ivory italic of the films' subtitles. It fades in and out
    /// on the scene's own clock, so a film drawn picture by picture shows it the same.
    @ViewBuilder
    private func subtitle(at spoken: Double) -> some View {
        let line = story.line(at: spoken)
        let shown = line.map { Self.fade($0, at: spoken) } ?? 0
        Text(line?.text ?? " ")
            .font(.custom("CormorantGaramond-MediumItalic", size: 23, relativeTo: .title3))
            .foregroundStyle(Color(red: 0.96, green: 0.92, blue: 0.84))
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .minimumScaleFactor(0.8)
            .shadow(color: .black, radius: 6)
            .shadow(color: .black.opacity(0.8), radius: 14)
            .opacity(max(0, shown))
            .frame(minHeight: 90, alignment: .bottom)
    }

    /// 0 to 1: a line fades in over a third of a second as she starts it, and out after she ends.
    private static func fade(_ line: VictoryStory.Line, at spoken: Double) -> Double {
        let rising = (spoken - (line.start - 0.15)) / 0.3
        let falling = (line.end + 0.55 - spoken) / 0.3
        return max(0, min(1, rising, falling))
    }
}

/// Keeps the scene's clock, which stops while the app is away, and its sound.
@MainActor
@Observable
final class VictoryDirector {
    let story: VictoryStory
    let art: VictoryArt
    private(set) var finished = false

    private let sound: VictorySound
    @ObservationIgnored private var startedAt: Date?
    @ObservationIgnored private var banked: Double = 0
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var soundHeld = false
    @ObservationIgnored private var finishing: (() -> Void)?

    init(story: VictoryStory) {
        self.story = story
        self.art = VictoryArt(story: story)
        self.sound = VictorySound(story: story)
    }

    /// Filmed on a test Mac (`-victoryPace 0.25`, VictorySceneFilmTests): the scene runs that much
    /// slower, so the Mac draws every picture, and in silence (the recording has no sound; her voice
    /// is laid under the film afterwards). It holds on black a moment first, so the film can tell
    /// where the scene starts. A normal launch never passes it.
    static var pace: Double {
        let pace = UserDefaults.standard.double(forKey: "victoryPace")
        return pace > 0 ? pace : 1
    }

    func time(at date: Date = Date()) -> Double {
        guard let startedAt else { return banked }
        return banked + max(0, date.timeIntervalSince(startedAt)) * Self.pace
    }

    func begin(finished: @escaping () -> Void) {
        guard startedAt == nil, !self.finished else { return }
        finishing = finished
        // Her voice is heard with the ring switch off, like the films'.
        SoundBoss.shared.claimAudio(.victoryScene, mode: .playback)
        soundHeld = true
        let filming = Self.pace != 1
        if !filming { sound.start() }
        startedAt = Date().addingTimeInterval(filming ? 1.5 : 0)
        ticker = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            // A timer scheduled here fires on the main run loop.
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func tick() {
        guard startedAt != nil, !finished else { return }
        let now = time()
        sound.follow(now)
        if now >= story.length, !LearnFilmView.holdsAtItsEnd {
            finishing?()
        }
    }

    /// The app went away (or came back): the picture and the sound wait for it.
    func hold(_ away: Bool) {
        guard !finished else { return }
        if away, let startedAt {
            banked += max(0, Date().timeIntervalSince(startedAt)) * Self.pace
            self.startedAt = nil
            sound.pause()
        } else if !away, startedAt == nil, banked > 0 {
            startedAt = Date()
            sound.resume()
        }
    }

    func end() {
        guard !finished else { return }
        banked = time()
        startedAt = nil
        finished = true
        ticker?.invalidate()
        ticker = nil
        sound.stop()
        if soundHeld {
            soundHeld = false
            SoundBoss.shared.releaseAudio(.victoryScene)
        }
    }
}

/// The pictures a scene needs, read once: the next rival with the sky of his card cut away,
/// and the coins.
struct VictoryArt {
    /// The next rival alone, clear around him.
    let rival: UIImage?
    /// The beaten rival's coin.
    let coin: UIImage?
    /// Every rival's coin, the Apprentice's first: the ones beaten on the way, in the smoke.
    let coins: [UIImage]

    init(story: VictoryStory) {
        rival = story.next.flatMap { Self.figure(of: $0) }
        coin = UIImage(named: story.beaten.rival.coinName)
        coins = MatchController.Level.allCases.compactMap { UIImage(named: $0.rival.coinName) }
    }

    /// The rival's card with its sky taken out by the cut (the cut is solid where the sky is,
    /// clear where the rival is), made small enough to draw every frame.
    static func figure(of level: MatchController.Level) -> UIImage? {
        let film = RivalFilm.of(level)
        guard let card = film.cardImage, let cut = film.cutImage else { return nil }
        let size = CGSize(width: 450, height: 800)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let frame = CGRect(origin: .zero, size: size)
            card.draw(in: frame)
            cut.draw(in: frame, blendMode: .destinationOut, alpha: 1)
        }
    }
}
