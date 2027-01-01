import SwiftUI

// MARK: - The gargoyle's watch (Alex picked it, 2027-01-01)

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
    /// The dragon's picture (YouCastleDragon) where it was cut from the painting.
    static let dragon: (u: CGFloat, v: CGFloat, w: CGFloat, h: CGFloat) = (123.0 / 1536, 376.0 / 2752,
                                                                           863.0 / 1536, 400.0 / 2752)
}

/// The storm over the painting, all drawn live so it never repeats the same way: slanting rain,
/// rain pocking the lake, water shimmering down the gargoyle's stream, torches flickering, fog
/// and cloud drifting, lightning lighting the sky now and then, and drops landing on the glass
/// that fade, some running down (as the sideways scenes, Alex's "Some run down").
struct YouCastleStorm: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 1.3 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000)
            Canvas { context, size in
                Self.draw(&context, size: size, t: t, flashes: !reduceMotion)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Drawing

    static let rainDrops = 170
    static let lightningEvery: Double = 5

    static func draw(_ context: inout GraphicsContext, size: CGSize, t: Double, flashes: Bool) {
        let map = YouCastleMap(size: size)
        moon(&context, map, t)
        clouds(&context, map, t)
        torches(&context, map, t)
        ripples(&context, map, t)
        stream(&context, map, t)
        fog(&context, map, t)
        rain(&context, size, map, t)
        if flashes { lightning(&context, size, t) }
        glass(&context, size, map, t)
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

    private static func torches(_ context: inout GraphicsContext, _ map: YouCastleMap, _ t: Double) {
        for (u, v) in YouCastleSpots.torches {
            let flicker = 0.35 + 0.25 * sin(t * 9 + Double(u) * 40) + 0.15 * sin(t * 23 + Double(v) * 70)
            glow(&context, at: map.point(u, v), radius: 13 * map.scale, color: fire, opacity: max(0, flicker))
        }
    }

    static let rippleSlots = 24
    static let rippleLasts: Double = 0.9

    private static func ripples(_ context: inout GraphicsContext, _ map: YouCastleMap, _ t: Double) {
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
            context.stroke(ring, with: .color(rainColor.opacity(0.3 * (1 - p))), lineWidth: 0.8)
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

    private static func stream(_ context: inout GraphicsContext, _ map: YouCastleMap, _ t: Double) {
        let pieces = 18
        for i in 0..<pieces {
            let p = (t * 1.5 + Double(i) / Double(pieces)).truncatingRemainder(dividingBy: 1)
            let at = streamPoint(p, map)
            var dash = Path()
            dash.move(to: at)
            dash.addLine(to: CGPoint(x: at.x - 1.2 * map.scale, y: at.y + 10 * map.scale))
            context.stroke(dash, with: .color(Color(red: 0.88, green: 0.93, blue: 0.99).opacity(0.32 * (1 - p * 0.7))),
                           style: StrokeStyle(lineWidth: CGFloat(1.4 * (1 - p) + 0.5), lineCap: .round))
        }
        // Spray at the mouth.
        let mouth = streamPoint(0, map)
        for i in 0..<6 {
            let p = (t * 2 + Double(i) / 6).truncatingRemainder(dividingBy: 1)
            let x = mouth.x + CGFloat(noise(i, Int(t * 2)) - 0.5) * 6 * map.scale
            let dot = CGRect(x: x - 1.2, y: mouth.y + CGFloat(4 + p * 10) * map.scale - 1.2, width: 2.4, height: 2.4)
            context.fill(Path(ellipseIn: dot), with: .color(Color.white.opacity(0.3 * (1 - p))))
        }
    }

    private static func fog(_ context: inout GraphicsContext, _ map: YouCastleMap, _ t: Double) {
        let span = map.size.width + 360 * map.scale
        for i in 0..<5 {
            let r = CGFloat(110 + 70 * noise(i, 21)) * map.scale
            let speed = Double(CGFloat(5 + 7 * noise(i, 22)) * map.scale)
            let x = CGFloat((noise(i, 23) * Double(span) + t * speed).truncatingRemainder(dividingBy: Double(span))) - 180 * map.scale
            let y = map.point(0, CGFloat(0.5 + 0.12 * noise(i, 24))).y
            glow(&context, at: CGPoint(x: x, y: y), radius: r, color: Color(red: 0.59, green: 0.65, blue: 0.73), opacity: 0.1)
        }
    }

    private static func rain(_ context: inout GraphicsContext, _ size: CGSize, _ map: YouCastleMap, _ t: Double) {
        let slant = 0.24
        let wide = Double(size.width) * 1.3
        let tall = Double(size.height) + 40
        let scale = Double(map.scale)
        for i in 0..<rainDrops {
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
            context.stroke(streak, with: .color(rainColor.opacity(0.33 * z)),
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

    private static func glass(_ context: inout GraphicsContext, _ size: CGSize, _ map: YouCastleMap, _ t: Double) {
        for k in 0..<glassSlots {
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

/// The dragon, cut from the painting, hovering in the storm: it rises and sinks on slow wing
/// beats, drifts a little and tilts into the wind (Alex picked "dragon hovers", 2027-01-01).
struct YouCastleDragon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let rise: CGFloat = 6
    static let beat: Double = 4.2

    var body: some View {
        GeometryReader { geo in
            let map = YouCastleMap(size: geo.size)
            let spot = YouCastleSpots.dragon
            let box = map.rect(spot.u, spot.v, spot.w, spot.h)
            TimelineView(.animation(paused: reduceMotion)) { timeline in
                let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000)
                let hover = Self.hover(at: t)
                Image("YouCastleDragon")
                    .resizable()
                    .interpolation(.high)
                    .frame(width: box.width, height: box.height)
                    .scaleEffect(x: 1, y: hover.wings, anchor: .center)
                    .rotationEffect(.degrees(hover.tilt))
                    .position(x: box.midX + hover.x * map.scale, y: box.midY + hover.y * map.scale)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Where the dragon is at a moment, in points on a 390-wide phone: up and down with its
    /// wing beat, a slower drift across, a tilt into the wind, and its wings lifting a little
    /// as it rises.
    static func hover(at t: Double) -> (x: CGFloat, y: CGFloat, tilt: Double, wings: CGFloat) {
        let beatPhase = t * 2 * .pi / beat
        let y = -sin(beatPhase) * Double(rise)
        let x = sin(t * 2 * .pi / 11) * 5
        let tilt = sin(t * 2 * .pi / 7.5) * 1.6
        let wings = 1 + 0.02 * sin(beatPhase + .pi / 2)
        return (CGFloat(x), CGFloat(y), tilt, CGFloat(wings))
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
}

struct YouNightRow: View {
    let glyph: String
    let title: String
    let detail: String
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var tile: CGFloat = 36

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Glyph(name: glyph, size: tile * 0.55)
                    .foregroundStyle(YouNight.gold)
                    .frame(width: tile, height: tile)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.25)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(YouNight.gold.opacity(0.45), lineWidth: 1))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title.uppercased())
                        .font(.carved(15, relativeTo: .headline))
                        .tracking(1)
                        .foregroundStyle(Color(red: 0.95, green: 0.886, blue: 0.714))
                    Text(detail)
                        .font(.app(.footnote))
                        .foregroundStyle(YouNight.line)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.app(.footnote, weight: .semibold))
                    .foregroundStyle(YouNight.gold)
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
    var body: some View {
        Rectangle().fill(YouNight.hairline).frame(height: 0.5).accessibilityHidden(true)
    }
}
