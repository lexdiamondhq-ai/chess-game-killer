import AVFoundation
import SwiftUI
import CoreText
import UIKit

/// The opening as the app starts, on every open: "Slow Motion Gold" (Alex's pick, 2026-12-13).
///
/// Out of the black launch screen (`LaunchDark`), "Beauty / of Chess" gathers in fine gold dots
/// (Cormorant Garamond, "of" in its italic) in the top third, from left to right (`0 -> 0.45s`). A gold
/// knight (290 pt on an 844 pt screen) glides down from above, straight through the words, and
/// settles in the middle of the screen (`0.45s -> 2.45s`), shedding a trail of gold dust: as it passes, the dots around it bulge outward
/// as if the words were seen through a glass ball, then spring back. A pool of gold light grows on
/// a dark glossy floor as it nears, and it settles there with a thin ring and a soft
/// haptic (`2.45s`). The whole picture pushes in slowly like a film camera, then dissolves into Home
/// (`3.2s -> 3.7s`). Alex, 2026-12-14: smaller, centred and quicker than the first cut.
/// Sound (Alex, 2026-12-14): a soft temple bell as the fall begins, with strings swelling into the landing.
///
/// The dots and the dust are worked out once per screen size (`GoldDustField`) and replayed by
/// time, so a frozen time (tests, previews) draws exactly what the phone shows at that moment.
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
    /// The simulated dots and dust, built once for the screen size.
    @State private var fieldCache = GoldDustField.Cache()

    /// The choreography beats, in seconds from launch.
    enum Beat {
        static let wordsGather = 0.0
        static let wordsLength = 0.45
        static let fallStarts = 0.45
        static let lands = 2.45
        static let dissolves = 3.20
        static let dissolveLength = 0.50
        /// The slow camera push-in over the whole opening.
        static let pushIn = 0.06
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
        if reduceMotion { return 3.17 }
        guard let startedAt else { return 0 }
        return max(0, date.timeIntervalSince(startedAt))
    }

    // MARK: - Drawing

    private static let gold: (r: Double, g: Double, b: Double) = (240, 205, 135)
    private static let lensTint: (r: Double, g: Double, b: Double) = (255, 238, 200)
    private static let floorGold = Color(red: 0.94, green: 0.78, blue: 0.47)

    private func draw(in ctx: inout GraphicsContext, size: CGSize, time t: TimeInterval) {
        guard size.width > 10, size.height > 10 else { return }
        let field = fieldCache.field(for: size)
        let layout = field.layout

        // Warm black stage (it does not move with the camera).
        let full = CGRect(origin: .zero, size: size)
        ctx.fill(Path(full), with: .color(.black))
        ctx.fill(
            Path(full),
            with: .radialGradient(
                Gradient(colors: [Color(hex: 0x17120C), Color(hex: 0x030203)]),
                center: CGPoint(x: size.width / 2, y: size.height * 0.45),
                startRadius: 40,
                endRadius: size.height * 0.75
            )
        )

        // The slow camera push-in.
        var scene = ctx
        let zoom = 1 + Beat.pushIn * Self.clamp(t / (Beat.dissolves + Beat.dissolveLength))
        let pivot = CGPoint(x: size.width / 2, y: size.height * 0.55)
        scene.translateBy(x: pivot.x, y: pivot.y)
        scene.scaleBy(x: zoom, y: zoom)
        scene.translateBy(x: -pivot.x, y: -pivot.y)

        drawDots(field, in: &scene, time: t, width: size.width)

        let knight = layout.knightState(at: t)
        guard knight.visible else { return }
        let cx = size.width / 2
        let s = layout.scale
        let kh = layout.knightHeight
        let kw = kh * layout.knightAspect
        let floorY = layout.floorY
        let image = scene.resolve(Image(Self.knightImageName))

        // A pool of gold light grows on the floor as the knight nears it.
        let near = Self.clamp(Double((knight.y - (layout.landY - 200 * s)) / (200 * s)))
        let glowR = kh * 0.48
        var glow = scene
        glow.translateBy(x: cx, y: floorY)
        glow.scaleBy(x: 1, y: 0.2)
        glow.fill(
            Path(ellipseIn: CGRect(x: -glowR, y: -glowR, width: glowR * 2, height: glowR * 2)),
            with: .radialGradient(
                Gradient(colors: [Self.floorGold.opacity(0.6 * near * near), .clear]),
                center: .zero, startRadius: 2, endRadius: glowR
            )
        )
        // One thin ring spreads out as it settles.
        let lu = Self.clamp((t - Beat.lands) / 0.9)
        if t > Beat.lands && lu < 1 {
            let rx = (60 + lu * 150) * kh / 400
            scene.stroke(
                Path(ellipseIn: CGRect(x: cx - rx, y: floorY - rx * 0.16, width: rx * 2, height: rx * 0.32)),
                with: .color(Color(red: 0.94, green: 0.80, blue: 0.55).opacity(0.5 * (1 - lu))),
                lineWidth: 1
            )
        }

        // Its reflection in the dark glossy floor.
        if near > 0 {
            var mirror = scene
            mirror.opacity = 0.16 * near
            mirror.translateBy(x: cx, y: floorY + (floorY - knight.y))
            mirror.scaleBy(x: 1, y: -1)
            mirror.rotate(by: .degrees(-knight.rotation))
            mirror.draw(image, in: CGRect(x: -kw / 2, y: -kh / 2, width: kw, height: kh))
            // The floor fades the reflection out into the dark.
            scene.fill(
                Path(CGRect(x: -size.width, y: floorY + 1, width: size.width * 3, height: size.height)),
                with: .linearGradient(
                    Gradient(colors: [Color(red: 0.04, green: 0.03, blue: 0.024).opacity(0), Color(red: 0.031, green: 0.024, blue: 0.02)]),
                    startPoint: CGPoint(x: 0, y: floorY),
                    endPoint: CGPoint(x: 0, y: floorY + kh * 0.55)
                )
            )
        }

        drawDust(field, in: &scene, time: t)

        var piece = scene
        piece.translateBy(x: cx, y: knight.y)
        piece.rotate(by: .degrees(knight.rotation))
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

    /// The gold dust the knight sheds as it falls: soft specks that drift upward and fade.
    private func drawDust(_ field: GoldDustField, in ctx: inout GraphicsContext, time t: TimeInterval) {
        let bucketCount = 6
        var halos = [Path](repeating: Path(), count: bucketCount)
        var cores = [Path](repeating: Path(), count: bucketCount)
        field.forEachDust(at: t) { x, y, r, life in
            let b = min(bucketCount - 1, max(0, Int(life * Double(bucketCount))))
            let hr = r * 2
            halos[b].addEllipse(in: CGRect(x: x - hr, y: y - hr, width: hr * 2, height: hr * 2))
            cores[b].addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
        let halo = Color(red: 0.98, green: 0.84, blue: 0.55)
        let core = Color(red: 1.0, green: 0.91, blue: 0.67)
        for b in 0..<bucketCount {
            let life = (Double(b) + 0.5) / Double(bucketCount)
            if !halos[b].isEmpty { ctx.fill(halos[b], with: .color(halo.opacity(life * 0.10))) }
            if !cores[b].isEmpty { ctx.fill(cores[b], with: .color(core.opacity(life * 0.9))) }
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
        // A soft tap in the hand as the knight settles.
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

/// "Beauty / of Chess" as fine gold dots, how every dot moves while the knight passes through, and
/// the dust it sheds. Built once for a screen size: the words are drawn with Core Text, sampled on a
/// fine grid, and the fall is simulated at 60 steps a second (a spring pulls each dot home; inside
/// the glass ball the dots are pushed outward and swirled a little). Drawing then only looks up a
/// frame. The dust is worked out from seeded numbers, so it is the same on every open.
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
        /// Everything is laid out on a 390 x 844 design and scaled to the screen; the knight settles
        /// in the middle of the screen (its centre at 58% of the height).
        let scale: CGFloat
        let baselines: [CGFloat]
        let knightHeight: CGFloat
        let knightAspect: CGFloat = 606.0 / 1200.0
        let startY: CGFloat
        let landY: CGFloat
        let floorY: CGFloat
        let lensRadius: CGFloat
        let gap: CGFloat
        let dotRadius: CGFloat

        init(size: CGSize) {
            self.size = size
            let s = min(size.width / 390, size.height / 844)
            scale = s
            let centre = size.height * 0.21
            // Design baselines 150 / 205 / 284 around a block centred at 177: the title sits
            // in the top third, above the knight.
            baselines = [150, 205, 284].map { centre + ($0 - 177) * s }
            knightHeight = 290 * s
            startY = -knightHeight / 2 - 20
            landY = size.height * 0.58
            floorY = landY + knightHeight * 0.48
            lensRadius = max(knightHeight * 0.62, 170 * s)
            gap = 2.6 * s
            dotRadius = 1.0 * s
        }

        struct Knight { var visible: Bool; var y: CGFloat; var rotation: Double }

        /// A calm glide: mostly steady, easing in at the top and settling very softly.
        func knightState(at t: TimeInterval) -> Knight {
            typealias Beat = GildedKnightOpening.Beat
            if t < Beat.fallStarts { return Knight(visible: false, y: startY, rotation: 0) }
            let u = min(1, (t - Beat.fallStarts) / (Beat.lands - Beat.fallStarts))
            let io = u < 0.5 ? 4 * u * u * u : 1 - pow(-2 * u + 2, 3) / 2
            let e = 0.35 * u + 0.65 * io
            return Knight(visible: true, y: startY + (landY - startY) * CGFloat(e), rotation: (1 - io) * -6)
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
    static let settleAfterLanding = 0.7

    /// The dust: one speck every 1/540 s from `fallStarts` until just after landing.
    private var dustSeeds: [(dx: Float, dy: Float, vx: Float, vy: Float, r: Float)] = []
    static let dustPerSecond = 540.0
    static let dustLife = 100.0 / 60.0

    init(size: CGSize) {
        layout = Layout(size: size)
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        let random = { () -> Float in
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Float(seed >> 40) / Float(1 << 24)
        }
        sampleWords(random)
        makeDust(random)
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

    /// Calls `body(x, y, radius, life)` for every speck of dust alive at `t` (life 1 -> 0).
    func forEachDust(at t: TimeInterval, _ body: (CGFloat, CGFloat, CGFloat, Double) -> Void) {
        typealias Beat = GildedKnightOpening.Beat
        let kw = Float(layout.knightHeight * layout.knightAspect), kh = Float(layout.knightHeight)
        let cx = Float(layout.size.width / 2)
        let s = Float(layout.scale)
        for (i, d) in dustSeeds.enumerated() {
            let born = Beat.fallStarts + Double(i) / Self.dustPerSecond
            let age = t - born
            guard age >= 0, age < Self.dustLife else { continue }
            let steps = Float(age * Self.stepsPerSecond)
            let bornY = Float(layout.knightState(at: born).y)
            let x = cx + d.dx * kw * 0.8 + d.vx * steps * s
            let rise = d.vy * (1 - pow(0.99, steps)) / 0.01
            let y = bornY + d.dy * kh * 0.7 + rise * s
            body(CGFloat(x), CGFloat(y), CGFloat(d.r * s), 1 - age / Self.dustLife)
        }
    }

    private func makeDust(_ random: () -> Float) {
        typealias Beat = GildedKnightOpening.Beat
        let total = Int(((Beat.lands + 0.3) - Beat.fallStarts) * Self.dustPerSecond)
        dustSeeds.reserveCapacity(total)
        for _ in 0..<total {
            dustSeeds.append((
                dx: random() - 0.5,
                dy: random() - 0.3,
                vx: (random() - 0.5) * 0.5,
                vy: -0.3 - random() * 0.6,
                r: 0.4 + random() * 0.9
            ))
        }
    }

    private func sampleWords(_ random: () -> Float) {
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
            ("Beauty", GildedKnightOpening.titleFont, 104),
            ("of", GildedKnightOpening.titleItalicFont, 58),
            ("Chess", GildedKnightOpening.titleFont, 104),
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
        let spring: Float = 0.12, damp: Float = 0.82

        frames.withUnsafeMutableBufferPointer { out in
            for f in 0..<frameCount {
                let t = Beat.fallStarts + Double(f) * dt
                let knightY = Float(layout.knightState(at: t).y)
                let lensOn = t < Beat.lands
                for i in 0..<n {
                    var tx = homeX[i], ty = homeY[i], ts: Float = 1
                    if lensOn {
                        let dx = homeX[i] - cx, dy = homeY[i] - knightY
                        let d = (dx * dx + dy * dy).squareRoot()
                        if d < lens {
                            let nrm = d / lens
                            let m = nrm.squareRoot()
                            let angle = atan2(dy, dx) + (1 - nrm) * 0.3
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
                        x[i] += (tx - x[i]) * 0.5
                        y[i] += (ty - y[i]) * 0.5
                        vx[i] *= 0.5
                        vy[i] *= 0.5
                    }
                    x[i] += vx[i]
                    y[i] += vy[i]
                    s[i] += (ts - s[i]) * 0.3
                    let o = (f * n + i) * 3
                    out[o] = x[i]
                    out[o + 1] = y[i]
                    out[o + 2] = s[i]
                }
            }
        }
    }
}

#Preview("Slow Motion Gold - through the words") {
    GildedKnightOpening(frozenAt: 1.3)
}

#Preview("Slow Motion Gold - settled") {
    GildedKnightOpening(frozenAt: 3.1)
}
