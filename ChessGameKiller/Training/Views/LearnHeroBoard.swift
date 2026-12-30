import ChessKit
import SwiftUI

/// A pure-Swift, legal tactical game loop for Learn's live 3D hero board.
/// Pieces glide smoothly forward through a classic Knight-fork opening line and then
/// gracefully step back in reverse, so the board stays alive with zero harsh resets.
enum LearnHeroGameLoop {
    static let startFEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

    /// Italian Game — Two Knights Defense (lively knight leaps & bishop diagonal play).
    static let moves: [String] = [
        "e2e4", "e7e5",
        "g1f3", "b8c6",
        "f1c4", "g8f6",
        "f3g5", "d7d5",
        "e4d5", "c6a5",
        "c4b5", "c7c6",
    ]

    /// Every legal FEN along the line, starting from `startFEN`.
    static let fens: [String] = {
        var result: [String] = [startFEN]
        var current = startFEN
        for move in moves {
            guard let next = TrainingChess.fen(after: [move], from: current) else { break }
            result.append(next)
            current = next
        }
        return result
    }()

    /// Every board position's piece list, matched to `fens`.
    static let positions: [[Piece]] = fens.compactMap { fen in
        PositionDraft(fen: fen)?.pieces
    }

    /// Ping-pong step index so pieces move smoothly forward and then gracefully back.
    static func positionIndex(forStep step: Int) -> Int {
        let count = positions.count
        guard count > 1 else { return 0 }
        let period = (count - 1) * 2
        let m = ((step % period) + period) % period
        return m < count ? m : period - m
    }

    static func pieces(atStep step: Int) -> [Piece] {
        guard !positions.isEmpty else { return [] }
        return positions[positionIndex(forStep: step)]
    }

    /// Still showcase frame (used for Reduce Motion & snapshot tests): the White Knight poised on `g5`.
    static var stillStep: Int {
        min(7, max(0, positions.count - 1))
    }

    static var stillPieces: [Piece] {
        pieces(atStep: stillStep)
    }
}

/// Learn's live, unboxed 3D hero board over Nero Portoro dark marble.
/// Unlike Home's steady 40° circular turntable, Learn drops down to a cinematic low
/// telephoto pendulum sweep while the real sculpted 3D pieces slowly play back and forth.
struct LearnHeroBoard: View {
    let paused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = SculptedStage()
    @State private var clock: HomeOrbitClock
    @State private var moveStep: Int = LearnHeroGameLoop.stillStep

    init(paused: Bool = false) {
        self.paused = paused
        _clock = State(initialValue: HomeOrbitClock(startsStill: paused))
    }

    var body: some View {
        let still = paused || reduceMotion
        GeometryReader { geo in
            ZStack {
                // Edge-to-edge Nero Portoro veined marble backdrop (matching Home's world).
                Image("home-marble-dark")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()

                // Warm cathedral key-light pool behind the sweeping walnut board.
                RadialGradient(
                    colors: [
                        Color(hex: 0xD8B470).opacity(0.24),
                        Color(hex: 0x3A2E1C).opacity(0.10),
                        Color.clear,
                    ],
                    center: UnitPoint(x: 0.62, y: 0.34),
                    startRadius: 12,
                    endRadius: geo.size.width * 0.68
                )

                // The real 3D walnut-and-ivory sculpted board sweeping gently while playing.
                if SculptedAssets.shared.isLoaded {
                    TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { context in
                        let time = still ? 0.0 : clock.time(at: context.date.timeIntervalSinceReferenceDate)
                        HomeHeroBoard(
                            stage: stage,
                            look: SculptedLook.clay,
                            pieces: LearnHeroGameLoop.pieces(atStep: still ? LearnHeroGameLoop.stillStep : moveStep),
                            camera: Self.camera(size: geo.size, time: time),
                            presence: nil,
                            plinth: nil
                        )
                    }
                    .id(SculptedLook.clay.name)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: still) { _, stops in
            let now = Date.now.timeIntervalSinceReferenceDate
            if stops { clock.stop(at: now) } else { clock.go(at: now) }
        }
        .task(id: still) {
            guard !still else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.2))
                guard !Task.isCancelled else { break }
                moveStep += 1
            }
        }
    }

    /// Unique low-angle telephoto pendulum sweep — distinctly different from Home's 40° turntable.
    static func camera(size: CGSize, time: Double) -> SculptedCamera {
        var camera = SculptedCamera()
        camera.fieldOfView = 22 * .pi / 180
        camera.aspect = Float(size.width / max(size.height, 1))
        // Graceful pendulum glide left-to-right (~22s cycle) instead of an endless circular spin.
        camera.azimuth = -0.18 + 0.36 * Float(sin(time * 0.28))
        // Low sculptural elevation breathing gently between 21° and 27°.
        camera.elevation = Float((24.0 + 3.0 * sin(time * 0.23)) * .pi / 180)
        camera.distance = 24.4 + 1.0 * Float(cos(time * 0.21))
        // Frame the full beveled board cleanly above the open headline & CTA.
        camera.focus = SIMD3<Float>(-0.25, -1.65, 0.10)
        return camera
    }
}
