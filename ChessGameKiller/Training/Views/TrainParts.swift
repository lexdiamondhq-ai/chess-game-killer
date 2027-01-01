import ChessKit
import SwiftUI

// The building blocks of the Train screens: the doors on the hub, the rows on each
// door's own screen, and the screen around them. All drawn on the training glass.

/// The six ways into training from the hub.
enum TrainDoor: String, CaseIterable, Identifiable, Hashable {
    case puzzles, lessons, openings, endgames, calculation, games

    var id: String { rawValue }

    var title: String {
        switch self {
        case .puzzles: return "Puzzles"
        case .lessons: return "Lessons"
        case .openings: return "Openings"
        case .endgames: return "Endgames"
        case .calculation: return "Calculation"
        case .games: return "Chess DNA"
        }
    }

    /// A chess glyph where the app has one, otherwise an SF Symbol of the same weight.
    var symbol: String {
        switch self {
        case .puzzles: return Glyphs.puzzles
        case .lessons: return Glyphs.train
        case .openings: return "book.closed.fill"
        case .endgames: return "flag.checkered"
        case .calculation: return "brain.head.profile.fill"
        case .games: return Glyphs.games
        }
    }

    /// The door's own stone. Puzzles and Lessons wear the stones they wear on Home's tiles.
    var stone: HomeAuroraJewel.Stone {
        switch self {
        case .puzzles: return .amethyst
        case .lessons: return .jade
        case .openings: return .sapphire
        case .endgames: return .ruby
        case .calculation: return .violet
        case .games: return .amber
        }
    }

    /// Editorial corridor eyebrow label shown above each full-width diorama section.
    var corridorNumber: String {
        switch self {
        case .puzzles: return "01 · TACTICS"
        case .lessons: return "02 · MASTERY"
        case .openings: return "03 · REPERTOIRE"
        case .endgames: return "04 · PRECISION"
        case .calculation: return "05 · VISION"
        case .games: return "06 · SIGNATURE"
        }
    }

    /// Edge-feathered 3D diorama artwork displayed along the right side of the Living Corridor.
    var corridorImageName: String {
        switch self {
        case .puzzles: return "LearnCorridorPuzzles"
        case .lessons: return "LearnCorridorLessons"
        case .openings: return "LearnCorridorOpenings"
        case .endgames: return "LearnCorridorEndgames"
        case .calculation: return "LearnCorridorCalculation"
        case .games: return "LearnCorridorChessDNA"
        }
    }

    /// Hammered-gold lateral vine tendril that unfurls rightward from the left spine into this row.
    var tendrilImageName: String {
        switch self {
        case .puzzles, .openings, .endgames: return "LearnVineTendril1"
        case .lessons, .calculation, .games: return "LearnVineTendril2"
        }
    }

    /// Zero-based position down the corridor for staggered Vine Unfurl timing.
    var corridorIndex: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }
}

/// A square of color behind an icon, in the accent: lit from above, with a fine rim, so it
/// reads as a small enamel plate and not a flat patch.
struct TrainIcon: View {
    let symbol: String
    let theme: BoardTheme
    var size: CGFloat = 44
    var tint: Color?

    var body: some View {
        let color = tint ?? theme.trainingAccent
        let tile = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
        Glyph(name: symbol, size: size * (Glyph.isGlyph(symbol) ? 0.62 : 0.56), weight: .semibold)
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background {
                tile.fill(LinearGradient(colors: [color.opacity(0.24), color.opacity(0.1)],
                                         startPoint: .top, endPoint: .bottom))
            }
            .overlay {
                tile.strokeBorder(LinearGradient(colors: [color.opacity(0.5), color.opacity(0.2)],
                                                 startPoint: .top, endPoint: .bottom),
                                  lineWidth: 0.75)
            }
            .accessibilityHidden(true)
    }
}

/// A small count, like "3" reviews due.
struct TrainBadge: View {
    let count: Int
    let theme: BoardTheme

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(.app(.caption, weight: .bold).monospacedDigit())
            .foregroundStyle(theme.screenTone != nil ? Polish.onMetal : Color.black)
            .padding(.horizontal, 7)
            .frame(minWidth: 22, minHeight: 22)
            .background { MainPillFill(gilded: theme.screenTone != nil, plain: theme.trainingAccent) }
            .accessibilityHidden(true)
    }
}

/// Timing and organic motion math for Learn's Living Corridor vine tendrils.
/// Driven directly by `TimelineView` so the sliding width mask, leading spark, and
/// settled living shimmer advance smoothly every frame on iOS 17+.
enum VineUnfurlMotion {
    static let duration: Double = 1.65
    static let shimmerCycle: Double = 5.2
    static let shimmerSweep: Double = 1.6

    /// Top rows wait briefly for the Learn transition to settle, then stagger rightward;
    /// lower scrolled rows start gently the first moment they enter the viewport.
    static func startDelay(for index: Int) -> Double {
        index < 3 ? 0.35 + Double(index) * 0.40 : 0.15
    }

    /// Smooth `easeInOutCubic` reveal fraction `0...1`.
    static func progress(elapsed: Double, delay: Double) -> CGFloat {
        guard elapsed > delay else { return 0 }
        let raw = min(1.0, (elapsed - delay) / duration)
        if raw < 0.5 {
            return CGFloat(4.0 * raw * raw * raw)
        }
        return CGFloat(1.0 - pow(-2.0 * raw + 2.0, 3.0) / 2.0)
    }

    /// Whisper-gentle breathing sway once a tendril settles into its 3D scene.
    static func swayDegrees(elapsed: Double, settled: Bool, index: Int) -> Double {
        guard settled else { return 0 }
        return 0.65 * sin(elapsed * 1.15 + Double(index) * 1.3)
    }

    /// Periodic slow champagne light sweep along a settled tendril (`-0.25...1.25`).
    static func shimmerPosition(elapsed: Double, index: Int) -> CGFloat {
        let phase = (elapsed + Double(index) * 1.1).truncatingRemainder(dividingBy: shimmerCycle)
        guard phase < shimmerSweep else { return -0.4 }
        let t = phase / shimmerSweep
        return CGFloat(-0.25 + 1.50 * t)
    }
}

private struct CorridorRowMinYKey: PreferenceKey {
    static var defaultValue: CGFloat = .greatestFiniteMagnitude
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = min(value, nextValue())
    }
}

/// One door in the Living Chessboard Corridor: zero card boxes. A borderless full-width
/// obsidian stage pairing editorial serif typography on the left with edge-feathered 3D
/// diorama art on the right, connected by a hammered-gold tendril that smoothly unfurls
/// rightward from the main left vine spine on open (and gently shimmers/sways once settled).
struct DoorTile: View {
    let door: TrainDoor
    let status: String
    var badge = 0
    let theme: BoardTheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var unfurlStart: Date?

    var body: some View {
        let accent: Color = theme.glows ? theme.trainingAccent : Color(hex: 0xE8C27A)
        let lines: Int = typeSize.isAccessibilitySize ? 2 : 1
        let delay = VineUnfurlMotion.startDelay(for: door.corridorIndex)

        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { context in
            let elapsed: Double = unfurlStart.map { max(0, context.date.timeIntervalSince($0)) } ?? 0
            let reveal: CGFloat = reduceMotion ? 1.0 : VineUnfurlMotion.progress(elapsed: elapsed, delay: delay)
            let settled = reveal >= 0.99
            let sway = reduceMotion ? 0.0 : VineUnfurlMotion.swayDegrees(elapsed: elapsed, settled: settled, index: door.corridorIndex)
            let shimmer = reduceMotion ? CGFloat(-0.4) : VineUnfurlMotion.shimmerPosition(elapsed: elapsed, index: door.corridorIndex)

            ZStack(alignment: .leading) {
                // Right-side 3D diorama art melting smoothly into #0D0E11 obsidian.
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Image(door.corridorImageName)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(maxWidth: 215, maxHeight: 138, alignment: .trailing)
                        .overlay {
                            // Subtle warm wake-up glow as the golden tendril reaches this scene.
                            let wake = Double(max(0, (reveal - 0.70) / 0.30))
                            RadialGradient(
                                colors: [accent.opacity(0.22 * wake), .clear],
                                center: UnitPoint(x: 0.42, y: 0.56),
                                startRadius: 2,
                                endRadius: 96
                            )
                            .blendMode(.plusLighter)
                            .allowsHitTesting(false)
                        }
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 138, maxHeight: 146, alignment: .trailing)

                // Left editorial typography column (clearly spaced beside the hammered-gold vine spine).
                VStack(alignment: .leading, spacing: 4) {
                    Text(door.corridorNumber)
                        .font(.app(.caption2, weight: .semibold))
                        .tracking(1.6)
                        .foregroundStyle(accent.opacity(0.92))
                        .lineLimit(1)

                    Text(door.title)
                        .font(.display(size: 25, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xF5F0E6))
                        .lineLimit(lines)
                        .minimumScaleFactor(0.78)

                    HStack(spacing: 6) {
                        Text(status)
                            .font(.app(.caption))
                            .foregroundStyle(Color(hex: 0xBDB6AA))
                            .lineLimit(2)
                            .minimumScaleFactor(0.84)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(accent.opacity(0.75))
                            .accessibilityHidden(true)
                    }

                    if badge > 0 {
                        Text(door == .games ? (badge == 1 ? "1 to fix" : "\(badge) to fix") : "\(badge) due")
                            .font(.app(.caption2, weight: .bold).monospacedDigit())
                            .foregroundStyle(Polish.onMetal)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background {
                                Capsule()
                                    .fill(LinearGradient(
                                        colors: [Color(hex: 0xF6DFA2), Color(hex: 0xC99F52)],
                                        startPoint: .top, endPoint: .bottom
                                    ))
                            }
                            .padding(.top, 2)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.leading, 48)
                .padding(.trailing, 152)
                .padding(.top, 14)
                .padding(.bottom, 30)
                .frame(maxWidth: .infinity, minHeight: 144, alignment: .leading)
            }
            .overlay {
                // One gold vine grows from the left spine all the way to the right edge and is the row's divider.
                CorridorVine(reveal: reveal, shimmer: settled ? shimmer : -0.4, sway: sway,
                             index: door.corridorIndex, accent: accent, glowing: !reduceMotion)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 144, alignment: .leading)
        .background {
            // iOS 17-safe viewport visibility check so scrolled rows (04–06) unfurl on entry.
            GeometryReader { geo in
                Color.clear
                    .preference(key: CorridorRowMinYKey.self, value: geo.frame(in: .global).minY)
            }
        }
        .onPreferenceChange(CorridorRowMinYKey.self) { minY in
            guard unfurlStart == nil, door.corridorIndex >= 3 else { return }
            let screenH = UIScreen.main.bounds.height
            if minY < screenH - 12 {
                unfurlStart = Date()
            }
        }
        .contentShape(Rectangle())
        .onAppear {
            if door.corridorIndex < 3, unfurlStart == nil {
                unfurlStart = Date()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(door.title). \(status)\(badge > 0 ? ". \(badge) due" : "")")
        .accessibilityAddTraits(.isButton)
    }
}

/// A row on a door's screen: what it is, one line on why it helps, and where the player stands.
struct TrainRow: View {
    let symbol: String
    let title: String
    let detail: String
    var value: String?
    var badge = 0
    var tint: Color?
    let theme: BoardTheme

    var body: some View {
        HStack(spacing: 14) {
            TrainIcon(symbol: symbol, theme: theme, size: 44, tint: tint)
            VStack(alignment: .leading, spacing: 3) {
                heading
                Text(detail)
                    .font(.app(.subheadline))
                    .foregroundStyle(.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if badge > 0 {
                TrainBadge(count: badge, theme: theme)
            }
            Image(systemName: "chevron.right")
                .font(.app(.caption, weight: .bold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(16)
        .trainingCard(theme)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// The row's name, with where the player stands at the far end of its line. That note had a
    /// column of its own, which squeezed the words under the name into four and six short lines.
    @ViewBuilder
    private var heading: some View {
        if let value {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    name.lineLimit(1)
                    Spacer(minLength: 0)
                    standing(value)
                }
                // Too wide for one line, in large type: the note goes under the name.
                VStack(alignment: .leading, spacing: 3) {
                    name
                    standing(value)
                }
            }
        } else {
            name
        }
    }

    private var name: some View {
        Text(title)
            .font(.display(.headline, weight: .semibold))
            .foregroundStyle(.primary)
    }

    private func standing(_ value: String) -> some View {
        Text(value)
            .font(.app(.subheadline, weight: .semibold).monospacedDigit())
            .foregroundStyle(.quiet)
            .lineLimit(1)
            .fixedSize()
    }
}

/// A heading above a group of rows: carved gold capitals and a fine rule (`SectionLabel`).
struct TrainSectionTitle: View {
    let text: String
    /// A quiet note at the far end ("won, drawn, lost").
    var note: String? = nil

    var body: some View {
        SectionLabel(text: text, note: note)
            .padding(.horizontal, 4)
            .padding(.top, 12)
            .padding(.bottom, 1)
    }
}

/// A door's own screen: a large title over the board's backdrop, one short line on
/// what's here, then the rows.
struct TrainScreen<Content: View>: View {
    let theme: BoardTheme
    let title: String
    var intro: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let intro {
                    Text(intro)
                        .font(.app(.subheadline))
                        .foregroundStyle(Color.quietInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 4)
                }
                content()
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 32)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { TrainingBackdrop(theme: theme) }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
    }
}

/// The streak, as a flame and a number.
struct StreakPill: View {
    let streak: Int
    let theme: BoardTheme

    var body: some View {
        let color = theme.streakFlame
        HStack(spacing: 5) {
            Image(systemName: "flame.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(streak > 0 ? color : Color.secondary.opacity(0.6))
                .symbolEffect(.bounce, value: streak)
            Text("\(streak)")
                .font(.app(.headline).monospacedDigit())
            Text(streak == 1 ? "day" : "days")
                .font(.app(.footnote))
                .foregroundStyle(.quiet)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .glassPane(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Training streak: \(streak) \(streak == 1 ? "day" : "days")")
    }
}

/// Learn's row divider: one hammered-gold vine drawn in code that grows from the left spine
/// across the whole row, with three leaves and a curl at the right edge (Alex picked A, 2027-01-01:
/// the vine goes "all the way from the left to the right", no straight line after it).
struct CorridorVine: View {
    var reveal: CGFloat
    var shimmer: CGFloat
    var sway: Double
    var index: Int
    var accent: Color
    var glowing: Bool

    /// Where the leaves sit along the stem, as fractions of its length.
    static let leafStops: [CGFloat] = [0.22, 0.47, 0.72]
    static let samples = 72

    /// The stem's points, left to right: it rises out of the spine, waves once, and lifts a touch at the end.
    static func stem(in size: CGSize, index: Int) -> [CGPoint] {
        let x0: CGFloat = 22
        let x1 = max(x0 + 40, size.width - 18)
        let base = size.height - 11
        let phase = index.isMultiple(of: 2) ? 0.0 : Double.pi
        return (0...samples).map { i in
            let t = Double(i) / Double(samples)
            let wave = 3.0 * sin(t * 2 * .pi * 1.15 + phase)
            let lift = -9.0 * pow(1 - t, 4)
            let settle = -3.0 * pow(t, 3)
            return CGPoint(x: x0 + (x1 - x0) * CGFloat(t), y: base + CGFloat(wave + lift + settle))
        }
    }

    /// The point and direction (radians) at a fraction of the stem.
    static func point(_ points: [CGPoint], at f: CGFloat) -> (CGPoint, Double) {
        let s = CGFloat(points.count - 1) * min(max(f, 0), 1)
        let i = min(Int(s), points.count - 2)
        let a = points[i], b = points[i + 1], u = s - CGFloat(i)
        let p = CGPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u)
        return (p, atan2(Double(b.y - a.y), Double(b.x - a.x)))
    }

    /// The stem from its start up to a fraction.
    static func stemPath(_ points: [CGPoint], to f: CGFloat) -> Path {
        var path = Path()
        guard f > 0, let first = points.first else { return path }
        path.move(to: first)
        let end = CGFloat(points.count - 1) * min(f, 1)
        var i = 1
        while CGFloat(i) <= end {
            path.addLine(to: points[i])
            i += 1
        }
        path.addLine(to: point(points, at: f).0)
        return path
    }

    /// A pointed leaf lying along +x from the origin.
    static func leafPath(length l: CGFloat) -> Path {
        var p = Path()
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: l, y: 0), control1: CGPoint(x: l * 0.23, y: -l * 0.33), control2: CGPoint(x: l * 0.68, y: -l * 0.36))
        p.addCurve(to: .zero, control1: CGPoint(x: l * 0.68, y: l * 0.36), control2: CGPoint(x: l * 0.23, y: l * 0.33))
        return p
    }

    private static let goldLight = Color(hex: 0xF0D28E)
    private static let goldMid = Color(hex: 0xC99F52)
    private static let goldDeep = Color(hex: 0xB88C44)

    private static func ease(_ x: CGFloat) -> CGFloat {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }

    var body: some View {
        Canvas { gc, size in
            let points = Self.stem(in: size, index: index)
            let stem = Self.stemPath(points, to: reveal)
            let left = CGPoint(x: points.first?.x ?? 0, y: 0)
            let right = CGPoint(x: points.last?.x ?? size.width, y: 0)
            let gold = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [Self.goldMid, Self.goldLight, Self.goldDeep]), startPoint: left, endPoint: right)
            let round = StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round)

            // Stem: soft shadow, gold body, a fine highlight on top.
            gc.stroke(stem.offsetBy(dx: 0, dy: 1.1), with: .color(.black.opacity(0.5)), style: round.with(width: 3.8))
            gc.stroke(stem, with: gold, style: round)
            gc.stroke(stem.offsetBy(dx: 0, dy: -0.55), with: .color(Color(hex: 0xFFF3CA).opacity(0.45)), style: round.with(width: 0.6))

            // Leaves open one by one as the stem passes them, alternating up and down.
            for (n, stop) in Self.leafStops.enumerated() {
                let grow = Self.ease((reveal - stop) / 0.12)
                guard grow > 0 else { continue }
                let (p, angle) = Self.point(points, at: stop)
                let up = n.isMultiple(of: 2)
                let side: Double = up ? -1 : 1
                let stalkAngle = angle + side * 0.95
                let stalkEnd = CGPoint(x: p.x + CGFloat(cos(stalkAngle)) * 4.5 * grow,
                                       y: p.y + CGFloat(sin(stalkAngle)) * 4.5 * grow)
                var stalk = Path()
                stalk.move(to: p)
                stalk.addQuadCurve(to: stalkEnd, control: CGPoint(x: p.x + 3 * grow, y: p.y))
                gc.stroke(stalk, with: gold, style: round.with(width: 1.0))
                let flutter: Double = sway * Double.pi / 60 * side
                let leafLength: CGFloat = (up ? 13 : 11) * grow
                drawLeaf(in: gc, at: stalkEnd, angle: angle + side * 0.66 + flutter, length: leafLength)
            }

            // A curl and a leaf where the vine ends, at the right edge.
            let endGrow = Self.ease((reveal - 0.9) / 0.1)
            if endGrow > 0, let tip = points.last {
                var curl = Path()
                curl.move(to: tip)
                curl.addCurve(to: CGPoint(x: tip.x + 6, y: tip.y - 13), control1: CGPoint(x: tip.x + 7, y: tip.y - 2), control2: CGPoint(x: tip.x + 11, y: tip.y - 9))
                curl.addCurve(to: CGPoint(x: tip.x + 1, y: tip.y - 7), control1: CGPoint(x: tip.x + 2, y: tip.y - 16), control2: CGPoint(x: tip.x - 3, y: tip.y - 10))
                curl.addCurve(to: CGPoint(x: tip.x + 5, y: tip.y - 8), control1: CGPoint(x: tip.x + 3, y: tip.y - 5), control2: CGPoint(x: tip.x + 5, y: tip.y - 6))
                gc.stroke(curl.trimmedPath(from: 0, to: endGrow), with: gold, style: round.with(width: 1.4))
                drawLeaf(in: gc, at: CGPoint(x: tip.x - 3, y: tip.y - 1), angle: -2.05 + sway * Double.pi / 60, length: 12 * endGrow)
            }

            // A slow champagne light that travels along the grown vine now and then.
            if shimmer > -0.25, let first = points.first, let last = points.last {
                let x = first.x + (last.x - first.x) * shimmer
                let sheen = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [.clear, Color(hex: 0xFFF3CA).opacity(0.85), .clear]),
                    startPoint: CGPoint(x: x - 26, y: 0), endPoint: CGPoint(x: x + 26, y: 0))
                var glow = gc
                glow.blendMode = .plusLighter
                glow.stroke(stem, with: sheen, style: round.with(width: 2.4))
            }

            // A warm spark at the growing tip.
            if glowing, reveal > 0.02, reveal < 0.985 {
                let tip = Self.point(points, at: reveal).0
                var spark = gc
                spark.blendMode = .plusLighter
                spark.fill(Path(ellipseIn: CGRect(x: tip.x - 12, y: tip.y - 12, width: 24, height: 24)),
                           with: .radialGradient(Gradient(colors: [Color(hex: 0xFFF8DC), accent.opacity(0.7), .clear]),
                                                 center: tip, startRadius: 1, endRadius: 12))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func drawLeaf(in gc: GraphicsContext, at base: CGPoint, angle: Double, length: CGFloat) {
        guard length > 0.5 else { return }
        var leaf = gc
        leaf.translateBy(x: base.x, y: base.y)
        leaf.rotate(by: .radians(angle))
        let shape = Self.leafPath(length: length)
        leaf.fill(shape, with: .linearGradient(Gradient(colors: [Color(hex: 0xF6DFA2), Color(hex: 0xA8803C)]),
                                               startPoint: CGPoint(x: 0, y: -length * 0.36),
                                               endPoint: CGPoint(x: 0, y: length * 0.36)))
        leaf.stroke(shape, with: .color(Color(hex: 0x7A5A26)), lineWidth: 0.5)
        var vein = Path()
        vein.move(to: CGPoint(x: length * 0.05, y: 0))
        vein.addLine(to: CGPoint(x: length * 0.85, y: 0))
        leaf.stroke(vein, with: .color(Color(hex: 0x8A6A30)), lineWidth: 0.6)
    }
}

private extension StrokeStyle {
    func with(width: CGFloat) -> StrokeStyle {
        var copy = self
        copy.lineWidth = width
        return copy
    }
}
