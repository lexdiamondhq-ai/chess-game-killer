import ChessKit
import Foundation
import SwiftUI

/// The fallen king by torchlight (Alex's pick, 2026-12-06): every checkmate, for every player,
/// won or lost. As the mated king goes over, the board sinks into the dark and the view slowly
/// closes in on him; one warm, flickering torch glow is left on the king, a war horn sounds as he
/// lands, a few embers drift up and "Checkmate" appears as if carved in stone. Three seconds in
/// all, a tap skips it, then the summary opens. It took the place of the gold cracks finale that
/// played only for a mate given to a rival.
struct TorchFinale: Equatable {
    /// Where the mated king stands (and lies).
    let king: Square
    /// The mated king is the player's own (defeat) rather than an opponent's (victory).
    let yours: Bool
    /// The line under "Checkmate".
    let line: String

    /// From the king starting to go over until the summary opens.
    static let length: TimeInterval = 3.0
    /// The finale starts this long before the king is down, so the dark and the zoom come in
    /// as he falls.
    static let lead: TimeInterval = 0.6
    /// How long the dark takes to come in.
    static let darkTime: TimeInterval = 0.7
    /// "Checkmate" fades in.
    static let wordsAt: TimeInterval = 0.95
    /// How close the flat board comes in on the king; the 3D board's camera leans in by itself.
    static let zoom: CGFloat = 1.32
    /// How long the flat board's zoom takes.
    static let zoomTime: TimeInterval = 2.2

    /// `yours`: the king that fell is the person's own (not in a game where one phone plays both sides).
    init(king: Square, yours: Bool) {
        self.king = king
        self.yours = yours
        self.line = yours ? "Your king has fallen." : "The king has fallen."
    }
}

/// The finale drawn over a board, flat or 3D: `project` turns a point on the board, in squares
/// (`TorchFinale.BoardPoint`: x runs a to h from 0 to 8, y rank 1 to 8 from 0 to 8), into a point
/// on this layer, so the torch lands on the king however the board is seen. `unit` is about one
/// square's size on screen.
struct TorchFinaleLayer: View {
    typealias BoardPoint = CGPoint

    let finale: TorchFinale
    /// Seconds from the layer appearing until the finale starts: as the mated king goes over.
    let delay: TimeInterval
    let unit: CGFloat
    let project: (BoardPoint) -> CGPoint
    /// Optional time-varying projection so the 3D spotlight tracks the leaning camera smoothly.
    var projectAt: ((BoardPoint, Double) -> CGPoint)? = nil
    /// The person tapped to skip it.
    var skip: () -> Void = {}
    /// Pictures and tests hold the finale still this many seconds in.
    var frozenAt: TimeInterval?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var appeared = Date.now
    @State private var skipped = false
    @State private var finished = false

    private static let night = Color(hex: 0x050302)
    private static let victoryTorch = Color(hex: 0xF5D076)
    private static let victoryEmber = Color(hex: 0xF6DF9F)
    private static let victoryEmberGlow = Color(hex: 0xD4AF37)
    private static let defeatTorch = Color(hex: 0xFF7B3B)
    private static let defeatEmber = Color(hex: 0xFFB067)
    private static let defeatEmberGlow = Color(hex: 0xD93829)
    private static let victoryStone = Color(hex: 0xF0DFB8)
    private static let defeatStone = Color(hex: 0xE9D3A4)

    private var ember: Color { finale.yours ? Self.defeatEmber : Self.victoryEmber }
    private var emberGlow: Color { finale.yours ? Self.defeatEmberGlow : Self.victoryEmberGlow }
    private var torch: Color { finale.yours ? Self.defeatTorch : Self.victoryTorch }
    private var stone: Color { finale.yours ? Self.defeatStone : Self.victoryStone }

    var body: some View {
        TimelineView(.animation(paused: frozenAt != nil || skipped || finished || scenePhase != .active)) { context in
            let time = self.time(at: context.date)
            GeometryReader { geo in
                ZStack {
                    Canvas { canvas, size in draw(in: &canvas, size: size, at: time) }
                    words(at: time, in: geo.size)
                }
            }
            .contentShape(Rectangle())
            .allowsHitTesting(time >= 0 && time < TorchFinale.length && !skipped && !finished)
            .onTapGesture { skipFinale() }
        }
        .onAppear {
            appeared = .now
            finished = false
        }
        .task(id: appeared) {
            guard frozenAt == nil else { return }
            let total = max(0, delay + TorchFinale.length + 0.1)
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
    /// dark has come in, jumps to its end.
    private func time(at date: Date) -> TimeInterval {
        if let frozenAt { return frozenAt }
        if skipped { return TorchFinale.length }
        let time = date.timeIntervalSince(appeared) - delay
        if reduceMotion, time > 0.4 { return TorchFinale.length }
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

    /// The torch's breath, around 1: a few slow waves laid over each other, never quite repeating.
    /// Still with Reduce Motion, and once the finale is over.
    private func flicker(at time: TimeInterval) -> Double {
        guard !reduceMotion, time < TorchFinale.length else { return 1 }
        let wave = 0.5 * sin(time * 11.0) + 0.3 * sin(time * 17.3 + 1.1) + 0.2 * sin(time * 5.1 + 2.3)
        return 1 + 0.12 * wave
    }

    /// Where the king is on this layer at `time`.
    private func kingPoint(at time: TimeInterval) -> CGPoint {
        let boardPoint = BoardPoint(x: CGFloat(finale.king.fileIndex) + 0.5, y: CGFloat(finale.king.rankIndex) + 0.5)
        return projectAt?(boardPoint, time) ?? project(boardPoint)
    }

    private func draw(in canvas: inout GraphicsContext, size: CGSize, at time: TimeInterval) {
        guard time >= 0 else { return }
        let king = kingPoint(at: time)
        let whole = Path(CGRect(origin: .zero, size: size))
        let dark = Self.ease(time / TorchFinale.darkTime)
        let breath = flicker(at: time)
        let nightStrength: Double = finale.yours ? 0.93 : 0.88
        // The torch pool, a little wider as it breathes.
        let pool = unit * 1.62 * CGFloat(breath)

        // 1. Night falls over everything but a pool of light around the king.
        canvas.fill(whole, with: .radialGradient(
            Gradient(stops: [
                .init(color: Self.night.opacity(0), location: 0),
                .init(color: Self.night.opacity(0.10 * dark), location: 0.18),
                .init(color: Self.night.opacity(0.62 * dark), location: 0.42),
                .init(color: Self.night.opacity(nightStrength * dark), location: 1),
            ]),
            center: king, startRadius: 0, endRadius: max(pool * 3.6, unit * 4)
        ))

        // 2. The torch: warm champagne-gold on victory, crimson-amber ember light on defeat.
        var light = canvas
        light.blendMode = .plusLighter
        light.fill(whole, with: .radialGradient(
            Gradient(colors: [
                torch.opacity(0.32 * dark * breath),
                torch.opacity(0.13 * dark * breath),
                torch.opacity(0),
            ]),
            center: CGPoint(x: king.x, y: king.y - unit * 0.15), startRadius: 0, endRadius: pool
        ))

        // 3. Embers drifting up from the torch once the king is down, gone by the end.
        let lit = time - TorchFinale.lead
        guard lit > 0, !reduceMotion else { return }
        let fadeOut = 1 - Self.ease((time - (TorchFinale.length - 0.5)) / 0.5)
        for index in 0..<18 {
            let seed = Double(index)
            let speed = 0.55 + 0.25 * (0.5 + 0.5 * sin(seed * 3.7))
            // Each ember sets off a moment after the one before, so none pops in mid-air.
            let run = lit * speed - seed * 0.055
            guard run > 0 else { continue }
            let life = run.truncatingRemainder(dividingBy: 1)
            let rise = CGFloat(life)
            let sway = CGFloat(sin(seed * 2.1 + lit * 2.4)) * unit * 0.18
            let x = king.x + CGFloat(sin(seed * 2.39996)) * unit * 0.85 + sway
            let y = king.y - unit * (0.1 + 2.3 * rise)
            let alpha = sin(Double(rise) * .pi) * 0.9 * fadeOut
            let r = max(1.0, unit * (index.isMultiple(of: 3) ? 0.045 : 0.03))
            let halo = CGRect(x: x - r * 2.6, y: y - r * 2.6, width: r * 5.2, height: r * 5.2)
            let core = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
            light.fill(Path(ellipseIn: halo), with: .color(emberGlow.opacity(0.30 * alpha)))
            light.fill(Path(ellipseIn: core), with: .color(ember.opacity(alpha)))
        }
    }

    /// "Checkmate", as if cut into stone, and the line under it: on the half of the board away
    /// from the king, so it never covers him.
    private func words(at time: TimeInterval, in size: CGSize) -> some View {
        let shown = Self.easeOut((time - TorchFinale.wordsAt) / 0.6)
        let kingHigh = kingPoint(at: time).y < size.height / 2
        let y = size.height * (kingHigh ? 0.74 : 0.26)
        return VStack(spacing: max(4, unit * 0.12)) {
            Text("Checkmate")
                .textCase(.uppercase)
                .font(.custom(CastleStyle.titleFont, fixedSize: max(20, unit * 0.62)))
                .tracking(max(4, unit * 0.13))
                .foregroundStyle(stone)
                // Cut into the stone: a dark lip under the letters, and the torch's warmth on them.
                .shadow(color: Color(hex: 0x2A1C0C), radius: 0, y: 2)
                .shadow(color: torch.opacity(0.45), radius: 14)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(finale.line)
                .font(.system(size: max(13, unit * 0.30), weight: .regular, design: .serif).italic())
                .foregroundStyle(Color(hex: 0xC9BFAE))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, unit * 0.6)
        .padding(.vertical, unit * 0.3)
        .background {
            // A little more night behind the words, so they read on any square.
            Ellipse()
                .fill(RadialGradient(colors: [Self.night.opacity(0.55), Self.night.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: max(140, unit * 4)))
                .scaleEffect(x: 1.25, y: 1.1)
        }
        .opacity(shown)
        .offset(y: (1 - shown) * 8)
        .position(x: size.width / 2, y: y)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Cuts the flat board to its own square while the finale has it zoomed in, and lets it be
/// otherwise, so a tall piece on the far rank may still rise above the frame.
struct TorchZoomClip: Shape {
    var on: Bool

    func path(in rect: CGRect) -> Path {
        Path(on ? rect : rect.insetBy(dx: -rect.width, dy: -rect.height))
    }
}
