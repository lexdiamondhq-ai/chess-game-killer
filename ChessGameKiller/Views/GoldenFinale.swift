import ChessKit
import Foundation
import SwiftUI

/// The living board (Alex's pick A1, 2026-11-30): when the person checkmates a rival, the game
/// holds still for a few seconds before the summary. A trail of gold light slowly retraces the
/// winning move, a deep bell rings, thin gold cracks run out across the board from the
/// checkmate square as if it could not hold the moment, and "Checkmate" glows over it.
/// Every checkmate win against a rival counts (Alex: "all count as a big win").
struct GoldenFinale: Equatable {
    /// Where the winning piece came from and where it gave mate.
    let from: Square
    let to: Square
    /// The piece that gave mate, as it stands now (a promoted pawn is its new piece).
    let kind: Piece.Kind

    /// From the moment the mated king is down until the summary opens.
    static let length: TimeInterval = 3.4
    /// The board dims, then the gold trail runs from `from` to `to` in slow motion.
    static let trailStart: TimeInterval = 0.25
    static let trailLength: TimeInterval = 1.05
    /// The bell and the cracks, as the trail reaches the mate square.
    static let bellAt: TimeInterval = 1.3
    /// How long the cracks take to run out to their ends.
    static let crackLength: TimeInterval = 0.65
    /// "Checkmate" fades in.
    static let wordsAt: TimeInterval = 1.65

    /// The cracks running out from the mate square, precomputed once so Canvas doesn't regenerate them every frame.
    let cracks: [Crack]

    init(from: Square, to: Square, kind: Piece.Kind) {
        self.from = from
        self.to = to
        self.kind = kind
        let seed = UInt64(to.fileIndex * 8 + to.rankIndex) &+ UInt64(from.fileIndex * 64 + from.rankIndex * 512)
        self.cracks = Self.cracks(from: Self.middle(of: to), seed: seed)
    }

    /// The finale of `move`, the mate just played on `game`'s board.
    @MainActor init?(move: PlayedMove, game: GameModel) {
        guard move.uci.count >= 4 else { return nil }
        let from = Square(String(move.uci.prefix(2)))
        let to = Square(String(move.uci.dropFirst(2).prefix(2)))
        guard let piece = game.piece(at: to) else { return nil }
        self.init(from: from, to: to, kind: piece.kind)
    }

    /// The line under "Checkmate": "Rook to e8. The final blow."
    var line: String {
        "\(kind.word.capitalized) to \(to.notation). The final blow."
    }

    // MARK: The cracks

    /// A point on the board in squares: x runs a to h (0 to 8), y rank 1 to 8 (0 to 8).
    typealias BoardPoint = CGPoint

    /// The middle of a square, in squares.
    static func middle(of square: Square) -> BoardPoint {
        BoardPoint(x: CGFloat(square.fileIndex) + 0.5, y: CGFloat(square.rankIndex) + 0.5)
    }

    /// One crack: its points from the mate square outward, and how thick it is (1 for a main
    /// crack, thinner for a branch).
    struct Crack: Equatable {
        var points: [BoardPoint]
        var weight: CGFloat
        /// Where along the cracks' growth this one starts, 0 to 1: branches start late.
        var start: CGFloat
    }

    static func cracks(from origin: BoardPoint, seed: UInt64, count: Int = 11) -> [Crack] {
        var random = CrackRandom(seed: seed)
        var cracks: [Crack] = []
        for index in 0..<count {
            // Spread evenly around the square, each turned a little.
            var angle = Double(index) / Double(count) * 2 * .pi + random.next(in: -0.25...0.25)
            var point = origin
            var points = [point]
            let reach = random.next(in: 2.6...6.2)
            var travelled = 0.0
            while travelled < reach {
                let step = random.next(in: 0.3...0.55)
                angle += random.next(in: -0.38...0.38)
                let next = BoardPoint(x: point.x + CGFloat(cos(angle) * step), y: point.y + CGFloat(sin(angle) * step))
                guard (0...8).contains(next.x), (0...8).contains(next.y) else { break }
                point = next
                points.append(point)
                travelled += step
                // Now and then a short branch splits off.
                if random.next(in: 0...1) < 0.2 {
                    var branchAngle = angle + (random.next(in: 0...1) < 0.5 ? 0.85 : -0.85)
                    var branchPoint = point
                    var branch = [branchPoint]
                    for _ in 0..<3 {
                        branchAngle += random.next(in: -0.3...0.3)
                        let next = BoardPoint(x: branchPoint.x + CGFloat(cos(branchAngle) * 0.32),
                                              y: branchPoint.y + CGFloat(sin(branchAngle) * 0.32))
                        guard (0...8).contains(next.x), (0...8).contains(next.y) else { break }
                        branchPoint = next
                        branch.append(branchPoint)
                    }
                    if branch.count > 1 {
                        cracks.append(Crack(points: branch, weight: 0.5, start: CGFloat(min(travelled / reach, 0.9))))
                    }
                }
            }
            if points.count > 1 { cracks.append(Crack(points: points, weight: 1, start: 0)) }
        }
        return cracks
    }
}

/// A small steady random source (its own, beside the army's `SeededRandom`), so a mate's cracks are the same every time it is drawn.
private struct CrackRandom {
    private var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func next(in range: ClosedRange<Double>) -> Double {
        let unit = Double(next() >> 11) / Double(1 << 53)
        return range.lowerBound + unit * (range.upperBound - range.lowerBound)
    }
}

/// The finale drawn over a board, flat or 3D: `project` turns a point on the board, in squares
/// (`GoldenFinale.BoardPoint`), into a point on this layer, so the obsidian vignette, silk gold
/// move ribbon, square seal and acoustic bell ripples lie on the board's own surface however it
/// is seen. `unit` is about one square's size on screen.
struct GoldenFinaleLayer: View {
    let finale: GoldenFinale
    /// Seconds from the layer appearing until the finale starts: once the mated king is down.
    let delay: TimeInterval
    let unit: CGFloat
    let project: (GoldenFinale.BoardPoint) -> CGPoint
    /// The person tapped to skip it.
    var skip: () -> Void = {}
    /// Pictures and tests hold the finale still this many seconds in.
    var frozenAt: TimeInterval?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var appeared = Date.now
    @State private var skipped = false
    @State private var finished = false

    private static let gold = Color(hex: 0xE8C27A)
    private static let paleGold = Color(hex: 0xFFF3D4)
    private static let obsidian = Color(hex: 0x0B0C0F)

    var body: some View {
        TimelineView(.animation(paused: frozenAt != nil || skipped || finished || scenePhase != .active)) { context in
            let time = self.time(at: context.date)
            ZStack {
                Canvas { canvas, _ in draw(in: &canvas, at: time) }
                crest(at: time)
            }
            .contentShape(Rectangle())
            .allowsHitTesting(time >= 0 && time < GoldenFinale.length && !skipped && !finished)
            .onTapGesture { skipFinale() }
        }
        .onAppear {
            appeared = .now
            finished = false
        }
        .task(id: appeared) {
            guard frozenAt == nil else { return }
            let total = max(0, delay + GoldenFinale.length + 0.1)
            try? await Task.sleep(for: .seconds(total))
            guard !Task.isCancelled else { return }
            finished = true
        }
        .accessibilityElement()
        .accessibilityLabel("Checkmate. \(finale.line)")
        .accessibilityHint("Tap to skip")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { skipFinale() }
    }

    private func skipFinale() {
        skipped = true
        finished = true
        SoundPlayer.shared.stopAll(fade: 0.12)
        skip()
    }

    /// Seconds into the finale: below 0 before it starts. A skip, or Reduce Motion once the
    /// board has dimmed, jumps to its end.
    private func time(at date: Date) -> TimeInterval {
        if let frozenAt { return frozenAt }
        if skipped { return GoldenFinale.length }
        let time = date.timeIntervalSince(appeared) - delay
        if reduceMotion, time > 0.4 { return GoldenFinale.length }
        return time
    }

    private static func ease(_ x: Double) -> Double {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }

    private static func easeOut(_ x: Double) -> Double {
        let t = min(max(x, 0), 1)
        return 1 - pow(1 - t, 3)
    }

    private func squareQuad(_ square: Square) -> Path {
        let x = CGFloat(square.fileIndex)
        let y = CGFloat(square.rankIndex)
        let pts = [
            project(CGPoint(x: x, y: y)),
            project(CGPoint(x: x + 1, y: y)),
            project(CGPoint(x: x + 1, y: y + 1)),
            project(CGPoint(x: x, y: y + 1)),
        ]
        var path = Path()
        path.addLines(pts)
        path.closeSubpath()
        return path
    }

    /// Projects a circle lying flat on the board plane so acoustic bell ripples follow 3D perspective.
    private func boardRing(center: CGPoint, radiusSquares: CGFloat, segments: Int = 56) -> Path {
        var path = Path()
        for step in 0...segments {
            let angle = Double(step) / Double(segments) * 2 * .pi
            let pt = project(CGPoint(x: center.x + CGFloat(cos(angle)) * radiusSquares,
                                     y: center.y + CGFloat(sin(angle)) * radiusSquares))
            if step == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }

    private func draw(in canvas: inout GraphicsContext, at time: TimeInterval) {
        guard time >= 0 else { return }
        let corners = [CGPoint(x: 0, y: 0), CGPoint(x: 8, y: 0), CGPoint(x: 8, y: 8), CGPoint(x: 0, y: 8)].map(project)
        var board = Path()
        board.addLines(corners)
        board.closeSubpath()

        let fromBoard = GoldenFinale.middle(of: finale.from)
        let toBoard = GoldenFinale.middle(of: finale.to)
        let to = project(toBoard)

        // 1. Cinematic radial obsidian vignette focusing attention onto the checkmate square.
        let dim = Self.ease(time / 0.45)
        canvas.drawLayer { layer in
            layer.clip(to: board)
            layer.fill(
                board,
                with: .radialGradient(
                    Gradient(colors: [
                        Self.obsidian.opacity(0.14 * dim),
                        Self.obsidian.opacity(0.42 * dim),
                        Self.obsidian.opacity(0.62 * dim),
                    ]),
                    center: to,
                    startRadius: unit * 0.4,
                    endRadius: unit * 6.2
                )
            )
        }

        // 2. Luminous silk champagne-gold ribbon retracing the winning move.
        let run = (time - GoldenFinale.trailStart) / GoldenFinale.trailLength
        if run > 0 {
            let head = Self.ease(run)
            let tail = Self.ease(run - 0.42)
            let fade = run > 1 ? max(0, 1 - (run - 1) * 2.2) : 1
            func along(_ part: Double) -> CGPoint {
                project(CGPoint(x: fromBoard.x + (toBoard.x - fromBoard.x) * part,
                                y: fromBoard.y + (toBoard.y - fromBoard.y) * part))
            }
            if fade > 0 {
                var trail = Path()
                trail.move(to: along(tail))
                trail.addLine(to: along(head))
                var glow = canvas
                glow.addFilter(.blur(radius: unit * 0.16))
                glow.stroke(trail, with: .color(Self.gold.opacity(0.52 * fade)),
                            style: StrokeStyle(lineWidth: unit * 0.24, lineCap: .round))
                canvas.stroke(
                    trail,
                    with: .linearGradient(
                        Gradient(colors: [Self.paleGold.opacity(0), Self.gold.opacity(0.85 * fade), Self.paleGold.opacity(fade)]),
                        startPoint: along(tail),
                        endPoint: along(head)
                    ),
                    style: StrokeStyle(lineWidth: unit * 0.065, lineCap: .round)
                )
                let spot = along(head)
                canvas.fill(
                    Path(ellipseIn: CGRect(x: spot.x - unit * 0.30, y: spot.y - unit * 0.30,
                                           width: unit * 0.60, height: unit * 0.60)),
                    with: .radialGradient(
                        Gradient(colors: [Self.paleGold.opacity(0.92 * fade), Self.gold.opacity(0.25 * fade), Self.gold.opacity(0)]),
                        center: spot, startRadius: 0, endRadius: unit * 0.30
                    )
                )
            }
        }

        // 3. The Sovereign Seal: precision champagne square frame, perspective acoustic bell ripples,
        //    and quiet rising gold motes — zero harsh cracked-glass lines.
        let resonance = time - GoldenFinale.bellAt
        if resonance > 0 {
            let sealIn = Self.easeOut(resonance / 0.38)
            let mateSquare = squareQuad(finale.to)

            canvas.drawLayer { layer in
                layer.clip(to: board)

                // Soft volumetric champagne aura inside and around the winning square.
                let flash = resonance < 0.28 ? resonance / 0.28 : max(0.58, 1 - (resonance - 0.28) * 0.32)
                let haloRadius = unit * (1.15 + 0.35 * CGFloat(Self.easeOut(resonance / 0.7)))
                layer.fill(
                    Path(ellipseIn: CGRect(x: to.x - haloRadius, y: to.y - haloRadius,
                                           width: haloRadius * 2, height: haloRadius * 2)),
                    with: .radialGradient(
                        Gradient(colors: [
                            Self.paleGold.opacity(0.38 * flash),
                            Self.gold.opacity(0.14 * flash),
                            Self.gold.opacity(0),
                        ]),
                        center: to, startRadius: 0, endRadius: haloRadius
                    )
                )

                // Precision square seal glowing around the winning move's landing square.
                layer.fill(mateSquare, with: .color(Self.gold.opacity(0.16 * sealIn)))
                var squareGlow = layer
                squareGlow.addFilter(.blur(radius: unit * 0.08))
                squareGlow.stroke(mateSquare, with: .color(Self.gold.opacity(0.65 * sealIn)),
                                  style: StrokeStyle(lineWidth: max(2.2, unit * 0.06), lineJoin: .round))
                layer.stroke(mateSquare, with: .color(Self.paleGold.opacity(0.92 * sealIn)),
                             style: StrokeStyle(lineWidth: max(1.15, unit * 0.03), lineJoin: .round))

                // Three staggered concentric champagne-gold acoustic bell ripples in board perspective.
                let ripples: [(delay: Double, duration: Double, maxSquares: CGFloat, width: CGFloat, color: Color)] = [
                    (0.00, 1.35, 3.8, 1.5, Self.paleGold),
                    (0.18, 1.55, 5.2, 1.0, Self.gold),
                    (0.36, 1.75, 6.6, 0.7, Self.paleGold),
                ]
                for ripple in ripples {
                    let progress = (resonance - ripple.delay) / ripple.duration
                    guard progress > 0, progress < 1 else { continue }
                    let expanded = Self.easeOut(progress)
                    let alpha = pow(1 - progress, 1.55) * 0.72
                    let ring = boardRing(center: toBoard, radiusSquares: 0.48 + ripple.maxSquares * CGFloat(expanded))
                    layer.stroke(ring, with: .color(ripple.color.opacity(alpha)),
                                 style: StrokeStyle(lineWidth: ripple.width))
                }
            }

            // Whisper-fine golden light motes drifting gently upward from the checkmate square.
            for index in 0..<14 {
                let angle = Double(index) * 2.39996 + Double(finale.to.fileIndex) * 0.7
                let stagger = Double(index % 5) * 0.08
                let life = (resonance - stagger) / 1.85
                guard life > 0, life < 1 else { continue }
                let rise = Self.easeOut(life)
                let fade = sin(life * .pi) * 0.85
                let spread = unit * (0.35 + CGFloat(index % 4) * 0.32)
                let x = to.x + CGFloat(cos(angle)) * spread * (0.55 + 0.55 * CGFloat(rise))
                let y = to.y + CGFloat(sin(angle)) * spread * 0.35 - unit * (0.4 + 1.35 * CGFloat(rise))
                let r = max(1.0, unit * (index.isMultiple(of: 3) ? 0.042 : 0.026))
                let halo = CGRect(x: x - r * 2.4, y: y - r * 2.4, width: r * 4.8, height: r * 4.8)
                let core = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                canvas.fill(Path(ellipseIn: halo), with: .color(Self.gold.opacity(0.28 * fade)))
                canvas.fill(Path(ellipseIn: core), with: .color(Self.paleGold.opacity(fade)))
            }
        }
    }

    /// Floating Smoked Liquid Glass ceremonial checkmate crest aligned to the app's Dark Obsidian
    /// and Champagne Gold design language.
    private func crest(at time: TimeInterval) -> some View {
        let shown = Self.easeOut((time - GoldenFinale.wordsAt) / 0.50)
        let plaque = RoundedRectangle(cornerRadius: max(18, unit * 0.46), style: .continuous)
        let innerPlaque = RoundedRectangle(cornerRadius: max(14, unit * 0.36), style: .continuous)
        let horizontalPad = max(20, unit * 0.62)
        let verticalPad = max(14, unit * 0.42)

        return VStack(spacing: max(6, unit * 0.16)) {
            // Ceremonial crown ornament flanked by fading champagne hairlines.
            HStack(spacing: max(8, unit * 0.22)) {
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, Self.gold.opacity(0.7)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(26, unit * 0.9), height: 0.75)
                Image(systemName: "crown.fill")
                    .font(.system(size: max(11, unit * 0.28), weight: .semibold))
                    .foregroundStyle(LinearGradient(colors: [Self.paleGold, Self.gold], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Self.gold.opacity(0.55), radius: 6)
                Rectangle()
                    .fill(LinearGradient(colors: [Self.gold.opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(26, unit * 0.9), height: 0.75)
            }

            Text("Checkmate")
                .textCase(.uppercase)
                .font(.custom(CastleStyle.titleFont, size: max(18, unit * 0.54)))
                .tracking(max(3.5, unit * 0.11))
                .foregroundStyle(LinearGradient(colors: [Self.paleGold, Self.gold], startPoint: .top, endPoint: .bottom))
                .shadow(color: Self.gold.opacity(0.35), radius: 10)
                .lineLimit(1)
                .minimumScaleFactor(0.65)

            Text(finale.line)
                .font(.system(size: max(12, unit * 0.27), weight: .regular, design: .serif).italic())
                .foregroundStyle(Color(hex: 0xF0E7D8).opacity(0.84))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, horizontalPad)
        .padding(.vertical, verticalPad)
        .frame(maxWidth: max(220, unit * 6.8))
        .background {
            ZStack {
                plaque
                    .fill(LinearGradient(
                        colors: [Color(hex: 0x18191E).opacity(0.90), Color(hex: 0x0C0D11).opacity(0.93)],
                        startPoint: .top, endPoint: .bottom
                    ))
                // Soft overhead champagne illumination pooled inside the smoked glass plaque.
                plaque
                    .fill(RadialGradient(
                        colors: [Self.gold.opacity(0.18), .clear],
                        center: .top, startRadius: 2, endRadius: max(90, unit * 3.2)
                    ))
                // Whisper-thin inset gold filigree hairline.
                innerPlaque
                    .strokeBorder(Self.gold.opacity(0.24), lineWidth: 0.65)
                    .padding(5)
                // Top-lit optical Liquid Glass specular rim.
                plaque
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: Color.white.opacity(0.34), location: 0),
                                .init(color: Self.gold.opacity(0.32), location: 0.35),
                                .init(color: Color.white.opacity(0.08), location: 0.75),
                                .init(color: Self.gold.opacity(0.22), location: 1),
                            ],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
            }
            .shadow(color: Color.black.opacity(0.62), radius: 26, y: 12)
            .shadow(color: Self.gold.opacity(0.14), radius: 18)
        }
        .opacity(shown)
        .scaleEffect(0.92 + 0.08 * shown)
        .offset(y: (1 - shown) * 10)
        .position(project(CGPoint(x: 4, y: 4)))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
