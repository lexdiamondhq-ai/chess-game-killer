import ChessKit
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
/// (`GoldenFinale.BoardPoint`), into a point on this layer, so the light and the cracks lie on
/// the board's own surface however it is seen. `unit` is about one square's size on screen.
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

    private static let gold = Color(red: 0.96, green: 0.80, blue: 0.45)
    private static let paleGold = Color(red: 1.0, green: 0.93, blue: 0.75)

    var body: some View {
        TimelineView(.animation(paused: frozenAt != nil || skipped || finished || scenePhase != .active)) { context in
            let time = self.time(at: context.date)
            ZStack {
                Canvas { canvas, _ in draw(in: &canvas, at: time) }
                words(at: time)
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

    private func draw(in canvas: inout GraphicsContext, at time: TimeInterval) {
        guard time >= 0 else { return }
        // The board dims, so the light reads.
        let corners = [CGPoint(x: 0, y: 0), CGPoint(x: 8, y: 0), CGPoint(x: 8, y: 8), CGPoint(x: 0, y: 8)].map(project)
        var board = Path()
        board.addLines(corners)
        board.closeSubpath()
        canvas.fill(board, with: .color(.black.opacity(0.34 * Self.ease(time / 0.4))))

        let to = project(GoldenFinale.middle(of: finale.to))
        let fromBoard = GoldenFinale.middle(of: finale.from)
        let toBoard = GoldenFinale.middle(of: finale.to)

        // The trail: gold light retracing the winning move, slowly.
        let run = (time - GoldenFinale.trailStart) / GoldenFinale.trailLength
        if run > 0 {
            let head = Self.ease(run)
            let tail = Self.ease(run - 0.45)
            let fade = run > 1 ? max(0, 1 - (run - 1) * 2.5) : 1
            func along(_ part: Double) -> CGPoint {
                project(CGPoint(x: fromBoard.x + (toBoard.x - fromBoard.x) * part,
                                y: fromBoard.y + (toBoard.y - fromBoard.y) * part))
            }
            if fade > 0 {
                var trail = Path()
                trail.move(to: along(tail))
                trail.addLine(to: along(head))
                var glow = canvas
                glow.addFilter(.blur(radius: unit * 0.18))
                glow.stroke(trail, with: .color(Self.gold.opacity(0.55 * fade)),
                            style: StrokeStyle(lineWidth: unit * 0.32, lineCap: .round))
                canvas.stroke(trail, with: .linearGradient(Gradient(colors: [Self.paleGold.opacity(0), Self.paleGold.opacity(fade)]),
                                                           startPoint: along(tail), endPoint: along(head)),
                              style: StrokeStyle(lineWidth: unit * 0.09, lineCap: .round))
                let spot = along(head)
                canvas.fill(Path(ellipseIn: CGRect(x: spot.x - unit * 0.35, y: spot.y - unit * 0.35, width: unit * 0.7, height: unit * 0.7)),
                            with: .radialGradient(Gradient(colors: [Self.paleGold.opacity(0.9 * fade), Self.gold.opacity(0)]),
                                                  center: spot, startRadius: 0, endRadius: unit * 0.35))
            }
        }

        // The cracks, run out from the mate square as the bell rings.
        let crack = (time - GoldenFinale.bellAt) / GoldenFinale.crackLength
        if crack > 0 {
            let grown = CGFloat(Self.ease(crack))
            var glow = canvas
            glow.addFilter(.blur(radius: unit * 0.09))
            for item in finale.cracks {
                let share = max(0, min(1, (grown - item.start) / max(1 - item.start, 0.01)))
                guard share > 0 else { continue }
                let path = Self.path(item.points.map(project), share: share)
                let width = unit * 0.045 * item.weight
                glow.stroke(path, with: .color(Self.gold.opacity(0.55)), style: StrokeStyle(lineWidth: width * 5, lineCap: .round, lineJoin: .round))
                canvas.stroke(path, with: .color(Color(red: 0.16, green: 0.10, blue: 0.03).opacity(0.85)),
                              style: StrokeStyle(lineWidth: width * 2, lineCap: .round, lineJoin: .miter))
                canvas.stroke(path, with: .color(Self.paleGold), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .miter))
            }
            // Light pours out of the mate square: a flash with the bell, then a steady glow.
            let flash = crack < 0.35 ? crack / 0.35 : max(0.55, 1 - (crack - 0.35) * 0.5)
            let radius = unit * (0.9 + 0.5 * CGFloat(min(crack, 1)))
            canvas.fill(Path(ellipseIn: CGRect(x: to.x - radius, y: to.y - radius, width: radius * 2, height: radius * 2)),
                        with: .radialGradient(Gradient(colors: [Self.paleGold.opacity(0.75 * flash), Self.gold.opacity(0.25 * flash), Self.gold.opacity(0)]),
                                              center: to, startRadius: 0, endRadius: radius))
        }
    }

    /// The first `share` of a line through `points`, by length.
    private static func path(_ points: [CGPoint], share: CGFloat) -> Path {
        var lengths: [CGFloat] = []
        for (a, b) in zip(points, points.dropFirst()) { lengths.append(hypot(b.x - a.x, b.y - a.y)) }
        var left = lengths.reduce(0, +) * share
        var path = Path()
        path.move(to: points[0])
        for (index, length) in lengths.enumerated() {
            let a = points[index], b = points[index + 1]
            if length >= left {
                let part = length > 0 ? left / length : 0
                path.addLine(to: CGPoint(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part))
                break
            }
            path.addLine(to: b)
            left -= length
        }
        return path
    }

    private func words(at time: TimeInterval) -> some View {
        let shown = Self.ease((time - GoldenFinale.wordsAt) / 0.45)
        return VStack(spacing: unit * 0.12) {
            Text("Checkmate")
                .textCase(.uppercase)
                .font(.custom(CastleStyle.titleFont, size: unit * 0.62))
                .tracking(unit * 0.11)
                .foregroundStyle(Self.paleGold)
                .shadow(color: Self.gold.opacity(0.9), radius: unit * 0.3)
                .shadow(color: .black.opacity(0.7), radius: unit * 0.08, y: unit * 0.03)
            Text(finale.line)
                .font(.system(size: unit * 0.3, weight: .regular, design: .serif).italic())
                .foregroundStyle(.white.opacity(0.9))
                .shadow(color: .black.opacity(0.8), radius: unit * 0.1)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, unit * 0.3)
        .padding(.vertical, unit * 0.2)
        .background {
            // A soft dark pool behind the words keeps them readable over the pieces.
            Ellipse().fill(.black.opacity(0.45)).blur(radius: unit * 0.4)
        }
        .opacity(shown)
        .scaleEffect(0.96 + 0.04 * shown)
        .position(project(CGPoint(x: 4, y: 4)))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
