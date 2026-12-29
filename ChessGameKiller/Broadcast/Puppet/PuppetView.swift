import Metal
import QuartzCore
import SwiftUI
import UIKit

/// Draws a hall's living painting: the clean plate and, over it, whatever the scene shows at this
/// moment (`PuppetScene.frame(at:)`): both players, their arms and hands, the pieces on the little
/// table and their shadows.
///
/// It keeps the scene's clock, which stands still while the game is out of sight. Each picture
/// is worked out on the main thread (the scene is the main thread's) and painted away from it
/// (`PuppetKit.paint`), sixty times a second while a hand is out, or while one of them shows what he
/// feels, and thirty while both only breathe. It fades in over the still plate once its first pictures are up.
@MainActor
final class PuppetPainter {
    let surface = PuppetSurface()

    /// What this phone was seen to manage. It is known until the app is closed.
    static var effort = PuppetEffort()

    private let kit: PuppetKit
    private var clock: PuppetClock
    private var link: CADisplayLink?
    /// The phone is hot or in Low Power Mode (`PowerPolicy`): slower and coarser.
    private var held = false
    /// A hand is out, pieces are on their way, or somebody shows what he feels.
    private var lively = false
    /// Something was just asked of the scene: drawn at the full rate until then, on the scene's clock.
    private var stirredUntil = 0.0
    private var painted = 0
    /// The latest picture that was painted: when, on the phone's clock, and how large.
    private var last = (at: 0.0, size: CGSize.zero)
    /// The latest time anybody was given. The scene is never asked for an earlier one: a picture
    /// that comes late (the main thread was busy) must not show a moment from before the last
    /// thing asked of the scene.
    private var latest = 0.0
    /// What the latest picture was drawn from.
    private var items: [PuppetItem] = []
    /// Has the little films of what the two feel ready in time.
    private var projector: PuppetProjector
    /// Told whenever something new becomes of what the rival feels about the game's end. Nil: the game goes on.
    var onRival: (@MainActor (PuppetProjector.Fate?) -> Void)?
    /// What comes up together with each picture, asked for at the scene's time of that picture (`bring`).
    var along: (@MainActor (Double) -> PuppetKit.Companion?)?
    /// The weather over it.
    private weak var weather: BroadcastWeatherPainter?

    /// With iOS's Reduce Motion: nobody breathes and no hand moves, so a picture now and then is enough.
    var isCalm = false {
        didSet { if isCalm != oldValue { setPace() } }
    }

    init(kit: PuppetKit) {
        self.kit = kit
        projector = PuppetProjector(kit.art.compactMapValues { $0.film == nil ? nil : kit.films[$0.texture] })
        clock = PuppetClock(at: CACurrentMediaTime(), pace: PuppetPace.current)
        surface.start(on: kit.device)
        let link = CADisplayLink(target: Ticker(self), selector: #selector(Ticker.tick))
        self.link = link
        Self.effort.tryAgain()
        setPace()
        link.add(to: .main, forMode: .common)
    }

    /// The scene this draws.
    var scene: PuppetScene { kit.scene }

    /// The part of the painting the game is played in, in its pixels (`PuppetScene.playArea`).
    var playArea: CGRect { kit.playArea }

    /// Both players as the latest picture has them, for the weather that stays behind them. Nil
    /// before the first: they sit as in the still then.
    var figures: PuppetFigures? { items.isEmpty ? nil : PuppetFigures(kit: kit, items: items) }

    /// Makes ready what the weather needs of this painting (`bring`), away from the main thread.
    func prepare(_ weather: BroadcastWeatherPainter) async {
        await weather.prepare(for: kit)
    }

    /// From the next picture on this weather comes up together with the painting. It stays behind both
    /// players, wherever they lean and reach, and what lands on the glass keeps off the real game on the
    /// little table and the hands that play it.
    func bring(_ weather: BroadcastWeatherPainter) {
        weather.figures = { [weak self] in self?.figures }
        weather.table = playArea
        along = { [weak weather] in weather?.companion(at: $0) }
        self.weather = weather
        setPace()
    }

    /// How long one of the two has sat still by now, in the scene's seconds. Nil while his hand is
    /// out or on its way.
    func calmFor(_ side: PuppetSide) -> Double? {
        let calm = now - max(kit.scene.busyUntil[side] ?? 0, 0) - 0.5
        return calm > 0 ? calm : nil
    }

    /// Whether he sits as he was painted. He does not while he shows what he feels in a film of all of him.
    func isAsPainted(_ side: PuppetSide) -> Bool {
        !(kit.scene.feels[side]?.holdsHim(at: now) ?? false)
    }

    /// The scene's time now. It never runs back.
    var now: Double {
        latest = max(latest, clock.now(at: CACurrentMediaTime()))
        return latest
    }

    /// Stops it for good. The painter isn't used again.
    func stop() {
        link?.invalidate()
        link = nil
    }

    /// The scene's clock stands still, and nothing is drawn, while the game is out of sight.
    var isPaused: Bool {
        get { clock.isPaused }
        set {
            clock.setPaused(newValue, at: CACurrentMediaTime())
            link?.isPaused = newValue
        }
    }

    /// Jumps the scene's clock ahead: for a scene that opens on something already done.
    func skip(_ seconds: Double) {
        clock.skip(seconds)
    }

    /// Something was asked of the scene (a move, pieces put back, an ending): it is drawn at the
    /// full rate for a while, whatever the scene says of its hands, and at once when it is calm.
    func stir(for seconds: Double = 4) {
        stirredUntil = max(stirredUntil, now + seconds)
        if isCalm { tick(at: CACurrentMediaTime()) }
    }

    /// Waits until the scene's clock shows `time`, for as long as `going` holds. While the game is
    /// out of sight the clock stands, and so does the wait.
    func wait(until time: Double, while going: @MainActor () -> Bool = { true }) async {
        while going(), !Task.isCancelled {
            let left = time - now
            guard left > 0 else { return }
            try? await Task.sleep(for: .seconds(min(left / PuppetPace.current, 0.1)))
        }
    }

    // MARK: Time

    /// Holds the painter weakly: a display link keeps its target.
    private final class Ticker: NSObject {
        private weak var painter: PuppetPainter?
        init(_ painter: PuppetPainter) { self.painter = painter }

        @objc func tick(_ link: CADisplayLink) {
            MainActor.assumeIsolated {
                guard let painter else { return link.invalidate() }
                painter.tick(at: link.targetTimestamp)
            }
        }
    }

    /// How often it draws and how finely: see `pace`, and no more than the phone was seen to manage.
    private func setPace() {
        let pace = Self.pace(lively: lively, held: held, calm: isCalm), step = Self.effort.step
        let wanted = min(pace.most, step.pictures)
        let least = PuppetPace.pictures(min(pace.least, wanted)), most = PuppetPace.pictures(wanted)
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: least, maximum: most, preferred: most)
        clock.step = PuppetPace.step(wanted)
        surface.sharpness = min(pace.sharpness, step.painting)
        weather?.sharpness = step.weather
    }

    /// Pictures a second, and pixels for each point at the most. A hand in motion gets sixty; two
    /// players who only breathe, thirty; a hot phone or Low Power Mode half as many for a hand, twenty
    /// for the two, and coarser; a calm scene (Reduce Motion) looks ten times a second whether there
    /// is anything new to draw.
    nonisolated static func pace(lively: Bool, held: Bool, calm: Bool) -> (least: Float, most: Float, sharpness: CGFloat) {
        if calm { return (5, 10, held ? 2 : 3) }
        if held { return lively ? (20, 30, 2) : (15, 20, 2) }
        return lively ? (30, 60, 3) : (20, 30, 3)
    }

    private func tick(at host: CFTimeInterval) {
        latest = max(latest, clock.picture(at: host))
        let t = latest
        let busy = t < max(stirredUntil, (kit.scene.busyUntil.values.max() ?? 0) + 0.5, kit.scene.feelsUntil)
        let constrained = PowerPolicy.shared.isConstrained
        if busy != lively || constrained != held {
            lively = busy
            held = constrained
            setPace()
        }
        let size = surface.bounds.size
        guard size.width > 1, size.height > 1 else { return }
        // Nobody moves and nothing was asked of the scene: the picture that is up still holds. Once a
        // second it is drawn all the same, so whatever the screen lost comes back.
        if isCalm, !busy, painted >= 3, size == last.size, host - last.at < 1 { return }
        let fate = projector.fates[.rival]
        let ready = projector.isReady(kit.scene, at: t, host: host, opens: painted == 0, isCalm: isCalm)
        if projector.fates[.rival] != fate { onRival?(projector.fates[.rival]) }
        guard ready else { return }
        let frame = BroadcastLayout(size: size).sceneFrame
        let place = PuppetDrawList.placement(frame: (x: Double(frame.minX), y: Double(frame.minY),
                                                     width: Double(frame.width), height: Double(frame.height)),
                                             view: (width: Double(size.width), height: Double(size.height)),
                                             sceneWidth: Double(BroadcastLayout.scene.width), sceneHeight: Double(BroadcastLayout.scene.height))
        items = kit.scene.frame(at: t, alive: !isCalm)
        let paints = kit.paint(items, lies: [place.scaleX, place.scaleY, place.offsetX, place.offsetY], on: surface.metal, along: along?(t))
        // Not in its first second (much is being made ready then), nor while it is filmed, a hand in motion
        // tells whether the phone keeps up.
        if lively, !held, !isCalm, painted > 60, PuppetPace.current == 1, Self.effort.note(painted: paints) {
            NSLog("The living painting asks less of this phone: step %ld", Self.effort.down)
            setPace()
        }
        guard paints else { return }
        painted += 1
        last = (host, size)
        // The third picture is under way, so the first is on the screen: the painting comes up.
        if painted == 3 { surface.comeUp() }
    }
}

// MARK: - On the screen

/// Where a living painting is drawn. It takes no touches. Until its first pictures are up it
/// shows nothing, and the hall's still plate is seen through it; then it fades in.
final class PuppetSurface: UIView {
    /// How many pixels it draws for each point, at the most.
    var sharpness: CGFloat = 3 {
        didSet { if sharpness != oldValue { setNeedsLayout() } }
    }

    /// Metal's canvas: a layer of its own, so its fading is nobody else's business.
    let metal = CAMetalLayer()

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isOpaque = false
        backgroundColor = .clear
        metal.opacity = 0
        layer.addSublayer(metal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func start(on device: MTLDevice) {
        metal.device = device
        metal.pixelFormat = .bgra8Unorm
        // The phone shows a picture's numbers as they are, so nothing is converted.
        metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metal.framebufferOnly = true
        // The plate fills it: nothing behind shows through, and nothing behind is drawn for it.
        metal.isOpaque = true
    }

    /// Fades the painting in over the still plate.
    func comeUp(over seconds: Double = 0.35) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(seconds)
        metal.opacity = 1
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = min(sharpness, max(1, traitCollection.displayScale))
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        // No sliding into place: the canvas is simply where the view is.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        metal.frame = bounds
        metal.contentsScale = scale
        CATransaction.commit()
        if size.width >= 1, size.height >= 1, metal.drawableSize != size { metal.drawableSize = size }
    }
}

/// The living painting inside SwiftUI.
struct PuppetLayer: UIViewRepresentable {
    let surface: PuppetSurface

    func makeUIView(context: Context) -> PuppetSurface { surface }
    func updateUIView(_ surface: PuppetSurface, context: Context) {}
}
