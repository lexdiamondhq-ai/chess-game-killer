import AVFoundation
import SwiftUI
import CoreText
import UIKit

/// The opening as the app starts, on every open: "Gold Dust Glass" (Alex's pick, 2026-12-13).
///
/// Out of the black launch screen (`LaunchDark`), "Beauty / of Chess" gathers in fine gold dots
/// (Cormorant Garamond, "of" in its italic) from left to right (`0 -> 0.7s`). A gold knight then
/// falls from above, straight through the words (`0.85s -> 1.95s`): as it passes, the dots around it
/// bulge outward as if the words were seen through a glass ball, then spring back into place. The
/// knight lands softly under the title with a wooden tock, a pool of gold light and a thin ring
/// (`1.95s`), and the picture dissolves into Home (`3.1s -> 3.6s`).
///
/// The dots are simulated once per screen size (`GoldDustField`) and replayed by time, so a frozen
/// time (tests, previews) draws exactly what the phone shows at that moment.
/// A tap skips it cleanly. With Reduce Motion it shows the settled picture briefly and dissolves.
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
    /// True once dissolve begins.
    @State private var dissolving = false
    /// True only after the dissolve completes, pausing the timeline right before unmount.
    @State private var ended = false
    /// The simulated dots, built once for the screen size.
    @State private var fieldCache = GoldDustField.Cache()

    /// The choreography beats, in seconds from launch.
    enum Beat {
        static let wordsGather = 0.0
        static let wordsLength = 0.70
        static let fallStarts = 0.85
        static let lands = 1.95
        static let dissolves = 3.10
        static let dissolveLength = 0.50
        /// With Reduce Motion: brief settled hold, then a plain dissolve.
        static let stillDissolve = 0.40
        static let skipLength = 0.25
    }

    static let knightImageName = "OpeningDropKnight"

    static var audioURL: URL? {
        Bundle.main.url(forResource: "opening-drop", withExtension: "mp3")
    }

    /// The title's faces: Cormorant Garamond (OFL, App/Fonts), "of" in its italic.
    static let titleFont = "CormorantGaramond-SemiBold"
    static let titleItalicFont = "CormorantGaramond-MediumItalic"

    /// Whether the opening covers the app as it starts. Tests and screenshots start on the app
    /// itself; the tap tests pass `-openingOff YES`, so their first tap reaches Home.
    static var showsOnLaunch: Bool {
        !Welcome.isUnderTest && !UserDefaults.standard.bool(forKey: "openingOff")
    }

    /// Whether the animated opening (and its sound) plays as the app starts,
    /// suppressing ContentView's standalone welcome chime.
    @MainActor static var playsFilm: Bool {
        showsOnLaunch && !UIAccessibility.isReduceMotionEnabled && audioURL != nil
    }

    private var isPaused: Bool {
        frozenAt != nil || ended || reduceMotion || scenePhase != .active
    }

    var body: some View {
        TimelineView(.animation(paused: isPaused)) { context in
            let time = currentTime(at: context.date)
            GeometryReader { geo in
                ZStack {
                    Canvas { ctx, size in
                        draw(in: &ctx, size: size, time: time)
                    }
                    if frozenAt == nil && !reduceMotion && !dissolving {
                        skipHint(elapsed: time, in: geo.size, safeArea: geo.safeAreaInsets)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .background(Color.black)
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
        if reduceMotion { return 3.0 }
        guard let startedAt else { return 0 }
        return max(0, date.timeIntervalSince(startedAt))
    }

    // MARK: - Drawing

    private static let gold: (r: Double, g: Double, b: Double) = (240, 205, 135)
    private static let lensTint: (r: Double, g: Double, b: Double) = (255, 238, 200)

    private func draw(in ctx: inout GraphicsContext, size: CGSize, time t: TimeInterval) {
        guard size.width > 10, size.height > 10 else { return }
        let field = fieldCache.field(for: size)
        let layout = field.layout

        // Warm black stage.
        let full = CGRect(origin: .zero, size: size)
        ctx.fill(Path(full), with: .color(.black))
        ctx.fill(
            Path(full),
            with: .radialGradient(
                Gradient(colors: [Color(hex: 0x16110C), Color(hex: 0x030203)]),
                center: CGPoint(x: size.width / 2, y: size.height * 0.45),
                startRadius: 40,
                endRadius: size.height * 0.75
            )
        )

        drawDots(field, in: &ctx, time: t, width: size.width)

        let knight = layout.knightState(at: t)
        guard knight.visible else { return }
        let cx = size.width / 2

        // Landing: a pool of gold light and one thin ring that spreads out.
        if t > Beat.lands - 0.15 {
            let floorY = layout.landY + layout.knightHeight * 0.47
            let lu = Self.clamp((t - Beat.lands) / 0.6)
            let rise = sin(min(1, (t - Beat.lands + 0.15) / 0.75) * .pi / 2)
            let glowAlpha = 0.55 * rise * (1 - 0.35 * lu)
            let glowR = 120 * layout.scale
            var glow = ctx
            glow.translateBy(x: cx, y: floorY)
            glow.scaleBy(x: 1, y: 0.22)
            glow.fill(
                Path(ellipseIn: CGRect(x: -glowR, y: -glowR, width: glowR * 2, height: glowR * 2)),
                with: .radialGradient(
                    Gradient(colors: [Color(red: 0.94, green: 0.78, blue: 0.47).opacity(glowAlpha), .clear]),
                    center: .zero, startRadius: 2, endRadius: glowR
                )
            )
            if lu < 1 {
                let rx = (30 + lu * 120) * layout.scale
                ctx.stroke(
                    Path(ellipseIn: CGRect(x: cx - rx, y: floorY - rx * 0.18, width: rx * 2, height: rx * 0.36)),
                    with: .color(Color(red: 0.94, green: 0.80, blue: 0.55).opacity(0.6 * (1 - lu))),
                    lineWidth: 1
                )
            }
        }

        // A faint glass edge around the knight while it is inside the words.
        let top = layout.wordsTop, bottom = layout.wordsBottom
        if knight.y > top - 20 && knight.y < bottom + 20 {
            let edge = min(1, (knight.y - (top - 20)) / 60, ((bottom + 20) - knight.y) / 60)
            let r = layout.lensRadius
            ctx.fill(
                Path(ellipseIn: CGRect(x: cx - r, y: knight.y - r, width: r * 2, height: r * 2)),
                with: .radialGradient(
                    Gradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .clear, location: 0.6),
                        .init(color: Color(red: 1, green: 0.9, blue: 0.7).opacity(0.025 * edge), location: 0.95),
                        .init(color: .clear, location: 1),
                    ]),
                    center: CGPoint(x: cx, y: knight.y), startRadius: 0, endRadius: r
                )
            )
        }

        // The knight, with a short soft trail while it falls.
        let image = ctx.resolve(Image(Self.knightImageName))
        let kh = layout.knightHeight
        let kw = kh * layout.knightAspect
        var piece = ctx
        piece.translateBy(x: cx, y: knight.y)
        piece.rotate(by: .degrees(knight.rotation))
        if t < Beat.lands - 0.1 {
            for i in stride(from: 3, through: 1, by: -1) {
                var ghost = piece
                ghost.opacity = 0.08 * Double(i) / 3
                ghost.draw(image, in: CGRect(x: -kw / 2, y: -kh / 2 - CGFloat(i) * 9 * layout.scale, width: kw, height: kh))
            }
        }
        piece.draw(image, in: CGRect(x: -kw / 2, y: -kh / 2, width: kw, height: kh))
    }

    /// Draws the dots in a few batches (by brightness), and the dots inside the glass one by one.
    private func drawDots(_ field: GoldDustField, in ctx: inout GraphicsContext, time t: TimeInterval, width: CGFloat) {
        let gather = Self.clamp((t - Beat.wordsGather) / Beat.wordsLength)
        let frame = field.frameIndex(at: t)
        let bucketCount = 8
        var buckets = [Path](repeating: Path(), count: bucketCount)
        let baseR = field.layout.dotRadius
        let g = Self.gold, lt = Self.lensTint

        for i in 0..<field.count {
            let delay = Double(field.homeX[i]) / Double(width) * 0.35
            let appear = Self.clamp(gather * 1.35 - delay)
            guard appear > 0 else { continue }
            let twinkle = 0.86 + 0.14 * sin(t * 3.2 + Double(field.phase[i]))
            let alpha = min(1, appear * twinkle * Double(field.shade[i]))
            let (x, y, s) = field.position(i, frame: frame)
            let r = baseR * CGFloat(s)
            let rect = CGRect(x: CGFloat(x) - r, y: CGFloat(y) - r, width: r * 2, height: r * 2)
            if s > 1.05 {
                let lift = min(1, (Double(s) - 1) * 0.5) * 0.6
                ctx.fill(
                    Path(ellipseIn: rect),
                    with: .color(Color(
                        red: (g.r + (lt.r - g.r) * lift) / 255,
                        green: (g.g + (lt.g - g.g) * lift) / 255,
                        blue: (g.b + (lt.b - g.b) * lift) / 255
                    ).opacity(alpha))
                )
            } else {
                let b = min(bucketCount - 1, max(0, Int(alpha * Double(bucketCount))))
                buckets[b].addEllipse(in: rect)
            }
        }
        let color = Color(red: g.r / 255, green: g.g / 255, blue: g.b / 255)
        for b in 0..<bucketCount where !buckets[b].isEmpty {
            ctx.fill(buckets[b], with: .color(color.opacity((Double(b) + 0.5) / Double(bucketCount))))
        }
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

    // MARK: - Timeline

    private func runTimeline() async {
        guard frozenAt == nil else { return }
        guard !reduceMotion else {
            try? await Task.sleep(for: .milliseconds(150))
            return finish(after: Beat.stillDissolve)
        }
        startedAt = .now
        if SoundPlayer.shared.isEnabled, let url = Self.audioURL {
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            if let player = try? AVAudioPlayer(contentsOf: url) {
                player.volume = 0.9
                player.prepareToPlay()
                player.play()
                audioPlayer = player
            }
        }
        // A soft tap in the hand as the knight lands.
        try? await Task.sleep(for: .seconds(Beat.lands))
        if !dissolving { UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7) }
        try? await Task.sleep(for: .seconds(Beat.dissolves - Beat.lands))
        guard !dissolving else { return }
        finish(after: Beat.dissolveLength)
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

    static func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return t * t * (3 - 2 * t)
    }

    static func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }
}

// MARK: - The gold dust words

/// "Beauty / of Chess" as fine gold dots, and how every dot moves while the knight falls through.
/// Built once for a screen size: the words are drawn with Core Text, sampled on a fine grid, and the
/// fall is simulated at 60 steps a second (a spring pulls each dot home; inside the glass ball the
/// dots are pushed outward and swirled a little). Drawing then only looks up a frame.
final class GoldDustField {
    /// Holds the field for the current size, so SwiftUI redraws reuse it.
    final class Cache {
        private var field: GoldDustField?
        func field(for size: CGSize) -> GoldDustField {
            if let field, field.layout.size == size { return field }
            let made = GoldDustField(size: size)
            field = made
            return made
        }
    }

    struct Layout {
        let size: CGSize
        /// Everything is laid out on a 390 x 844 design and scaled to the screen.
        let scale: CGFloat
        let baselines: [CGFloat]
        let wordsTop: CGFloat
        let wordsBottom: CGFloat
        let knightHeight: CGFloat
        let knightAspect: CGFloat = 325.0 / 640.0
        let startY: CGFloat
        let landY: CGFloat
        let lensRadius: CGFloat
        let gap: CGFloat
        let dotRadius: CGFloat

        init(size: CGSize) {
            self.size = size
            let s = min(size.width / 390, size.height / 844)
            scale = s
            let centre = size.height * 0.383
            // Design baselines 290 / 358 / 456 around a block centred at 323.
            baselines = [290, 358, 456].map { centre + ($0 - 323) * s }
            wordsTop = baselines[0] - 100 * s
            wordsBottom = baselines[2] + 30 * s
            knightHeight = 176 * s
            startY = -knightHeight
            landY = size.height * 0.77
            lensRadius = 125 * s
            gap = 2.6 * s
            dotRadius = 1.0 * s
        }

        struct Knight { var visible: Bool; var y: CGFloat; var rotation: Double }

        /// Falls fast through the words, then slows to land softly (no thud, no bounce).
        func knightState(at t: TimeInterval) -> Knight {
            typealias Beat = GildedKnightOpening.Beat
            if t < Beat.fallStarts { return Knight(visible: false, y: startY - 200, rotation: 0) }
            if t >= Beat.lands { return Knight(visible: true, y: landY, rotation: 0) }
            let u = (t - Beat.fallStarts) / (Beat.lands - Beat.fallStarts)
            let e: Double
            if u < 0.78 {
                let v = u / 0.78
                e = v * v * (2.2 - 1.2 * v) * 0.92
            } else {
                let v = (u - 0.78) / 0.22
                e = 0.92 + 0.08 * (1 - pow(1 - v, 3))
            }
            return Knight(visible: true, y: startY + (landY - startY) * CGFloat(e), rotation: (1 - u) * -10)
        }
    }

    let layout: Layout
    private(set) var homeX: [Float] = []
    private(set) var homeY: [Float] = []
    private(set) var phase: [Float] = []
    private(set) var shade: [Float] = []
    var count: Int { homeX.count }

    /// x, y, size for every dot, frame after frame, from `fallStarts` until the dots settle.
    private var frames: [Float] = []
    private var frameCount = 0
    static let stepsPerSecond = 60.0
    static let settleAfterLanding = 0.9

    init(size: CGSize) {
        layout = Layout(size: size)
        sampleWords()
        simulate()
    }

    func frameIndex(at t: TimeInterval) -> Int? {
        let f = Int((t - GildedKnightOpening.Beat.fallStarts) * Self.stepsPerSecond)
        return (t >= GildedKnightOpening.Beat.fallStarts && f < frameCount) ? f : nil
    }

    func position(_ i: Int, frame: Int?) -> (Float, Float, Float) {
        guard let frame else { return (homeX[i], homeY[i], 1) }
        let o = (frame * count + i) * 3
        return (frames[o], frames[o + 1], frames[o + 2])
    }

    private func sampleWords() {
        let w = Int(layout.size.width.rounded(.up)), h = Int(layout.size.height.rounded(.up))
        guard w > 0, h > 0,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return }
        ctx.setFillColor(gray: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let s = layout.scale
        let lines: [(String, String, CGFloat)] = [
            ("Beauty", GildedKnightOpening.titleFont, 128),
            ("of", GildedKnightOpening.titleItalicFont, 72),
            ("Chess", GildedKnightOpening.titleFont, 128),
        ]
        for (index, line) in lines.enumerated() {
            let font = UIFont(name: line.1, size: line.2 * s) ?? UIFont.systemFont(ofSize: line.2 * s)
            let text = NSAttributedString(string: line.0, attributes: [
                .font: font,
                .foregroundColor: UIColor.white,
            ])
            let ctLine = CTLineCreateWithAttributedString(text)
            let width = CTLineGetTypographicBounds(ctLine, nil, nil, nil)
            // Core Graphics counts y from the bottom.
            ctx.textPosition = CGPoint(x: (CGFloat(w) - CGFloat(width)) / 2, y: CGFloat(h) - layout.baselines[index])
            CTLineDraw(ctLine, ctx)
        }
        guard let data = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return }
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        func random() -> Float {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Float(seed >> 40) / Float(1 << 24)
        }
        var y: CGFloat = 0
        while y < CGFloat(h) {
            var x: CGFloat = 0
            let row = min(h - 1, Int(y.rounded()))
            while x < CGFloat(w) {
                let col = min(w - 1, Int(x.rounded()))
                if data[row * w + col] > 110 {
                    homeX.append(Float(x))
                    homeY.append(Float(y))
                    phase.append(random() * 6.283)
                    shade.append(0.75 + random() * 0.35)
                }
                x += layout.gap
            }
            y += layout.gap
        }
    }

    private func simulate() {
        typealias Beat = GildedKnightOpening.Beat
        let n = count
        guard n > 0 else { return }
        let dt = 1 / Self.stepsPerSecond
        frameCount = Int(((Beat.lands - Beat.fallStarts) + Self.settleAfterLanding) * Self.stepsPerSecond)
        frames = [Float](repeating: 0, count: frameCount * n * 3)
        var x = homeX, y = homeY
        var vx = [Float](repeating: 0, count: n), vy = vx
        var s = [Float](repeating: 1, count: n)
        let cx = Float(layout.size.width / 2)
        let lens = Float(layout.lensRadius)
        let spring: Float = 0.16, damp: Float = 0.78

        frames.withUnsafeMutableBufferPointer { out in
            for f in 0..<frameCount {
                let t = Beat.fallStarts + Double(f) * dt
                let knightY = Float(layout.knightState(at: t).y)
                let lensOn = t < Beat.lands + 0.05
                for i in 0..<n {
                    var tx = homeX[i], ty = homeY[i], ts: Float = 1
                    if lensOn {
                        let dx = homeX[i] - cx, dy = homeY[i] - knightY
                        let d = (dx * dx + dy * dy).squareRoot()
                        if d < lens {
                            let nrm = d / lens
                            let m = nrm.squareRoot()
                            let angle = atan2(dy, dx) + (1 - nrm) * 0.36
                            tx = cx + cos(angle) * m * lens * 1.02
                            ty = knightY + sin(angle) * m * lens * 1.02
                            ts = 1 + (1 - nrm) * 1.3
                        }
                    }
                    vx[i] += (tx - x[i]) * spring
                    vy[i] += (ty - y[i]) * spring
                    vx[i] *= damp
                    vy[i] *= damp
                    if ts > 1.0001 {
                        // Inside the glass the dots follow closely, so the bulge reads as a lens.
                        x[i] += (tx - x[i]) * 0.55
                        y[i] += (ty - y[i]) * 0.55
                        vx[i] *= 0.5
                        vy[i] *= 0.5
                    }
                    x[i] += vx[i]
                    y[i] += vy[i]
                    s[i] += (ts - s[i]) * 0.35
                    let o = (f * n + i) * 3
                    out[o] = x[i]
                    out[o + 1] = y[i]
                    out[o + 2] = s[i]
                }
            }
        }
    }
}

#Preview("Gold Dust Glass - through the words") {
    GildedKnightOpening(frozenAt: 1.45)
}

#Preview("Gold Dust Glass - landed") {
    GildedKnightOpening(frozenAt: 2.6)
}
