import AVFoundation
import SwiftUI

/// The opening as the app starts, on every open: "The Awakening".
/// Out of pure obsidian dark (`LaunchDark`), the exact Gilded Knight's amber eye ignites first
/// (`0.12s`), molten gold traces curl-by-curl through his baroque filigree (`0.52s -> 2.15s`),
/// the matte-satin obsidian sculpture lifts out of shadow over a mirror-black obsidian floor,
/// "Beauty of Chess" rises in Cormorant Garamond (`2.15s`), and the picture dissolves cleanly
/// into Home (`3.35s -> 3.85s`) under a bespoke 4s bronze singing-bowl & ember resonance cue.
///
/// A tap skips it cleanly. With Reduce Motion it presents the settled Gilded Knight briefly
/// and dissolves from black.
struct GildedKnightOpening: View {
    /// Called once the picture has faded away (or was tapped away).
    var finished: () -> Void = {}
    /// Called the moment the dissolve begins so Home's live stage wakes up underneath without a pop.
    var onDissolveStart: () -> Void = {}
    /// Optional frozen timestamp (seconds) for deterministic tests and previews.
    var frozenAt: TimeInterval? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @State private var audioPlayer: AVAudioPlayer?
    @State private var startedAt: Date?
    /// 1 while the opening covers Home, 0 once dissolved.
    @State private var cover = 1.0
    /// True once dissolve begins (animations keep running smoothly underneath the fade).
    @State private var dissolving = false
    /// True only after the dissolve completes, pausing the timeline right before unmount.
    @State private var ended = false
    /// Same-day repeat opens play the crisp 1.15s Ember Flash instead of the full 3.85s hold.
    @State private var abbreviated = false

    /// The choreography beats, in seconds from launch.
    enum Beat {
        static let eyeIgnites = 0.12
        static let filigreeStarts = 0.52
        static let titleRises = 2.15
        static let titleLength = 0.70
        static let dissolves = 3.35
        static let dissolveLength = 0.50
        /// Abbreviated "Ember Flash" timings for same-day repeat launches.
        static let quickDissolves = 0.80
        static let quickDissolveLength = 0.35
        /// With Reduce Motion: brief settled hold, then a plain dissolve.
        static let stillDissolve = 0.40
        static let skipLength = 0.25
    }

    static let lastFullDayKey = "opening.lastFullDay"

    static let heroImageName = "GildedKnightHero"
    static let filigreeImageName = "GildedKnightFiligree"
    static let eyeImageName = "GildedKnightEye"

    static var audioURL: URL? {
        Bundle.main.url(forResource: "opening-awakening", withExtension: "mp3")
    }

    /// The title's faces: Cormorant Garamond (OFL, App/Fonts), "of" in its italic.
    static let titleFont = "CormorantGaramond-SemiBold"
    static let titleItalicFont = "CormorantGaramond-MediumItalic"

    /// Whether the opening covers the app as it starts. Tests and screenshots start on the app
    /// itself; the tap tests pass `-openingOff YES`, so their first tap reaches Home.
    static var showsOnLaunch: Bool {
        !Welcome.isUnderTest && !UserDefaults.standard.bool(forKey: "openingOff")
    }

    /// Whether the animated opening (and its bespoke audio) plays as the app starts,
    /// suppressing ContentView's standalone welcome chime.
    @MainActor static var playsFilm: Bool {
        showsOnLaunch && !UIAccessibility.isReduceMotionEnabled && audioURL != nil
    }

    private static let gold = Color(hex: 0xE8C27A)
    private static let paleGold = Color(hex: 0xFBEFCB)
    private static let deepGold = Color(hex: 0xB8893F)
    private static let amberCore = Color(hex: 0xFF9E2C)
    private static let obsidianStage = Color(hex: 0x0D0E11)
    /// Normalized eye center and pedestal base of the 1024x1024 knight plates.
    private static let eyeCenter = CGPoint(x: 0.638, y: 0.281)
    private static let pedestalBaseY: CGFloat = 0.888

    private var isPaused: Bool {
        frozenAt != nil || ended || reduceMotion || scenePhase != .active
    }

    var body: some View {
        TimelineView(.animation(paused: isPaused)) { context in
            let elapsed = currentTime(at: context.date)
            let time = abbreviated ? elapsed * (3.10 / Beat.quickDissolves) : elapsed
            GeometryReader { geo in
                stage(at: time, in: geo.size, safeArea: geo.safeAreaInsets, elapsed: elapsed)
            }
        }
        .ignoresSafeArea()
        .scaleEffect(reduceMotion ? 1 : 1 + 0.06 * (1 - cover))
        .blur(radius: reduceMotion ? 0 : 7 * (1 - cover))
        .opacity(cover)
        .contentShape(Rectangle())
        .allowsHitTesting(frozenAt == nil && !dissolving)
        .onTapGesture { finish(after: Beat.skipLength) }
        .accessibilityHidden(true)
        .task { await runTimeline() }
        .onDisappear {
            audioPlayer?.stop()
            audioPlayer = nil
        }
    }

    private func currentTime(at date: Date) -> TimeInterval {
        if let frozenAt { return frozenAt }
        if reduceMotion { return 3.15 }
        guard let startedAt else { return 0 }
        return max(0, date.timeIntervalSince(startedAt))
    }

    private func stage(at time: TimeInterval, in size: CGSize, safeArea: EdgeInsets, elapsed: TimeInterval) -> some View {
        let knightSize = min(size.width * 0.86, size.height * 0.45)
        let centerY = size.height * 0.50
        let pedestalY = centerY + (Self.pedestalBaseY - 0.5) * knightSize
        let push = 0.945 + 0.067 * Self.easeOut(min(max(time / 3.2, 0), 1))

        return ZStack {
            backdrop(at: time, knightSize: knightSize, centerY: centerY, size: size)
            mirrorFloor(at: time, knightSize: knightSize, centerY: centerY, pedestalY: pedestalY, push: push, size: size)
            heroKnight(at: time, knightSize: knightSize, centerY: centerY, push: push, size: size)
            goldMotes(at: time, knightSize: knightSize, centerY: centerY, size: size)
            titleWords(at: time, in: size, safeArea: safeArea)
            if frozenAt == nil && !reduceMotion && !abbreviated && !dissolving {
                skipHint(elapsed: elapsed, in: size, safeArea: safeArea)
            }
        }
        .frame(width: size.width, height: size.height)
        .background(Color.black)
    }

    private func backdrop(at time: TimeInterval, knightSize: CGFloat, centerY: CGFloat, size: CGSize) -> some View {
        let stageWarmth = Self.smoothstep(0.55, 2.20, time)
        let haloStrength = Self.smoothstep(0.90, 2.35, time)
        let centerPoint = UnitPoint(x: 0.5, y: centerY / max(size.height, 1))
        let haloPoint = UnitPoint(x: 0.5, y: (centerY - knightSize * 0.04) / max(size.height, 1))

        return ZStack {
            Color.black
            RadialGradient(
                colors: [
                    Self.obsidianStage.opacity(stageWarmth),
                    Color(hex: 0x050608).opacity(stageWarmth * 0.85),
                    .black
                ],
                center: centerPoint,
                startRadius: 20,
                endRadius: max(size.height * 0.65, 320)
            )
            RadialGradient(
                colors: [
                    Self.deepGold.opacity(0.16 * haloStrength),
                    Color(hex: 0x3A240E).opacity(0.09 * haloStrength),
                    .clear
                ],
                center: haloPoint,
                startRadius: knightSize * 0.08,
                endRadius: knightSize * 0.68
            )
            .blendMode(.screen)
        }
    }

    private func mirrorFloor(
        at time: TimeInterval,
        knightSize: CGFloat,
        centerY: CGFloat,
        pedestalY: CGFloat,
        push: CGFloat,
        size: CGSize
    ) -> some View {
        let floorVis = Self.smoothstep(0.75, 2.05, time)
        let contactGlow = Self.smoothstep(1.10, 2.25, time)
        let anchor = UnitPoint(x: 0.5, y: Self.pedestalBaseY)

        return ZStack(alignment: .top) {
            LinearGradient(
                colors: [
                    Color(hex: 0x15141A).opacity(0.42 * floorVis),
                    Color(hex: 0x090A0E).opacity(0.75 * floorVis),
                    Color.black
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: size.width, height: max(size.height - pedestalY, 1))
            .offset(y: pedestalY)

            knightLayers(at: time, knightSize: knightSize, includeSpark: false)
                .frame(width: knightSize, height: knightSize)
                .blur(radius: 2.2)
                .opacity(0.36 * floorVis)
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: .white, location: 0.35),
                            .init(color: .white.opacity(0.55), location: 0.68),
                            .init(color: .clear, location: 0.90)
                        ],
                        startPoint: .bottom,
                        endPoint: .top
                    )
                }
                .scaleEffect(x: 1, y: -0.56, anchor: anchor)
                .scaleEffect(push, anchor: anchor)
                .position(x: size.width / 2, y: centerY)

            Ellipse()
                .fill(
                    RadialGradient(
                        colors: [
                            Self.gold.opacity(0.26 * contactGlow),
                            Self.deepGold.opacity(0.11 * contactGlow),
                            .clear
                        ],
                        center: .center,
                        startRadius: 2,
                        endRadius: knightSize * 0.28
                    )
                )
                .frame(width: knightSize * 0.54 * push, height: 18)
                .position(x: size.width / 2, y: pedestalY)
                .blendMode(.screen)

            LinearGradient(
                colors: [.clear, Self.gold.opacity(0.18 * floorVis), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: knightSize * 0.72, height: 1)
            .position(x: size.width / 2, y: pedestalY)
        }
    }

    private func heroKnight(
        at time: TimeInterval,
        knightSize: CGFloat,
        centerY: CGFloat,
        push: CGFloat,
        size: CGSize
    ) -> some View {
        let anchor = UnitPoint(x: 0.5, y: Self.pedestalBaseY)

        return knightLayers(at: time, knightSize: knightSize, includeSpark: true)
            .frame(width: knightSize, height: knightSize)
            .scaleEffect(push, anchor: anchor)
            .position(x: size.width / 2, y: centerY)
    }

    /// Reusable 4-layer GPU-composited knight choreography shared between the hero knight
    /// and its mirror-black floor reflection.
    private func knightLayers(at time: TimeInterval, knightSize: CGFloat, includeSpark: Bool) -> some View {
        let bodyReveal = Self.smoothstep(0.78, 2.18, time)
        let traceProgress = min(max((time - Beat.filigreeStarts) / 1.52, 0), 1.25)

        return ZStack {
            obsidianSculptureLayer(bodyReveal: bodyReveal, knightSize: knightSize)
            filigreeTraceLayer(progress: traceProgress, time: time, knightSize: knightSize)
            moltenWavefrontLayer(progress: traceProgress, time: time, knightSize: knightSize)
            reliefGlintLayer(at: time, knightSize: knightSize)
            emberEyeLayer(at: time, knightSize: knightSize, includeSpark: includeSpark)
        }
    }

    private func obsidianSculptureLayer(bodyReveal: Double, knightSize: CGFloat) -> some View {
        Image(Self.heroImageName)
            .resizable()
            .aspectRatio(1, contentMode: .fit)
            .opacity(bodyReveal)
            .mask {
                RadialGradient(
                    colors: [.white, .white.opacity(0.85), .clear],
                    center: UnitPoint(x: Self.eyeCenter.x, y: Self.eyeCenter.y),
                    startRadius: knightSize * 0.04,
                    endRadius: max(knightSize * (0.14 + 1.05 * bodyReveal), 1)
                )
            }
    }

    private func filigreeTraceLayer(progress: Double, time: TimeInterval, knightSize: CGFloat) -> some View {
        let vis = Self.smoothstep(Beat.filigreeStarts - 0.02, Beat.filigreeStarts + 0.14, time)
        return Image(Self.filigreeImageName)
            .resizable()
            .aspectRatio(1, contentMode: .fit)
            .opacity(vis)
            .mask {
                filigreeRevealMask(progress: progress, knightSize: knightSize)
            }
    }

    /// Organic multi-lobe reveal path expanding from temple/eye -> jaw/neck curls -> mane -> pedestal.
    private func filigreeRevealMask(progress: Double, knightSize: CGFloat) -> some View {
        let lobes: [(CGPoint, Double, CGFloat)] = [
            (Self.eyeCenter, 0.00, 0.26),
            (CGPoint(x: 0.58, y: 0.38), 0.14, 0.25),
            (CGPoint(x: 0.45, y: 0.34), 0.26, 0.28),
            (CGPoint(x: 0.47, y: 0.50), 0.38, 0.30),
            (CGPoint(x: 0.33, y: 0.48), 0.50, 0.28),
            (CGPoint(x: 0.52, y: 0.65), 0.62, 0.32),
            (CGPoint(x: 0.50, y: 0.82), 0.74, 0.38)
        ]

        return Canvas { context, size in
            guard progress > 0.005 else { return }
            for (center, start, maxFrac) in lobes {
                let local = min(max((progress - start) / 0.34, 0), 1)
                guard local > 0.001 else { continue }
                let radius = size.width * maxFrac * Self.easeOut(local)
                let pt = CGPoint(x: center.x * size.width, y: center.y * size.height)
                let grad = Gradient(colors: [
                    .white,
                    .white.opacity(0.92),
                    .clear
                ])
                context.fill(
                    Path(ellipseIn: CGRect(x: pt.x - radius, y: pt.y - radius, width: radius * 2, height: radius * 2)),
                    with: .radialGradient(grad, center: pt, startRadius: radius * 0.25, endRadius: max(radius, 1))
                )
            }
        }
        .frame(width: knightSize, height: knightSize)
    }

    private func moltenWavefrontLayer(progress: Double, time: TimeInterval, knightSize: CGFloat) -> some View {
        let active = Self.smoothstep(Beat.filigreeStarts, Beat.filigreeStarts + 0.18, time)
                   * (1.0 - Self.smoothstep(2.00, 2.48, time))
        let frontRadius = knightSize * (0.04 + 0.88 * min(progress, 1.0))
        let inner = max(frontRadius - knightSize * 0.10, 0)
        let outer = frontRadius + knightSize * 0.10
        let eyePt = CGPoint(x: knightSize * Self.eyeCenter.x, y: knightSize * Self.eyeCenter.y)

        return Image(Self.filigreeImageName)
            .resizable()
            .aspectRatio(1, contentMode: .fit)
            .colorMultiply(Color(hex: 0xFFE6A6))
            .brightness(0.28)
            .opacity(active * 0.85)
            .blendMode(.plusLighter)
            .mask {
                Canvas { context, size in
                    guard active > 0.01 else { return }
                    let ring = Gradient(stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .white.opacity(0.95), location: 0.5),
                        .init(color: .clear, location: 1.0)
                    ])
                    let rect = CGRect(
                        x: eyePt.x - outer,
                        y: eyePt.y - outer,
                        width: outer * 2,
                        height: outer * 2
                    )
                    context.fill(
                        Path(ellipseIn: rect),
                        with: .radialGradient(ring, center: eyePt, startRadius: inner, endRadius: max(outer, 1))
                    )
                }
            }
    }

    private func reliefGlintLayer(at time: TimeInterval, knightSize: CGFloat) -> some View {
        let window = Self.smoothstep(1.92, 2.12, time) * (1.0 - Self.smoothstep(2.85, 3.12, time))
        let travel = Self.smoothstep(1.95, 3.05, time)
        let offset = (travel - 0.5) * knightSize * 1.45

        return LinearGradient(
            colors: [.clear, Self.paleGold.opacity(0.52 * window), .clear],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(width: knightSize * 0.28, height: knightSize * 1.5)
        .rotationEffect(.degrees(-26))
        .offset(x: offset)
        .frame(width: knightSize, height: knightSize)
        .blendMode(.plusLighter)
        .mask {
            Image(Self.filigreeImageName)
                .resizable()
                .aspectRatio(1, contentMode: .fit)
        }
    }

    private func emberEyeLayer(at time: TimeInterval, knightSize: CGFloat, includeSpark: Bool) -> some View {
        let eyeLit = Self.smoothstep(Beat.eyeIgnites, Beat.eyeIgnites + 0.44, time)
        let surge = exp(-pow((time - 0.36) / 0.20, 2))
        let pulse = 1.0 + 0.06 * sin(max(0, time - 0.60) * 2.8)
        let eyeX = knightSize * Self.eyeCenter.x
        let eyeY = knightSize * Self.eyeCenter.y

        return ZStack {
            Image(Self.eyeImageName)
                .resizable()
                .aspectRatio(1, contentMode: .fit)
                .opacity(eyeLit)

            Image(Self.eyeImageName)
                .resizable()
                .aspectRatio(1, contentMode: .fit)
                .blur(radius: 4.5)
                .opacity(eyeLit * (0.42 * pulse + 0.65 * surge))
                .blendMode(.plusLighter)

            if includeSpark {
                emberSpark(eyeLit: eyeLit, surge: surge, pulse: pulse, knightSize: knightSize)
                    .position(x: eyeX, y: eyeY)
            }
        }
    }

    /// Faceted ember-amber optical flare locked onto the knight's eye.
    private func emberSpark(eyeLit: Double, surge: Double, pulse: Double, knightSize: CGFloat) -> some View {
        let intensity = eyeLit * (0.28 * pulse + 0.72 * surge)
        let glowSize = knightSize * 0.28
        return ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        stops: [
                            .init(color: Self.paleGold.opacity(0.58 * intensity), location: 0.0),
                            .init(color: Self.amberCore.opacity(0.34 * intensity), location: 0.24),
                            .init(color: Self.amberCore.opacity(0.08 * intensity), location: 0.56),
                            .init(color: .clear, location: 1.0)
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: glowSize * 0.48
                    )
                )
                .frame(width: glowSize, height: glowSize)

            Capsule()
                .fill(
                    LinearGradient(
                        colors: [.clear, Self.paleGold.opacity(0.55 * surge * eyeLit), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: knightSize * (0.06 + 0.08 * surge), height: 1.5)
                .blur(radius: 0.9)
                .rotationEffect(.degrees(-8))
        }
        .blendMode(.screen)
    }

    private func goldMotes(at time: TimeInterval, knightSize: CGFloat, centerY: CGFloat, size: CGSize) -> some View {
        let visibility = Self.smoothstep(0.65, 1.85, time)
        return Canvas { context, _ in
            guard visibility > 0.01 else { return }
            for index in 0..<18 {
                let seed = Double(index) * 1.6180339
                let fracX = Self.fract(sin(seed * 41.3) * 43758.54)
                let fracY = Self.fract(sin(seed * 73.9) * 29431.17)
                let speed = 12.0 + 18.0 * Self.fract(seed * 19.7)
                let radius = 0.8 + 1.1 * Self.fract(seed * 11.3)
                let drift = sin(time * 1.4 + seed * 5.0) * 6.0

                let x = size.width * 0.5 + (fracX - 0.5) * knightSize * 0.95 + drift
                let startY = centerY + (fracY - 0.48) * knightSize * 0.82
                let y = startY - time * speed
                let twinkle = 0.35 + 0.65 * (0.5 + 0.5 * sin(time * 3.0 + seed * 9.0))
                let alpha = visibility * twinkle * 0.62

                let haloR = radius * 2.8
                let haloRect = CGRect(x: x - haloR, y: y - haloR, width: haloR * 2, height: haloR * 2)
                context.fill(Path(ellipseIn: haloRect), with: .color(Self.gold.opacity(alpha * 0.28)))
                let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(Self.paleGold.opacity(alpha)))
            }
        }
        .blendMode(.screen)
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .clear, location: 0.24),
                    .init(color: .white, location: 0.34),
                    .init(color: .white, location: 0.82),
                    .init(color: .clear, location: 0.94)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .allowsHitTesting(false)
    }

    /// "Beauty / of Chess" in Royal script: Cormorant Garamond, "of" in its italic, rising above
    /// the awakened knight over a hairline gold rule.
    private func titleWords(at time: TimeInterval, in size: CGSize, safeArea: EdgeInsets) -> some View {
        let rise = Self.easeOut(min(max((time - Beat.titleRises) / Beat.titleLength, 0), 1))
        let yOffset = 10 * (1 - rise)
        let mainSize = min(50, max(38, size.width * 0.12))
        let titleY = max(safeArea.top + 66, size.height * 0.165) + yOffset

        return VStack(spacing: 10) {
            VStack(spacing: -6) {
                Text("Beauty")
                (Text("of ").font(.custom(Self.titleItalicFont, size: mainSize * 0.80)) + Text("Chess"))
            }
            .font(.custom(Self.titleFont, size: mainSize))
            .tracking(0.5)
            .foregroundStyle(
                LinearGradient(
                    colors: [Self.paleGold, Self.gold, Self.deepGold],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            LinearGradient(
                colors: [.clear, Self.gold, .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 120 * max(0.25, rise), height: 1)
        }
        .shadow(color: .black.opacity(0.75), radius: 10, y: 2)
        .multilineTextAlignment(.center)
        .frame(width: size.width)
        .position(x: size.width / 2, y: titleY)
        .opacity(rise)
    }

    private func skipHint(elapsed: TimeInterval, in size: CGSize, safeArea: EdgeInsets) -> some View {
        let hintAlpha = Self.smoothstep(1.25, 1.80, elapsed) * 0.42
        return Text("TAP TO SKIP")
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(1.6)
            .foregroundStyle(Color(hex: 0xF5F0E6).opacity(hintAlpha))
            .position(x: size.width / 2, y: size.height - max(safeArea.bottom + 24, 34))
            .allowsHitTesting(false)
    }

    private func runTimeline() async {
        guard frozenAt == nil else { return }
        guard !reduceMotion else {
            try? await Task.sleep(for: .milliseconds(150))
            return finish(after: Beat.stillDissolve)
        }
        let today = Self.dayStamp()
        let defaults = UserDefaults.standard
        let quick = defaults.string(forKey: Self.lastFullDayKey) == today
        if !quick {
            defaults.set(today, forKey: Self.lastFullDayKey)
        }
        abbreviated = quick
        startedAt = .now
        if SoundPlayer.shared.isEnabled, let url = Self.audioURL {
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            if let player = try? AVAudioPlayer(contentsOf: url) {
                player.volume = quick ? 0.55 : 0.85
                player.prepareToPlay()
                player.play()
                audioPlayer = player
            }
        }
        let holdDuration = quick ? Beat.quickDissolves : Beat.dissolves
        let fadeDuration = quick ? Beat.quickDissolveLength : Beat.dissolveLength
        try? await Task.sleep(for: .seconds(holdDuration))
        guard !dissolving else { return }
        finish(after: fadeDuration)
    }

    /// Dissolves into Home over `length` seconds, waking Home's live stage underneath immediately.
    private func finish(after length: Double) {
        guard !dissolving else { return }
        dissolving = true
        onDissolveStart()
        audioPlayer?.setVolume(0, fadeDuration: min(0.24, length))
        withAnimation(.easeInOut(duration: length)) { cover = 0 }
        Task {
            try? await Task.sleep(for: .seconds(length))
            ended = true
            audioPlayer?.stop()
            audioPlayer = nil
            finished()
        }
    }

    private static func dayStamp(date: Date = .now) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }

    private static func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return t * t * (3 - 2 * t)
    }

    private static func easeOut(_ x: Double) -> Double {
        let t = min(max(x, 0), 1)
        return 1 - pow(1 - t, 3)
    }

    private static func fract(_ x: Double) -> Double {
        x - floor(x)
    }
}

#Preview("Awakening - Full") {
    GildedKnightOpening(frozenAt: 2.95)
}

#Preview("Awakening - Eye") {
    GildedKnightOpening(frozenAt: 0.42)
}
