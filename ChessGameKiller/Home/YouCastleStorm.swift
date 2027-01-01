import AVFoundation
import SwiftUI

// MARK: - The gargoyle's watch (Alex picked it, 2027-01-01)

/// Which of the three paintings the You page shows, by the player's Light / Middle / Dark
/// setting (Alex, 2027-01-01): the storm night, a gold sunset in the rain, a silver morning
/// just after the storm. Each has its own looping film (water gushing from the gargoyle's
/// mouth, the dragon beating its wings); the painting is the film's own
/// first picture, so nothing jumps when it starts.
enum YouCastleMood: String, CaseIterable {
    case dark, middle, light

    init(_ mode: HomeToneMode) {
        switch mode {
        case .dark: self = .dark
        case .middle: self = .middle
        case .light: self = .light
        }
    }

    var painting: String {
        switch self {
        case .dark: return "YouCastleWall"
        case .middle: return "YouCastleWallMiddle"
        case .light: return "YouCastleWallLight"
        }
    }

    var filmURL: URL? { Bundle.main.url(forResource: "you-castle-\(rawValue)", withExtension: "mp4") }

    /// The color the painting fades into at its foot, filling any screen taller than it.
    var base: Color {
        switch self {
        case .dark, .middle: return .black
        case .light: return Color(red: 0.87, green: 0.86, blue: 0.84)
        }
    }
}

/// The painting's film, playing over and over with no sound and no controls. It lays itself
/// exactly over the painting, so the painting shows until the film's first picture is ready
/// and nothing jumps.
struct YouCastleFilm: UIViewRepresentable {
    let url: URL

    final class FilmView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
        var looper: AVPlayerLooper?
        var url: URL?
        private var waking: NSObjectProtocol?

        func play(_ url: URL) {
            guard url != self.url else { return }
            self.url = url
            let player = AVQueuePlayer()
            // The film is silent: it never stops music the player has on.
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
            playerLayer.player = player
            player.play()
            if waking == nil {
                // Leaving the app pauses a film; coming back picks it up.
                waking = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                                                object: nil, queue: .main) { [weak self] _ in
                    self?.playerLayer.player?.play()
                }
            }
        }

        func stop() {
            playerLayer.player?.pause()
            looper?.disableLooping()
            looper = nil
            playerLayer.player = nil
            url = nil
            if let waking { NotificationCenter.default.removeObserver(waking) }
            waking = nil
        }
    }

    func makeUIView(context: Context) -> FilmView {
        let view = FilmView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.playerLayer.videoGravity = .resizeAspectFill
        view.play(url)
        return view
    }

    func updateUIView(_ view: FilmView, context: Context) {
        view.play(url)
    }

    static func dismantleUIView(_ view: FilmView, coordinator: ()) {
        view.stop()
    }
}

/// Where a spot of the You castle painting lands on the screen. The painting (YouCastleWall,
/// 1536 × 2752) fills the screen by its height on a phone, cut evenly at both sides, and by its
/// width on a wider screen, from the top. Spots are given as fractions of the painting.
struct YouCastleMap {
    static let aspect: CGFloat = 1536.0 / 2752.0

    let size: CGSize

    var width: CGFloat { max(size.width, size.height * Self.aspect) }
    var height: CGFloat { width / Self.aspect }
    var left: CGFloat { (size.width - width) / 2 }
    /// Sizes in the weather were set on a 390-point-wide phone, where the painting is 471 wide.
    var scale: CGFloat { width / 471 }

    func point(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
        CGPoint(x: left + u * width, y: v * height)
    }

    func rect(_ u: CGFloat, _ v: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(origin: point(u, v), size: CGSize(width: w * width, height: h * height))
    }
}

/// The painted spots the weather keeps to: where the gargoyle's water falls, the torches of the
/// lake castle, the lake, the moon. Measured on the painting itself.
enum YouCastleSpots {
    /// From the gargoyle's mouth down into the gorge.
    static let stream: [(CGFloat, CGFloat)] = [(0.591, 0.334), (0.527, 0.363), (0.488, 0.436), (0.458, 0.509),
                                                 (0.430, 0.580), (0.410, 0.668)]
    static let torches: [(CGFloat, CGFloat)] = [(0.109, 0.425), (0.232, 0.431), (0.336, 0.434), (0.384, 0.438),
                                                  (0.417, 0.418), (0.056, 0.443)]
    /// The lake, left of the gargoyle's wall: from and to, across and down.
    static let lake = (u: (CGFloat(0.0), CGFloat(0.70)), v: (CGFloat(0.50), CGFloat(0.60)))
    static let moon: (CGFloat, CGFloat) = (0.319, 0.178)
    /// Where the dragon hovers in the paintings' sky.
    static let dragon: (u: CGFloat, v: CGFloat, w: CGFloat, h: CGFloat) = (123.0 / 1536, 376.0 / 2752,
                                                                           863.0 / 1536, 400.0 / 2752)
}

/// The weather over the painting's film, all drawn live so it never repeats the same way:
/// slanting rain, rain pocking the lake, fog and cloud drifting, lightning lighting the sky now
/// and then, and drops landing on the glass that fade, some running down (as the sideways
/// scenes, Alex's "Some run down").
struct YouCastleStorm: View {
    var mood: YouCastleMood = .dark
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 1.3 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000)
            Canvas { context, size in
                Self.draw(&context, size: size, t: t, flashes: !reduceMotion, mood: mood)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Drawing

    static let rainDrops = 170
    static let lightningEvery: Double = 5

    /// The film already has the gargoyle's water, the dragon and the torches; the code adds what
    /// should never repeat: rain, rain pocking the lake, fog, lightning and drops on the glass.
    /// The night gets all of it; the sunset a lighter rain; the silver morning a drizzle.
    static func draw(_ context: inout GraphicsContext, size: CGSize, t: Double, flashes: Bool,
                     mood: YouCastleMood = .dark) {
        let map = YouCastleMap(size: size)
        switch mood {
        case .dark:
            moon(&context, map, t)
            clouds(&context, map, t)
            ripples(&context, map, t, strength: 1)
            fog(&context, map, t, color: Color(red: 0.59, green: 0.65, blue: 0.73), opacity: 0.1)
            rain(&context, size, map, t, drops: rainDrops, color: rainColor, strength: 1)
            if flashes { lightning(&context, size, t) }
            glass(&context, size, map, t, slots: glassSlots)
        case .middle:
            ripples(&context, map, t, strength: 0.8)
            fog(&context, map, t, color: Color(red: 0.98, green: 0.78, blue: 0.5), opacity: 0.06)
            rain(&context, size, map, t, drops: 120, color: Color(red: 1, green: 0.9, blue: 0.75), strength: 0.8)
            glass(&context, size, map, t, slots: 10)
        case .light:
            ripples(&context, map, t, strength: 0.5)
            rain(&context, size, map, t, drops: 60, color: Color(red: 0.42, green: 0.46, blue: 0.52), strength: 0.7)
            glass(&context, size, map, t, slots: 8)
        }
    }

    /// A steady number in 0..<1 for each drop, cloud or ripple and each of its rounds.
    static func noise(_ i: Int, _ k: Int = 0) -> Double {
        let x = sin(Double(i) * 12.9898 + Double(k) * 78.233) * 43_758.5453
        return x - x.rounded(.down)
    }

    private static func glow(_ context: inout GraphicsContext, at p: CGPoint, radius r: CGFloat, color: Color, opacity: Double) {
        guard opacity > 0.002, r > 0 else { return }
        let box = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
        context.fill(Path(ellipseIn: box),
                     with: .radialGradient(Gradient(colors: [color.opacity(opacity), color.opacity(0)]),
                                           center: p, startRadius: 0, endRadius: r))
    }

    static let moonLight = Color(red: 0.86, green: 0.9, blue: 1)
    static let stormDark = Color(red: 0.047, green: 0.063, blue: 0.1)
    static let fire = Color(red: 1, green: 0.67, blue: 0.24)
    static let rainColor = Color(red: 0.78, green: 0.84, blue: 0.92)

    private static func moon(_ context: inout GraphicsContext, _ map: YouCastleMap, _ t: Double) {
        let p = map.point(YouCastleSpots.moon.0, YouCastleSpots.moon.1)
        glow(&context, at: p, radius: 70 * map.scale, color: moonLight, opacity: 0.14 + 0.05 * sin(t * 0.7))
    }

    /// Thin dark cloud drifting across the moon, left to right.
    private static func clouds(_ context: inout GraphicsContext, _ map: YouCastleMap, _ t: Double) {
        let moon = map.point(YouCastleSpots.moon.0, YouCastleSpots.moon.1)
        let span = map.size.width + 240 * map.scale
        for i in 0..<3 {
            let r = CGFloat(50 + 40 * noise(i, 1)) * map.scale
            let speed = Double(CGFloat(10 + 8 * noise(i, 2)) * map.scale)
            let x = CGFloat((noise(i, 3) * Double(span) + t * speed).truncatingRemainder(dividingBy: Double(span))) - 120 * map.scale
            let y = moon.y + CGFloat(noise(i, 4) - 0.5) * 80 * map.scale
            glow(&context, at: CGPoint(x: x, y: y), radius: r, color: stormDark, opacity: 0.5)
        }
    }

    static let rippleSlots = 24
    static let rippleLasts: Double = 0.9

    private static func ripples(_ context: inout GraphicsContext, _ map: YouCastleMap, _ t: Double, strength: Double) {
        let lake = YouCastleSpots.lake
        for k in 0..<rippleSlots {
            let local = t / rippleLasts + noise(k, 9)
            let round = Int(local.rounded(.down))
            let p = local - Double(round)
            let u = lake.u.0 + (lake.u.1 - lake.u.0) * CGFloat(noise(k, round))
            let v = lake.v.0 + (lake.v.1 - lake.v.0) * CGFloat(noise(k, round + 7_919))
            let c = map.point(u, v)
            let r = CGFloat(2 + p * 14) * map.scale
            let ring = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.28, width: r * 2, height: r * 0.56))
            context.stroke(ring, with: .color(rainColor.opacity(0.3 * strength * (1 - p))), lineWidth: 0.8)
        }
    }

    /// A point along the gargoyle's stream, 0 at the mouth and 1 where it falls out of sight.
    static func streamPoint(_ f: Double, _ map: YouCastleMap) -> CGPoint {
        let spots = YouCastleSpots.stream
        let scaled = min(max(f, 0), 1) * Double(spots.count - 1)
        let i = min(Int(scaled), spots.count - 2)
        let w = CGFloat(scaled - Double(i))
        let a = map.point(spots[i].0, spots[i].1), b = map.point(spots[i + 1].0, spots[i + 1].1)
        return CGPoint(x: a.x + (b.x - a.x) * w, y: a.y + (b.y - a.y) * w)
    }

    private static func fog(_ context: inout GraphicsContext, _ map: YouCastleMap, _ t: Double, color: Color, opacity: Double) {
        let span = map.size.width + 360 * map.scale
        for i in 0..<5 {
            let r = CGFloat(110 + 70 * noise(i, 21)) * map.scale
            let speed = Double(CGFloat(5 + 7 * noise(i, 22)) * map.scale)
            let x = CGFloat((noise(i, 23) * Double(span) + t * speed).truncatingRemainder(dividingBy: Double(span))) - 180 * map.scale
            let y = map.point(0, CGFloat(0.5 + 0.12 * noise(i, 24))).y
            glow(&context, at: CGPoint(x: x, y: y), radius: r, color: color, opacity: opacity)
        }
    }

    private static func rain(_ context: inout GraphicsContext, _ size: CGSize, _ map: YouCastleMap, _ t: Double,
                             drops: Int, color: Color, strength: Double) {
        let slant = 0.24
        let wide = Double(size.width) * 1.3
        let tall = Double(size.height) + 40
        let scale = Double(map.scale)
        for i in 0..<drops {
            let z = 0.3 + 0.7 * noise(i, 31)
            let speed = 950 * (0.7 + 0.6 * noise(i, 32)) * scale
            let length = 24 * (0.6 + 0.8 * noise(i, 33)) * scale
            let fall = t * speed
            let y = (noise(i, 34) * tall + fall).truncatingRemainder(dividingBy: tall) - 20
            var x = (noise(i, 35) * wide - fall * slant).truncatingRemainder(dividingBy: wide)
            if x < 0 { x += wide }
            var streak = Path()
            streak.move(to: CGPoint(x: x, y: y))
            streak.addLine(to: CGPoint(x: x + length * slant, y: y - length))
            context.stroke(streak, with: .color(color.opacity(0.33 * z * strength)),
                           style: StrokeStyle(lineWidth: CGFloat(z * 1.1), lineCap: .round))
        }
    }

    /// How bright the lightning is at a moment, 0 when the sky is dark. Once in each stretch of
    /// `lightningEvery` seconds, at its own time, a quick double flash.
    static func lightning(at t: Double) -> Double {
        let round = Int((t / lightningEvery).rounded(.down))
        let start = Double(round) * lightningEvery + noise(round, 41) * (lightningEvery - 1)
        let d = t - start
        func pulse(_ d: Double) -> Double {
            guard d >= 0, d < 0.35 else { return 0 }
            return d < 0.05 ? d / 0.05 : 1 - (d - 0.05) / 0.3
        }
        return max(pulse(d), 0.7 * pulse(d - 0.18))
    }

    private static func lightning(_ context: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let f = lightning(at: t)
        guard f > 0 else { return }
        context.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .color(Color(red: 0.75, green: 0.82, blue: 1).opacity(0.28 * f * f)))
    }

    static let glassSlots = 14

    private static func glass(_ context: inout GraphicsContext, _ size: CGSize, _ map: YouCastleMap, _ t: Double, slots: Int) {
        for k in 0..<slots {
            let life = 3 + 4 * noise(k, 51)
            let local = t / life + noise(k, 52)
            let round = Int(local.rounded(.down))
            let age = (local - Double(round)) * life
            let x = size.width * CGFloat(noise(k, round + 101))
            var y = size.height * 0.62 * CGFloat(noise(k, round + 202))
            let r = CGFloat(2 + 4 * noise(k, round + 303)) * map.scale
            let runs = noise(k, round + 404) < 0.35
            let opacity: Double = min(1, age * 3) * max(0, 1 - age / life)
            if runs && age > 1 {
                let fallen = CGFloat(35 * (age - 1) * (age - 1)) * map.scale
                let moved = min(fallen, size.height)
                var trail = Path()
                trail.move(to: CGPoint(x: x, y: y))
                y += moved
                trail.addLine(to: CGPoint(x: x, y: y))
                context.stroke(trail, with: .color(rainColor.opacity(0.12 * opacity)),
                               style: StrokeStyle(lineWidth: r * 0.6, lineCap: .round))
            }
            let c = CGPoint(x: x, y: y)
            let box = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: box),
                         with: .radialGradient(Gradient(stops: [
                            .init(color: .white.opacity(0.5 * opacity), location: 0),
                            .init(color: rainColor.opacity(0.18 * opacity), location: 0.6),
                            .init(color: .black.opacity(0.25 * opacity), location: 1)]),
                                               center: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.3), startRadius: 0, endRadius: r))
        }
    }
}

// MARK: - The You panel over the storm

/// The You panel's look over the gargoyle's night, as Alex saw it in the picture: dark glass with
/// a fine gold edge, "You" in Cormorant, each door a gold-edged tile with its sign in gold, its
/// name in Cinzel capitals and its line beneath.
enum YouNight {
    static let gold = Color(red: 0.906, green: 0.78, blue: 0.478)
    static let ivory = Color(red: 0.957, green: 0.918, blue: 0.831)
    static let line = Color(red: 0.63, green: 0.6, blue: 0.56)
    static let hairline = gold.opacity(0.16)
    static let title = Font.custom("CormorantGaramond-SemiBold", size: 34, relativeTo: .title)
    // Over the silver morning (Light): pale glass, dark ink, a deeper gold that reads on it.
    static let ink = Color(red: 0.17, green: 0.145, blue: 0.11)
    static let deepGold = Color(red: 0.6, green: 0.45, blue: 0.18)
    static let pearl = Color(red: 0.97, green: 0.95, blue: 0.91)
    static let silverLine = Color(red: 0.36, green: 0.33, blue: 0.29)
}

struct YouNightRow: View {
    let glyph: String
    let title: String
    let detail: String
    var silver = false
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var tile: CGFloat = 36

    private var gold: Color { silver ? YouNight.deepGold : YouNight.gold }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Glyph(name: glyph, size: tile * 0.55)
                    .foregroundStyle(gold)
                    .frame(width: tile, height: tile)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(silver ? Color.white.opacity(0.5) : Color.black.opacity(0.25)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(gold.opacity(0.45), lineWidth: 1))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title.uppercased())
                        .font(.carved(15, relativeTo: .headline))
                        .tracking(1)
                        .foregroundStyle(silver ? YouNight.ink : Color(red: 0.95, green: 0.886, blue: 0.714))
                    Text(detail)
                        .font(.app(.footnote))
                        .foregroundStyle(silver ? YouNight.silverLine : YouNight.line)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.app(.footnote, weight: .semibold))
                    .foregroundStyle(gold)
            }
            .padding(.vertical, 11)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomePressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
    }
}

struct YouNightHairline: View {
    var silver = false

    var body: some View {
        Rectangle().fill(silver ? YouNight.deepGold.opacity(0.22) : YouNight.hairline).frame(height: 0.5).accessibilityHidden(true)
    }
}
