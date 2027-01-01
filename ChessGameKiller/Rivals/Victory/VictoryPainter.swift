import SwiftUI
import UIKit

/// Draws one picture of a victory scene, `time` seconds in. Every part is its own small step,
/// back to front: sky, the light behind the gate, the next rival in the smoke, the gate, the
/// road and its torches, mist, the coin, the weather, then the dark around the edges.
/// (Small steps also keep the newest Xcode's type checker well under its one second limit.)
struct VictoryPainter {
    let story: VictoryStory
    let art: VictoryArt
    let size: CGSize
    let time: Double

    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }
    /// Seconds into her voice.
    private var spoken: Double { time - VictoryStory.voiceDelay }
    private var horizon: CGFloat { h * 0.56 }
    private var center: CGFloat { w / 2 }
    private var light: Color { Color(hex: story.gateLight) }

    // MARK: Small helpers, shared with the words over the picture

    /// 0 to 1, eased in and out, for `x` from 0 to 1.
    static func ease(_ x: Double) -> Double {
        let t = max(0, min(1, x))
        return t * t * (3 - 2 * t)
    }

    /// How black the screen is: from black as it opens, back to black as it ends.
    static func curtain(at time: Double, length: Double) -> Double {
        let opening = 1 - time / 1.1
        let closing = (time - (length - 0.9)) / 0.9
        return max(0, min(1, max(opening, closing)))
    }

    /// A steady random number from 0 to 1 for `index`, the same every frame.
    private static func seeded(_ index: Int, _ salt: Int = 0) -> CGFloat {
        var x = UInt64(truncatingIfNeeded: index &* 73_856_093 ^ salt &* 19_349_663) &+ 0x9E37_79B9_7F4A_7C15
        x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
        x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
        x ^= x >> 31
        return CGFloat(x % 10_000) / 10_000
    }

    private static func ease(_ x: CGFloat) -> CGFloat { CGFloat(ease(Double(x))) }

    // MARK: The whole picture

    func paint(_ context: GraphicsContext) {
        var c = context
        let shake = shaking
        if shake != .zero { c.translateBy(x: shake.width, y: shake.height) }
        sky(c)
        gateGlow(c)
        rivalInSmoke(c)
        flash(c, bolts: true)
        gate(c)
        road(c)
        torches(c)
        mist(c)
        beatenCoins(c)
        coin(c)
        finaleCoins(c)
        weather(c)
        flash(c, bolts: false)
        vignette(context)
        let dark = Self.curtain(at: time, length: story.length)
        if dark > 0 {
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(dark)))
        }
    }

    // MARK: Sky and light

    private func sky(_ c: GraphicsContext) {
        let top = Color(hex: story.skyTop)
        let low = Color(hex: story.skyLow)
        let sky = Path(CGRect(x: -40, y: -40, width: w + 80, height: horizon + 40))
        c.fill(sky, with: .linearGradient(Gradient(colors: [top, low]),
                                          startPoint: CGPoint(x: center, y: 0),
                                          endPoint: CGPoint(x: center, y: horizon)))
        let ground = Path(CGRect(x: -40, y: horizon, width: w + 80, height: h - horizon + 40))
        c.fill(ground, with: .color(Color(hex: 0x050505)))
    }

    /// How bright the light behind the gate is, 0 to about 1.3.
    private var glowStrength: Double {
        let reveal = Self.ease((spoken - story.revealAt) / 4)
        switch story.weather {
        case .torchesDie:
            // Dies with the torches, then burns red as he wakes.
            let out = Double(torchesOut) / 6
            let wake = Self.ease((spoken - story.nameAt) / 0.6)
            return 0.55 - 0.35 * out + 0.45 * reveal + 0.4 * wake
        case .dawn:
            return 0.5 + 0.8 * reveal
        default:
            return 0.45 + 0.4 * reveal
        }
    }

    private func gateGlow(_ c: GraphicsContext) {
        let strength = glowStrength
        let reach = w * (0.55 + 0.35 * CGFloat(strength))
        let spot = CGPoint(x: center, y: horizon - gateHeight * 0.45)
        let glow = Path(ellipseIn: CGRect(x: spot.x - reach, y: spot.y - reach, width: reach * 2, height: reach * 2))
        let shade = Gradient(colors: [light.opacity(0.55 * strength), light.opacity(0.12 * strength), .clear])
        c.fill(glow, with: .radialGradient(shade, center: spot, startRadius: 0, endRadius: reach))
    }

    // MARK: The next rival, huge in the smoke behind the gate

    /// 0 to 1: how much of him has come out of the mist.
    private var rivalShown: CGFloat {
        let rising = Self.ease(CGFloat((spoken - story.revealAt) / 4.5))
        return rising * (0.82 + 0.18 * CGFloat(flashLevel))
    }

    private func rivalInSmoke(_ c: GraphicsContext) {
        guard let figure = art.rival else { return }
        let shown = rivalShown
        guard shown > 0.01 else { return }
        let breath = 1 + 0.012 * CGFloat(sin(time * 0.7))
        // Sized so his whole head is on the screen, under the name, with his body sinking
        // behind the gate into the mist.
        let height = min(h * 0.74, w * 0.92 * 16 / 9) * breath
        let width = height * 9 / 16
        let bottom = horizon + h * 0.2 + (1 - shown) * h * 0.04
        let frame = CGRect(x: center - width / 2, y: bottom - height, width: width, height: height)
        let image = Image(uiImage: figure)
        let veil = Color(hex: story.skyLow).opacity(0.3 * Double(1 - shown * 0.5))
        c.drawLayer { glowing in
            glowing.opacity = Double(shown)
            // His rim catches the gate's light.
            glowing.addFilter(.shadow(color: light.opacity(0.7), radius: 16))
            glowing.drawLayer { layer in
                layer.draw(image, in: frame)
                // His feet melt into the mist.
                layer.blendMode = .destinationIn
                let fade = Gradient(stops: [.init(color: .white, location: 0),
                                            .init(color: .white, location: 0.55),
                                            .init(color: .clear, location: 0.92)])
                layer.fill(Path(frame), with: .linearGradient(fade, startPoint: CGPoint(x: center, y: frame.minY),
                                                              endPoint: CGPoint(x: center, y: frame.maxY)))
                // A veil of the sky's colour over him, so he stays half in the smoke.
                layer.blendMode = .sourceAtop
                layer.fill(Path(frame), with: .color(veil))
            }
        }
    }

    // MARK: The gate

    /// The gate grows as the road carries you toward it.
    private var approach: CGFloat {
        CGFloat(Self.ease(time / story.length)) * 0.75 + CGFloat(Self.ease((spoken - story.revealAt) / 8)) * 0.25
    }

    private var gateWidth: CGFloat { w * (0.2 + 0.2 * approach) }
    private var gateHeight: CGFloat { gateWidth * 1.45 }

    private func gateFrame() -> CGRect {
        CGRect(x: center - gateWidth / 2, y: horizon - gateHeight, width: gateWidth, height: gateHeight)
    }

    private func doorway(in frame: CGRect) -> Path {
        let inset = frame.width * 0.24
        let door = CGRect(x: frame.minX + inset, y: frame.minY + frame.height * 0.3,
                          width: frame.width - inset * 2, height: frame.height * 0.7)
        var path = Path()
        let radius = door.width / 2
        path.move(to: CGPoint(x: door.minX, y: door.maxY))
        path.addLine(to: CGPoint(x: door.minX, y: door.minY + radius))
        path.addArc(center: CGPoint(x: door.midX, y: door.minY + radius), radius: radius,
                    startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: door.maxX, y: door.maxY))
        path.closeSubpath()
        return path
    }

    private func gate(_ c: GraphicsContext) {
        let frame = gateFrame()
        var stone = Path()
        // Two towers and the wall between, with battlements on top.
        let tower = frame.width * 0.3
        stone.addRect(CGRect(x: frame.minX, y: frame.minY, width: tower, height: frame.height))
        stone.addRect(CGRect(x: frame.maxX - tower, y: frame.minY, width: tower, height: frame.height))
        stone.addRect(CGRect(x: frame.minX, y: frame.minY + frame.height * 0.16, width: frame.width, height: frame.height * 0.84))
        let merlon = tower / 3
        for side in [frame.minX, frame.maxX - tower] {
            for step in 0..<2 {
                let x = side + CGFloat(step) * merlon * 2
                stone.addRect(CGRect(x: x, y: frame.minY - merlon * 0.9, width: merlon, height: merlon))
            }
        }
        c.fill(stone, with: .color(Color(hex: 0x0C0B0A)))
        c.stroke(stone, with: .color(light.opacity(0.14 * glowStrength)), lineWidth: 1)
        let door = doorway(in: frame)
        let inside = Gradient(colors: [light.opacity(min(1, 0.55 + 0.4 * glowStrength)), light.opacity(0.2 * glowStrength)])
        c.fill(door, with: .linearGradient(inside, startPoint: CGPoint(x: frame.midX, y: frame.maxY),
                                           endPoint: CGPoint(x: frame.midX, y: frame.minY + frame.height * 0.3)))
    }

    // MARK: The road

    private func roadEdges(at depth: CGFloat) -> (left: CGFloat, right: CGFloat, y: CGFloat) {
        let y = horizon + (h - horizon) * depth
        let far = gateWidth * 0.26
        let near = w * 0.78
        let half = far + (near - far) * depth
        return (center - half, center + half, y)
    }

    private func road(_ c: GraphicsContext) {
        let far = roadEdges(at: 0)
        let near = roadEdges(at: 1.15)
        var road = Path()
        road.move(to: CGPoint(x: far.left, y: far.y))
        road.addLine(to: CGPoint(x: far.right, y: far.y))
        road.addLine(to: CGPoint(x: near.right, y: near.y))
        road.addLine(to: CGPoint(x: near.left, y: near.y))
        road.closeSubpath()
        let stone = Gradient(colors: [light.opacity(0.22 * glowStrength), Color(hex: 0x141210), Color(hex: 0x0A0908)])
        c.fill(road, with: .linearGradient(stone, startPoint: CGPoint(x: center, y: horizon), endPoint: CGPoint(x: center, y: h)))
        cobbles(c)
    }

    /// Rows of cobbles gliding toward you: the road moves, so you do.
    private func cobbles(_ c: GraphicsContext) {
        let rows = 16
        let glide = CGFloat((time * 0.22).truncatingRemainder(dividingBy: 1))
        for row in 0..<rows {
            let along = (CGFloat(row) + glide) / CGFloat(rows)
            let depth = along * along * along
            let edges = roadEdges(at: depth)
            var seam = Path()
            seam.move(to: CGPoint(x: edges.left, y: edges.y))
            seam.addLine(to: CGPoint(x: edges.right, y: edges.y))
            let near = Double(along)
            c.stroke(seam, with: .color(.black.opacity(0.35 + 0.4 * near)), lineWidth: 0.6 + 2.4 * depth)
            c.stroke(seam.offsetBy(dx: 0, dy: -1), with: .color(light.opacity(0.06 * glowStrength * (1 - near))), lineWidth: 0.5)
        }
    }

    // MARK: Torches along the road

    private static let torchDepths: [CGFloat] = [0.04, 0.1, 0.19, 0.32, 0.5, 0.74]

    /// How many pairs have gone out on the stairs to the throne.
    private var torchesOut: Int {
        guard story.weather == .torchesDie else { return 0 }
        return story.beats.filter { spoken >= $0 }.count
    }

    /// Pair `pair` (0 = farthest): how brightly it burns, 0 to 1.
    private func torchFlame(_ pair: Int) -> CGFloat {
        switch story.weather {
        case .torchesLight:
            let lit = story.beats.dropFirst()
            guard pair < lit.count else { return 0 }
            let at = lit[lit.startIndex + pair]
            return Self.ease(CGFloat((spoken - at) / 0.35))
        case .torchesDie:
            guard pair < story.beats.count else { return 1 }
            let at = story.beats[pair]
            return 1 - Self.ease(CGFloat((spoken - at) / 0.5))
        default:
            return 0
        }
    }

    private func torches(_ c: GraphicsContext) {
        guard story.weather == .torchesLight || story.weather == .torchesDie else { return }
        for (pair, depth) in Self.torchDepths.enumerated() {
            let edges = roadEdges(at: depth)
            let pole = 8 + 90 * depth
            let flame = torchFlame(pair)
            for x in [edges.left - 6 * depth, edges.right + 6 * depth] {
                torch(c, base: CGPoint(x: x, y: edges.y), pole: pole, flame: flame, index: pair)
            }
        }
    }

    private func torch(_ c: GraphicsContext, base: CGPoint, pole: CGFloat, flame: CGFloat, index: Int) {
        var stick = Path()
        stick.move(to: base)
        stick.addLine(to: CGPoint(x: base.x, y: base.y - pole))
        c.stroke(stick, with: .color(Color(hex: 0x1A1410)), lineWidth: max(1, pole / 30))
        let top = CGPoint(x: base.x, y: base.y - pole)
        // A wisp of smoke where a torch went out.
        if flame < 0.98, story.weather == .torchesDie {
            let wisp = (1 - flame) * CGFloat(max(0, 1 - (spoken - story.beats[min(index, story.beats.count - 1)]) / 4))
            let puff = Path(ellipseIn: CGRect(x: top.x - pole * 0.12, y: top.y - pole * 0.5, width: pole * 0.24, height: pole * 0.4))
            c.fill(puff, with: .color(.gray.opacity(0.25 * Double(wisp))))
        }
        guard flame > 0.01 else { return }
        let flicker = 0.85 + 0.15 * CGFloat(sin(time * 17 + Double(index) * 2.1) * sin(time * 5.3 + Double(index)))
        let size = pole * 0.16 * flicker * flame
        let halo = size * 7
        let haloPath = Path(ellipseIn: CGRect(x: top.x - halo, y: top.y - halo, width: halo * 2, height: halo * 2))
        c.fill(haloPath, with: .radialGradient(Gradient(colors: [Color(hex: 0xFFB357).opacity(0.35 * Double(flame)), .clear]),
                                               center: top, startRadius: 0, endRadius: halo))
        let fire = Path(ellipseIn: CGRect(x: top.x - size * 0.6, y: top.y - size * 2, width: size * 1.2, height: size * 2.2))
        c.fill(fire, with: .color(Color(hex: 0xFFD08A).opacity(Double(flame))))
    }

    // MARK: Mist

    /// How thick the mist is: thickest just before the next rival shows, then it parts.
    private var mistThickness: CGFloat {
        let gathering = Self.ease(CGFloat((spoken - (story.revealAt - 6)) / 5))
        let parting = Self.ease(CGFloat((spoken - story.revealAt) / 5))
        return 0.35 + 0.4 * gathering - 0.3 * parting
    }

    private func mist(_ c: GraphicsContext) {
        let thick = Double(mistThickness)
        let parting = Self.ease(CGFloat((spoken - story.revealAt) / 6))
        let tone = Color(hex: 0x8E8A86)
        for index in 0..<14 {
            let seedX = Self.seeded(index, 1)
            let speed = 6 + 14 * Self.seeded(index, 2)
            let direction: CGFloat = index % 2 == 0 ? 1 : -1
            var x = (seedX * 1.6 - 0.3) * w + CGFloat(time) * speed * direction
            x = x.truncatingRemainder(dividingBy: w * 1.6)
            if x < -w * 0.3 { x += w * 1.6 }
            // Parting: each bank drifts away from the middle.
            let outward: CGFloat = x < center ? -1 : 1
            x += outward * parting * w * 0.25
            let y = horizon - h * 0.2 + Self.seeded(index, 3) * h * 0.3
            let radius = w * (0.22 + 0.25 * Self.seeded(index, 4))
            let bank = Path(ellipseIn: CGRect(x: x - radius * 1.5, y: y - radius * 0.6, width: radius * 3, height: radius * 1.2))
            let shade = Gradient(colors: [tone.opacity(0.22 * thick), .clear])
            c.fill(bank, with: .radialGradient(shade, center: CGPoint(x: x, y: y), startRadius: 0, endRadius: radius * 1.5))
        }
        // A low ground mist over the road.
        let low = Path(CGRect(x: 0, y: horizon - 20, width: w, height: h * 0.2))
        c.fill(low, with: .linearGradient(Gradient(colors: [.clear, tone.opacity(0.18 * thick), .clear]),
                                          startPoint: CGPoint(x: center, y: horizon - 20),
                                          endPoint: CGPoint(x: center, y: horizon + h * 0.2)))
    }

    // MARK: The beaten rival's coin

    private var coinFrame: CGRect {
        let side = w * 0.3
        let drift = CGFloat(time) * h * 0.004
        return CGRect(x: center - side / 2, y: h * 0.72 + drift, width: side, height: side)
    }

    /// The crack through the coin, top to bottom, in coin sizes.
    private func crack(in frame: CGRect) -> [CGPoint] {
        let swings: [CGFloat] = [0, 0.07, -0.05, 0.09, -0.06, 0.04, -0.03, 0]
        return swings.enumerated().map { index, swing in
            CGPoint(x: frame.midX + swing * frame.width,
                    y: frame.minY - 2 + (frame.height + 4) * CGFloat(index) / CGFloat(swings.count - 1))
        }
    }

    private func half(of frame: CGRect, left: Bool, along crack: [CGPoint]) -> Path {
        var path = Path()
        let side = left ? frame.minX - 4 : frame.maxX + 4
        path.move(to: CGPoint(x: side, y: frame.minY - 4))
        crack.forEach { path.addLine(to: $0) }
        path.addLine(to: CGPoint(x: side, y: frame.maxY + 4))
        path.closeSubpath()
        return path
    }

    private func coin(_ c: GraphicsContext) {
        guard let coin = art.coin else { return }
        let frame = coinFrame
        let since = spoken - story.crackAt
        let arrived = Self.ease(time / 1.5)
        let gone = 1 - Self.ease((since - 1.6) / 2.2)
        guard gone > 0.01 else { return }
        let image = Image(uiImage: coin)
        let split = CGFloat(Self.ease((since - 0.45) / 1.6))
        let grey = Self.ease((since - 0.2) / 0.6)
        let lines = crack(in: frame)
        for left in [true, false] {
            var piece = c
            piece.opacity = arrived * gone
            if grey > 0 { piece.addFilter(.grayscale(grey)) }
            if grey > 0 { piece.addFilter(.brightness(-0.25 * grey)) }
            let sign: CGFloat = left ? -1 : 1
            let away = sign * split * frame.width * 0.22
            piece.translateBy(x: away + frame.midX, y: split * frame.height * 0.1 + frame.midY)
            piece.rotate(by: .degrees(Double(sign * split) * 14))
            piece.translateBy(x: -frame.midX, y: -frame.midY)
            piece.clip(to: half(of: frame, left: left, along: lines))
            piece.draw(image, in: frame)
        }
        crackLight(c, lines: lines, since: since)
        ash(c, from: frame, since: since)
    }

    /// The crack glows as it runs through the coin, then goes dark.
    private func crackLight(_ c: GraphicsContext, lines: [CGPoint], since: Double) {
        guard since > 0, since < 1.2 else { return }
        let run = min(1, since / 0.35)
        let count = max(2, Int(Double(lines.count) * run))
        var path = Path()
        path.addLines(Array(lines.prefix(count)))
        let fade = 1 - Self.ease((since - 0.5) / 0.7)
        c.stroke(path, with: .color(Color(hex: 0xFFE2A8).opacity(fade)), lineWidth: 2)
    }

    /// Ash rising from the broken coin.
    private func ash(_ c: GraphicsContext, from frame: CGRect, since: Double) {
        guard since > 0.4, since < 6 else { return }
        for index in 0..<26 {
            let life = CGFloat(since - 0.4) - Self.seeded(index, 7) * 1.2
            guard life > 0 else { continue }
            let x = frame.midX + (Self.seeded(index, 8) - 0.5) * frame.width * (0.6 + life * 0.5)
            let y = frame.midY - life * (30 + 50 * Self.seeded(index, 9))
            let fade = Double(max(0, 1 - life / 4))
            let speck = Path(ellipseIn: CGRect(x: x, y: y, width: 2.2, height: 2.2))
            c.fill(speck, with: .color(Color(white: 0.7).opacity(0.7 * fade)))
        }
    }

    // MARK: The rivals already beaten, drifting in the smoke (the stairs to the throne)

    private func beatenCoins(_ c: GraphicsContext) {
        guard story.weather == .torchesDie else { return }
        let shown = Self.ease((spoken - 15.6) / 1.5) * (1 - Self.ease((spoken - 24.5) / 2))
        guard shown > 0.01 else { return }
        for (index, coin) in art.coins.prefix(story.step + 1).enumerated() {
            let side = w * 0.13
            let x = w * (0.12 + 0.19 * CGFloat(index)) + CGFloat(sin(time * 0.4 + Double(index))) * 8
            let y = horizon - h * 0.2 - CGFloat(spoken - 15.6) * 4 + Self.seeded(index, 11) * h * 0.08
            var piece = c
            piece.opacity = shown * 0.55
            piece.addFilter(.grayscale(1))
            piece.draw(Image(uiImage: coin), in: CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side))
        }
    }

    // MARK: The throne: all six coins, lit one by one as she names them

    private func finaleCoins(_ c: GraphicsContext) {
        guard story.weather == .dawn else { return }
        let fading = 1 - Self.ease((spoken - 19.5) / 2.5)
        guard fading > 0.01 else { return }
        let frame = gateFrame()
        let hub = CGPoint(x: center, y: frame.minY + frame.height * 0.15)
        let radius = w * 0.36
        for (index, coin) in art.coins.enumerated() where index < story.beats.count {
            let lit = Self.ease((spoken - story.beats[index]) / 0.5)
            guard lit > 0.01 else { continue }
            let angle = Double.pi * (1.1 + 0.8 * Double(index) / 5)
            let spot = CGPoint(x: hub.x + radius * CGFloat(cos(angle)), y: hub.y + radius * 0.75 * CGFloat(sin(angle)))
            let pulse = 1 + 0.25 * CGFloat(max(0, 1 - (spoken - story.beats[index]) / 0.6))
            let side = w * 0.15 * pulse
            let halo = side * 1.2
            let glow = Path(ellipseIn: CGRect(x: spot.x - halo, y: spot.y - halo, width: halo * 2, height: halo * 2))
            c.fill(glow, with: .radialGradient(Gradient(colors: [light.opacity(0.5 * lit * fading), .clear]),
                                               center: spot, startRadius: 0, endRadius: halo))
            var piece = c
            piece.opacity = lit * fading
            piece.draw(Image(uiImage: coin), in: CGRect(x: spot.x - side / 2, y: spot.y - side / 2, width: side, height: side))
        }
    }

    // MARK: Weather

    private func weather(_ c: GraphicsContext) {
        switch story.weather {
        case .embers: embers(c, count: 46, colour: Color(hex: 0xFFA04A), rising: true)
        case .leaves: leaves(c)
        case .storm: rain(c, amount: 1)
        case .torchesLight: rain(c, amount: 1 - Self.ease((spoken - 6) / 5))
        case .torchesDie: embers(c, count: 60, colour: Color(white: 0.62), rising: false)
        case .dawn: embers(c, count: 40, colour: Color(hex: 0xFFD98A), rising: true)
        }
    }

    /// Embers from the Apprentice's stove, ash on the King's stairs, gold motes at the throne.
    private func embers(_ c: GraphicsContext, count: Int, colour: Color, rising: Bool) {
        for index in 0..<count {
            let speed = 0.03 + 0.05 * Self.seeded(index, 21)
            var along = (Self.seeded(index, 22) + CGFloat(time) * speed).truncatingRemainder(dividingBy: 1)
            if !rising { along = 1 - along }
            let y = h * (1.05 - along * 1.1)
            let sway = CGFloat(sin(time * (0.6 + Double(Self.seeded(index, 23))) + Double(index))) * 18
            let x = Self.seeded(index, 24) * w + sway
            let side = 1.4 + 2.4 * Self.seeded(index, 25)
            let twinkle = 0.45 + 0.55 * abs(sin(time * 2.2 + Double(index) * 1.7))
            let speck = Path(ellipseIn: CGRect(x: x, y: y, width: side, height: side))
            c.fill(speck, with: .color(colour.opacity(0.75 * twinkle)))
        }
    }

    private func leaves(_ c: GraphicsContext) {
        for index in 0..<28 {
            let speed = 0.04 + 0.05 * Self.seeded(index, 31)
            let along = (Self.seeded(index, 32) + CGFloat(time) * speed).truncatingRemainder(dividingBy: 1)
            let y = h * (along * 1.1 - 0.05)
            let sway = CGFloat(sin(time * 0.9 + Double(index) * 1.3)) * 30
            let x = Self.seeded(index, 33) * w + sway
            var leaf = c
            leaf.translateBy(x: x, y: y)
            leaf.rotate(by: .radians(time * (1 + Double(Self.seeded(index, 34)) * 2) + Double(index)))
            let side = 5 + 6 * Self.seeded(index, 35)
            let shape = Path(ellipseIn: CGRect(x: -side, y: -side * 0.4, width: side * 2, height: side * 0.8))
            let tone = index % 3 == 0 ? Color(hex: 0x5C3A1C) : Color(hex: 0x3B2A16)
            leaf.fill(shape, with: .color(tone.opacity(0.85)))
        }
    }

    private func rain(_ c: GraphicsContext, amount: Double) {
        guard amount > 0.01 else { return }
        var streaks = Path()
        for index in 0..<110 {
            let speed = 1.3 + 0.8 * Self.seeded(index, 41)
            let along = (Self.seeded(index, 42) + CGFloat(time) * speed).truncatingRemainder(dividingBy: 1)
            let y = h * (along * 1.2 - 0.1)
            let x = Self.seeded(index, 43) * (w + 80) - 40 - along * 60
            let length = 14 + 16 * Self.seeded(index, 44)
            streaks.move(to: CGPoint(x: x, y: y))
            streaks.addLine(to: CGPoint(x: x - length * 0.25, y: y + length))
        }
        c.stroke(streaks, with: .color(Color(white: 0.8).opacity(0.28 * amount)), lineWidth: 1)
    }

    // MARK: Lightning, and the King waking

    /// 0 to 1: how bright the sky flashes now.
    private var flashLevel: Double {
        switch story.weather {
        case .storm:
            return story.beats.map { flash(since: spoken - $0) }.max() ?? 0
        case .torchesLight:
            return flash(since: spoken - (story.beats.first ?? -10)) * 0.5
        case .torchesDie:
            return flash(since: spoken - story.nameAt)
        default:
            return 0
        }
    }

    /// A flash and its quick second flicker.
    private func flash(since: Double) -> Double {
        guard since >= 0, since < 1 else { return 0 }
        let first = exp(-since * 9)
        let second = since > 0.12 ? 0.6 * exp(-(since - 0.12) * 11) : 0
        return max(first, second)
    }

    private func flash(_ c: GraphicsContext, bolts: Bool) {
        let level = flashLevel
        guard level > 0.02 else { return }
        if bolts {
            guard story.weather == .storm || story.weather == .torchesLight else { return }
            bolt(c, level: level)
        } else {
            let tint = story.weather == .torchesDie ? Color(hex: 0xFF5A3C) : Color(hex: 0xD8E0FF)
            c.fill(Path(CGRect(origin: .zero, size: size)), with: .color(tint.opacity(0.35 * level)))
        }
    }

    /// The bolt of the flash now: a crooked line from the clouds down toward the gate.
    private func bolt(_ c: GraphicsContext, level: Double) {
        let which = story.beats.lastIndex { spoken >= $0 } ?? 0
        var x = w * (0.15 + 0.7 * Self.seeded(which, 51))
        var y: CGFloat = 0
        var path = Path()
        path.move(to: CGPoint(x: x, y: y))
        var step = 0
        while y < horizon - gateHeight * 0.5 {
            step += 1
            y += h * 0.045
            x += (Self.seeded(which * 31 + step, 52) - 0.5) * w * 0.09
            path.addLine(to: CGPoint(x: x, y: y))
        }
        c.stroke(path, with: .color(.white.opacity(level)), lineWidth: 2.2)
        c.stroke(path, with: .color(Color(hex: 0xB9C6FF).opacity(0.4 * level)), lineWidth: 7)
    }

    /// The ground shaking as the King wakes.
    private var shaking: CGSize {
        guard story.weather == .torchesDie else { return .zero }
        let since = spoken - story.nameAt
        guard since >= 0, since < 1.4 else { return .zero }
        let force = CGFloat(exp(-since * 3)) * 7
        return CGSize(width: CGFloat(sin(since * 61)) * force, height: CGFloat(cos(since * 47)) * force)
    }

    // MARK: The dark around the edges

    private func vignette(_ c: GraphicsContext) {
        let reach = max(w, h) * 0.75
        let spot = CGPoint(x: center, y: h * 0.48)
        let shade = Gradient(stops: [.init(color: .clear, location: 0.45), .init(color: .black.opacity(0.75), location: 1)])
        c.fill(Path(CGRect(origin: .zero, size: size)),
               with: .radialGradient(shade, center: spot, startRadius: 0, endRadius: reach))
    }
}
