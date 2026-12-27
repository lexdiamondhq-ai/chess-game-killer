import Foundation

/// The weather behind a game played sideways, each rival his own: the Berserker's thunderstorm and
/// its waving banner, the Ashen King's with his two dragons in it, rain and cold lightning light
/// through the Lionheart's broken roof, snow over the Hunter's fire, falling leaves for the Cub and
/// curling stove smoke for the Apprentice (Alex, 2026-12-24: "there is not enough movement going on
/// in the background. There should be lightning going, etc., while you're playing"). It never stops,
/// and it follows the game: when you take a piece the wind rises, the fires flare and, in a storm,
/// one big strike comes down (Alex's pick that day: "The storm follows the game").
///
/// This is its clock. It knows nothing of drawing or of video: `now` is what the shader
/// (`BroadcastWeatherShader`) is told for one picture, and `flying` the small things in the air.
///
/// All places are in the film's pixels, 1920 by 1080.
struct BroadcastWeather {
    /// One of the bolts painted on the sheet (`weather-bolts.jpg`, 1024 by 1024).
    enum Bolt {
        case painted, tall, crawl, left, far

        /// Where it is on the sheet: x, y, width, height.
        var cell: SIMD4<Float> {
            switch self {
            case .painted: return [0, 0, 544, 416]
            case .tall: return [560, 0, 368, 496]
            case .crawl: return [0, 424, 608, 240]
            case .left: return [0, 672, 416, 352]
            case .far: return [640, 520, 288, 304]
            }
        }
    }

    /// A strike a scene's sky can have.
    struct Strike {
        let bolt: Bolt
        /// The bolt's corner in the film, and how large it is there (a minus width: mirrored).
        let hangs: SIMD4<Float>
        /// The light it throws into the clouds: its middle, and how far that reaches.
        let light: SIMD4<Float>
        let strength: Double

        init(_ bolt: Bolt, _ x: Float, _ y: Float, _ wide: Float, _ tall: Float,
             light: SIMD4<Float>, _ strength: Double = 1) {
            self.bolt = bolt
            hangs = [x, y, wide, tall]
            self.light = light
            self.strength = strength
        }
    }

    /// What flies in the air, by the numbers the shader's `bit` knows it by.
    enum Kind: Float {
        case farRain = 0, rain, nearRain, splash, spark
        case farSnow, snow, nearSnow, blurredSnow
        case farLeaf, leaf, nearLeaf, dust
        /// A spark from a fire that burns behind the two players: a hand held out before it hides it.
        case sparkBehind = 4.25
    }

    /// Many of one kind, drawn in one go. The shader places each by its number and the time, so
    /// nothing has to be remembered from picture to picture.
    struct Flying {
        let count: Int
        /// The kind, where its numbers start, how strong, how large.
        let how: SIMD4<Float>
        /// The part of the film it lives in or is born in: x, y, width, height.
        let from: SIMD4<Float>
        /// Sparks: how far they fly to the right (at least, and up to so much more), how far up.
        /// Leaves: 1 in front of the players, 0 behind them. Dust: 1 by a fire, 0 in the moonlight.
        let go: SIMD4<Float>

        init(_ kind: Kind, _ count: Double, first: Float, strength: Double = 1, size: Float = 1,
             from: SIMD4<Float> = [0, 0, 1920, 1080], go: SIMD4<Float> = .zero) {
            self.count = max(0, Int(count.rounded()))
            how = [kind.rawValue, first, Float(strength), size]
            self.from = from
            self.go = go
        }
    }

    let hall: BroadcastHall
    /// Off when iOS is asked to dim flashing lights: the storm stays, without its lightning.
    var flashes = true
    /// How much of what lies behind the players is ours to draw, on the left and on the right:
    /// less while a film moves or lights it itself (`BroadcastClip.ownsBackdrop`).
    private(set) var ours: (left: Double, right: Double) = (1, 1)

    /// It starts in the middle of things: the rain is already falling.
    private(set) var time = 40.0
    /// How far the wind has risen, 0 to 1, and how the fires flare with it.
    private(set) var gust = 0.0
    private(set) var flare = 0.0

    /// When your last capture was answered, and how the wind and the fires stood just then.
    private var struckAt = -99.0
    private var before = (gust: 0.0, flare: 0.0)
    /// The clouds' turns, and the wind's own time, which runs faster in a gust: whatever waves or
    /// climbs goes by this, so that nothing jumps when the wind rises.
    private var turns = 0.0
    private var air = 40.0
    /// How far the rain, the snow or the leaves have fallen (far, middle, near), and how far the
    /// wind has carried them.
    private var fallen = SIMD3<Double>.zero
    private var carried = 0.0
    private var blowing = 0.0

    /// The strikes under way, two at the most. `single` skips the first flicker.
    private var live: [(strike: Strike, at: Double, power: Double, single: Bool)] = []
    private var nextStrike = 42.2
    private var strikes = 0
    private var lastStrike = -1
    /// When each of the King's dragons began to beat its wings.
    private var beats = [38.5, 40.6]
    /// It goes along with a living painting (`Puppet`). No film brings the King's dragons back there to
    /// where they are painted, so they sail about, and their wings never quite stop (`soar`). And the
    /// light of the Apprentice's lantern and stove reaches the far corners of his room.
    var living = false
    /// Which picture of its flight each dragon is at as it roams, and how often it has come round.
    private var flown = [(at: 40.0, rounds: 0), (at: 2.0, rounds: 0)]
    /// When the last breath left each mouth: your challenger's, the rival's (or his bull's), his horse's.
    private var breathed: [Double] = [-99, -99, -99]
    private var calmFor: [Double] = [0, 0]

    init(hall: BroadcastHall) {
        self.hall = hall
    }

    // MARK: The game

    /// You took a piece: the wind rises and the fires flare, and in a storm one big strike comes
    /// down, unless the rival's film brings its own.
    mutating func pieceFell(strikes: Bool) {
        // A strike that has only just come keeps its flicker; the big one then does without, so
        // there are never more than three flashes in a second.
        let hurried = live.contains { time - $0.at < 1 }
        struckAt = time
        before = (gust, flare)
        let big = hall.bigStrikes(living: living)
        if strikes, flashes, !big.isEmpty {
            live = big.map { ($0, time, 1, hurried) }
        }
        nextStrike = max(nextStrike, time + 4.2)
        // The dragons beat their wings, one just after the other.
        for i in beats.indices where time - beats[i] > Self.wingBeat {
            beats[i] = time + 0.12 + Double(i) * 0.2
        }
    }

    /// His animal's hoof came down: a last light, far off.
    mutating func hoofFell() {
        guard flashes, hall == .berserker, time - struckAt > 1 else { return }
        live = [(Strike(.far, 1560, 0, 1.2, 1.2, light: [1700, 60, 330, 200], 0.6), time, 1, true)]
        nextStrike = max(nextStrike, time + 2)
    }

    // MARK: Time

    mutating func step(_ seconds: Double, films: Films = Films()) {
        time += seconds
        // A film's own sky comes quickly, with the film; ours comes back over it softly.
        func follow(_ now: Double, _ to: Double) -> Double {
            now + (to - now) * (1 - exp(-seconds / (to < now ? 0.09 : 0.30)))
        }
        ours = (follow(ours.left, films.ours.left), follow(ours.right, films.ours.right))
        let since = time - struckAt
        // One capture soon after another finds the wind still up: it rises on from there.
        gust = since < 0 ? 0 : (since < 3 ? max(before.gust, min(1, since / 0.5)) : max(0, 1 - (since - 3) / 4))
        flare = since < 0 ? 0 : exp(-since * 0.9) * max(before.flare, min(1, since * 8))
        turns += seconds / 9 * (1 + 0.6 * gust)
        air += seconds * (1 + 0.5 * gust)
        let wind = hall.wind
        blowing = (wind.calm + wind.gust * gust) * wind.way
        carried += seconds * blowing
        fallen += wind.falls * seconds * (1 + wind.whirl * gust)
        lightning()
        for i in beats.indices where time - beats[i] > Self.wingBeat + 2.2 + 3 * Self.chance(beats[i].rounded(.down) + Double(i)) {
            beats[i] = time
        }
        for i in flown.indices {
            flown[i].at += seconds * 24 * wingPace(i)
            if flown[i].at >= 102 { flown[i] = (flown[i].at - 102, flown[i].rounds + 1) }
        }
        breathe(films.calm)
    }

    /// The King's dragons beat their wings for this long (102 pictures), then glide a while.
    private static let wingBeat = 102.0 / 24

    /// How fast a roaming dragon's pictures go by: 1 while it beats its wings. When it has spread them
    /// at the end of its flight, it glides: they hardly move, longer one time than the next, until it
    /// brings them down again. The storm that answers your capture lets it glide no more for a while.
    private func wingPace(_ i: Int) -> Double {
        let at = flown[i].at, since = time - struckAt, ending = at > 51
        let calm = since < 0 ? 1 : Self.rise(since, Self.wingBeat, Self.wingBeat + 1)
        let spread = ending ? Self.rise(at, 92, 98) : 1 - Self.rise(at, 2, 8)
        let round = Double((flown[i].rounds + (ending ? 1 : 0)) * 2 + i)
        return 1 - (0.65 + 0.2 * Self.chance(round + 60)) * spread * calm
    }

    /// From 0 at `from` softly up to 1 at `to`.
    private static func rise(_ x: Double, _ from: Double, _ to: Double) -> Double {
        let t = min(1, max(0, (x - from) / (to - from)))
        return t * t * (3 - 2 * t)
    }

    private mutating func lightning() {
        live.removeAll { time - $0.at >= Self.flashLasts }
        guard flashes, !hall.strikes.isEmpty, time >= nextStrike else { return }
        // A film that has lightning of its own comes first.
        guard min(ours.left, ours.right) > 0.98 else {
            nextStrike = time + 0.8
            return
        }
        let all = hall.strikes
        var index = Int(Self.chance(Double(strikes) * 3.7 + 11) * Double(all.count)) % all.count
        if index == lastStrike, all.count > 1 {
            index = (index + 1 + Int(Self.chance(Double(strikes) + 5) * Double(all.count - 1))) % all.count
        }
        lastStrike = index
        strikes += 1
        live = live.suffix(1) + [(all[index], time, 0.8 + 0.2 * Self.chance(Double(strikes) + 9), false)]
        nextStrike = time + (3 + 3.5 * Self.chance(Double(strikes) * 5.3 + 2)) * hall.strikesApart
    }

    /// How long a strike's afterglow lasts.
    static let flashLasts = 1.8

    /// How bright a strike is, `age` seconds after it came: the light in the clouds, and the bolt
    /// itself. A flicker, a breath of dark, the strike, then the afterglow.
    static func flash(_ age: Double, single: Bool = false) -> (light: Double, bolt: Double) {
        if age < 0 || age > flashLasts { return (0, 0) }
        if !single {
            if age < 0.05 { return (0.7, 0.9) }
            if age < 0.11 { return (0.28, 0.2) }
        }
        if age < 0.22 { return (1, 1) }
        return (exp(-(age - 0.22) * 3.6), exp(-(age - 0.22) * 9))
    }

    /// A steady random number in 0..<1.
    static func chance(_ n: Double) -> Double {
        func fraction(_ x: Double) -> Double { x - x.rounded(.down) }
        var n = fraction(n * 0.1031)
        n *= n + 33.33
        n *= n + n
        return fraction(n)
    }

    /// How long each breath hangs in the air.
    private static let breathLasts = [2.3, 2.2, 2.8]

    /// Breath leaves a mouth that is where it was drawn, so only in the calm film.
    private mutating func breathe(_ calm: (knight: Double?, rival: Double?)) {
        let moments = hall.breaths
        for (figure, seconds) in [calm.knight, calm.rival].enumerated() {
            guard let seconds else {
                calmFor[figure] = .infinity
                continue
            }
            // The rival's film holds his horse too.
            for mouth in figure == 0 ? [0] : [1, 2] where moments[mouth].contains(where: { $0 > calmFor[figure] && $0 <= seconds }) {
                breathed[mouth] = time
            }
            calmFor[figure] = seconds
        }
    }

    // MARK: For the picture

    /// What the shader is told: its first lines say what each number is.
    /// - Parameter part: the part of the film on the screen: x, y, width, height.
    func now(part: SIMD4<Float>) -> [SIMD4<Float>] {
        var out = [SIMD4<Float>](repeating: .zero, count: 17)
        out[0] = [Float(time), Float(1 + 0.55 * gust), Float(gust), Float(flare)]
        out[1] = part
        for (i, one) in live.prefix(2).enumerated() {
            let age = time - one.at
            let flash = Self.flash(age, single: one.single)
            let power = one.power * one.strike.strength
            out[2 + i * 4] = [Float(flash.light * power), Float(flash.bolt * power), Float(min(1.1, age / 0.07 + 0.15)), 0]
            out[3 + i * 4] = one.strike.hangs
            out[4 + i * 4] = one.strike.bolt.cell
            out[5 + i * 4] = one.strike.light
        }
        out[10] = farLight
        out[11] = [Float(ours.left), Float(air), hall.wind.lean, Float(ours.right)]
        out[12] = [Float(fallen.x), Float(fallen.y), Float(fallen.z), Float(carried)]
        for i in 0...1 {
            let dragon = living ? soar(i) : (how: beat(i), lean: 0)
            out[13 + i] = dragon.how
            out[16][i] = dragon.lean
        }
        out[16].z = living ? 1 : 0
        let breaths = breathed.indices.map { i in
            let gone = (time - breathed[i]) / Self.breathLasts[i]
            return Float(gone < 1 ? gone : -1)
        }
        out[15] = [breaths[0], breaths[1], breaths[2], Float(blowing)]
        return out
    }

    /// Light far off inside the clouds, now here, now there: too soft and too small to be a flash.
    /// With it, the turns of the clouds.
    private var farLight: SIMD4<Float> {
        guard flashes else { return [0, 0, 0, Float(turns)] }
        let round = (time / 2.3).rounded(.down)
        let age = time - round * 2.3 - Self.chance(round + 41) * 1.1
        var light = 0.0
        if age > 0 {
            light = (0.30 + 0.25 * Self.chance(round + 42)) * exp(-age * 3.2) * min(1, age * 14)
            light *= 1 - 0.35 * max(0, sin(age * 31))
        }
        return [Float(150 + Self.chance(round + 43) * 1650), Float(60 + Self.chance(round + 44) * 210), Float(light), Float(turns)]
    }

    /// One of the King's dragons: which picture of its wing beat, how far it has drifted from where
    /// it is painted, and its size.
    private func beat(_ i: Int) -> SIMD4<Float> {
        let beat = min(101, max(0, (time - beats[i]) * 24))
        let own = i == 0 ? 0 : 2.1
        let lift = sin(min(1, beat / 101) * .pi * 2) * 5
        return [Float(beat.rounded(.down)), Float(sin(time * 0.21 + own) * 26), Float(sin(time * 0.34 + own * 1.7) * 11 - lift),
                Float(1 + 0.05 * sin(time * 0.13 + own))]
    }

    /// A dragon that roams, and how far it leans over (radians, clockwise). Every stroke of its wings
    /// lifts it, nose up. On spread wings it sails ahead and sinks, nose down.
    private func soar(_ i: Int) -> (how: SIMD4<Float>, lean: Float) {
        let at = flown[i].at, own = i == 0 ? 0 : 2.1
        // The one on the left looks to the right, the other to the left.
        let ahead = i == 0 ? 1.0 : -1.0
        // A flight from its first stroke, at picture 12, to the next one's.
        let x = at < 12 ? at + 102 : at
        let strokes: [(from: Double, to: Double, up: Double)] = [(12, 27, 11), (27, 48, -7), (48, 57, 5), (57, 72, -6), (72, 85, 11), (85, 114, -14)]
        let height = strokes.reduce(-6) { $0 + $1.up * Self.rise(x, $1.from, $1.to) }
        let sailed = 14 + 28 * (Self.rise(x, 86, 114) - Self.rise(x, 12, 80))
        let nose = 0.036 * (2 * Self.rise(x, 12, 26) - 2 * Self.rise(x, 86, 102) - 1)
        // While the wings hardly move, one picture runs into the next. In a beat each stands for itself.
        let picture = at.rounded(.down)
        let next = min(1, max(0, (at - picture - 0.5) / max(1 - wingPace(i), 0.01) + 0.5))
        return ([Float(picture + next < 102 ? picture + next : 0),
                 Float(sin(time * 0.19 + own) * 34 + ahead * sailed + (i == 0 ? 4 : 16)),
                 // The right one keeps higher and farther off, or it seems to sit on the King's crown.
                 Float(sin(time * 0.31 + own * 1.7) * 13 - height + (i == 0 ? 4 : -9)),
                 Float((i == 0 ? 1 : 0.88) + 0.07 * sin(time * 0.13 + own))],
                Float(0.022 * sin(time * 0.37 + own) - ahead * nose))
    }

    /// The small things in the air, the farthest first.
    var flying: [Flying] {
        hall.flying(hard: 1 + 0.55 * gust, gust: gust).filter { $0.count > 0 && $0.how.z > 0.003 }
    }
}

// MARK: - What the films show

extension BroadcastWeather {
    /// A film on show: how far it has played, and how much of it is seen (less than all of it while
    /// it fades into the next).
    struct Film {
        let clip: BroadcastClip
        let seconds: Double
        let share: Double

        /// An ending that has played out: it holds its last picture, and nothing in it moves.
        var hasEnded: Bool { clip.holds && seconds * 24 >= Double(clip.frames) - 2 }
    }

    /// What the weather has to know of the films just now.
    struct Films {
        /// Where the players are.
        var players: [BroadcastShapes.Player] = []
        /// How much of what lies behind them no film moves or lights itself, on each side.
        var ours: (left: Double, right: Double) = (1, 1)
        /// How far the calm film ("think") has played, your challenger's and the rival's: nil while
        /// they do something else.
        var calm: (knight: Double?, rival: Double?) = (nil, nil)

        init() {}

        /// - Parameter there: how much of your challenger's film is there: none once it has stood
        ///   aside for an ending that holds them both.
        init(hall: BroadcastHall, knight: [Film], there: Double, rival: [Film]) {
            func player(_ films: [Film], _ presence: Double, _ side: BroadcastShapes.Player.Side) -> BroadcastShapes.Player {
                BroadcastShapes.Player(showing: films.map { .init(name: $0.clip.shapes, frame: $0.seconds * 24, share: $0.share) },
                                       presence: presence, side: side)
            }
            players = [player(knight, there, .left), player(rival, 1, .right)]

            func owned(_ films: [Film]) -> Double {
                films.filter { $0.clip.ownsBackdrop && !$0.hasEnded }.reduce(0) { $0 + $1.share }
            }
            let his = owned(rival)
            // The King's film is the whole picture; in the other scenes each has his own side of it.
            ours = hall == .ashenKing ? (1 - his, 1 - his) : (1 - there * owned(knight) - (1 - there) * his, 1 - his)

            func calm(_ films: [Film]) -> Double? {
                films.max { $0.share < $1.share }.flatMap { $0.clip.name == "think" ? $0.seconds : nil }
            }
            self.calm = (calm(knight), calm(rival))
        }
    }
}

// MARK: - Each rival's own weather

extension BroadcastHall {
    /// The name of the shader's functions for the scene.
    var weatherScene: String {
        switch self {
        case .ashenKing: return "throne"
        case .cub: return "wood"
        case .apprentice: return "cellar"
        case .hunter: return "camp"
        case .berserker: return "battlefield"
        case .lionheart: return "ruin"
        }
    }

    /// The wind: how the rain leans (minus: to the left), which way it blows, how fast in the calm
    /// and how much faster in a gust, how fast things fall (far, middle, near), and how much faster
    /// those go in a gust.
    struct Wind {
        var lean: Float = 0
        var way = -1.0
        var calm = 40.0
        var gust = 24.0
        var falls = SIMD3<Double>(1000, 1650, 2750)
        var whirl = 0.12
    }

    var wind: Wind {
        switch self {
        case .berserker: return Wind(lean: 0.27, way: 1)
        case .ashenKing: return Wind(lean: -0.24)
        case .lionheart: return Wind(lean: -0.20)
        case .hunter: return Wind(calm: 26, gust: 900, falls: [46, 80, 138], whirl: 0.9)
        case .cub: return Wind(calm: 24, gust: 620, falls: [44, 70, 118], whirl: 0.5)
        case .apprentice: return Wind(calm: 10, gust: 60, falls: [20, 30, 40])
        }
    }

    /// The strikes a storm's sky has, one every three to six and a half seconds. Over the Lionheart's
    /// roof only their light is seen, and they come half as often.
    var strikes: [BroadcastWeather.Strike] {
        switch self {
        case .berserker:
            return [.init(.painted, 200, 60, 1.25, 1.25, light: [440, 170, 330, 190]),
                    .init(.tall, 1580, -50, 1.05, 0.95, light: [1790, 60, 330, 210]),
                    .init(.left, -120, -40, 1.25, 1.2, light: [330, 60, 340, 200]),
                    .init(.crawl, 1190, 10, 1.15, 1.15, light: [1500, 90, 420, 150], 0.9),
                    .init(.painted, 60, 40, 1.12, 1.15, light: [270, 140, 330, 190]),
                    .init(.left, 1500, -30, -1.05, 1.0, light: [1590, 50, 320, 190], 0.95),
                    .init(.crawl, 20, 0, -1.1, 1.1, light: [330, 90, 420, 160], 0.9),
                    .init(.far, 1180, 60, 1.15, 1.2, light: [1300, 110, 260, 170], 0.85)]
        case .ashenKing:
            return [.init(.left, 150, -30, 1.2, 1.15, light: [440, 90, 330, 190], 0.82),
                    .init(.crawl, 1240, -10, 1.1, 1.1, light: [1540, 70, 420, 150], 0.80),
                    .init(.tall, 90, -60, 1.1, 1.0, light: [300, 100, 300, 210], 0.82),
                    .init(.far, 1440, -20, 1.1, 1.1, light: [1600, 80, 280, 180], 0.78),
                    .init(.painted, 700, -30, -1.05, 1.1, light: [480, 110, 340, 190], 0.82),
                    .init(.tall, 1290, -60, 1.0, 0.95, light: [1470, 50, 300, 190], 0.82),
                    .init(.crawl, 40, 0, 1.0, 1.05, light: [380, 80, 400, 160], 0.78),
                    .init(.left, 1560, -40, -1.1, 1.1, light: [1790, 80, 300, 190], 0.80)]
        case .lionheart:
            return [.init(.far, 0, 0, 1, 1, light: [950, 40, 330, 170], 0.70),
                    .init(.far, 0, 0, 1, 1, light: [830, 30, 330, 170], 0.55),
                    .init(.far, 0, 0, 1, 1, light: [1080, 30, 330, 170], 0.60)]
        default:
            return []
        }
    }

    var strikesApart: Double { self == .lionheart ? 1.9 : 1 }

    /// How far the scene drops when a hoof comes down (`BroadcastClip.stamps`), in points.
    var jolt: Double { self == .berserker ? 3 : 2 }

    /// The big strike when you take a piece: two bolts at once, one on each side of the board. The
    /// King's own films bring the storm down on him (`BroadcastLoss`), so over them there is none of
    /// ours; a living painting (`living`) has no films, and there he gets his two.
    func bigStrikes(living: Bool) -> [BroadcastWeather.Strike] {
        switch self {
        case .berserker:
            return [.init(.painted, 90, 20, 1.32, 1.35, light: [330, 150, 460, 260], 1.15),
                    .init(.tall, 1560, -60, -1.2, 1.12, light: [1760, 60, 460, 260], 1.15)]
        case .ashenKing where living:
            return [.init(.left, 110, -40, 1.32, 1.25, light: [400, 110, 460, 260]),
                    .init(.tall, 1270, -60, 1.08, 1.02, light: [1470, 60, 430, 250])]
        case .lionheart:
            return [.init(.far, 0, 0, 1, 1, light: [880, 30, 420, 220], 0.85),
                    .init(.far, 0, 0, 1, 1, light: [1040, 30, 420, 220], 0.85)]
        default:
            return []
        }
    }

    /// Seconds into the calm film when a breath leaves each mouth: your challenger's, the rival's (on
    /// the battlefield his bull's), his horse's. The horse only while its head is where it was drawn.
    var breaths: [[Double]] {
        switch self {
        case .hunter: return [[0.8, 5.4], [2.4, 7.4], [0.2, 7.8]]
        case .berserker: return [[], [1.6, 6.2], []]
        default: return [[], [], []]
        }
    }

    /// What flies in the air.
    /// - Parameters:
    ///   - hard: how hard it rains, 1 as usual.
    ///   - gust: how far the wind has risen. What only a gust brings has that for its strength, so it
    ///     comes and goes softly.
    func flying(hard: Double, gust: Double) -> [BroadcastWeather.Flying] {
        switch self {
        case .berserker:
            return [.init(.farRain, 230 * hard, first: 0), .init(.rain, 130 * hard, first: 1000), .init(.nearRain, 34 * hard, first: 2000),
                    // on the mud at the far left and right, on the flooded field, and on top of the drum
                    .init(.splash, 6 * hard, first: 3000, from: [20, 745, 185, 165]),
                    .init(.splash, 11 * hard, first: 3100, size: 0.8, from: [640, 652, 560, 84]),
                    .init(.splash, 3 * hard, first: 3200, from: [1760, 770, 160, 150]),
                    .init(.splash, 4 * hard, first: 3300, size: 0.8, from: [785, 800, 380, 54]),
                    .init(.sparkBehind, 36, first: 4000, from: [846, 615, 165, 1], go: [77, 99, 165, 143])]
        case .ashenKing:
            return [.init(.farRain, 230 * hard, first: 0), .init(.rain, 130 * hard, first: 1000), .init(.nearRain, 34 * hard, first: 2000),
                    // on the floor at the far left, on the stone table, and on the floor on either side of its foot
                    .init(.splash, 7 * hard, first: 3000, from: [20, 830, 100, 190]),
                    .init(.splash, 7 * hard, first: 3100, size: 0.6, from: [715, 772, 500, 84]),
                    .init(.splash, 8 * hard, first: 3200, from: [700, 930, 110, 110]),
                    .init(.splash, 6 * hard, first: 3300, from: [1110, 935, 100, 110]),
                    .init(.sparkBehind, 26, first: 4000, size: 0.9, from: [606, 690, 56, 10], go: [-90, 130, 130, 170]),
                    .init(.spark, 30, first: 4100, size: 1.15, from: [1840, 900, 80, 20], go: [-140, 150, 190, 260])]
        case .lionheart:
            // Only under the hole in the roof.
            return [.init(.farRain, 90 * hard, first: 0, strength: 1.2, from: [620, 0, 640, 800]),
                    .init(.rain, 90 * hard, first: 1000, strength: 1.1, from: [600, 0, 680, 900]),
                    .init(.nearRain, 9 * hard, first: 2000, strength: 0.9, from: [560, 0, 760, 1000]),
                    .init(.splash, 16 * hard, first: 3000, strength: 1.1, from: [690, 716, 470, 70]),
                    // on top of the stone table, and on the floor on either side of its foot
                    .init(.splash, 8 * hard, first: 3100, size: 0.8, from: [765, 806, 405, 48]),
                    .init(.splash, 4 * hard, first: 3200, from: [775, 930, 105, 120]),
                    .init(.splash, 4 * hard, first: 3300, from: [1055, 930, 110, 120]),
                    .init(.spark, 20, first: 4000, size: 0.8, from: [144, 214, 20, 20], go: [-40, 90, 90, 130]),
                    .init(.spark, 16, first: 4100, size: 0.9, from: [1840, 60, 24, 20], go: [-60, 90, 50, 90]),
                    .init(.spark, 9, first: 4200, size: 0.7, from: [1494, 206, 16, 10], go: [-10, 50, 60, 90]),
                    .init(.spark, 8, first: 4300, strength: 0.9, size: 0.6, from: [632, 452, 10, 10], go: [-16, 40, 40, 70])]
        case .hunter:
            // Snow is lit by the fire: `from` is where it burns.
            let fire: SIMD4<Float> = [985, 640, 0, 0]
            return [.init(.farSnow, 220, first: 0, from: fire), .init(.snow, 130, first: 1000, from: fire),
                    .init(.nearSnow, 56, first: 2000, from: fire), .init(.blurredSnow, 7, first: 3000, from: fire),
                    .init(.farSnow, 120, first: 5000, strength: gust, from: fire),
                    .init(.snow, 80, first: 6000, strength: gust, from: fire),
                    .init(.nearSnow, 40, first: 7000, strength: gust, from: fire),
                    .init(.sparkBehind, 34, first: 4000, from: [950, 660, 70, 24], go: [-60, 130, 120, 260]),
                    .init(.sparkBehind, 60, first: 4500, strength: gust, size: 1.2, from: [940, 640, 90, 40], go: [-200, 330, 160, 380])]
        case .cub:
            // They sink behind the two players; only a gust sweeps a few past in front of them (`go`).
            return [.init(.farLeaf, 20, first: 0), .init(.leaf, 13, first: 1000), .init(.nearLeaf, 5, first: 2000),
                    .init(.farLeaf, 22, first: 3000, strength: gust), .init(.leaf, 26, first: 4000, strength: gust),
                    .init(.nearLeaf, 9, first: 5000, strength: gust, go: [1, 0, 0, 0])]
        case .apprentice:
            // Dust in the moonlight, and by the lantern and the stove (`go`), and the stove's sparks.
            return [.init(.dust, 70, first: 0, strength: 0.9, size: 1.1, from: [1010, 150, 460, 420]),
                    .init(.dust, 16, first: 1000, strength: 0.34, from: [830, 480, 400, 260], go: [1, 0, 0, 0]),
                    .init(.dust, 12, first: 2000, strength: 0.34, from: [1590, 560, 250, 260], go: [1, 0, 0, 0]),
                    .init(.spark, 7, first: 4000, strength: 0.8, size: 0.7, from: [1668, 742, 94, 60], go: [-40, 60, 50, 110]),
                    .init(.spark, 34, first: 4500, strength: gust, size: 0.9, from: [1664, 736, 104, 70], go: [-150, 260, 90, 260])]
        }
    }
}
