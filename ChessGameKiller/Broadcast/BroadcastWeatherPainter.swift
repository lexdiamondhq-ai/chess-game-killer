import ImageIO
import Metal
import QuartzCore
import SwiftUI
import UIKit

/// Draws a scene's weather (`BroadcastWeather`) over its films, thirty times a second, in two
/// layers: one that lightens the films where fire and lightning fall on them, and over it the
/// sky, the rain, the smoke and everything else that moves. Whatever lies behind the players
/// stays behind them (`BroadcastShapes`). Last of all, in front of everyone, what lands on the
/// glass (`BroadcastGlass`).
///
/// It is made away from the main thread, and so is each picture: the game never waits for the
/// weather. It fades in over the films. If it can't be made, the scene is as it was without it.
///
/// Over a living painting it keeps no time of its own: it comes up together with each of the
/// painting's pictures (`companion(at:)`), sixty times a second while a hand is out.
@MainActor
final class BroadcastWeatherPainter {
    /// The light on the films: laid over them with a color dodge, which turns half a gray of
    /// strength a into film x (1 + a). It is soft, so it is drawn small.
    let glow = BroadcastWeatherSurface(sharpness: 0.5)
    let air = BroadcastWeatherSurface(sharpness: 2)

    private(set) var weather: BroadcastWeather
    private(set) var glass: BroadcastGlass
    /// The parts of the screen that nothing lands on: the board, the words under it, the buttons,
    /// the names and the clocks.
    var clear: [CGRect] = []
    /// The board on the table, in the film's pixels, where it is not the still's (a living painting):
    /// nothing lands there either.
    var table: CGRect?
    /// A living painting's players, as its latest picture has them. Nil for films, whose shapes are
    /// known beforehand, and until the painting is up: then they sit as in the still.
    var figures: (@MainActor () -> PuppetFigures?)?
    private let kit: Kit
    private let films: @MainActor () -> BroadcastWeather.Films
    private var link: CADisplayLink?
    /// Its time in the latest picture, on whichever clock it goes by. Nil before the first since it stood still.
    private var lastTick: Double?
    /// How far the weather has faded in.
    private var shown = 0.0
    private var held = false
    /// Whether it goes by a living painting's clock (`companion(at:)`). Its own stands still then.
    private(set) var comesAlong = false

    /// - Parameter films: tells what the films show at this moment. Asked for each picture.
    init(kit: Kit, flashes: Bool, films: @escaping @MainActor () -> BroadcastWeather.Films) {
        self.kit = kit
        self.films = films
        weather = BroadcastWeather(hall: kit.hall)
        weather.living = kit.isForLiving
        weather.flashes = flashes
        glass = BroadcastGlass(hall: kit.hall, seed: .random(in: 0 ... .max))
        for surface in [glow, air] { surface.start(on: kit.device) }
        let link = CADisplayLink(target: Ticker(self), selector: #selector(Ticker.tick))
        self.link = link
        setPace()
        link.add(to: .main, forMode: .common)
    }

    /// Stops it for good. The painter isn't used again.
    func stop() {
        link?.invalidate()
        link = nil
    }

    var isPaused = false {
        didSet {
            link?.isPaused = isPaused || comesAlong
            lastTick = nil
        }
    }

    var flashes: Bool {
        get { weather.flashes }
        set { weather.flashes = newValue }
    }

    // MARK: The game

    /// You took a piece. `strikes`: whether the big strike is ours to bring.
    func pieceFell(strikes: Bool) { weather.pieceFell(strikes: strikes) }

    /// His animal's hoof came down.
    func hoofFell() { weather.hoofFell() }

    // MARK: Time

    /// Holds the painter weakly: a display link keeps its target.
    private final class Ticker: NSObject {
        private weak var painter: BroadcastWeatherPainter?
        init(_ painter: BroadcastWeatherPainter) { self.painter = painter }

        @objc func tick(_ link: CADisplayLink) {
            MainActor.assumeIsolated {
                guard let painter else { return link.invalidate() }
                painter.tick(at: link.targetTimestamp)
            }
        }
    }

    /// Slower and coarser on a hot phone or in Low Power Mode (`PowerPolicy`).
    private func setPace() {
        let least = PuppetPace.pictures(held ? 15 : 24), rate = PuppetPace.pictures(held ? 20 : 30)
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: least, maximum: rate, preferred: rate)
        air.sharpness = held ? 1 : 2
    }

    private func tick(at time: CFTimeInterval) {
        // The screen may already have called for this picture when the painting took its clock over.
        guard !comesAlong else { return }
        // A picture that comes late moves it on by a tenth of a second at the most.
        let seconds = min(0.1, max(0, time - (lastTick ?? time)) * PuppetPace.current)
        lastTick = time
        guard let moment = step(seconds) else { return }
        kit.paint(moment, air: air.metal, glow: glow.metal)
    }

    /// The weather for a living painting's next picture, to be painted along with it
    /// (`PuppetPainter.along`). It stays behind both players, so it has to show them at the very same
    /// moment: a picture late, it would leave a hole in the sky where a hand has just been, and lie over
    /// the fingers where they are now. From the first time it is asked, it goes by the painting's clock.
    /// - Parameter time: the painting's own time, in seconds.
    func companion(at time: Double) -> PuppetKit.Companion? {
        if !comesAlong {
            comesAlong = true
            link?.isPaused = true
            lastTick = nil
        }
        let seconds = min(0.1, max(0, time - (lastTick ?? time)))
        lastTick = time
        guard let moment = step(seconds) else { return nil }
        let kit = self.kit, air = self.air.metal, glow = self.glow.metal
        return { kit.paint(moment, air: air, glow: glow, along: $0) }
    }

    /// Makes what draws this painting's players, before the first picture that needs it (`companion(at:)`).
    func prepare(for painting: PuppetKit) async {
        await kit.prepare(for: painting)
    }

    /// Moves the weather on.
    /// - Returns: what there is to paint now. Nil while it has no place on the screen.
    private func step(_ seconds: Double) -> Kit.Moment? {
        if held != PowerPolicy.shared.isConstrained {
            held.toggle()
            setPace()
        }
        shown = min(1, shown + seconds / 0.9)
        let films = self.films()
        weather.step(seconds, films: films)
        guard air.bounds.width > 1 else { return nil }
        glass.step(seconds, on: pane(films.players), gust: weather.gust, few: held)
        let part = Self.part(of: air.bounds.size)
        return Kit.Moment(weather: weather, glass: glass.lines(part: part), players: films.players, figures: figures?(),
                          part: part, shown: Float(shown))
    }

    /// The glass as it is just now: the screen, what stays clear on it, where the faces are, and
    /// where the two players are in their films.
    private func pane(_ players: [BroadcastShapes.Player]) -> BroadcastGlass.Pane {
        let size = air.bounds.size
        return BroadcastGlass.Pane(size: size, film: BroadcastLayout(size: size).sceneFrame, hall: kit.hall, clear: clear,
                                   table: table, players: kit.shapes.standing(players))
    }

    /// The part of the film a screen of this size shows: x, y, width, height, in the film's pixels.
    static func part(of size: CGSize) -> SIMD4<Float> {
        let layout = BroadcastLayout(size: size)
        let frame = layout.sceneFrame
        return [Float(-frame.minX / layout.scale), Float(-frame.minY / layout.scale),
                Float(size.width / layout.scale), Float(size.height / layout.scale)]
    }
}

// MARK: - What it takes to draw a scene

extension BroadcastWeatherPainter {
    enum Failure: Error {
        case noMetal, noFunction(String), noPicture(String)
    }

    /// The scene's pictures and Metal's side of the drawing. Making one takes a moment (the
    /// shader is compiled when the first scene opens), so it is done away from the main thread.
    final class Kit: @unchecked Sendable {
        let hall: BroadcastHall
        let device: MTLDevice
        let queue: MTLCommandQueue
        let shapes: BroadcastShapes
        /// The players' shape, once for each picture that can be under way, and one more.
        private let who: [MTLTexture]
        /// Two pictures may be under way at a time.
        private let free = DispatchSemaphore(value: 2)
        /// Where the pictures are painted, one after the other. Never on the main thread: a busy
        /// screen can keep the next picture's canvas waiting, for up to a second at a time.
        private let desk = DispatchQueue(label: "broadcast.weather", qos: .userInteractive, autoreleaseFrequency: .workItem)
        /// The desk's own: the players' shape as last laid, and which of `who` holds it.
        private var shape: [UInt8]
        private var turn = 0
        /// Whether it goes over a living painting, and not over films.
        let isForLiving: Bool
        /// The desk's own: draws a living painting's players. Made ahead (`prepare(for:)`), or else with the
        /// first picture that has them.
        private var living: PuppetShape?
        private var livingFailed = false
        private let airPaint: MTLRenderPipelineState
        private let glowPaint: MTLRenderPipelineState
        private let flyingPaint: MTLRenderPipelineState
        private let glassPaint: MTLRenderPipelineState
        /// In the shader's order: the sky, how much of it is ours, the bolts, what else moves, the fires.
        private let pictures: [MTLTexture]
        /// The still, small: what a bead of water on the glass shows of the scene behind it.
        private let plate: MTLTexture?

        /// Metal and the shader, once for the whole app.
        private static let shop: Result<(device: MTLDevice, queue: MTLCommandQueue, library: MTLLibrary), Error> = Result {
            guard let device = PuppetKit.chip, let queue = device.makeCommandQueue() else { throw Failure.noMetal }
            return (device, queue, try device.makeLibrary(source: BroadcastWeatherShader.source, options: nil))
        }

        /// - Parameter living: for a living painting, not for films. There more of the two moves: the
        ///   Hunter's horse tosses its head, so less of them may be painted into what lies behind, and the
        ///   King leans off his throne, so the storm goes right up to it.
        init(_ hall: BroadcastHall, living: Bool = false) throws {
            self.hall = hall
            isForLiving = living
            let (device, queue, library) = try Self.shop.get()
            self.device = device
            self.queue = queue
            guard let shapes = BroadcastShapes(hall: hall) else { throw Failure.noPicture("weather-\(hall.rawValue).shapes") }
            self.shapes = shapes

            func paint(_ vertex: String, _ fragment: String) throws -> MTLRenderPipelineState {
                let plan = MTLRenderPipelineDescriptor()
                plan.vertexFunction = library.makeFunction(name: vertex)
                plan.fragmentFunction = library.makeFunction(name: fragment)
                guard plan.vertexFunction != nil, plan.fragmentFunction != nil else { throw Failure.noFunction("\(vertex), \(fragment)") }
                // A color that is already multiplied by its alpha: with none, it is added light.
                let target = plan.colorAttachments[0]!
                target.pixelFormat = .bgra8Unorm
                target.isBlendingEnabled = true
                target.sourceRGBBlendFactor = .one
                target.sourceAlphaBlendFactor = .one
                target.destinationRGBBlendFactor = .oneMinusSourceAlpha
                target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
                return try device.makeRenderPipelineState(descriptor: plan)
            }
            airPaint = try paint("weatherScreen", hall.weatherScene + "Air")
            glowPaint = try paint("weatherScreen", hall.weatherScene + "Glow")
            flyingPaint = try paint("weatherBit", "weatherBitColor")
            glassPaint = try paint("weatherGlass", "weatherGlassColor")

            let blank = try Self.gray([0], 1, 1, on: device)
            /// A living painting's own picture of it, where there is one.
            func own(_ part: String, _ type: String) -> URL? {
                living ? Bundle.main.url(forResource: "weather-\(hall.rawValue)-\(part)-living", withExtension: type) : nil
            }
            func picture(_ part: String) throws -> MTLTexture {
                guard let url = own(part, "jpg") ?? Bundle.main.url(forResource: "weather-\(hall.rawValue)-\(part)", withExtension: "jpg")
                else { return blank }
                return try Self.picture(url, mask: shapes.mask(part), small: part == "sky", on: device, queue)
            }
            plate = try Bundle.main.url(forResource: hall.plate, withExtension: "jpg").map {
                try Self.picture($0, mask: nil, small: true, longest: 480, on: device, queue)
            }
            guard let bolts = Bundle.main.url(forResource: "weather-bolts", withExtension: "jpg") else { throw Failure.noPicture("weather-bolts") }
            let ours = try own("ours", "png").map { try Self.picture($0, mask: nil, small: false, on: device, queue) }
                ?? shapes.mask("ours").map { try Self.gray($0.pixels, $0.width, $0.height, on: device) }
            pictures = [try picture("sky"),
                        ours ?? blank,
                        try Self.picture(bolts, mask: nil, small: false, on: device, queue),
                        try picture("extra"),
                        try picture("fires")]
            who = try (0..<3).map { _ in try Self.gray(shapes.rest, BroadcastShapes.width, BroadcastShapes.height, on: device) }
            shape = shapes.rest
        }

        /// What there is to paint: the weather at one moment, and who stands before it.
        struct Moment {
            let weather: BroadcastWeather
            /// What lies on the glass (`BroadcastGlass.lines`).
            let glass: [SIMD4<Float>]
            /// Where the two are, by their films.
            let players: [BroadcastShapes.Player]
            /// Where the two are in a living painting, instead.
            let figures: PuppetFigures?
            /// The part of the film on the screen (`BroadcastWeatherPainter.part`).
            let part: SIMD4<Float>
            /// How far the weather has faded in.
            let shown: Float
        }

        /// Paints the next picture and brings it up. A phone that can't keep up skips one.
        func paint(_ moment: Moment, air: CAMetalLayer, glow: CAMetalLayer) {
            guard free.wait(timeout: .now()) == .success else { return }
            desk.async { [self] in
                guard let commands = queue.makeCommandBuffer(), lay(moment, on: air, glow, with: commands) else {
                    free.signal()
                    return
                }
                commands.commit()
            }
        }

        /// Paints the next picture in the commands of a living painting's own, so that both come up
        /// together. For the painting's desk (`PuppetKit.paint`), which sends those commands off for sure.
        /// - Returns: whether it did. A phone that can't keep up skips one.
        func paint(_ moment: Moment, air: CAMetalLayer, glow: CAMetalLayer, along commands: MTLCommandBuffer) -> Bool {
            guard free.wait(timeout: .now()) == .success else { return false }
            return desk.sync {
                let laid = lay(moment, on: air, glow, with: commands)
                if !laid { free.signal() }
                return laid
            }
        }

        /// All of one picture but sending it off. Only on the desk.
        /// - Returns: false when the screen has no canvas for it. Nothing was asked of the chip then.
        private func lay(_ moment: Moment, on air: CAMetalLayer, _ glow: CAMetalLayer, with commands: MTLCommandBuffer) -> Bool {
            let living = moment.figures.flatMap { drawer(of: $0.kit) }
            if living == nil { shapes.lay(moment.players, into: &shape) }
            guard let sky = air.nextDrawable() else { return false }
            let light = glow.nextDrawable()
            turn = (turn + 1) % who.count
            var people: MTLTexture?
            if let living, let figures = moment.figures {
                people = living.draw(figures.items, with: commands)
                if people == nil { show(shapes.rest, on: turn) }
            } else {
                show(shape, on: turn)
            }
            draw(moment.weather, glass: moment.glass, part: moment.part, shown: moment.shown, who: turn, people: people,
                 air: sky.texture, glow: light?.texture, with: commands)
            commands.present(sky)
            if let light { commands.present(light) }
            commands.addCompletedHandler { [free] _ in free.signal() }
            return true
        }

        /// Makes what draws this painting's players. That takes a moment, in which neither the painting
        /// nor the game should have to wait.
        func prepare(for painting: PuppetKit) async {
            await withCheckedContinuation { (made: CheckedContinuation<Void, Never>) in
                desk.async { [self] in
                    _ = drawer(of: painting)
                    made.resume()
                }
            }
        }

        /// Draws this painting's players. Only on the desk. Nil if it can't be made: then they count
        /// as sitting where the still has them.
        private func drawer(of painting: PuppetKit) -> PuppetShape? {
            if living?.kit !== painting, !livingFailed {
                living = try? PuppetShape(kit: painting, shapes: shapes)
                livingFailed = living == nil
            }
            return living
        }

        private static func gray(_ pixels: [UInt8], _ width: Int, _ height: Int, on device: MTLDevice) throws -> MTLTexture {
            let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: width, height: height, mipmapped: false)
            guard let texture = device.makeTexture(descriptor: plan) else { throw Failure.noMetal }
            texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: pixels, bytesPerRow: width)
            return texture
        }

        /// A picture's own numbers, with its mask for its alpha. Nothing is color matched: the phone
        /// shows a film's numbers as they are (measured on a screenshot of the King's hall from Alex's
        /// phone), and what is laid over a film must match it to the last gray.
        /// - Parameters:
        ///   - small: with its smaller versions, for the clouds' soft light.
        ///   - longest: its longer side, when the whole picture is wanted small.
        private static func picture(_ url: URL, mask: (width: Int, height: Int, pixels: [UInt8])?, small: Bool, longest: Int? = nil,
                                    on device: MTLDevice, _ queue: MTLCommandQueue) throws -> MTLTexture {
            let name = url.lastPathComponent
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw Failure.noPicture(name) }
            let whole: CGImage?
            if let longest {
                let shrunk = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: longest] as CFDictionary
                whole = CGImageSourceCreateThumbnailAtIndex(source, 0, shrunk)
            } else {
                whole = CGImageSourceCreateImageAtIndex(source, 0, nil)
            }
            guard let image = whole, let space = image.colorSpace else { throw Failure.noPicture(name) }
            let gray = space.model == .monochrome
            let width = image.width, height = image.height, bytes = gray ? 1 : 4
            var pixels = [UInt8](repeating: 255, count: width * height * bytes)
            let drawn = pixels.withUnsafeMutableBytes { raw -> Bool in
                let info = gray ? CGImageAlphaInfo.none : CGImageAlphaInfo.noneSkipLast
                guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                              bytesPerRow: width * bytes, space: space, bitmapInfo: info.rawValue) else { return false }
                context.interpolationQuality = .none
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            guard drawn else { throw Failure.noPicture(name) }
            if gray { return try Self.gray(pixels, width, height, on: device) }
            if let mask, mask.width == width, mask.height == height {
                for i in mask.pixels.indices { pixels[i * 4 + 3] = mask.pixels[i] }
            }
            let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: small)
            guard let texture = device.makeTexture(descriptor: plan) else { throw Failure.noMetal }
            texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: pixels, bytesPerRow: width * 4)
            if small, let commands = queue.makeCommandBuffer(), let shrink = commands.makeBlitCommandEncoder() {
                shrink.generateMipmaps(for: texture)
                shrink.endEncoding()
                commands.commit()
                // Over a living painting it is read in the painting's own commands, from another queue
                // (`paint(_:air:glow:along:)`): it is ready before that.
                commands.waitUntilCompleted()
            }
            return texture
        }

        /// The players' shape for the next picture.
        func show(_ shape: [UInt8], on turn: Int) {
            who[turn].replace(region: MTLRegionMake2D(0, 0, BroadcastShapes.width, BroadcastShapes.height), mipmapLevel: 0,
                              withBytes: shape, bytesPerRow: BroadcastShapes.width)
        }

        /// One picture of the weather, and of what lies on the glass in front of it.
        /// - Parameters:
        ///   - turn: which of `who` has the players' shape.
        ///   - people: a living painting's players (`PuppetShape`), in place of that one.
        func draw(_ weather: BroadcastWeather, glass: [SIMD4<Float>] = [], part: SIMD4<Float>, shown: Float, who turn: Int,
                  people: MTLTexture? = nil, air: MTLTexture, glow: MTLTexture?, with commands: MTLCommandBuffer) {
            let now = weather.now(part: part)
            let size = MemoryLayout<SIMD4<Float>>.stride
            var shown = shown

            func layer(_ texture: MTLTexture) -> MTLRenderCommandEncoder? {
                let pass = MTLRenderPassDescriptor()
                pass.colorAttachments[0].texture = texture
                pass.colorAttachments[0].loadAction = .clear
                pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
                pass.colorAttachments[0].storeAction = .store
                guard let paint = commands.makeRenderCommandEncoder(descriptor: pass) else { return nil }
                paint.setVertexBytes(now, length: size * now.count, index: 0)
                paint.setFragmentBytes(now, length: size * now.count, index: 0)
                paint.setFragmentBytes(&shown, length: MemoryLayout<Float>.size, index: 1)
                return paint
            }

            if let glow, let paint = layer(glow) {
                paint.setRenderPipelineState(glowPaint)
                paint.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                paint.endEncoding()
            }
            guard let paint = layer(air) else { return }
            for (i, picture) in (pictures + [people ?? who[turn]]).enumerated() { paint.setFragmentTexture(picture, index: i) }
            paint.setRenderPipelineState(airPaint)
            paint.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            paint.setRenderPipelineState(flyingPaint)
            for flock in weather.flying {
                let group = [flock.how, flock.from, flock.go]
                paint.setVertexBytes(group, length: size * group.count, index: 1)
                paint.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: flock.count)
            }
            if let plate, !glass.isEmpty {
                paint.setRenderPipelineState(glassPaint)
                // After the pictures and the players' shape.
                paint.setFragmentTexture(plate, index: pictures.count + 1)
                paint.setVertexBytes(glass, length: size * glass.count, index: 1)
                paint.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: glass.count / 3)
            }
            paint.endEncoding()
        }
    }
}

// MARK: - On the screen

/// A see-through layer that Metal draws into. It takes no touches.
final class BroadcastWeatherSurface: UIView {
    /// How many pixels it draws for each point, at the most.
    var sharpness: CGFloat {
        didSet { if sharpness != oldValue { setNeedsLayout() } }
    }

    override class var layerClass: AnyClass { CAMetalLayer.self }
    var metal: CAMetalLayer { layer as! CAMetalLayer }

    init(sharpness: CGFloat) {
        self.sharpness = sharpness
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isOpaque = false
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func start(on device: MTLDevice) {
        metal.device = device
        metal.pixelFormat = .bgra8Unorm
        // The films' numbers and a picture's look the same on the phone, so nothing is converted.
        metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metal.framebufferOnly = true
        metal.isOpaque = false
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = min(sharpness, max(1, traitCollection.displayScale))
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        if size.width >= 1, size.height >= 1, metal.drawableSize != size { metal.drawableSize = size }
    }
}

/// One of the weather's layers inside SwiftUI.
struct BroadcastWeatherLayer: UIViewRepresentable {
    let surface: BroadcastWeatherSurface

    func makeUIView(context: Context) -> BroadcastWeatherSurface { surface }
    func updateUIView(_ surface: BroadcastWeatherSurface, context: Context) {}
}
