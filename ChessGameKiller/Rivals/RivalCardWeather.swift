import SwiftUI

// The rival's card above the board comes alive (Alex, 2026-11-11): its coin turns now and then,
// flips when the rival takes a piece and dulls and cracks when the rival is losing, and behind
// the card is a dark slice of the rival's own film with that film's weather moving over it.
// The Apprentice's castle basement fills with drifting stove smoke, the Cub's birch woods drop leaves by lantern light, the Hunter's night forest snows, the
// Berserker's battlefield storms with lightning, the Lionheart's hall flickers with torches and
// sparks, and the Ashen King's throne burns with falling ash and rising embers.

/// The weather of a rival's film.
enum RivalWeather {
    case smoke, leaves, snow, storm, torches, ash

    init(_ level: MatchController.Level) {
        switch level {
        case .novice: self = .smoke
        case .beginner: self = .leaves
        case .casual: self = .snow
        case .club: self = .storm
        case .expert: self = .torches
        case .grandmaster: self = .ash
        }
    }
}

/// Behind the rival's card: the film's slice, a veil that keeps the words readable, and the
/// weather. With Reduce Motion on, the weather holds still.
struct RivalCardBackdrop: View {
    let rival: Rival

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.weatherRests) private var rests
    /// Nothing is drawn thirty times a second for a card nobody can see.
    private var paused: Bool { reduceMotion || rests || scenePhase != .active }

    private var weather: RivalWeather { RivalWeather(rival.level) }

    var body: some View {
        ZStack {
            Image("rival-" + rival.slug + "-card")
                .resizable()
                .interpolation(.high)
                .scaledToFill()
            // Darker on the left, where the coin and the words are.
            LinearGradient(colors: [.black.opacity(0.58), .black.opacity(0.32), .black.opacity(0.12)],
                           startPoint: .leading, endPoint: .trailing)
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { timeline in
                Canvas { context, size in
                    let time = reduceMotion ? 3.2 : timeline.date.timeIntervalSinceReferenceDate
                    WeatherPainter(weather: weather, time: time, size: size).paint(&context)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct WeatherRestsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The screen a rival's card is on is covered by another (Settings, Rewind, Leo): its weather rests.
    var weatherRests: Bool {
        get { self[WeatherRestsKey.self] }
        set { self[WeatherRestsKey.self] = newValue }
    }
}

/// Draws one frame of a rival's weather. Every flake, drop, leaf and spark comes from its index,
/// so the weather runs on its own without any state.
private struct WeatherPainter {
    let weather: RivalWeather
    let time: Double
    let size: CGSize

    private var w: Double { size.width }
    private var h: Double { size.height }

    /// A steady random number in 0..<1 for particle `i`, `salt` telling its numbers apart.
    private func noise(_ i: Int, _ salt: Int) -> Double {
        let x = sin(Double(i) * 12.9898 + Double(salt) * 78.233) * 43758.5453
        return x - x.rounded(.down)
    }

    /// `value` wrapped into 0..<length.
    private func wrap(_ value: Double, _ length: Double) -> Double {
        let r = value.truncatingRemainder(dividingBy: length)
        return r < 0 ? r + length : r
    }

    /// A soft flicker in about 0...1, like a flame.
    private func flicker(_ seed: Double) -> Double {
        0.5 + 0.22 * sin(time * 7.3 + seed) + 0.16 * sin(time * 12.1 + seed * 2) + 0.12 * sin(time * 3.1 + seed * 3)
    }

    func paint(_ context: inout GraphicsContext) {
        switch weather {
        case .smoke: smoke(&context)
        case .leaves: leaves(&context)
        case .snow: snow(&context)
        case .storm: storm(&context)
        case .torches: torches(&context)
        case .ash: ash(&context)
        }
    }

    private func glow(_ context: inout GraphicsContext, at center: CGPoint, radius: Double, color: Color, opacity: Double) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: rect), with: .radialGradient(
            Gradient(colors: [color.opacity(opacity), color.opacity(0)]),
            center: center, startRadius: 0, endRadius: radius))
    }

    // MARK: The Apprentice: stove smoke drifting through the castle basement in a light breeze.

    private func smoke(_ context: inout GraphicsContext) {
        // The wood stove's low glow on the right, as in his film.
        glow(&context, at: CGPoint(x: w - 30, y: h * 0.9), radius: h * 0.7,
             color: Color(red: 1, green: 0.5, blue: 0.18), opacity: 0.24 + 0.08 * flicker(2))
        var haze = context
        haze.addFilter(.blur(radius: 9))
        let grey = Color(red: 0.8, green: 0.82, blue: 0.86)
        for i in 0..<20 {
            // Each wisp drifts left on the breeze and rises a little, swelling and fading as it goes.
            let speed = 20 + noise(i, 1) * 18  // crosses the card in about 12 s, so it reads as moving
            let span = w + 120
            let travel = wrap(time * speed + noise(i, 2) * span, span)
            let life = travel / span
            let x = w + 60 - travel
            let y = h * (0.25 + noise(i, 3) * 0.75) - life * h * 0.35 + sin(time * 0.6 + Double(i)) * 4
            let r = 14 + noise(i, 4) * 18 + life * 22
            haze.opacity = (0.26 + noise(i, 5) * 0.18) * sin(Double.pi * life)
            haze.fill(Path(ellipseIn: CGRect(x: x - r * 1.6, y: y - r, width: r * 3.2, height: r * 2)), with: .color(grey))
        }
    }

    // MARK: The Cub: autumn leaves in the birch woods, and his lantern.

    private func leaves(_ context: inout GraphicsContext) {
        glow(&context, at: CGPoint(x: 34, y: h * 0.78), radius: h * 0.75,
             color: Color(red: 1, green: 0.62, blue: 0.22), opacity: 0.26 + 0.1 * flicker(1))
        let colors = [Color(red: 0.79, green: 0.4, blue: 0.16), Color(red: 0.88, green: 0.54, blue: 0.18),
                      Color(red: 0.66, green: 0.27, blue: 0.11), Color(red: 0.85, green: 0.63, blue: 0.23)]
        for i in 0..<11 {
            let fall = 9 + noise(i, 1) * 9
            let span = h + 24
            let y = wrap(time * fall + noise(i, 2) * span, span) - 12
            let x = wrap(noise(i, 3) * w + time * 5 + sin(time * 0.9 + Double(i)) * 14, w + 24) - 12
            let spin = Angle.degrees(time * (40 + noise(i, 4) * 80) + Double(i) * 47)
            let scale = 0.75 + noise(i, 5) * 0.6
            var leaf = context
            leaf.translateBy(x: x, y: y)
            leaf.rotate(by: spin)
            leaf.scaleBy(x: scale * (0.55 + 0.45 * abs(cos(time * 1.7 + Double(i)))), y: scale)
            var path = Path()
            path.move(to: CGPoint(x: 0, y: -5))
            path.addCurve(to: CGPoint(x: 0, y: 5), control1: CGPoint(x: 4, y: -2.5), control2: CGPoint(x: 4, y: 2.5))
            path.addCurve(to: CGPoint(x: 0, y: -5), control1: CGPoint(x: -4, y: 2.5), control2: CGPoint(x: -4, y: -2.5))
            leaf.opacity = 0.7 + noise(i, 6) * 0.3
            leaf.fill(path, with: .color(colors[i % colors.count]))
        }
    }

    // MARK: The Hunter: snow over the night forest.

    private func snow(_ context: inout GraphicsContext) {
        // Frost gathers along the card's floor.
        context.fill(Path(CGRect(x: 0, y: h - 24, width: w, height: 24)), with: .linearGradient(
            Gradient(colors: [Color(red: 0.9, green: 0.93, blue: 0.98).opacity(0), Color(red: 0.9, green: 0.93, blue: 0.98).opacity(0.12)]),
            startPoint: CGPoint(x: 0, y: h - 24), endPoint: CGPoint(x: 0, y: h)))
        // Each flake drifts down, lands on the floor of the card and melts away (Alex's rain clip, 2026-12-13).
        for i in 0..<40 {
            let period = 3 + noise(i, 1) * 2.5
            let u = wrap(time / period + noise(i, 2), 1)
            let r = 0.6 + noise(i, 4) * 1.5
            let x0 = noise(i, 3) * w
            let floor = h - 3 - noise(i, 6) * 5
            let drift = 8.0
            if u < 0.85 {
                let v = u / 0.85
                let y = -6 + (floor + 6) * v
                // The sway settles as the flake lands, so it comes to rest where it touched.
                let x = x0 + sin(time * 1.3 + Double(i)) * 6 * (1 - pow(v, 4)) + drift * v
                context.opacity = 0.35 + noise(i, 5) * 0.5
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white))
            } else {
                let melt = (u - 0.85) / 0.15
                context.opacity = 0.7 * (1 - melt)
                context.fill(Path(ellipseIn: CGRect(x: x0 + drift - r * 1.4, y: floor - r * 0.7, width: r * 2.8, height: r * 1.4)),
                             with: .color(.white))
            }
        }
        context.opacity = 1
    }

    // MARK: The Berserker: slanting rain, and lightning now and then.

    private func storm(_ context: inout GraphicsContext) {
        // Lightning: once in each 11-second stretch, at a different moment and place each time.
        let period = 11.0
        let cycle = Int((time / period).rounded(.down))
        let at = time - Double(cycle) * period - (2 + noise(cycle, 7) * 6)
        if at >= 0, at < 0.55 {
            // Two quick flashes, the second the brighter, then fading.
            let flash = at < 0.08 ? at / 0.08 * 0.6 : at < 0.16 ? 0.25 : at < 0.24 ? 1 : max(0, 1 - (at - 0.24) / 0.31)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Color(red: 0.8, green: 0.86, blue: 1).opacity(0.05 * flash),
                                  Color(red: 0.8, green: 0.86, blue: 1).opacity(0.42 * flash)]),
                startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: w, y: h)))
            var bolt = Path()
            var point = CGPoint(x: w * (0.62 + noise(cycle, 8) * 0.3), y: -2)
            bolt.move(to: point)
            for step in 1...6 {
                point = CGPoint(x: point.x + (noise(cycle * 7 + step, 9) - 0.55) * 26, y: h * Double(step) / 6 + 2)
                bolt.addLine(to: point)
            }
            var lit = context
            lit.opacity = flash
            lit.addFilter(.shadow(color: Color(red: 0.74, green: 0.82, blue: 1), radius: 5))
            lit.stroke(bolt, with: .color(Color(red: 0.94, green: 0.96, blue: 1)), lineWidth: 1.6)
        }
        // Thin slanted drops that splash when they reach the card's floor: a small crown of
        // spray and a ripple (Alex's rain clip, 2026-12-13).
        for i in 0..<30 {
            let period = 0.62 + noise(i, 1) * 0.3
            let u = wrap(time / period + noise(i, 3), 1)
            let length = 12 + noise(i, 2) * 10
            let top = -24.0
            let floor = h - 4 - noise(i, 6) * 6
            let x0 = noise(i, 4) * (w + 40)
            if u < Self.rainFall {
                let y = top + (floor - top) * u / Self.rainFall
                drop(&context, x: x0 - (y - top) * Self.rainSlant, y: y, length: length, opacity: 0.4 + noise(i, 5) * 0.2)
            } else {
                splash(&context, at: CGPoint(x: x0 - (floor - top) * Self.rainSlant, y: floor),
                       age: (u - Self.rainFall) / (1 - Self.rainFall), scale: 0.9)
            }
        }
    }

    /// How far across a drop moves for each point it falls.
    static let rainSlant = 0.27
    /// The part of a drop's life spent falling; the rest is its splash.
    static let rainFall = 0.8
    private static let rainColor = Color(red: 0.88, green: 0.91, blue: 0.96)

    /// One falling drop: a hairline that fades out toward its tail.
    private func drop(_ context: inout GraphicsContext, x: Double, y: Double, length: Double, opacity: Double) {
        let tail = CGPoint(x: x + length * Self.rainSlant, y: y - length)
        var path = Path()
        path.move(to: tail)
        path.addLine(to: CGPoint(x: x, y: y))
        context.stroke(path, with: .linearGradient(
            Gradient(colors: [Self.rainColor.opacity(0), Self.rainColor.opacity(opacity)]),
            startPoint: tail, endPoint: CGPoint(x: x, y: y)), lineWidth: 0.9)
    }

    /// Where a drop lands: two short sprays and a ripple that widens and fades. `age` runs 0...1.
    private func splash(_ context: inout GraphicsContext, at p: CGPoint, age: Double, scale: Double) {
        let left = 1 - age
        let up = (4 + 7 * age) * scale
        let spread = (2 + 6 * age) * scale
        var spray = Path()
        spray.move(to: CGPoint(x: p.x - 1, y: p.y))
        spray.addLine(to: CGPoint(x: p.x - spread, y: p.y - up))
        spray.move(to: CGPoint(x: p.x + 1, y: p.y))
        spray.addLine(to: CGPoint(x: p.x + spread, y: p.y - up * 0.9))
        context.stroke(spray, with: .color(Self.rainColor.opacity(0.55 * left)), lineWidth: 0.8)
        let rx = (3 + 12 * age) * scale
        let ry = (1 + 2.2 * age) * scale
        context.stroke(Path(ellipseIn: CGRect(x: p.x - rx, y: p.y + 1 - ry, width: rx * 2, height: ry * 2)),
                       with: .color(Self.rainColor.opacity(0.35 * left)), lineWidth: 0.8)
    }

    // MARK: The Lionheart: torchlight in the throne hall, and sparks rising.

    private func torches(_ context: inout GraphicsContext) {
        let ember = Color(red: 1, green: 0.62, blue: 0.2)
        glow(&context, at: CGPoint(x: w * 0.84, y: h * 0.8), radius: h * 1.0, color: ember, opacity: 0.3 + 0.16 * flicker(0))
        glow(&context, at: CGPoint(x: w * 0.16, y: h * 0.85), radius: h * 0.7, color: ember, opacity: 0.12 + 0.08 * flicker(2.4))
        var sparks = context
        sparks.addFilter(.shadow(color: Color(red: 1, green: 0.68, blue: 0.23), radius: 2))
        for i in 0..<20 {
            let rise = 9 + noise(i, 1) * 12
            let span = h + 6
            let y = h - wrap(time * rise + noise(i, 2) * span, span) + 3
            let x = w * (0.45 + noise(i, 3) * 0.55) + sin(time * 1.3 + Double(i) * 2) * 6
            let r = 0.6 + noise(i, 4) * 1.1
            // Brightest low down, gone by the top.
            sparks.opacity = max(0, min(1, y / h * 1.4)) * (0.55 + 0.45 * flicker(Double(i)))
            sparks.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                        with: .color(Color(red: 1, green: 0.83, blue: 0.48)))
        }
    }

    // MARK: The Ashen King: a fire breathing from below, grey ash falling, embers rising.

    private func ash(_ context: inout GraphicsContext) {
        let breath = 0.5 + 0.5 * sin(time * 1.1)
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [Color(red: 0.9, green: 0.24, blue: 0.08).opacity(0.38 + 0.18 * breath),
                              Color(red: 0.63, green: 0.1, blue: 0.04).opacity(0.14 + 0.08 * breath),
                              Color(red: 0.47, green: 0.04, blue: 0.02).opacity(0)]),
            center: CGPoint(x: w * 0.55, y: h * 1.25), startRadius: 0, endRadius: w * 0.55))
        for i in 0..<30 {
            let fall = 6 + noise(i, 1) * 9
            let span = h + 8
            let y = wrap(time * fall + noise(i, 2) * span, span) - 4
            let x = wrap(noise(i, 3) * w + sin(time * 0.6 + Double(i)) * 10 + time * 2, w)
            let s = 0.8 + noise(i, 4) * 1.6
            var flake = context
            flake.translateBy(x: x, y: y)
            flake.rotate(by: .degrees(time * 50 * (noise(i, 5) - 0.5) + Double(i) * 30))
            flake.opacity = 0.35 + noise(i, 6) * 0.4
            flake.fill(Path(CGRect(x: -s * 0.8, y: -s * 0.5, width: s * 1.6, height: s)), with: .color(Color(white: 0.68)))
        }
        // The fire rises out of the card (Alex's clip, 2026-12-13): a warm glow along its floor
        // and embers that climb the whole card, yellow low down and red as they cool.
        let warm = 0.26 * (0.85 + 0.15 * sin(time * 9) * sin(time * 5.3))
        context.fill(Path(CGRect(x: 0, y: h - 40, width: w, height: 40)), with: .linearGradient(
            Gradient(colors: [Color(red: 1, green: 0.35, blue: 0.1).opacity(0), Color(red: 1, green: 0.43, blue: 0.12).opacity(warm)]),
            startPoint: CGPoint(x: 0, y: h - 40), endPoint: CGPoint(x: 0, y: h)))
        var embers = context
        embers.blendMode = .plusLighter
        embers.addFilter(.shadow(color: Color(red: 1, green: 0.4, blue: 0.1), radius: 3))
        for i in 0..<26 {
            let period = 1.6 + noise(i, 7) * 1.4
            let u = wrap(time / period + noise(i, 8), 1)
            let y = h + 4 - (h + 10) * u
            let x = noise(i, 9) * w + sin(u * 6 + Double(i)) * 10 + u * 14
            let r = 0.7 + noise(i, 10) * 1.3
            embers.opacity = sin(Double.pi * min(1, u * 1.2))
            embers.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                        with: .color(Color(red: 1, green: 0.78 - 0.5 * u, blue: 0.3 - 0.15 * u)))
        }
    }

    // MARK: Over the card's top edge

    /// The weather that reaches past the card's top edge: drops splashing on it, snow resting on
    /// it, sparks hopping over it. `card` is where the card sits in this canvas; nothing is drawn
    /// on the card itself.
    func paintRim(_ context: inout GraphicsContext, card: CGRect) {
        context.clip(to: Path(CGRect(x: card.minX, y: 0, width: card.width, height: card.minY + 1)))
        switch weather {
        case .storm:
            for i in 0..<9 {
                let period = 0.66 + noise(i, 21) * 0.3
                let u = wrap(time / period + noise(i, 22), 1)
                let top = card.minY - 34
                let x0 = card.minX + 24 + noise(i, 23) * (card.width - 16)
                let landX = x0 - (card.minY - top) * Self.rainSlant
                guard landX > card.minX + 14, landX < card.maxX - 14 else { continue }
                if u < Self.rainFall {
                    let y = top + (card.minY - top) * u / Self.rainFall
                    drop(&context, x: x0 - (y - top) * Self.rainSlant, y: y, length: 14 + noise(i, 24) * 8, opacity: 0.5)
                } else {
                    splash(&context, at: CGPoint(x: landX, y: card.minY), age: (u - Self.rainFall) / (1 - Self.rainFall), scale: 1)
                }
            }
        case .snow:
            // A soft line of snow resting along the top edge, thinning out at the corners.
            var ridge = Path()
            let steps = 60
            let from = card.minX + 16
            let span = card.width - 32
            ridge.move(to: CGPoint(x: from, y: card.minY + 2))
            for k in 0...steps {
                let x = from + Double(k) * span / Double(steps)
                let ends = min(1, Double(k) / 8, Double(steps - k) / 8)
                let height = 3.2 * ends * (0.75 + 0.25 * sin(Double(k) * 0.9) + 0.2 * sin(Double(k) * 2.3))
                ridge.addLine(to: CGPoint(x: x, y: card.minY + 1 - height))
            }
            ridge.addLine(to: CGPoint(x: from + span, y: card.minY + 2))
            ridge.closeSubpath()
            var soft = context
            soft.addFilter(.blur(radius: 0.8))
            soft.fill(ridge, with: .color(Color(red: 0.93, green: 0.95, blue: 0.97).opacity(0.82)))
            for i in 0..<7 {
                let period = 3.4 + noise(i, 31) * 2
                let u = wrap(time / period + noise(i, 32), 1)
                guard u < 0.9 else { continue }
                let x = card.minX + 20 + noise(i, 33) * (card.width - 40) + sin(time + Double(i)) * 5 + 4 * u
                let y = card.minY - 30 + 27 * u / 0.9
                let r = 1 + noise(i, 34) * 1.5
                context.opacity = 0.75
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white))
            }
            context.opacity = 1
        case .ash, .torches:
            var sparks = context
            sparks.blendMode = .plusLighter
            sparks.addFilter(.shadow(color: Color(red: 1, green: 0.47, blue: 0.12), radius: 3))
            for i in 0..<4 {
                let period = 1.8 + noise(i, 41) * 1.2
                let u = wrap(time / period + noise(i, 42), 1)
                let x = card.minX + 30 + noise(i, 43) * (card.width - 60) + u * 16
                let y = card.minY - 2 - u * 20
                sparks.opacity = 1 - u
                sparks.fill(Path(ellipseIn: CGRect(x: x - 1.2, y: y - 1.2, width: 2.4, height: 2.4)),
                            with: .color(Color(red: 1, green: 0.67, blue: 0.27)))
            }
        case .smoke, .leaves:
            break
        }
    }
}

/// The part of a rival's weather that spills over the top edge of the card (Alex's clip,
/// 2026-12-13): put it in an overlay on the card. It draws only above the card, never on it.
struct RivalCardRim: View {
    let rival: Rival
    /// How far above the card the weather can reach.
    static let reach: CGFloat = 34

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.weatherRests) private var rests
    private var paused: Bool { reduceMotion || rests || scenePhase != .active }

    private var weather: RivalWeather { RivalWeather(rival.level) }

    var body: some View {
        if weather != .smoke, weather != .leaves {
            GeometryReader { geo in
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { timeline in
                    Canvas { context, size in
                        let time = reduceMotion ? 3.2 : timeline.date.timeIntervalSinceReferenceDate
                        let card = CGRect(x: 0, y: Self.reach, width: size.width, height: size.height - Self.reach)
                        WeatherPainter(weather: weather, time: time, size: card.size).paintRim(&context, card: card)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height + Self.reach)
                .offset(y: -Self.reach)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// The rival's coin on its card, alive: every 16 to 24 seconds it turns once slowly, like a coin
/// spun on a table; when the rival takes a piece it flips quickly and light runs across it; when
/// the rival is 3 or more behind it goes dull and a crack runs through it.
struct LivingRivalCoin: View {
    let rival: Rival
    let size: CGFloat
    /// How many of the player's pieces the rival has taken.
    let captures: Int
    let losing: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.weatherRests) private var rests
    @Environment(\.scenePhase) private var scenePhase
    @State private var turn: Double = 0
    @State private var glint: CGFloat = -1.3

    private var spinPaused: Bool { reduceMotion || rests || scenePhase != .active }

    var body: some View {
        RivalCoin(rival: rival, size: size)
            .saturation(losing ? 0.15 : 1)
            .brightness(losing ? -0.14 : 0)
            .overlay {
                if losing {
                    crack.transition(.opacity)
                }
            }
            .overlay { shine }
            .modifier(CoinTurn(angle: turn, size: size))
            .animation(.easeInOut(duration: 0.8), value: losing)
            .task(id: spinPaused) {
                guard !spinPaused else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(Double.random(in: 16...24)))
                    if Task.isCancelled { break }
                    withAnimation(.easeInOut(duration: 2.2)) { turn += 360 }
                }
            }
            .onChange(of: captures) { old, new in
                guard new > old else { return }
                if !reduceMotion {
                    withAnimation(.easeOut(duration: 0.6)) { turn += 360 }
                }
                glint = -1.3
                withAnimation(.easeInOut(duration: 0.7).delay(reduceMotion ? 0 : 0.4)) { glint = 1.3 }
            }
            .accessibilityHidden(true)
    }

    /// The coin's own shape, for keeping the crack and the light on the metal.
    private var coinMask: some View { RivalCoin(rival: rival, size: size) }

    private var crack: some View {
        let points: [CGPoint] = [
            CGPoint(x: 0.69, y: 0.07), CGPoint(x: 0.57, y: 0.31), CGPoint(x: 0.67, y: 0.42),
            CGPoint(x: 0.48, y: 0.61), CGPoint(x: 0.56, y: 0.75), CGPoint(x: 0.42, y: 0.94),
        ]
        let path = Path { p in
            p.addLines(points.map { CGPoint(x: $0.x * size, y: $0.y * size) })
            p.move(to: CGPoint(x: 0.57 * size, y: 0.31 * size))
            p.addLine(to: CGPoint(x: 0.44 * size, y: 0.26 * size))
        }
        return ZStack {
            path.stroke(Color.black.opacity(0.85), style: StrokeStyle(lineWidth: max(1, size * 0.035), lineJoin: .miter))
            path.stroke(Color.white.opacity(0.35), lineWidth: max(0.5, size * 0.012))
                .offset(x: size * 0.018)
        }
        .frame(width: size, height: size)
        .mask(coinMask)
        .allowsHitTesting(false)
    }

    private var shine: some View {
        Rectangle()
            .fill(LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: Color(red: 1, green: 0.98, blue: 0.88).opacity(0.9), location: 0.5),
                .init(color: .clear, location: 1),
            ], startPoint: .leading, endPoint: .trailing))
            .frame(width: size * 0.45, height: size * 1.8)
            .rotationEffect(.degrees(22))
            .offset(x: glint * size)
            .blendMode(.screen)
            .frame(width: size, height: size)
            .mask(coinMask)
            .allowsHitTesting(false)
    }
}

/// Turns the coin about its upright axis. Edge on, it darkens and its silver rim shows, so it
/// reads as a thick coin turning and not a picture squashing.
private struct CoinTurn: ViewModifier, Animatable {
    var angle: Double
    let size: CGFloat

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        let facing = abs(cos(angle * .pi / 180))
        content
            .brightness(-0.22 * (1 - facing))
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
            .background {
                Capsule()
                    .fill(LinearGradient(colors: [Color(white: 0.3), Color(white: 0.82), Color(white: 0.42)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: size * 0.09, height: size * 0.9)
                    .opacity(pow(1 - facing, 3))
            }
    }
}

#Preview("Rival weather") {
    VStack(spacing: 14) {
        ForEach(Rival.all) { rival in
            HStack(spacing: 12) {
                LivingRivalCoin(rival: rival, size: 40, captures: 0, losing: rival.level == .club)
                Text(rival.name).font(.headline).foregroundStyle(.white)
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(height: 96)
            .background { RivalCardBackdrop(rival: rival) }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }
    .padding()
    .background(Color.black)
}

/// The fight on the rival's card (Alex picked "the card feels the fight", 2026-11-14). Even: the
/// card as it is. The rival ahead: a fire glow spreads from its coin and the edge warms. You
/// ahead: the glass frosts from the far corner and a hairline crack runs down it. Near its end:
/// the card goes dark. Each fades in over the one before.
struct RivalMoodLayer: View {
    let mood: RivalMood
    let theme: BoardTheme

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                if mood == .ahead {
                    RadialGradient(colors: [Color(red: 0.84, green: 0.36, blue: 0.12).opacity(0.5),
                                            Color(red: 0.59, green: 0.16, blue: 0.04).opacity(0.18),
                                            .clear],
                                   center: UnitPoint(x: 0.08, y: 0.5), startRadius: 0, endRadius: size.width * 0.62)
                        .transition(.opacity)
                }
                if mood == .behind || mood == .doomed {
                    RadialGradient(colors: [Color(red: 0.6, green: 0.78, blue: 1).opacity(theme.isDark ? 0.26 : 0.32), .clear],
                                   center: .topTrailing, startRadius: 0, endRadius: size.width * 0.7)
                        .transition(.opacity)
                    crack(in: size)
                        .transition(.opacity)
                }
                if mood == .doomed {
                    Color.black.opacity(theme.isDark ? 0.42 : 0.18)
                        .transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height)
        }
        .overlay {
            // The edge: warm when it is winning, icy when it is losing.
            switch mood {
            case .ahead:
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color(red: 0.91, green: 0.5, blue: 0.24).opacity(0.7), lineWidth: 1)
                    .transition(.opacity)
            case .behind, .doomed:
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color(red: 0.67, green: 0.82, blue: 1).opacity(0.5), lineWidth: 1)
                    .transition(.opacity)
            case .even:
                EmptyView()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A hairline crack down the glass near its right edge, with a short branch.
    private func crack(in size: CGSize) -> some View {
        let w = size.width, h = size.height
        let path = Path { p in
            p.move(to: CGPoint(x: w * 0.77, y: 0))
            p.addLine(to: CGPoint(x: w * 0.75, y: h * 0.21))
            p.addLine(to: CGPoint(x: w * 0.795, y: h * 0.36))
            p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.58))
            p.addLine(to: CGPoint(x: w * 0.815, y: h * 0.77))
            p.addLine(to: CGPoint(x: w * 0.785, y: h))
            p.move(to: CGPoint(x: w * 0.795, y: h * 0.36))
            p.addLine(to: CGPoint(x: w * 0.87, y: h * 0.43))
            p.addLine(to: CGPoint(x: w * 0.95, y: h * 0.38))
        }
        let ink = theme.isDark ? Color(red: 0.86, green: 0.92, blue: 1).opacity(0.55) : Color.black.opacity(0.35)
        return path.stroke(ink, style: StrokeStyle(lineWidth: 0.9, lineJoin: .miter))
    }
}

/// The rival's words with the fight in them: half a size larger when it is ahead and bragging,
/// a little smaller and shivering now and then when it is behind. Reduce Motion keeps them still.
private struct RivalMoodLetters: ViewModifier {
    let mood: RivalMood
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var scale: CGFloat {
        switch mood {
        case .ahead: return 1.06
        case .behind, .doomed: return 0.94
        case .even: return 1
        }
    }

    func body(content: Content) -> some View {
        let scaled = content.scaleEffect(scale, anchor: .leading)
        if mood == .behind, !reduceMotion {
            scaled.keyframeAnimator(initialValue: 0.0, repeating: true) { view, shake in
                view.offset(x: shake).rotationEffect(.degrees(shake * 0.35), anchor: .leading)
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(0, duration: 2.6)
                    LinearKeyframe(1.1, duration: 0.05)
                    LinearKeyframe(-1.1, duration: 0.07)
                    LinearKeyframe(0.8, duration: 0.06)
                    LinearKeyframe(-0.5, duration: 0.06)
                    LinearKeyframe(0, duration: 0.06)
                }
            }
        } else {
            scaled
        }
    }
}

extension View {
    /// The rival's words, bragging or rattled as the fight goes.
    func rivalMood(_ mood: RivalMood) -> some View {
        modifier(RivalMoodLetters(mood: mood))
    }
}
