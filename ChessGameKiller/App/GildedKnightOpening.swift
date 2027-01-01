import AVFoundation
import CoreText
import SwiftUI
import UIKit

/// The opening as the app starts, on every open: "Gilded Ribbon Descent" (Alex's pick).
///
/// Out of the black launch screen (`LaunchDark`) onto the Home Dark Obsidian stage (`#0D0E11`
/// with warm champagne overhead aurora), monumental "Beauty / of / Chess" gathers in fine ivory
/// and 18k champagne-gold dots in the middle of the screen (`0 -> 0.45s`), then floats gracefully
/// upward into its crown (`0.55s -> 1.65s`) as the Sculpted Gold Ribbon Knight descends
/// dead-vertical (`0 deg`) down the central champagne precision spine (`0.45s -> 2.45s`). As it
/// passes, dots near the knight bulge outward as if seen through a glass lens while golden dust
/// drifts upward. On touchdown (`2.45s`), the dots resolve smoothly into crisp illuminated
/// Cormorant Garamond serif (`2.35s -> 2.82s`), a perspective dark-obsidian chessboard floor
/// emerges inside the spotlight pool, a bottom-to-top liquid-gold sheen wave sweeps up the
/// knight's sculpted ribbons, dual acoustic gold rings and 36 radial floor micro-sparks shimmer
/// outward, and a soft haptic plays alongside `opening-drop.mp3`. The whole scene pushes in
/// slowly (`5%`), then dissolves into Home (`3.2s -> 3.7s`).
struct GildedKnightOpening: View {
    /// Called once the picture has faded away (or was tapped away).
    var finished: () -> Void = {}
    /// Called the moment the dissolve begins so Home's live stage wakes up underneath without a pop.
    var onDissolveStart: () -> Void = {}
    /// Optional frozen timestamp (seconds) for deterministic tests and previews.
    var frozenAt: TimeInterval? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @State private var audioPlayer: AVAudioPlayer?
    @State private var startedAt: Date?
    /// 1 while the opening covers Home, 0 once dissolved.
    @State private var cover = 1.0
    /// True once dissolve begins.
    @State private var dissolving = false
    /// True only after the dissolve completes, pausing the timeline right before unmount.
    @State private var ended = false
    /// The simulated dots, dust, and floor sparks, built once for the screen size.
    @State private var fieldCache = GoldDustField.Cache()

    /// The choreography beats, in seconds from launch.
    enum Beat {
        static let wordsGather = 0.0
        static let wordsLength = 0.45
        static let fallStarts = 0.45
        static let lands = 2.45
        static let dissolves = 3.20
        static let dissolveLength = 0.50
        /// The slow camera push-in over the whole opening.
        static let pushIn = 0.05
        /// With Reduce Motion: brief settled hold, then a plain dissolve.
        static let stillDissolve = 0.40
        static let skipLength = 0.25
    }

    static let knightImageName = "OpeningDropKnight"
    static let knightVeinsImageName = "OpeningDropKnightVeins"

    static var audioURL: URL? {
        Bundle.main.url(forResource: "opening-drop", withExtension: "mp3")
    }

    /// The title's faces: Cormorant Garamond (OFL, Shared/Fonts), "of" in its italic.
    static let titleFont = "CormorantGaramond-SemiBold"
    static let titleItalicFont = "CormorantGaramond-MediumItalic"

    /// Whether the opening covers the app as it starts. Tests and screenshots start on the app
    /// itself; the tap tests pass `-openingOff YES`, so their first tap reaches Home.
    static var showsOnLaunch: Bool {
        !Welcome.isUnderTest && !UserDefaults.standard.bool(forKey: "openingOff")
    }

    /// Whether the animated opening (and its sound) plays as the app starts,
    /// suppressing ContentView's standalone welcome chime.
    @MainActor static var playsFilm: Bool {
        showsOnLaunch && !UIAccessibility.isReduceMotionEnabled && audioURL != nil
    }

    private var isPaused: Bool {
        frozenAt != nil || ended || reduceMotion || scenePhase != .active
    }

    var body: some View {
        TimelineView(.animation(paused: isPaused)) { context in
            let time = currentTime(at: context.date)
            GeometryReader { geo in
                ZStack {
                    Canvas { ctx, size in
                        draw(in: &ctx, size: size, time: time)
                    }
                    if frozenAt == nil && !reduceMotion && !dissolving {
                        skipHint(elapsed: time, in: geo.size, safeArea: geo.safeAreaInsets)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .background(Color.black)
            }
        }
        .ignoresSafeArea()
        .scaleEffect(reduceMotion ? 1 : 1 + 0.055 * (1 - cover))
        .blur(radius: reduceMotion ? 0 : 7 * (1 - cover))
        .opacity(cover)
        .contentShape(Rectangle())
        .allowsHitTesting(frozenAt == nil && !dissolving)
        .onTapGesture { finish(after: Beat.skipLength) }
        .accessibilityHidden(true)
        .task { await runTimeline() }
        .onDisappear {
            audioPlayer?.stop()
            audioPlayer = nil
        }
    }

    private func currentTime(at date: Date) -> TimeInterval {
        if let frozenAt { return frozenAt }
        if reduceMotion { return 3.17 }
        guard let startedAt else { return 0 }
        return max(0, date.timeIntervalSince(startedAt))
    }

    // MARK: - Drawing

    private static let ivory: (r: Double, g: Double, b: Double) = (245, 239, 228)
    private static let ivoryLens: (r: Double, g: Double, b: Double) = (255, 246, 224)
    private static let champagne: (r: Double, g: Double, b: Double) = (236, 198, 122)
    private static let champagneLens: (r: Double, g: Double, b: Double) = (255, 236, 185)
    private static let champagneAccent = Color(red: 232 / 255, green: 194 / 255, blue: 122 / 255)
    private static let floorGold = Color(red: 238 / 255, green: 202 / 255, blue: 130 / 255)

    private func draw(in ctx: inout GraphicsContext, size: CGSize, time t: TimeInterval) {
        guard size.width > 10, size.height > 10 else { return }
        let field = fieldCache.field(for: size)
        let layout = field.layout
        let cx = size.width / 2
        let s = layout.scale

        // Dark Obsidian stage + warm champagne overhead aurora (does not move with camera push).
        let full = CGRect(origin: .zero, size: size)
        ctx.fill(Path(full), with: .color(Color(red: 5 / 255, green: 5 / 255, blue: 8 / 255)))
        ctx.fill(
            Path(full),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: Color(red: 19 / 255, green: 21 / 255, blue: 27 / 255), location: 0.0),
                    .init(color: Color(hex: 0x0D0E11), location: 0.48),
                    .init(color: Color(red: 5 / 255, green: 5 / 255, blue: 8 / 255), location: 1.0),
                ]),
                center: CGPoint(x: cx, y: size.height * 0.48),
                startRadius: 0,
                endRadius: size.height * 0.72
            )
        )
        ctx.fill(
            Path(full),
            with: .radialGradient(
                Gradient(colors: [Self.champagneAccent.opacity(0.075), .clear]),
                center: CGPoint(x: cx, y: size.height * 0.48),
                startRadius: 0,
                endRadius: size.height * 0.56
            )
        )

        // Slow camera push-in anchored at the optical center of the screen.
        var scene = ctx
        let zoom = 1 + Beat.pushIn * Self.clamp(t / (Beat.dissolves + Beat.dissolveLength))
        let pivot = CGPoint(x: cx, y: size.height * 0.50)
        scene.translateBy(x: pivot.x, y: pivot.y)
        scene.scaleBy(x: zoom, y: zoom)
        scene.translateBy(x: -pivot.x, y: -pivot.y)

        drawArchitecture(layout, in: &scene, time: t, cx: cx, height: size.height)
        drawDots(field, in: &scene, time: t, cx: cx, width: size.width)

        let knight = layout.knightState(at: t)
        guard knight.visible else { return }

        let kh = layout.knightHeight * CGFloat(knight.scale)
        let kw = kh * layout.knightAspect
        let floorY = layout.floorY
        let image = scene.resolve(Image(Self.knightImageName))
        let veinsImage = scene.resolve(Image(Self.knightVeinsImageName))
        let near = Self.clamp(Double((knight.y - (layout.landY - 210 * s)) / (210 * s)))
        let lu = Self.clamp((t - Beat.lands) / 0.85)
        let veilBloom = Self.smoothstep(0.45, 2.35, t)

        // Warm backlit cathedral halo separating the obsidian silhouette from dark space.
        if veilBloom > 0.005 {
            let auraR = kh * 0.72
            let auraAlpha = 0.22 * veilBloom
            let auraCenter = CGPoint(x: cx, y: knight.y)
            scene.fill(
                Path(ellipseIn: CGRect(x: cx - auraR, y: knight.y - auraR, width: auraR * 2, height: auraR * 2)),
                with: .radialGradient(
                    Gradient(stops: [
                        .init(color: Self.champagneAccent.opacity(auraAlpha), location: 0.0),
                        .init(color: Self.champagneAccent.opacity(auraAlpha * 0.32), location: 0.45),
                        .init(color: .clear, location: 1.0),
                    ]),
                    center: auraCenter,
                    startRadius: 0,
                    endRadius: auraR
                )
            )
        }

        // Warm obsidian floor glow pool + subtle perspective chessboard floor grid.
        if near > 0.005 {
            let glowR = kh * 0.56
            let poolAlpha = min(0.72, 0.56 * near * near)
            var glow = scene
            glow.translateBy(x: cx, y: floorY)
            glow.scaleBy(x: 1, y: 0.21)
            glow.fill(
                Path(ellipseIn: CGRect(x: -glowR, y: -glowR, width: glowR * 2, height: glowR * 2)),
                with: .radialGradient(
                    Gradient(stops: [
                        .init(color: Self.floorGold.opacity(poolAlpha), location: 0.0),
                        .init(color: Self.champagneAccent.opacity(poolAlpha * 0.28), location: 0.48),
                        .init(color: .clear, location: 1.0),
                    ]),
                    center: .zero,
                    startRadius: 0,
                    endRadius: glowR
                )
            )

            drawPerspectiveFloorGrid(in: &scene, cx: cx, floorY: floorY, glowR: glowR, near: near, scale: s, width: size.width)
        }

        // Expanding dual concentric acoustic gold floor rings + 36 radial molten micro-sparks on touchdown.
        if t > Beat.lands && lu < 1 {
            let rx = (52 + lu * 144) * s
            scene.stroke(
                Path(ellipseIn: CGRect(x: cx - rx, y: floorY - rx * 0.16, width: rx * 2, height: rx * 0.32)),
                with: .color(Color(red: 245 / 255, green: 214 / 255, blue: 146 / 255).opacity(0.62 * (1 - lu))),
                lineWidth: 1.2 * s
            )
            let lu2 = Self.clamp((t - Beat.lands - 0.11) / 0.78)
            if lu2 > 0 && lu2 < 1 {
                let rx2 = (44 + lu2 * 124) * s
                scene.stroke(
                    Path(ellipseIn: CGRect(x: cx - rx2, y: floorY - rx2 * 0.16, width: rx2 * 2, height: rx2 * 0.32)),
                    with: .color(Color(red: 238 / 255, green: 200 / 255, blue: 126 / 255).opacity(0.38 * (1 - lu2))),
                    lineWidth: 0.9 * s
                )
            }
        }
        if t > Beat.lands && t < Beat.lands + 0.85 {
            drawFloorSparks(field, in: &scene, time: t, cx: cx, floorY: floorY, scale: s)
        }

        // True seamless alpha-faded mirror reflection in the obsidian glass floor.
        if near > 0.005 {
            let reflBounds = CGRect(x: 0, y: floorY, width: size.width, height: size.height - floorY)
            scene.drawLayer { reflCtx in
                reflCtx.clip(to: Path(reflBounds))
                var mirror = reflCtx
                mirror.opacity = 0.22 * near
                mirror.translateBy(x: cx, y: floorY + (floorY - knight.y))
                mirror.scaleBy(x: 1, y: -1)
                mirror.draw(image, in: CGRect(x: -kw / 2, y: -kh / 2, width: kw, height: kh))

                var fadeMask = reflCtx
                fadeMask.blendMode = .destinationOut
                fadeMask.fill(
                    Path(reflBounds),
                    with: .linearGradient(
                        Gradient(colors: [.clear, .black]),
                        startPoint: CGPoint(x: cx, y: floorY),
                        endPoint: CGPoint(x: cx, y: floorY + kh * 0.46)
                    )
                )
            }
        }

        // Grounded soft contact occlusion shadow beneath the pedestal.
        if near > 0.005 {
            let occRX = kw * 0.37
            let occRY = kw * 0.062
            var occ = scene
            occ.translateBy(x: cx, y: floorY)
            occ.scaleBy(x: 1, y: occRY / max(occRX, 1))
            occ.fill(
                Path(ellipseIn: CGRect(x: -occRX, y: -occRX, width: occRX * 2, height: occRX * 2)),
                with: .radialGradient(
                    Gradient(colors: [Color.black.opacity(0.68 * near * near), .clear]),
                    center: .zero,
                    startRadius: 0,
                    endRadius: occRX
                )
            )
        }

        drawDust(field, in: &scene, time: t)

        // Sculpted Gold Ribbon Knight (dead-vertical, zero rotation).
        var piece = scene
        piece.translateBy(x: cx, y: knight.y)
        let pieceRect = CGRect(x: -kw / 2, y: -kh / 2, width: kw, height: kh)
        piece.draw(image, in: pieceRect)

        // Progressive bottom-to-top liquid-gold bevel sheen wave at touchdown (2.42s -> 3.18s).
        if t >= 2.42 && t <= 3.18 {
            let waveProgress = Self.clamp((t - 2.42) / 0.48)
            let fadeTail = 1.0 - Self.smoothstep(2.90, 3.18, t) * 0.48
            let frontY = pieceRect.maxY - CGFloat(waveProgress) * pieceRect.height
            let bandH = pieceRect.height * 0.22

            var glowLayer = piece
            glowLayer.blendMode = .plusLighter
            glowLayer.opacity = 0.78 * fadeTail
            glowLayer.drawLayer { veinCtx in
                veinCtx.draw(veinsImage, in: pieceRect)
                var waveMask = veinCtx
                waveMask.blendMode = .destinationIn
                waveMask.fill(
                    Path(pieceRect),
                    with: .linearGradient(
                        Gradient(stops: [
                            .init(color: .black.opacity(0.45), location: 0.0),
                            .init(color: .black.opacity(1.00), location: 0.5),
                            .init(color: .black.opacity(0.10), location: 1.0),
                        ]),
                        startPoint: CGPoint(x: 0, y: frontY + bandH),
                        endPoint: CGPoint(x: 0, y: frontY - bandH * 0.7)
                    )
                )
            }
        }
    }

    private func drawArchitecture(
        _ layout: GoldDustField.Layout,
        in ctx: inout GraphicsContext,
        time t: TimeInterval,
        cx: CGFloat,
        height: CGFloat
    ) {
        let s = layout.scale

        // Whisper-thin vertical champagne precision spine above and below the settled wordmark band.
        let axisBloom = Self.smoothstep(1.35, 2.25, t)
        if axisBloom > 0.005 {
            let segments: [(CGFloat, CGFloat, Double, Double)] = [
                (82 * s, layout.baselines[0] - 74 * s, 0.0, 0.14 * axisBloom),
                (layout.baselines[2] + 18 * s, layout.floorY, 0.14 * axisBloom, 0.04 * axisBloom),
            ]
            for (y0, y1, a0, a1) in segments where y1 > y0 {
                ctx.fill(
                    Path(CGRect(x: cx - 0.35 * s, y: y0, width: 0.70 * s, height: y1 - y0)),
                    with: .linearGradient(
                        Gradient(colors: [Self.champagneAccent.opacity(a0), Self.champagneAccent.opacity(a1)]),
                        startPoint: CGPoint(x: cx, y: y0),
                        endPoint: CGPoint(x: cx, y: y1)
                    )
                )
            }
        }
    }

    private func drawPerspectiveFloorGrid(
        in ctx: inout GraphicsContext,
        cx: CGFloat,
        floorY: CGFloat,
        glowR: CGFloat,
        near: Double,
        scale s: CGFloat,
        width: CGFloat
    ) {
        let gridBounds = CGRect(x: 0, y: floorY - 34 * s, width: width, height: 170 * s)
        ctx.drawLayer { gridCtx in
            gridCtx.clip(to: Path(gridBounds))
            let vpY = floorY - 180 * s
            var path = Path()
            for col in -3...3 {
                let farX = cx + CGFloat(col) * 40 * s
                let nearX = cx + (farX - cx) * ((floorY + 136 * s - vpY) / (floorY - vpY))
                path.move(to: CGPoint(x: cx + (farX - cx) * 0.80, y: floorY - 34 * s))
                path.addLine(to: CGPoint(x: nearX, y: floorY + 136 * s))
            }
            for rowYOffset in [-27, -12, 4, 22, 44, 70, 102] as [CGFloat] {
                let py = floorY + rowYOffset * s
                let spread = 152 * s * ((py - vpY) / (floorY - vpY))
                path.move(to: CGPoint(x: cx - spread, y: py))
                path.addLine(to: CGPoint(x: cx + spread, y: py))
            }
            gridCtx.stroke(
                path,
                with: .color(Color(red: 236 / 255, green: 200 / 255, blue: 128 / 255).opacity(0.11 * near)),
                lineWidth: 0.7 * s
            )

            var maskCtx = gridCtx
            maskCtx.blendMode = .destinationIn
            maskCtx.translateBy(x: cx, y: floorY + 4 * s)
            maskCtx.scaleBy(x: 1, y: 0.21)
            let maskR = glowR * 0.90
            maskCtx.fill(
                Path(ellipseIn: CGRect(x: -maskR, y: -maskR, width: maskR * 2, height: maskR * 2)),
                with: .radialGradient(
                    Gradient(stops: [
                        .init(color: .black.opacity(1.0), location: 0.0),
                        .init(color: .black.opacity(0.45), location: 0.45),
                        .init(color: .clear, location: 1.0),
                    ]),
                    center: .zero,
                    startRadius: 0,
                    endRadius: maskR
                )
            )
        }
    }

    private func drawFloorSparks(
        _ field: GoldDustField,
        in ctx: inout GraphicsContext,
        time t: TimeInterval,
        cx: CGFloat,
        floorY: CGFloat,
        scale s: CGFloat
    ) {
        var sparkPath = Path()
        var sparks: [(CGRect, Double)] = []
        for sp in field.floorSparks {
            let age = (t - Beat.lands) - sp.delay
            guard age > 0 && age < sp.life else { continue }
            let su = age / sp.life
            let easeOutR = 1 - pow(1 - su, 1.8)
            let dist = CGFloat(34.0 + sp.speed * easeOutR) * s
            let sx = cx + CGFloat(cos(sp.angle)) * dist
            let sy = floorY + CGFloat(sin(sp.angle)) * dist * 0.18
            let sr = CGFloat(sp.size) * s
            let rect = CGRect(x: sx - sr, y: sy - sr, width: sr * 2, height: sr * 2)
            sparks.append((rect, (1 - su) * 0.92))
            sparkPath.addEllipse(in: rect)
        }
        guard !sparks.isEmpty else { return }
        let bucketCount = 5
        var buckets = [Path](repeating: Path(), count: bucketCount)
        for (rect, alpha) in sparks {
            let b = min(bucketCount - 1, max(0, Int((alpha / 0.92) * Double(bucketCount))))
            buckets[b].addEllipse(in: rect)
        }
        for b in 0..<bucketCount where !buckets[b].isEmpty {
            let alpha = ((Double(b) + 0.5) / Double(bucketCount)) * 0.92
            ctx.fill(buckets[b], with: .color(Color(red: 1.0, green: 0.88, blue: 0.55).opacity(alpha)))
        }
    }

    /// Draws the monumental two-tone wordmark dots (ivory "Beauty"/"Chess", champagne "of"),
    /// flanking editorial brackets, and smooth touchdown resolution into crisp Cormorant Garamond serif.
    private func drawDots(_ field: GoldDustField, in ctx: inout GraphicsContext, time t: TimeInterval, cx: CGFloat, width: CGFloat) {
        let s = field.layout.scale
        let bracketAlpha = Self.smoothstep(1.80, 2.30, t) * 0.52
        if bracketAlpha > 0.005 {
            let by = field.layout.baselines[1] - 12 * s
            let innerX = 28 * s
            let outerX = 66 * s
            for side in [-1.0, 1.0] as [CGFloat] {
                let xInner = cx + side * innerX
                let xOuter = cx + side * outerX
                let minX = min(xInner, xOuter)
                ctx.fill(
                    Path(CGRect(x: minX, y: by - 0.4 * s, width: abs(xOuter - xInner), height: 0.8 * s)),
                    with: .linearGradient(
                        Gradient(colors: [Self.champagneAccent.opacity(bracketAlpha), .clear]),
                        startPoint: CGPoint(x: xInner, y: by),
                        endPoint: CGPoint(x: xOuter, y: by)
                    )
                )
            }
        }

        let resolve = Self.smoothstep(2.35, 2.82, t)
        let dotEnvelope = 1.0 - 0.84 * resolve
        let gather = Self.clamp((t - Beat.wordsGather) / Beat.wordsLength)
        let frame = field.frameIndex(at: t)
        let bucketCount = 8
        var ivoryBuckets = [Path](repeating: Path(), count: bucketCount)
        var goldBuckets = [Path](repeating: Path(), count: bucketCount)
        let baseR = field.layout.dotRadius

        for i in 0..<field.count {
            let delay = Double(field.homeX[i]) / Double(width) * 0.35
            let appear = Self.clamp(gather * 1.35 - delay)
            guard appear > 0 else { continue }
            let twinkle = 0.86 + 0.14 * sin(t * 3.2 + Double(field.phase[i]))
            let alpha = min(1, appear * twinkle * Double(field.shade[i]) * dotEnvelope)
            let (x, y, ds) = field.position(i, at: t, frame: frame)
            let r = baseR * CGFloat(ds)
            let rect = CGRect(x: CGFloat(x) - r, y: CGFloat(y) - r, width: r * 2, height: r * 2)
            let isOfGold = field.lineIdx[i] == 1
            if ds > 1.05 {
                let lift = min(1, (Double(ds) - 1) * 0.5) * 0.65
                let baseRGB = isOfGold ? Self.champagne : Self.ivory
                let liftRGB = isOfGold ? Self.champagneLens : Self.ivoryLens
                ctx.fill(
                    Path(ellipseIn: rect),
                    with: .color(Color(
                        red: (baseRGB.r + (liftRGB.r - baseRGB.r) * lift) / 255,
                        green: (baseRGB.g + (liftRGB.g - baseRGB.g) * lift) / 255,
                        blue: (baseRGB.b + (liftRGB.b - baseRGB.b) * lift) / 255
                    ).opacity(alpha))
                )
            } else {
                let b = min(bucketCount - 1, max(0, Int(alpha * Double(bucketCount))))
                if isOfGold {
                    goldBuckets[b].addEllipse(in: rect)
                } else {
                    ivoryBuckets[b].addEllipse(in: rect)
                }
            }
        }
        let ivoryColor = Color(red: Self.ivory.r / 255, green: Self.ivory.g / 255, blue: Self.ivory.b / 255)
        let champagneColor = Color(red: Self.champagne.r / 255, green: Self.champagne.g / 255, blue: Self.champagne.b / 255)
        for b in 0..<bucketCount {
            let opacity = (Double(b) + 0.5) / Double(bucketCount)
            if !ivoryBuckets[b].isEmpty { ctx.fill(ivoryBuckets[b], with: .color(ivoryColor.opacity(opacity))) }
            if !goldBuckets[b].isEmpty { ctx.fill(goldBuckets[b], with: .color(champagneColor.opacity(opacity))) }
        }

        // Smooth touchdown resolution from shimmering dots into crisp illuminated Cormorant Garamond serif.
        if resolve > 0.005, let crisp = field.crispWordmark {
            var crispCtx = ctx
            crispCtx.opacity = resolve
            let resolved = crispCtx.resolve(Image(uiImage: crisp))
            crispCtx.draw(resolved, in: CGRect(origin: .zero, size: field.layout.size))
        }
    }

    /// The gold dust the knight sheds as it falls: soft specks that drift upward and fade.
    private func drawDust(_ field: GoldDustField, in ctx: inout GraphicsContext, time t: TimeInterval) {
        let bucketCount = 6
        var halos = [Path](repeating: Path(), count: bucketCount)
        var cores = [Path](repeating: Path(), count: bucketCount)
        field.forEachDust(at: t) { x, y, r, life in
            let b = min(bucketCount - 1, max(0, Int(life * Double(bucketCount))))
            let hr = r * 2
            halos[b].addEllipse(in: CGRect(x: x - hr, y: y - hr, width: hr * 2, height: hr * 2))
            cores[b].addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
        let halo = Color(red: 0.98, green: 0.84, blue: 0.55)
        let core = Color(red: 1.0, green: 0.91, blue: 0.67)
        for b in 0..<bucketCount {
            let life = (Double(b) + 0.5) / Double(bucketCount)
            if !halos[b].isEmpty { ctx.fill(halos[b], with: .color(halo.opacity(life * 0.11))) }
            if !cores[b].isEmpty { ctx.fill(cores[b], with: .color(core.opacity(life * 0.90))) }
        }
    }

    private func skipHint(elapsed: TimeInterval, in size: CGSize, safeArea: EdgeInsets) -> some View {
        let hintAlpha = Self.smoothstep(1.05, 1.45, elapsed) * 0.44
        let bottomY = size.height - max(safeArea.bottom + 24, 34)
        return VStack(spacing: 8) {
            Rectangle()
                .fill(Self.champagneAccent.opacity(hintAlpha * 0.9))
                .frame(width: 4.5, height: 4.5)
                .rotationEffect(.degrees(45))
            Text("TAP TO SKIP")
                .font(.system(size: 10.5, weight: .medium))
                .tracking(1.8)
                .foregroundStyle(Color(hex: 0xF5EFE4).opacity(hintAlpha))
        }
        .position(x: size.width / 2, y: bottomY - 6)
        .allowsHitTesting(false)
    }

    // MARK: - Timeline

    private func runTimeline() async {
        guard frozenAt == nil else { return }
        guard !reduceMotion else {
            try? await Task.sleep(for: .milliseconds(150))
            return finish(after: Beat.stillDissolve)
        }
        startedAt = .now
        if SoundPlayer.shared.isEnabled, let url = Self.audioURL {
            SoundBoss.shared.reconcileAudioSession()
            if let player = try? AVAudioPlayer(contentsOf: url) {
                player.volume = 0.9
                player.prepareToPlay()
                player.play()
                audioPlayer = player
            }
        }
        // A soft tap in the hand as the knight settles.
        try? await Task.sleep(for: .seconds(Beat.lands))
        if !dissolving { UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7) }
        try? await Task.sleep(for: .seconds(Beat.dissolves - Beat.lands))
        guard !dissolving else { return }
        finish(after: Beat.dissolveLength)
    }

    /// Dissolves into Home over `length` seconds, waking Home's live stage underneath immediately.
    private func finish(after length: Double) {
        guard !dissolving else { return }
        dissolving = true
        onDissolveStart()
        audioPlayer?.setVolume(0, fadeDuration: min(0.24, length))
        withAnimation(.easeInOut(duration: length)) { cover = 0 }
        Task {
            try? await Task.sleep(for: .seconds(length))
            ended = true
            audioPlayer?.stop()
            audioPlayer = nil
            finished()
        }
    }

    static func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return t * t * (3 - 2 * t)
    }

    static func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }
}

// MARK: - The gold dust words

/// "Beauty / of / Chess" as fine two-tone ivory & champagne dots: spawns dead-center on the
/// Dark Obsidian stage, lifts gracefully into its middle-band crown while the Obsidian Kintsugi
/// knight glides vertically through it, and sheds golden dust and floor micro-sparks on impact.
final class GoldDustField {
    /// Holds the field for the current size, so SwiftUI redraws reuse it.
    final class Cache {
        private var field: GoldDustField?
        func field(for size: CGSize) -> GoldDustField {
            if let field, field.layout.size == size { return field }
            let made = GoldDustField(size: size)
            field = made
            return made
        }
    }

    struct Layout {
        let size: CGSize
        /// Laid out on a 390 x 844 design and scaled to the screen; the monumental title lifts from
        /// center into its upper crown while the 274 pt Sculpted Gold Ribbon Knight seats at 62.6% height.
        let scale: CGFloat
        let baselines: [CGFloat]
        let titleSizes: [CGFloat]
        let knightHeight: CGFloat
        let knightAspect: CGFloat = 763.0 / 1400.0
        let startY: CGFloat
        let landY: CGFloat
        let floorY: CGFloat
        let lensRadius: CGFloat
        let gap: CGFloat
        let dotRadius: CGFloat

        static let initialCenterDropPt: CGFloat = 88

        init(size: CGSize) {
            self.size = size
            let s = min(size.width / 390, size.height / 844)
            scale = s
            // Compute monumental title sizes (94pt / 54pt / 94pt) clamped so "Beauty" always breathes cleanly.
            let desiredMain = 94 * s
            let desiredOf = 54 * s
            let probeFont = UIFont(name: GildedKnightOpening.titleFont, size: desiredMain) ?? UIFont.systemFont(ofSize: desiredMain)
            let probeLine = CTLineCreateWithAttributedString(NSAttributedString(string: "Beauty", attributes: [.font: probeFont]))
            let probeW = CGFloat(CTLineGetTypographicBounds(probeLine, nil, nil, nil))
            let maxAllowedW = max(120, size.width - 44 * s)
            let fit = probeW > maxAllowedW ? (maxAllowedW / probeW) : 1.0
            titleSizes = [desiredMain * fit, desiredOf * fit, desiredMain * fit]

            let titleCentre = size.height * 0.282
            baselines = [
                titleCentre - 26 * s * fit,
                titleCentre + 24 * s * fit,
                titleCentre + 94 * s * fit,
            ]
            knightHeight = 274 * s
            startY = -knightHeight / 2 - 22 * s
            landY = size.height * 0.626
            floorY = landY + knightHeight * 0.492
            lensRadius = max(knightHeight * 0.60, 168 * s)
            gap = 2.05 * s
            dotRadius = 0.84 * s
        }

        struct Knight { var visible: Bool; var y: CGFloat; var rotation: Double; var scale: Double }

        /// Slow, deliberate, dead-vertical hydraulic descent with magnetic cushion seat at `Beat.lands`.
        func knightState(at t: TimeInterval) -> Knight {
            typealias Beat = GildedKnightOpening.Beat
            if t < Beat.fallStarts { return Knight(visible: false, y: startY, rotation: 0, scale: 1) }
            let u = GildedKnightOpening.clamp((t - Beat.fallStarts) / (Beat.lands - Beat.fallStarts))
            let sCurve = u * u * (3 - 2 * u)
            let cushion = 1 - pow(1 - u, 2.5)
            let e = 0.78 * sCurve + 0.22 * cushion
            let pScale = 1.0 + 0.055 * pow(1 - u, 2.0)
            return Knight(visible: true, y: startY + (landY - startY) * CGFloat(e), rotation: 0, scale: pScale)
        }
    }

    let layout: Layout
    private(set) var homeX: [Float] = []
    private(set) var homeY: [Float] = []
    private(set) var lineIdx: [UInt8] = []
    private(set) var phase: [Float] = []
    private(set) var shade: [Float] = []
    /// Pre-rendered crisp Cormorant Garamond wordmark locked to exact dot baselines for touchdown resolution.
    private(set) var crispWordmark: UIImage?
    var count: Int { homeX.count }
    private let dropPx: Float

    /// x, y, size for every dot, frame after frame, from `fallStarts` until the dots settle.
    private var frames: [Float] = []
    private var frameCount = 0
    static let stepsPerSecond = 60.0
    static let settleAfterLanding = 0.7

    /// The dust: one speck every 1/520 s from `fallStarts` until just after landing.
    private var dustSeeds: [(dx: Float, dy: Float, vx: Float, vy: Float, r: Float)] = []
    static let dustPerSecond = 520.0
    static let dustLife = 1.65

    /// Floor micro-sparks radiating outward behind the acoustic ring at touchdown.
    let floorSparks: [(angle: Double, speed: Double, size: Double, delay: Double, life: Double)]

    init(size: CGSize) {
        let madeLayout = Layout(size: size)
        layout = madeLayout
        dropPx = Float(Layout.initialCenterDropPt * madeLayout.scale)
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        let random = { () -> Float in
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Float(seed >> 40) / Float(1 << 24)
        }
        var sparks: [(angle: Double, speed: Double, size: Double, delay: Double, life: Double)] = []
        sparks.reserveCapacity(36)
        for k in 0..<36 {
            let baseAngle = (Double(k) / 36.0) * .pi * 2.0 + Double(random() - 0.5) * 0.14
            sparks.append((
                angle: baseAngle,
                speed: 125.0 + Double(random()) * 85.0,
                size: 0.80 + Double(random()) * 0.80,
                delay: Double(random()) * 0.08,
                life: 0.52 + Double(random()) * 0.24
            ))
        }
        floorSparks = sparks
        sampleWords(random)
        makeDust(random)
        simulate()
    }

    func frameIndex(at t: TimeInterval) -> Int? {
        let f = Int((t - GildedKnightOpening.Beat.fallStarts) * Self.stepsPerSecond)
        return (t >= GildedKnightOpening.Beat.fallStarts && f >= 0 && f < frameCount) ? f : nil
    }

    /// Returns the settled home position when `frame == nil` (preserving `OpeningTests`).
    func position(_ i: Int, frame: Int?) -> (Float, Float, Float) {
        guard let frame else { return (homeX[i], homeY[i], 1) }
        let o = (frame * count + i) * 3
        return (frames[o], frames[o + 1], frames[o + 2])
    }

    /// Time-aware position lookup so dots stay dead-center (`homeY + dropPx`) before fallStarts
    /// and settled (`homeY`) after `simulate()` ends.
    func position(_ i: Int, at t: TimeInterval, frame: Int?) -> (Float, Float, Float) {
        if let frame {
            let o = (frame * count + i) * 3
            return (frames[o], frames[o + 1], frames[o + 2])
        }
        if t < GildedKnightOpening.Beat.fallStarts {
            return (homeX[i], homeY[i] + dropPx, 1)
        }
        return (homeX[i], homeY[i], 1)
    }

    /// Calls `body(x, y, radius, life)` for every speck of dust alive at `t` (life 1 -> 0).
    func forEachDust(at t: TimeInterval, _ body: (CGFloat, CGFloat, CGFloat, Double) -> Void) {
        typealias Beat = GildedKnightOpening.Beat
        let kw = Float(layout.knightHeight * layout.knightAspect), kh = Float(layout.knightHeight)
        let cx = Float(layout.size.width / 2)
        let s = Float(layout.scale)
        for (i, d) in dustSeeds.enumerated() {
            let born = Beat.fallStarts + Double(i) / Self.dustPerSecond
            let age = t - born
            guard age >= 0, age < Self.dustLife else { continue }
            let steps = Float(age * Self.stepsPerSecond)
            let bornY = Float(layout.knightState(at: born).y)
            let x = cx + d.dx * kw * 0.78 + d.vx * steps * s
            let rise = d.vy * (1 - pow(0.99, steps)) / 0.01
            let y = bornY + d.dy * kh * 0.68 + rise * s
            body(CGFloat(x), CGFloat(y), CGFloat(d.r * s), 1 - age / Self.dustLife)
        }
    }

    private func makeDust(_ random: () -> Float) {
        typealias Beat = GildedKnightOpening.Beat
        let total = Int(((Beat.lands + 0.3) - Beat.fallStarts) * Self.dustPerSecond)
        dustSeeds.reserveCapacity(total)
        for _ in 0..<total {
            dustSeeds.append((
                dx: random() - 0.5,
                dy: random() - 0.3,
                vx: (random() - 0.5) * 0.42,
                vy: -0.28 - random() * 0.52,
                r: 0.42 + random() * 0.84
            ))
        }
    }

    private func sampleWords(_ random: () -> Float) {
        let w = Int(layout.size.width.rounded(.up)), h = Int(layout.size.height.rounded(.up))
        guard w > 0, h > 0,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return }
        let lines: [(String, String, CGFloat)] = [
            ("Beauty", GildedKnightOpening.titleFont, layout.titleSizes[0]),
            ("of", GildedKnightOpening.titleItalicFont, layout.titleSizes[1]),
            ("Chess", GildedKnightOpening.titleFont, layout.titleSizes[2]),
        ]
        for (index, line) in lines.enumerated() {
            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let font = UIFont(name: line.1, size: line.2) ?? UIFont.systemFont(ofSize: line.2)
            let text = NSAttributedString(string: line.0, attributes: [
                .font: font,
                .foregroundColor: UIColor.white,
            ])
            let ctLine = CTLineCreateWithAttributedString(text)
            let width = CTLineGetTypographicBounds(ctLine, nil, nil, nil)
            // Core Graphics counts y from the bottom.
            ctx.textPosition = CGPoint(x: (CGFloat(w) - CGFloat(width)) / 2, y: CGFloat(h) - layout.baselines[index])
            CTLineDraw(ctLine, ctx)

            guard let data = ctx.data?.assumingMemoryBound(to: UInt8.self) else { continue }
            var y: CGFloat = 0
            while y < CGFloat(h) {
                var x: CGFloat = 0
                let row = min(h - 1, Int(y.rounded()))
                while x < CGFloat(w) {
                    let col = min(w - 1, Int(x.rounded()))
                    if data[row * w + col] > 108 {
                        homeX.append(Float(x))
                        homeY.append(Float(y))
                        lineIdx.append(UInt8(index))
                        phase.append(random() * 6.283)
                        shade.append(0.78 + random() * 0.30)
                    }
                    x += layout.gap
                }
                y += layout.gap
            }
        }
        renderCrispWordmark(lines: lines)
    }

    /// Renders crisp illuminated Cormorant Garamond text onto an offscreen Retina canvas using the
    /// exact same `CTLineDraw` coordinates as `sampleWords`, guaranteeing pixel-locked resolution.
    private func renderCrispWordmark(lines: [(String, String, CGFloat)]) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = min(UIScreen.main.scale, 3.0)
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: layout.size, format: format)
        crispWordmark = renderer.image { uiCtx in
            let cg = uiCtx.cgContext
            cg.translateBy(x: 0, y: layout.size.height)
            cg.scaleBy(x: 1, y: -1)
            let w = layout.size.width
            let h = layout.size.height
            let ivory = UIColor(red: 247 / 255, green: 241 / 255, blue: 229 / 255, alpha: 1)
            let champagne = UIColor(red: 236 / 255, green: 198 / 255, blue: 122 / 255, alpha: 1)
            let halo = UIColor(red: 236 / 255, green: 198 / 255, blue: 122 / 255, alpha: 0.38).cgColor
            for (index, line) in lines.enumerated() {
                let font = UIFont(name: line.1, size: line.2) ?? UIFont.systemFont(ofSize: line.2)
                let color = index == 1 ? champagne : ivory
                let text = NSAttributedString(string: line.0, attributes: [
                    .font: font,
                    .foregroundColor: color,
                ])
                let ctLine = CTLineCreateWithAttributedString(text)
                let width = CGFloat(CTLineGetTypographicBounds(ctLine, nil, nil, nil))
                cg.saveGState()
                cg.setShadow(offset: .zero, blur: index == 1 ? 10 * layout.scale : 8 * layout.scale, color: halo)
                cg.textPosition = CGPoint(x: (w - width) / 2, y: h - layout.baselines[index])
                CTLineDraw(ctLine, cg)
                cg.restoreGState()
            }
        }
    }

    private func simulate() {
        typealias Beat = GildedKnightOpening.Beat
        let n = count
        guard n > 0 else { return }
        let dt = 1 / Self.stepsPerSecond
        frameCount = Int(((Beat.lands - Beat.fallStarts) + Self.settleAfterLanding) * Self.stepsPerSecond)
        frames = [Float](repeating: 0, count: frameCount * n * 3)
        var x = homeX
        var y = homeY.map { $0 + dropPx }
        var vx = [Float](repeating: 0, count: n), vy = vx
        var s = [Float](repeating: 1, count: n)
        let cx = Float(layout.size.width / 2)
        let lens = Float(layout.lensRadius)
        let spring: Float = 0.12, damp: Float = 0.82

        frames.withUnsafeMutableBufferPointer { out in
            for f in 0..<frameCount {
                let t = Beat.fallStarts + Double(f) * dt
                let knightY = Float(layout.knightState(at: t).y)
                let lensOn = t < Beat.lands
                let liftOffset = Float(1.0 - GildedKnightOpening.smoothstep(0.55, 1.65, t)) * dropPx
                for i in 0..<n {
                    let targetY = homeY[i] + liftOffset
                    var tx = homeX[i], ty = targetY, ts: Float = 1
                    if lensOn {
                        let dx = homeX[i] - cx, dy = targetY - knightY
                        let d = (dx * dx + dy * dy).squareRoot()
                        if d < lens {
                            let nrm = d / lens
                            let m = nrm.squareRoot()
                            let angle = atan2(dy, dx) + (1 - nrm) * 0.28
                            tx = cx + cos(angle) * m * lens * 1.02
                            ty = knightY + sin(angle) * m * lens * 1.02
                            ts = 1 + (1 - nrm) * 1.25
                        }
                    }
                    vx[i] += (tx - x[i]) * spring
                    vy[i] += (ty - y[i]) * spring
                    vx[i] *= damp
                    vy[i] *= damp
                    if ts > 1.0001 {
                        // Inside the glass the dots follow closely, so the bulge reads as a lens.
                        x[i] += (tx - x[i]) * 0.5
                        y[i] += (ty - y[i]) * 0.5
                        vx[i] *= 0.5
                        vy[i] *= 0.5
                    }
                    x[i] += vx[i]
                    y[i] += vy[i]
                    s[i] += (ts - s[i]) * 0.3
                    let o = (f * n + i) * 3
                    out[o] = x[i]
                    out[o + 1] = y[i]
                    out[o + 2] = s[i]
                }
            }
        }
    }
}

#Preview("Kintsugi Resonance - through the words") {
    GildedKnightOpening(frozenAt: 1.35)
}

#Preview("Kintsugi Resonance - settled") {
    GildedKnightOpening(frozenAt: 3.1)
}
