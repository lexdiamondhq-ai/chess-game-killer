import Foundation

/// What lands on the glass in front of a game played sideways, and slowly fades away (Alex,
/// 2026-12-25: "randomly put raindrops on the front of the screen that slowly fade away. Doesn't be
/// a lot, just needs to be slightly noticeable. We can do this with every single other element as
/// well on the different rivals"). Raindrops for the Berserker, with the torches' gold in them for
/// the Lionheart, and cold ones with a glowing bit of ash for the Ashen King; snowflakes that melt
/// for the Hunter, and a spark from his fire; dew and a small leaf for the Cub; dust that glints
/// and a little mist from the stove for the Apprentice.
///
/// About six at a time, round the board and never on it, nor on the little board on the table, a
/// button, a name, a clock, a face or one of the two players, wherever his film has him or is
/// about to have him. Now and then a drop slides down a little and leaves a thin wet line before it
/// fades (Alex's pick that day: "Some run down").
///
/// This is its clock, as `BroadcastWeather` is the weather's: it knows nothing of drawing, and
/// `lines` is what the shader (`BroadcastWeatherShader`) is told for one picture.
///
/// All places are in points on the screen, which is the glass.
struct BroadcastGlass {
    /// What a thing on the glass is.
    enum Kind: CaseIterable {
        /// A bead of water: rain, or dew.
        case drop
        /// A snowflake, which melts into a bead.
        case flake
        /// A small leaf, which sticks for a moment and slips off.
        case leaf
        /// A speck of dust, which glints.
        case dust
        /// A glowing bit of ash or a spark, which cools and is gray.
        case ember
        /// A breath of mist.
        case mist

        /// The number the shader's `glass` knows it by. One more, 6, is the wet line behind a bead.
        var number: Float {
            switch self {
            case .drop: return 0
            case .flake: return 1
            case .leaf: return 2
            case .dust: return 3
            case .ember: return 4
            case .mist: return 5
            }
        }

        /// How far it is drawn from its middle, for each point of its size: a bead has a small
        /// shadow, a speck a halo. Nothing of it is ever drawn farther out.
        var spread: Double {
            switch self {
            case .drop: return 1.5
            case .flake, .mist: return 1.25
            case .leaf: return 1.1
            case .dust, .ember: return 1.8
            }
        }

        /// Water: it lands with a small splash, and it is all that ever runs.
        var isWater: Bool { self == .drop || self == .flake }

        /// How long it takes to be there, in seconds: a drop hits the glass, mist gathers.
        var lands: Double {
            switch self {
            case .drop, .ember: return 0.1
            case .leaf: return 0.14
            case .flake: return 0.3
            case .dust: return 0.7
            case .mist: return 1.4
            }
        }
    }

    /// One thing on the glass.
    struct Drop {
        let kind: Kind
        /// Where it landed, and how large it is: a bead's radius, half a leaf's length.
        var at = CGPoint.zero
        var size: Double
        var born = 0.0
        /// When it begins to fade, and when it is gone, in seconds after it landed.
        var fades: Double
        var lasts: Double
        /// A number of its own, for whatever makes it unlike the others.
        var own = 0.0
        /// A bead that runs: how long it sits first, how long it slides, and how far down.
        var run: (waits: Double, takes: Double, far: Double)?
        /// A leaf: how far it slips down as it lets go.
        var slips = 0.0
        /// An ember: how fast it cools, in seconds.
        var cools = 1.0
        /// When something came to lie where it is (the board changed its shape, a button came): it
        /// is wiped off.
        var wiped: Double?

        /// All the glass it touches in its life: where it lands, a little wide, and as far down as
        /// it runs or slips.
        var reach: CGRect {
            let far = CGFloat(size * kind.spread * (kind.isWater ? 1 + BroadcastGlass.splash : 1))
            return CGRect(x: at.x - far, y: at.y - far, width: 2 * far, height: 2 * far + CGFloat(run?.far ?? slips))
        }

        /// How much of it is there, 0 to 1: it lands, sits, and fades away.
        func strength(at time: Double) -> Double {
            let age = time - born
            let wipe = wiped.map { 1 - BroadcastGlass.ease((time - $0) / BroadcastGlass.wipe) } ?? 1
            return BroadcastGlass.ease(age / kind.lands) * (1 - dried(at: time)) * wipe
        }

        /// How far it has dried away, 0 to 1.
        func dried(at time: Double) -> Double {
            BroadcastGlass.ease((time - born - fades) / (lasts - fades))
        }

        /// How far down it has slid, in points. Water runs on glass in goes: it stops, gathers, and
        /// goes on.
        func slid(at time: Double) -> Double {
            guard let run else { return 0 }
            let gone = (time - born - run.waits) / run.takes
            let first = 0.3 + 0.25 * (own - own.rounded(.down))
            return run.far * (first * BroadcastGlass.ease(gone / 0.42) + (1 - first) * BroadcastGlass.ease((gone - 0.58) / 0.42))
        }
    }

    /// The glass as it is just now.
    struct Pane {
        var size: CGSize
        /// What stays clear: the board, the words under it, the buttons, the names and the clocks,
        /// and the little board on the table in the film.
        var boxes: [CGRect] = []
        /// And the faces: the middle of each, and how far it reaches.
        var faces: [(at: CGPoint, reach: Double)] = []
        /// Whether one of the two players is behind a part of the glass just now, wherever his film
        /// has him (`BroadcastShapes.Standing`): nothing lands in front of a player, and what lies
        /// where one leans to is wiped off.
        var players: ((CGRect) -> Bool)?
        /// Whether one of them is there or comes there at any time while the game goes on: nothing
        /// lands there either. A thing that landed where a head was about to swing was wiped off
        /// a moment later, which flickered, most of all beside the Hunter's horse.
        var comes: ((CGRect) -> Bool)?
    }

    let hall: BroadcastHall
    /// What lies on it just now, the oldest first.
    private(set) var drops: [Drop] = []
    private(set) var time = 0.0
    /// The glass the drops lie on.
    private var size = CGSize.zero
    /// When the next lands.
    private var next = 0.4
    private var dice: UInt64

    /// TEMPORARY, for one look on a test Mac: the glass flooded, to see that the board, the buttons,
    /// the names and the faces stay clear.
    static let flood = ProcessInfo.processInfo.arguments.contains("-glassFlood")
    /// The most at a time; half as many on a hot phone or in Low Power Mode.
    static var most: Int { flood ? 80 : 6 }
    static let fewest = 3
    /// One lands this often, in seconds, give or take.
    private static var every: Double { flood ? 0.03 : 0.9 }
    /// How near a clear part anything may come, and how near another thing, in points.
    static let margin: CGFloat = 4
    private static let apart: CGFloat = 10
    /// How many places a thing tries before it gives up: where there is no room, nothing lands.
    private static let tries = 12
    /// How long a thing takes to be wiped off.
    fileprivate static let wipe = 0.3
    /// How much wider a bead is as it lands than when it has gathered itself.
    fileprivate static let splash = 0.2
    /// How long a snowflake stays white, and how long it takes to melt into a bead, in seconds.
    static let white = 1.8
    static let melts = 1.2

    /// - Parameter seed: where its row of random numbers begins, so that no two games are alike, and
    ///   a test sees the same glass every time.
    init(hall: BroadcastHall, seed: UInt64 = 0) {
        self.hall = hall
        dice = seed
    }

    // MARK: Time

    /// - Parameters:
    ///   - pane: the glass as it is just now.
    ///   - gust: how far the wind has risen (`BroadcastWeather.gust`): it throws more against the glass.
    ///   - few: a hot phone or Low Power Mode (`PowerPolicy`).
    mutating func step(_ seconds: Double, on pane: Pane, gust: Double = 0, few: Bool = false) {
        time += seconds
        // The phone was turned, or its window is another size: what lay on the old glass has no
        // place on this one.
        if pane.size != size {
            size = pane.size
            drops.removeAll()
        }
        for i in drops.indices where drops[i].wiped == nil && !isClear(drops[i].reach, on: pane) {
            drops[i].wiped = time
        }
        drops.removeAll { drop in
            time - drop.born >= drop.lasts || drop.wiped.map { time - $0 >= Self.wipe } ?? false
        }
        guard time >= next else { return }
        next = time + Self.every * (0.4 + 1.2 * roll()) * (few ? 2 : 1) / (1 + 0.8 * gust)
        guard drops.count < (few ? Self.fewest : Self.most), size.width > 1, size.height > 1 else { return }
        if let drop = land(on: pane) { drops.append(drop) }
    }

    /// The next thing, where there is room for it. Of the places it tries it takes the one farthest
    /// from the others, so that they lie all over the glass and not in a heap.
    private mutating func land(on pane: Pane) -> Drop? {
        var sits = make(kind())
        sits.born = time
        sits.own = 100 * roll()
        // Now and then a bead runs, one at a time, where it has room to. Where it has none, it
        // stays as it lands.
        var runs = !drops.contains { $0.run != nil } && roll() < hall.runs ? running(sits) : nil
        var best: (drop: Drop, runs: Int, alone: CGFloat)?
        for _ in 0..<Self.tries {
            sits.at = CGPoint(x: CGFloat(roll()) * size.width, y: CGFloat(roll()) * size.height)
            runs?.at = sits.at
            guard let drop = [runs, sits].compactMap({ $0 }).first(where: { fits($0, on: pane) }) else { continue }
            // How far it is from its nearest neighbor, squared.
            let alone = drops.map { other -> CGFloat in
                let dx = other.at.x - drop.at.x, dy = other.at.y - drop.at.y
                return dx * dx + dy * dy
            }.min() ?? .infinity
            let running = drop.run == nil ? 0 : 1
            if best.map({ (running, alone) > ($0.runs, $0.alone) }) ?? true { best = (drop, running, alone) }
        }
        return best?.drop
    }

    /// Which kind is next: as the hall has them, and never two breaths of mist at once.
    private mutating func kind() -> Kind {
        let all = hall.lands
        var pick = roll() * all.reduce(0) { $0 + $1.share }
        for one in all {
            pick -= one.share
            if pick < 0 {
                return one.kind == .mist && drops.contains { $0.kind == .mist } ? .dust : one.kind
            }
        }
        return all[0].kind
    }

    /// A new thing of a kind: how large it is, and how long it stays.
    private mutating func make(_ kind: Kind) -> Drop {
        switch kind {
        case .drop:
            // Most beads are small.
            let lasts = 4.6 + 1.3 * roll(), big = roll()
            return Drop(kind: kind, size: 3.8 + 4.6 * big * big.squareRoot(), fades: 0.28 * lasts, lasts: lasts)
        case .flake:
            // It is white for a while and then it melts: what fades is its bead.
            let lasts = 5.6 + 1.3 * roll()
            return Drop(kind: kind, size: 4.2 + 3.4 * roll(), fades: Self.white + Self.melts, lasts: lasts)
        case .leaf:
            let lasts = 3.4 + roll()
            var leaf = Drop(kind: kind, size: 6.5 + 3 * roll(), fades: lasts - 1, lasts: lasts)
            leaf.slips = 12 + 8 * roll()
            return leaf
        case .dust:
            let lasts = 4 + 2.5 * roll()
            return Drop(kind: kind, size: 1.7 + 1.5 * roll(), fades: 0.45 * lasts, lasts: lasts)
        case .ember:
            // The Hunter's sparks are small and quick; the King's ash is bigger and glows longer.
            let spark = hall == .hunter
            let lasts = (spark ? 2.6 : 3.6) + roll()
            var ember = Drop(kind: kind, size: (spark ? 1.6 : 2) + 1.1 * roll(), fades: 0.45 * lasts, lasts: lasts)
            ember.cools = spark ? 0.5 : 1
            return ember
        case .mist:
            let lasts = 6 + 1.5 * roll()
            return Drop(kind: kind, size: 20 + 12 * roll(), fades: 0.35 * lasts, lasts: lasts)
        }
    }

    /// The same bead as one that runs: it sits a moment (a flake melts first), slides down a little,
    /// and dries where it stops. Only water runs, and only a heavy bead of it.
    private mutating func running(_ sits: Drop) -> Drop? {
        guard sits.kind.isWater else { return nil }
        let flake = sits.kind == .flake
        var runs = sits
        runs.size = max(sits.size, flake ? 6.4 : 5)
        let waits = (flake ? Self.white + Self.melts : 0.7) + 0.8 * roll(), takes = 1.6 + 0.8 * roll()
        runs.run = (waits, takes, 22 + 26 * roll())
        runs.fades = waits + takes + 0.4
        runs.lasts = runs.fades + 2.4 + 0.8 * roll()
        return runs
    }

    /// Whether it has room: on the glass, clear of what stays clear, and not touching another.
    private func fits(_ drop: Drop, on pane: Pane) -> Bool {
        let reach = drop.reach
        guard CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2).contains(reach),
              isClear(reach, on: pane, landing: true) else { return false }
        let room = reach.insetBy(dx: -Self.apart, dy: -Self.apart)
        return !drops.contains { $0.reach.intersects(room) }
    }

    /// - Parameter landing: it is about to land, and keeps off where a player is about to come, too.
    private func isClear(_ reach: CGRect, on pane: Pane, landing: Bool = false) -> Bool {
        let room = reach.insetBy(dx: -Self.margin, dy: -Self.margin)
        if pane.boxes.contains(where: { !$0.isEmpty && $0.intersects(room) }) { return false }
        let onFace = pane.faces.contains { face in
            let dx = max(room.minX - face.at.x, 0, face.at.x - room.maxX), dy = max(room.minY - face.at.y, 0, face.at.y - room.maxY)
            return dx * dx + dy * dy < CGFloat(face.reach * face.reach)
        }
        let behind = landing ? pane.comes ?? pane.players : pane.players
        return !onFace && !(behind?(room) ?? false)
    }

    /// Slow at both ends, 0 to 1.
    fileprivate static func ease(_ x: Double) -> Double {
        let x = min(1, max(0, x))
        return x * x * (3 - 2 * x)
    }

    /// The next of its own row of random numbers, 0..<1.
    private mutating func roll() -> Double {
        dice &+= 0x9E37_79B9_7F4A_7C15
        var z = dice
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / 9_007_199_254_740_992
    }

    // MARK: For the picture

    /// What the shader is told, three lines for each thing: its first lines say what each number is.
    /// - Parameter part: the part of the film on the screen: x, y, width, height.
    func lines(part: SIMD4<Float>) -> [SIMD4<Float>] {
        guard size.width > 1 else { return [] }
        // The film's pixels for each point.
        let scale = Double(part.z) / Double(size.width)
        func place(_ at: CGPoint, _ size: Double, _ number: Float) -> SIMD4<Float> {
            [part.x + Float(Double(at.x) * scale), part.y + Float(Double(at.y) * scale), Float(size * scale), number]
        }
        var out: [SIMD4<Float>] = []
        for drop in drops {
            let age = time - drop.born, strength = Float(drop.strength(at: time)), dried = drop.dried(at: time)
            let own = Float(drop.own), spread = Float(drop.kind.spread)
            var at = drop.at, size = drop.size
            var how: SIMD4<Float> = [strength, 0, own, 0]
            var light = SIMD4<Float>(hall.glint, spread)
            switch drop.kind {
            case .drop, .flake:
                let slid = drop.slid(at: time)
                // It lands a little flat and gathers itself, leaves some of itself behind as it
                // runs, and is smaller as it dries.
                size *= (1 + Self.splash * (1 - Self.ease(age / 0.25))) * (1 - 0.12 * slid / (drop.run?.far ?? 1)) * (1 - 0.25 * dried)
                if let run = drop.run, slid > 0.5 {
                    // Its wet line first, for the bead lies on the end of it. It dries from where it
                    // began. It is as wide as the bead was, whatever the bead is now.
                    let stopped = run.waits + run.takes
                    out += [place(drop.at, drop.size, 6),
                            [strength, Float(Self.ease((age - stopped) / (drop.lasts - stopped) * 1.3)), own, Float(slid * scale)],
                            SIMD4(hall.glint, 0.5)]
                }
                at.y += CGFloat(slid)
                how.y = drop.kind == .flake ? Float(Self.ease((age - Self.white) / Self.melts)) : hall.glitter
            case .leaf:
                // It lets go: slowly, then quickly, and turns as it slips.
                let slipped = dried * dried
                at.y += CGFloat(drop.slips * slipped)
                how.w = Float(drop.own * 0.0628 + 0.5 * slipped)
            case .dust:
                // Most of it shows in the moonlight, a little by the fire.
                if own > 80 { light = [1, 0.66, 0.32, spread] }
            case .ember:
                how.y = Float(exp(-age / drop.cools))
                light = [1, 0.5, 0.16, spread]
            case .mist:
                // It clears from its edge.
                size *= 1 - 0.3 * dried
                light = [0.8, 0.78, 0.78, spread]
            }
            out += [place(at, size, drop.kind.number), how, light]
        }
        return out
    }
}

extension BroadcastGlass.Pane {
    /// The glass of a screen with a scene's film on it.
    /// - Parameters:
    ///   - film: where the whole film lies on the screen (`BroadcastLayout.sceneFrame`).
    ///   - clear: the parts of the screen the view keeps clear.
    ///   - players: where the two players are in their films just now, and where they come.
    init(size: CGSize, film: CGRect, hall: BroadcastHall, clear: [CGRect] = [], players: BroadcastShapes.Standing? = nil) {
        let scale = film.width / BroadcastLayout.scene.width
        // The board on the table is in the film, so it lies where the film does.
        let table = hall.table
        let onTable = CGRect(x: film.minX + table.minX * scale, y: film.minY + table.minY * scale,
                             width: table.width * scale, height: table.height * scale)
        self.init(size: size, boxes: clear + [onTable], faces: hall.faces.map { face in
            (CGPoint(x: film.minX + CGFloat(face.x) * scale, y: film.minY + CGFloat(face.y) * scale), face.z * Double(scale))
        }, players: players.map { standing in { standing.isBehind($0, film: film) } },
                  comes: players.map { standing in { standing.comesBehind($0, film: film) } })
    }
}

// MARK: - Each rival's own

extension BroadcastHall {
    /// What lands on the glass here, and how many of a hundred are of each kind.
    var lands: [(kind: BroadcastGlass.Kind, share: Double)] {
        switch self {
        case .berserker, .lionheart: return [(.drop, 100)]
        case .ashenKing: return [(.drop, 84), (.ember, 16)]
        case .hunter: return [(.flake, 84), (.ember, 16)]
        case .cub: return [(.drop, 78), (.leaf, 22)]
        case .apprentice: return [(.dust, 86), (.mist, 14)]
        }
    }

    /// How many of its beads run down, of one: now and then, about one in ten seconds. In the
    /// Apprentice's dry cellar there is no water to run.
    var runs: Double {
        switch self {
        case .berserker, .lionheart, .ashenKing: return 0.12
        case .hunter, .cub: return 0.09
        case .apprentice: return 0
        }
    }

    /// The light a bead catches here: the storm's, the torches' gold, the King's cold, the sun's.
    /// For dust, the moon's.
    var glint: SIMD3<Float> {
        switch self {
        case .berserker: return [0.86, 0.92, 1]
        case .lionheart: return [1, 0.78, 0.42]
        case .ashenKing: return [0.7, 0.84, 1]
        case .hunter: return [0.92, 0.95, 1]
        case .cub: return [1, 0.9, 0.62]
        case .apprentice: return [0.72, 0.84, 1]
        }
    }

    /// How much that light comes and goes on a bead: dew catches the sun, and torches are never still.
    var glitter: Float {
        switch self {
        case .cub: return 0.8
        case .lionheart: return 0.35
        default: return 0
        }
    }

    /// The board on the table between the two players, with its pieces, in the film's pixels:
    /// nothing lands on it either, nor on the hand that moves a piece there. Measured on the stills.
    var table: CGRect {
        switch self {
        // His is a slab of stone, and wider.
        case .ashenKing: return CGRect(x: 717, y: 723, width: 463, height: 144)
        // The Apprentice's desk stands higher in his picture.
        case .apprentice: return CGRect(x: 780, y: 712, width: 355, height: 129)
        case .berserker, .lionheart, .hunter, .cub: return CGRect(x: 780, y: 745, width: 355, height: 129)
        }
    }

    /// The faces in the still, in the film's pixels: x, y, and how far each reaches. Your
    /// challenger's and his wolf's, the rival's and his animal's. Measured on the stills by hand: a
    /// scene that is painted again needs them measured again.
    ///
    /// The two players, the Berserker's bull and the Hunter's horse move, and the glass is told
    /// where they are and where they come by their films (`Pane.players`, `Pane.comes`). The
    /// animals of the Cub's wood are in no film's shapes, so they are kept dry here, whole: the two
    /// owls and the fox, who only turn their heads; the two little birds, who flutter where they
    /// sit; and the horse, who lifts its head from the hay as high as its withers, and higher when
    /// the game is over (looked at in every film of his).
    var faces: [SIMD3<Double>] {
        let knight: [SIMD3<Double>] = [[472, 400, 82], [320, 530, 80]]
        switch self {
        case .berserker: return knight + [[1272, 480, 100], [1662, 470, 112]]
        // His wolf's head is not on your challenger's shoulder here.
        case .hunter: return [knight[0], [1280, 490, 100], [1652, 320, 105]]
        // In the wood your challenger sits a little farther in.
        case .cub:
            let players: [SIMD3<Double>] = [[505, 390, 82], [352, 528, 82], [1285, 490, 100]]
            let owls: [SIMD3<Double>] = [[322, 85, 55], [285, 195, 75], [1780, 100, 55], [1790, 225, 75]]
            let small: [SIMD3<Double>] = [[150, 760, 55], [500, 112, 50], [1652, 85, 50]]
            let horse: [SIMD3<Double>] = [[1745, 800, 80], [1745, 660, 85], [1745, 520, 100], [1748, 400, 90], [1590, 520, 110]]
            return players + owls + small + horse
        case .apprentice: return knight + [[1322, 505, 92]]
        case .lionheart: return knight + [[1292, 365, 112]]
        // In the King's hall your challenger sits lower, in black armor.
        case .ashenKing: return [[462, 478, 78], [1402, 365, 100]]
        }
    }
}
