import SwiftUI

/// The opening as the app starts: "The Knight's Move" (Alex's pick, 2026-11-30, played on
/// every open). It begins on the launch screen's exact picture (Home's cream with the gold
/// knight in the middle, `UILaunchScreen` in project.yml), so the hand-off from iOS is seamless.
/// Then a faint board rises around the knight, the knight jumps an L (two up, one right) with a
/// thin gold trail, lands with a soft wooden tock and a ring of light, and the whole picture
/// fades into Home. About 1.3 seconds. A tap skips it. With Reduce Motion it is the old
/// plain fade.
struct KnightsMoveOpening: View {
    /// A picture of one moment (seconds from the start), for the tests' frame-by-frame check.
    /// Nil plays it live.
    var frozenAt: Double? = nil
    /// Called once the picture has faded away (or was tapped away).
    var finished: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var start = Date()
    /// When a tap skipped it, in seconds from the start.
    @State private var skippedAt: Double?
    @State private var landed = 0

    /// One square of the faint board; the knight jumps two up and one across.
    static let square: CGFloat = 52
    /// The jump: the knight stands at the middle of the board and lands two up, one right.
    static let leap = CGSize(width: square, height: -2 * square)
    /// The Light home's gold metal, the launch knight's own color (`make_launch_knight.py`).
    static let gold = Color(red: 168 / 255, green: 122 / 255, blue: 46 / 255)

    /// The beats, in seconds from the start. A beat first lets Home's first frame be drawn behind.
    enum Beat {
        static let boardRises = 0.12...0.42
        /// A slow lift, a quick flight, a gentle set-down.
        static let leap = 0.25...0.70
        static let ringSpreads = 0.70...1.25
        static let trailFades = 0.70...1.10
        static let fadesToHome = 0.90...1.30
        /// With Reduce Motion: the old plain dissolve.
        static let stillFade = 0.12...0.57
        static let skipFade = 0.2
    }

    var body: some View {
        TimelineView(.animation(paused: frozenAt != nil)) { context in
            frame(at: frozenAt ?? context.date.timeIntervalSince(start))
        }
        .contentShape(Rectangle())
        .onTapGesture { skip() }
        .sensoryFeedback(.impact(weight: .light), trigger: landed)
        .accessibilityHidden(true)
        .task { await play() }
    }

    private func frame(at t: Double) -> some View {
        let still = reduceMotion
        let board = still ? 0 : Self.ease(t, Beat.boardRises, .out)
        let hop = still ? 0 : Self.ease(t, Beat.leap, .inOut)
        let ring = still ? 0 : Self.ease(t, Beat.ringSpreads, .out)
        let trail = 1 - Self.ease(t, Beat.trailFades, .out)
        var cover = 1 - Self.ease(t, still ? Beat.stillFade : Beat.fadesToHome, .inOut)
        if let skippedAt {
            cover = min(cover, 1 - Self.ease(t, skippedAt...(skippedAt + Beat.skipFade), .out))
        }
        return GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                Color("LaunchBackground")
                FaintBoard(center: center, square: Self.square)
                    .opacity(board)
                KnightTrail(start: center, leap: Self.leap)
                    .trim(from: 0, to: hop)
                    .stroke(Self.gold, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    .shadow(color: Self.gold.opacity(0.7), radius: 4)
                    .opacity(hop > 0 ? 0.85 * trail : 0)
                Circle()
                    .stroke(Self.gold, lineWidth: 2)
                    .frame(width: 120, height: 120)
                    .scaleEffect(0.6 + 1.6 * ring)
                    .opacity(ring > 0 ? 0.6 * (1 - ring) : 0)
                    .position(x: center.x + Self.leap.width, y: center.y + Self.leap.height)
                // The line knight is open inside, so a cream body behind it keeps the trail
                // from showing through it.
                Image("launch-knight")
                    .background {
                        KnightBody()
                            .fill(Color("LaunchBackground"))
                    }
                    .modifier(KnightHop(progress: hop, leap: Self.leap))
                    .position(center)
            }
        }
        .ignoresSafeArea()
        .opacity(cover)
    }

    enum Curve { case out, inOut }

    /// 0 before `span`, 1 after it, eased between.
    static func ease(_ t: Double, _ span: ClosedRange<Double>, _ curve: Curve) -> Double {
        let x = min(max((t - span.lowerBound) / (span.upperBound - span.lowerBound), 0), 1)
        switch curve {
        case .out: return 1 - pow(1 - x, 3)
        case .inOut: return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
        }
    }

    private func play() async {
        guard frozenAt == nil else { return }
        start = Date()
        if !reduceMotion {
            // The tock is timed by the audio clock so it lands with the knight.
            SoundPlayer.shared.play(.rivalMove, after: Beat.leap.upperBound - 0.02)
            try? await Task.sleep(for: .seconds(Beat.leap.upperBound))
            if skippedAt == nil { landed += 1 }
        }
        let end = reduceMotion ? Beat.stillFade.upperBound : Beat.fadesToHome.upperBound
        try? await Task.sleep(for: .seconds(max(end - Date().timeIntervalSince(start), 0)))
        if skippedAt == nil { finished() }
    }

    private func skip() {
        guard skippedAt == nil, frozenAt == nil else { return }
        skippedAt = Date().timeIntervalSince(start)
        Task {
            try? await Task.sleep(for: .seconds(Beat.skipFade))
            finished()
        }
    }
}

/// Moves the knight along its L as `progress` runs 0 to 1: two squares up, then one across,
/// lifted (a little larger, a slight lean and a soft shadow) in the air and set down level.
struct KnightHop: ViewModifier, Animatable {
    var progress: Double
    let leap: CGSize

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let point = KnightTrail.point(at: progress, leap: leap)
        let air = sin(.pi * min(max(progress, 0), 1))
        content
            .shadow(color: .black.opacity(0.18 * air), radius: 10 * air, y: 8 * air)
            .scaleEffect(1 + 0.1 * air)
            .rotationEffect(.degrees(-7 * air))
            .offset(x: point.x, y: point.y)
    }
}

/// The L the knight flies, from its square: up two squares, then across one, with the corner
/// rounded so the flight reads as one move.
struct KnightTrail: Shape {
    let start: CGPoint
    let leap: CGSize

    /// How far along the L the knight is at `t` (0 to 1), from its start, measured like the
    /// trimmed trail so the knight always sits at the trail's tip.
    static func point(at t: Double, leap: CGSize) -> CGPoint {
        let up = abs(leap.height), across = abs(leap.width)
        let total = up + across
        let walked = min(max(t, 0), 1) * total
        if walked <= up { return CGPoint(x: 0, y: leap.height < 0 ? -walked : walked) }
        let over = walked - up
        return CGPoint(x: leap.width < 0 ? -over : over, y: leap.height)
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: start)
        path.addLine(to: CGPoint(x: start.x, y: start.y + leap.height))
        path.addLine(to: CGPoint(x: start.x + leap.width, y: start.y + leap.height))
        return path
    }
}

/// The knight's outline filled, the same size and place as its lines in launch-knight.png.
private struct KnightBody: Shape {
    func path(in rect: CGRect) -> Path {
        BoardKnightLines.rimPath.applying(BoardKnightLines.transform(into: rect))
    }
}

/// A faint 5 × 5 patch of board around the knight, fading out at its edges.
private struct FaintBoard: View {
    let center: CGPoint
    let square: CGFloat

    var body: some View {
        Canvas { context, _ in
            for row in -2...2 {
                for col in -2...2 where (row + col) % 2 != 0 {
                    let rect = CGRect(x: center.x + CGFloat(col) * square - square / 2,
                                      y: center.y + CGFloat(row) * square - square / 2,
                                      width: square, height: square)
                    context.fill(Path(rect), with: .color(KnightsMoveOpening.gold.opacity(0.09)))
                }
            }
        }
        .mask(
            RadialGradient(colors: [.black, .black, .clear], center: .center, startRadius: 0,
                           endRadius: square * 3)
                .frame(width: square * 6, height: square * 6)
                .position(center)
        )
    }
}

#Preview {
    KnightsMoveOpening()
}
