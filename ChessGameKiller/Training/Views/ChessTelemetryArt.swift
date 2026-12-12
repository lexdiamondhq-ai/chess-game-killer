import Foundation
import SwiftUI

/// 6-axis horological Chess Constellation radar plotting the player's six `CoachReport` areas
/// inside a precision degree-ticked orbital dial with a golden knight crest at the core.
struct DNAConstellationRadar: View {
    let dna: ChessDNA

    /// Ordered axes clockwise starting at 12 o'clock.
    private static let axes: [(area: CoachReport.Area, label: String)] = [
        (.tactics, "TACTICS"),
        (.checkmates, "MATES"),
        (.endgames, "ENDGAMES"),
        (.safety, "SAFETY"),
        (.calculation, "VISION"),
        (.openings, "OPENINGS"),
    ]

    private func normalizedValue(for area: CoachReport.Area) -> Double {
        if let score = dna.report.scores.first(where: { $0.area == area }), let value = score.value {
            // Keep polygon readable even on extreme values.
            return min(max(value, 0.24), 0.96)
        }
        // Forming calibration silhouette before every area has enough moves.
        switch area {
        case .tactics: return 0.78
        case .checkmates: return 0.68
        case .endgames: return 0.56
        case .safety: return 0.70
        case .calculation: return 0.74
        case .openings: return 0.54
        }
    }

    /// How tall the chart stands: 192 on a card, more as the hero of the Chess DNA page.
    var height: CGFloat = 192

    /// 0 folded at the center, 1 fully drawn: the shape opens out axis by axis.
    @State private var bloom: CGFloat = Welcome.isUnderTest ? 1 : 0
    /// The leak's star breathing, 0 to 1 and back.
    @State private var pulse: CGFloat = 0
    /// The shape has finished opening, so the leak's breath may show at its star.
    @State private var settled: Bool = Welcome.isUnderTest
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let leakArea = dna.leak?.area
        let values = Self.axes.map { normalizedValue(for: $0.area) }
        let leakIndex: Int? = Self.axes.firstIndex { $0.area == leakArea }
        ZStack {
            RadarInk(values: values, leakIndex: leakIndex, bloom: bloom)
            if let leakIndex {
                leakBreath(index: leakIndex, value: values[leakIndex])
            }

            // Crisp axis labels arranged around the orbital ring, kept inside the card's edges
            // on a narrow phone.
            GeometryReader { geo in
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                let labelRadius: CGFloat = min(geo.size.width, geo.size.height) * 0.48
                let reach: CGFloat = max(40, geo.size.width / 2 - 32)
                ForEach(Array(Self.axes.enumerated()), id: \.offset) { idx, axis in
                    let angle: Double = (Double(idx) * 60.0 - 90.0) * .pi / 180.0
                    let side: CGFloat = labelRadius + (idx == 0 || idx == 3 ? 0 : 12)
                    let dx: CGFloat = min(reach, max(-reach, CGFloat(cos(angle)) * side))
                    let y: CGFloat = center.y + CGFloat(sin(angle)) * labelRadius
                    let isLeak: Bool = axis.area == leakArea
                    let shown: Double = min(1, max(0, Double(bloom) * 2.2 - Double(idx) * 0.16))
                    Text(axis.label)
                        .font(.system(size: 8.5, weight: .bold))
                        .tracking(1.3)
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(isLeak ? Color(hex: 0xF09A74) : Color(hex: 0xEBDABE).opacity(0.76))
                        .opacity(shown)
                        .position(x: center.x + dx, y: y)
                }
            }

            // Sculpted obsidian-gold center crest.
            ZStack {
                Circle()
                    .fill(Color(hex: 0x111010).opacity(0.92))
                    .frame(width: 34, height: 34)
                    .overlay {
                        Circle().strokeBorder(Color(hex: 0xF2D498).opacity(0.62), lineWidth: 1)
                    }
                    .shadow(color: Color(hex: 0xE8C27A).opacity(0.25), radius: 8)
                if let style = dna.style {
                    Image(systemName: style.symbol)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xF4D794))
                } else {
                    // The app's own knight, drawn as a shape: the font's chess knight came out
                    // soft, and as an emoji on some systems.
                    Glyph(name: Glyphs.train, size: 17, weight: .semibold)
                        .foregroundStyle(Color(hex: 0xF4D794))
                }
            }
            .scaleEffect(0.7 + 0.3 * min(1, max(0, bloom * 2)))
        }
        .frame(height: height)
        .onAppear(perform: open)
        .accessibilityHidden(true)
    }

    /// The leak's star breathing: a ring that leaves the star and fades, over and over. It is two
    /// plain circles moved by the system's own animation, not redrawn ink, so it costs nothing
    /// while it runs (a chart redrawn every frame kept the whole page busy).
    private func leakBreath(index: Int, value: Double) -> some View {
        GeometryReader { geo in
            let radius: Double = min(geo.size.width, geo.size.height) * 0.34 * value
            let angle: Double = (Double(index) * 60.0 - 90.0) * .pi / 180.0
            let x: CGFloat = geo.size.width / 2 + CGFloat(cos(angle) * radius)
            let y: CGFloat = geo.size.height / 2 + CGFloat(sin(angle) * radius)
            let star: Color = Color(hex: 0xE8865C)
            let beat: Double = Double(pulse)
            let haloScale: CGFloat = 1 + 0.7 * pulse
            let haloFade: Double = 1 - 0.5 * beat
            let ringScale: CGFloat = 1 + 0.9 * pulse
            let ringFade: Double = 0.5 - 0.45 * beat
            ZStack {
                Circle()
                    .fill(star.opacity(0.22))
                    .frame(width: 14, height: 14)
                    .scaleEffect(haloScale)
                    .opacity(haloFade)
                Circle()
                    .strokeBorder(star, lineWidth: 0.8)
                    .frame(width: 14, height: 14)
                    .scaleEffect(ringScale)
                    .opacity(ringFade)
            }
            .position(x: x, y: y)
            .opacity(settled ? 1 : 0)
        }
        .allowsHitTesting(false)
    }

    private func open() {
        guard !reduceMotion, !Welcome.isUnderTest else {
            bloom = 1
            return
        }
        if bloom < 1 {
            withAnimation(.spring(response: 1.1, dampingFraction: 0.78).delay(0.2)) { bloom = 1 }
        }
        guard dna.leak != nil, pulse == 0 else { return }
        withAnimation(.easeIn(duration: 0.3).delay(1.2)) { settled = true }
        withAnimation(.easeInOut(duration: 1.7).repeatForever(autoreverses: true).delay(1.3)) { pulse = 1 }
    }
}

/// The chart's drawn part: the dial's ticks, the web, the player's own shape and its stars. It is
/// its own animatable view so the shape can open out once, frame by frame, as the card arrives.
private struct RadarInk: View, Animatable {
    let values: [Double]
    let leakIndex: Int?
    var bloom: CGFloat

    var animatableData: CGFloat {
        get { bloom }
        set { bloom = newValue }
    }

    /// How far axis `index` has opened: each a beat behind the one before it, clockwise.
    private func opened(_ index: Int) -> Double {
        let lag: Double = Double(index) * 0.07
        let part: Double = (Double(bloom) - lag) / (1 - 0.35)
        return min(1, max(0, part))
    }

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius: Double = min(size.width, size.height) * 0.34
            let tickInnerMajor: Double = radius + 7
            let tickInnerMinor: Double = radius + 9.5
            let tickOuter: Double = radius + 13
            let dial: Double = min(1, Double(bloom) * 1.6)

            // 60 horological degree ticks around outer orbital ring, lit round the dial in turn.
            for step in 0..<60 {
                let angle: Double = (Double(step) * 6.0 - 90.0) * .pi / 180.0
                let major: Bool = step % 5 == 0
                let r1: Double = major ? tickInnerMajor : tickInnerMinor
                let lit: Double = min(1, max(0, dial * 60 - Double(step)))
                guard lit > 0 else { continue }
                var path = Path()
                path.move(to: CGPoint(x: center.x + cos(angle) * r1, y: center.y + sin(angle) * r1))
                path.addLine(to: CGPoint(x: center.x + cos(angle) * tickOuter, y: center.y + sin(angle) * tickOuter))
                context.stroke(path, with: .color(Color(hex: 0xEED094).opacity((major ? 0.44 : 0.16) * lit)),
                               lineWidth: major ? 1 : 0.6)
            }

            // 3 concentric hexagonal radar webs + 6 radial axis lines.
            for ring in [1.0, 0.67, 0.34] {
                var hex = Path()
                for idx in 0..<6 {
                    let pt = Self.vertex(center: center, radius: radius * ring, index: idx)
                    if idx == 0 { hex.move(to: pt) } else { hex.addLine(to: pt) }
                }
                hex.closeSubpath()
                context.stroke(hex, with: .color(Color(hex: 0xEBD2A2).opacity(0.16)), lineWidth: 0.8)
            }
            for idx in 0..<6 {
                var spoke = Path()
                spoke.move(to: center)
                spoke.addLine(to: Self.vertex(center: center, radius: radius, index: idx))
                context.stroke(spoke, with: .color(Color(hex: 0xEBD2A2).opacity(0.14)), lineWidth: 0.75)
            }

            // Translucent golden Chess DNA polygon, opening out from the crest.
            var points: [CGPoint] = []
            for idx in 0..<6 {
                points.append(Self.vertex(center: center, radius: radius * values[idx] * opened(idx), index: idx))
            }
            var poly = Path()
            for idx in 0..<6 {
                if idx == 0 { poly.move(to: points[idx]) } else { poly.addLine(to: points[idx]) }
            }
            poly.closeSubpath()
            context.fill(
                poly,
                with: .radialGradient(
                    Gradient(colors: [Color(hex: 0xF8DC99).opacity(0.42), Color(hex: 0xC89238).opacity(0.11)]),
                    center: center, startRadius: 4, endRadius: radius
                )
            )
            context.stroke(
                poly,
                with: .linearGradient(
                    Gradient(colors: [Color(hex: 0xFFF2CC), Color(hex: 0xE5BC6E), Color(hex: 0xB98534)]),
                    startPoint: CGPoint(x: center.x - radius, y: center.y - radius),
                    endPoint: CGPoint(x: center.x + radius, y: center.y + radius)
                ),
                style: StrokeStyle(lineWidth: 1.65, lineJoin: .round)
            )

            // Luminous vertex stars (warm carnelian on the primary leak axis, which breathes).
            for idx in 0..<6 {
                let pt = points[idx]
                let isLeak: Bool = idx == leakIndex
                let starColor: Color = isLeak ? Color(hex: 0xE8865C) : Color(hex: 0xFFF2CC)
                let lit: Double = min(1, max(0, opened(idx) * 1.4 - 0.4))
                let halo = CGRect(x: pt.x - 5.5, y: pt.y - 5.5, width: 11, height: 11)
                let core = CGRect(x: pt.x - 2.8, y: pt.y - 2.8, width: 5.6, height: 5.6)
                context.fill(Path(ellipseIn: halo), with: .color(starColor.opacity(0.28 * lit)))
                context.fill(Path(ellipseIn: core), with: .color(starColor.opacity(lit)))
            }
        }
    }

    private static func vertex(center: CGPoint, radius: Double, index: Int) -> CGPoint {
        let angle = (Double(index) * 60.0 - 90.0) * .pi / 180.0
        return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
    }
}

/// Crisp miniature 4x4 tactical chessboard preview with golden motif arrows, used on Chess DNA
/// diagnostic cards and active Lesson rows. In Noir, like every small board (Alex, 2026-12-10):
/// a corner of Noir's marble and the Floating Cut-outs.
struct TacticalMiniBoard: View {
    enum Motif {
        case fork, opening, backRank, safety, endgame, vision

        static func forArea(_ area: CoachReport.Area) -> Motif {
            switch area {
            case .tactics: return .fork
            case .openings: return .opening
            case .checkmates: return .backRank
            case .safety: return .safety
            case .endgames: return .endgame
            case .calculation: return .vision
            }
        }

        /// The picture for a lesson, from its skill in course.json, so each lesson row shows
        /// its own idea instead of the same back-rank board.
        static func forSkill(_ skill: String) -> Motif {
            switch skill {
            case "forks", "pins", "skewers", "discovered": return .fork
            case "back-rank": return .backRank
            case "opening": return .opening
            case "threats", "safety": return .safety
            case "queen-mate", "ladder-mate", "rook-mate": return .endgame
            default: return .vision
            }
        }
    }

    let motif: Motif
    var size: CGFloat = 48

    private static let gold = Color(hex: 0xF4C765)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        ZStack {
            Color(hex: 0x0D0D0E)
            Canvas { context, sz in
                let pad: CGFloat = 2
                let cell = (sz.width - pad * 2) / 4
                // The top left quarter of Noir's stone: a light square in the corner, as before.
                context.drawLayer { stone in
                    stone.clip(to: Path(CGRect(x: pad, y: pad, width: cell * 4, height: cell * 4)))
                    stone.draw(Image("noir-mini-squares"), in: CGRect(x: pad, y: pad, width: cell * 8, height: cell * 8))
                }
                drawMotif(in: &context, pad: pad, cell: cell)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay { shape.strokeBorder(LiveGameBoard.champagne.opacity(0.5), lineWidth: 0.65) }
        .shadow(color: Color.black.opacity(0.36), radius: 8, y: 4)
        .accessibilityHidden(true)
    }

    private func center(col: Int, row: Int, pad: CGFloat, cell: CGFloat) -> CGPoint {
        CGPoint(x: pad + (CGFloat(col) + 0.5) * cell, y: pad + (CGFloat(row) + 0.5) * cell)
    }

    private func highlight(col: Int, row: Int, color: Color, in ctx: inout GraphicsContext, pad: CGFloat, cell: CGFloat) {
        let rect = CGRect(x: pad + CGFloat(col) * cell, y: pad + CGFloat(row) * cell, width: cell, height: cell)
        ctx.fill(Path(rect), with: .color(color))
    }

    /// A Floating Cut-out with its soft shadow, named by its chess glyph (♜ is a rook).
    private func drawPiece(_ glyph: String, white: Bool, col: Int, row: Int, in ctx: inout GraphicsContext, pad: CGFloat, cell: CGFloat) {
        let kinds: [String: String] = ["\u{265A}": "K", "\u{265B}": "Q", "\u{265C}": "R",
                                       "\u{265D}": "B", "\u{265E}": "N", "\u{265F}": "P"]
        guard let kind = kinds[glyph] else { return }
        let piece = (white ? "w" : "b") + kind
        let pt = center(col: col, row: row, pad: pad, cell: cell)
        let span = cell * LiveGameBoard.span(piece)
        var shadow = ctx
        shadow.opacity = 0.42
        shadow.draw(Image("noir-mini-shadow-" + kind),
                    in: CGRect(x: pt.x - span / 2 + cell * 0.075, y: pt.y - span / 2 + cell * 0.1, width: span, height: span))
        ctx.draw(Image("noir-mini-" + piece), in: CGRect(x: pt.x - span / 2, y: pt.y - span / 2, width: span, height: span))
    }

    private func drawRay(from: CGPoint, to: CGPoint, dashed: Bool = false, in ctx: inout GraphicsContext) {
        var path = Path()
        path.move(to: from)
        path.addLine(to: to)
        let style = dashed
            ? StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2.5, 2])
            : StrokeStyle(lineWidth: 1.8, lineCap: .round)
        ctx.stroke(path, with: .color(Self.gold), style: style)
    }

    private func drawMotif(in ctx: inout GraphicsContext, pad: CGFloat, cell: CGFloat) {
        switch motif {
        case .fork:
            highlight(col: 1, row: 1, color: Self.gold.opacity(0.45), in: &ctx, pad: pad, cell: cell)
            let knight = center(col: 1, row: 1, pad: pad, cell: cell)
            drawRay(from: knight, to: center(col: 0, row: 0, pad: pad, cell: cell), in: &ctx)
            drawRay(from: knight, to: center(col: 3, row: 0, pad: pad, cell: cell), in: &ctx)
            drawPiece("\u{265C}", white: false, col: 0, row: 0, in: &ctx, pad: pad, cell: cell)
            drawPiece("\u{265A}", white: false, col: 3, row: 0, in: &ctx, pad: pad, cell: cell)
            drawPiece("\u{265E}", white: true, col: 1, row: 1, in: &ctx, pad: pad, cell: cell)
        case .backRank:
            highlight(col: 0, row: 0, color: Self.gold.opacity(0.45), in: &ctx, pad: pad, cell: cell)
            highlight(col: 2, row: 0, color: Color(hex: 0xE04B5A).opacity(0.36), in: &ctx, pad: pad, cell: cell)
            drawRay(from: center(col: 0, row: 3, pad: pad, cell: cell), to: center(col: 0, row: 0, pad: pad, cell: cell), in: &ctx)
            drawRay(from: center(col: 0, row: 0, pad: pad, cell: cell), to: center(col: 2, row: 0, pad: pad, cell: cell), dashed: true, in: &ctx)
            drawPiece("\u{265C}", white: true, col: 0, row: 0, in: &ctx, pad: pad, cell: cell)
            drawPiece("\u{265A}", white: false, col: 2, row: 0, in: &ctx, pad: pad, cell: cell)
            drawPiece("\u{265F}", white: false, col: 1, row: 1, in: &ctx, pad: pad, cell: cell)
            drawPiece("\u{265F}", white: false, col: 2, row: 1, in: &ctx, pad: pad, cell: cell)
            drawPiece("\u{265F}", white: false, col: 3, row: 1, in: &ctx, pad: pad, cell: cell)
        case .opening:
            highlight(col: 1, row: 1, color: Self.gold.opacity(0.38), in: &ctx, pad: pad, cell: cell)
            drawRay(from: center(col: 1, row: 3, pad: pad, cell: cell), to: center(col: 1, row: 1, pad: pad, cell: cell), in: &ctx)
            drawPiece("\u{265D}", white: true, col: 1, row: 1, in: &ctx, pad: pad, cell: cell)
            drawPiece("\u{265F}", white: true, col: 2, row: 2, in: &ctx, pad: pad, cell: cell)
            drawPiece("\u{265F}", white: false, col: 2, row: 1, in: &ctx, pad: pad, cell: cell)
        case .safety:
            highlight(col: 2, row: 2, color: Color(hex: 0xE04B5A).opacity(0.34), in: &ctx, pad: pad, cell: cell)
            drawRay(from: center(col: 0, row: 0, pad: pad, cell: cell), to: center(col: 2, row: 2, pad: pad, cell: cell), dashed: true, in: &ctx)
            drawPiece("\u{265D}", white: false, col: 0, row: 0, in: &ctx, pad: pad, cell: cell)
            drawPiece("\u{265B}", white: true, col: 2, row: 2, in: &ctx, pad: pad, cell: cell)
        case .endgame:
            highlight(col: 1, row: 0, color: Self.gold.opacity(0.42), in: &ctx, pad: pad, cell: cell)
            drawRay(from: center(col: 1, row: 2, pad: pad, cell: cell), to: center(col: 1, row: 0, pad: pad, cell: cell), in: &ctx)
            drawPiece("\u{265F}", white: true, col: 1, row: 1, in: &ctx, pad: pad, cell: cell)
            drawPiece("\u{265A}", white: true, col: 2, row: 2, in: &ctx, pad: pad, cell: cell)
            drawPiece("\u{265A}", white: false, col: 3, row: 0, in: &ctx, pad: pad, cell: cell)
        case .vision:
            highlight(col: 2, row: 1, color: Self.gold.opacity(0.42), in: &ctx, pad: pad, cell: cell)
            drawRay(from: center(col: 0, row: 3, pad: pad, cell: cell), to: center(col: 2, row: 1, pad: pad, cell: cell), in: &ctx)
            drawPiece("\u{265B}", white: true, col: 2, row: 1, in: &ctx, pad: pad, cell: cell)
            drawPiece("\u{265A}", white: false, col: 3, row: 0, in: &ctx, pad: pad, cell: cell)
        }
    }
}
