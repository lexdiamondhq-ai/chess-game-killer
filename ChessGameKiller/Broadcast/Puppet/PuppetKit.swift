import CoreGraphics
import Foundation
import ImageIO
import Metal
import QuartzCore

/// One hall's living painting, ready to draw: the scene itself (`PuppetScene`, from the kit's rig
/// and pieces), its pictures on the graphics chip, and Metal's side of the drawing.
///
/// The kit's files lie flat in the app (`Broadcast/Puppet/Kits`): `puppet-<hall>-rig.json`,
/// `puppet-<hall>-pieces.json`, `puppet-<hall>-plate.jpg` and one `puppet-<hall>-<item>.png` for
/// every picture the scene can name (an animal without see-through parts may be a `.jpg`). What the two
/// feel when a game is over is in little films, `puppet-<hall>-<side>-<lost or won>.mp4` (`PuppetFilm`):
/// those are only opened when a game ends.
///
/// Making one reads some forty pictures and, the first time, compiles the shader, so it is done
/// away from the main thread (`PuppetShow`). It is let go when the game leaves the screen, and
/// its pictures with it.
final class PuppetKit: @unchecked Sendable {
    enum Failure: Error {
        case noMetal, noFunction(String), noFile(String), noPicture(String)
    }

    /// Whether the hall's kit is in the app: its rig, its pieces and its plate.
    static func isInBundle(_ hall: BroadcastHall, _ bundle: Bundle = .main) -> Bool {
        [("rig", "json"), ("pieces", "json"), ("plate", "jpg")].allSatisfy {
            bundle.url(forResource: name(hall, $0.0), withExtension: $0.1) != nil
        }
    }

    /// A kit file's name without its ending: "puppet-cub-rig".
    static func name(_ hall: BroadcastHall, _ item: String) -> String { "puppet-\(hall.rawValue)-\(item)" }

    let hall: BroadcastHall
    let device: MTLDevice
    private let queue: MTLCommandQueue
    /// The scene. Made here with the kit; from then on it is the main thread's alone
    /// (`PuppetPainter`, `PuppetDirector`).
    let scene: PuppetScene
    /// The part of the painting the game is played in, in its pixels (`PuppetScene.playArea`).
    let playArea: CGRect
    /// Every picture, and every little film, by the name the scene calls it.
    let art: [String: PuppetArt]
    let textures: [MTLTexture]
    let films: [PuppetFilm]
    /// The clean plate's place among the textures.
    private let plate: Int
    /// The corners' numbers of every triangle: the four-cornered picture's first, then each mesh's painted
    /// cells. `list` has the same for the graphics chip.
    let numbers: [UInt16]
    let list: MTLBuffer
    /// How much of each place in the painting its moving parts cover while everybody is at rest, as
    /// small as the weather's own masks (`BroadcastShapes`): what the players' shape needs (`PuppetShape`).
    let covered: [UInt8]
    private let platePaint: MTLRenderPipelineState
    private let overPaint: MTLRenderPipelineState
    private let filmPaint: MTLRenderPipelineState
    /// At how many places of each pixel the chip looks. Where a sheet folds over (a bent elbow, a cloak
    /// that gives way), its edge is a triangle's and not its picture's own soft one: looked at only
    /// once a pixel, it would be a tiny stair that crawls as the arm moves. Every chip can do four.
    private static let looks = 4
    /// Two pictures may be under way at a time.
    private let free = DispatchSemaphore(value: 2)
    /// Where the pictures are painted, one after the other. Never on the main thread: a busy
    /// screen can keep the next picture's canvas waiting.
    private let desk = DispatchQueue(label: "broadcast.puppet", qos: .userInteractive, autoreleaseFrequency: .workItem)
    /// The desk's own: what is drawn at this moment, and the sheets the chip reads it from.
    private var moment = PuppetMoment()
    private var sheets: PuppetSheets
    /// The desk's own, too: what a picture is painted on before it goes to the screen (`roughCanvas(like:)`).
    private var rough: MTLTexture?

    /// The graphics chip. The weather over a living painting reads the painting's own pictures
    /// (`PuppetShape`), so both must have asked for the very same one.
    static let chip = MTLCreateSystemDefaultDevice()

    /// Metal and the shader, once for the whole app.
    static let shop: Result<(device: MTLDevice, queue: MTLCommandQueue, library: MTLLibrary), Error> = Result {
        guard let device = chip, let queue = device.makeCommandQueue() else { throw Failure.noMetal }
        return (device, queue, try device.makeLibrary(source: PuppetShader.source, options: nil))
    }

    /// - Parameter playerColor: "w" or "b": whose pieces your challenger moves.
    init(_ hall: BroadcastHall, playerColor: Character, bundle: Bundle = .main) throws {
        self.hall = hall
        let (device, queue, library) = try Self.shop.get()
        self.device = device
        self.queue = queue

        func file(_ item: String, _ type: String) throws -> URL {
            guard let url = bundle.url(forResource: Self.name(hall, item), withExtension: type) else { throw Failure.noFile(Self.name(hall, item)) }
            return url
        }
        let decoder = JSONDecoder()
        let rig = try decoder.decode(PuppetRig.self, from: Data(contentsOf: file("rig", "json")))
        let pieces = try decoder.decode(PuppetPieces.self, from: Data(contentsOf: file("pieces", "json")))
        // The scene takes a sound rig for granted: one that is not must never be staged.
        guard rig.isSound else { throw Failure.noFile(Self.name(hall, "rig")) }
        guard pieces.isSound else { throw Failure.noFile(Self.name(hall, "pieces")) }
        let scene = PuppetScene(rig: rig, pieces: pieces, playerColor: playerColor)
        self.scene = scene
        let area = scene.playArea()
        playArea = CGRect(x: area.x, y: area.y, width: area.w, height: area.h)

        // The pictures: the plate first, then every picture of this hall's kit.
        var textures: [MTLTexture] = [try Self.texture(Self.pixels(of: file("plate", "jpg")), on: device)]
        var art: [String: PuppetArt] = [:]
        var numbers = PuppetDrawList.quad
        var covered = [UInt8](repeating: 0, count: BroadcastShapes.width * BroadcastShapes.height)
        let meshes = scene.meshInfo(), whole = Set(scene.spriteNames())
        let resting = Set(scene.frame(at: 0, alive: false).map(\.name))
        let prefix = Self.name(hall, "")
        var files: [URL] = bundle.urls(forResourcesWithExtension: "png", subdirectory: nil) ?? []
        files += bundle.urls(forResourcesWithExtension: "jpg", subdirectory: nil) ?? []
        files = files.filter { $0.lastPathComponent.hasPrefix(prefix) }
        files.removeAll { $0.lastPathComponent == prefix + "plate.jpg" }
        files.sort { $0.lastPathComponent < $1.lastPathComponent }
        for url in files {
            // The phone may have been turned back meanwhile.
            try Task.checkCancellation()
            let item = String(url.deletingPathExtension().lastPathComponent.dropFirst(prefix.count))
            let picture = try Self.pixels(of: url)
            var entry = PuppetArt(texture: textures.count, width: Double(picture.width), height: Double(picture.height))
            if let mesh = meshes[item] {
                entry.cell = mesh.cell
                entry.cols = mesh.cols
                entry.rows = mesh.rows
                entry.left = mesh.box.x
                entry.top = mesh.box.y
                let painted = PuppetDrawList.paintedCells(rgba: picture.bytes, width: picture.width, height: picture.height,
                                                          cell: mesh.cell, cols: mesh.cols, rows: mesh.rows)
                let triangles = PuppetDrawList.indices(cols: mesh.cols, rows: mesh.rows, painted: painted)
                entry.indexStart = numbers.count
                entry.indexCount = triangles.count
                numbers.append(contentsOf: triangles)
            }
            // A hand has both: it is drawn whole, or bent on its grid while it turns into another.
            if meshes[item] == nil || whole.contains(item) {
                let anchor = scene.spriteAnchor(item)
                entry.anchorX = anchor.x
                entry.anchorY = anchor.y
            }
            entry.hides = PuppetCover(item, in: hall)
            if resting.contains(item), entry.hides == .whole || entry.hides == .painted {
                PuppetCover.lay(rgba: picture.bytes, width: picture.width, height: picture.height,
                                left: Int(entry.left.rounded()), top: Int(entry.top.rounded()),
                                into: &covered, mapWidth: BroadcastShapes.width, mapHeight: BroadcastShapes.height)
            }
            textures.append(try Self.texture(picture, on: device))
            art[item] = entry
        }
        // The little films. One that is not there is not in `art`, and then his puppet shows what he feels as well
        // as it can (`PuppetProjector`).
        var films: [PuppetFilm] = []
        for film in scene.films() {
            guard let url = bundle.url(forResource: Self.name(hall, film.film), withExtension: "mp4") else { continue }
            var entry = PuppetArt(texture: films.count, width: film.box[2], height: film.box[3])
            (entry.cols, entry.rows) = film.cells
            entry.film = PuppetArt.Film(fps: film.fps, pictures: film.pictures)
            // Of a film of his face the rim is soft, and his body, which it lies on, hides the weather already.
            entry.hides = film.on == nil ? .whole : .nothing
            let triangles = PuppetDrawList.indices(cols: entry.cols, rows: entry.rows,
                                                   painted: [Bool](repeating: true, count: entry.cols * entry.rows))
            entry.indexStart = numbers.count
            entry.indexCount = triangles.count
            numbers.append(contentsOf: triangles)
            films.append(PuppetFilm(url, film: film, on: device))
            art[film.film] = entry
        }
        // A kit with a picture missing would show a player without his body, or a move without
        // its piece: better the still. Shut eyes or an animal that is not there is simply not drawn.
        let needed = (Array(meshes.keys) + scene.spriteNames()).filter { !PuppetScene.canDoWithout($0) }
        if let missing = needed.sorted().first(where: { art[$0] == nil }) { throw Failure.noPicture(Self.name(hall, missing)) }
        self.textures = textures
        self.films = films
        self.art = art
        self.covered = covered
        plate = 0

        // Smaller versions of every picture, for where it is drawn small.
        if let commands = queue.makeCommandBuffer(), let shrink = commands.makeBlitCommandEncoder() {
            for texture in textures where texture.mipmapLevelCount > 1 { shrink.generateMipmaps(for: texture) }
            shrink.endEncoding()
            commands.commit()
            // Two queues read them (`paint` here, and the weather's `PuppetShape`): they are ready before either does.
            commands.waitUntilCompleted()
        }

        guard let list = device.makeBuffer(bytes: numbers, length: numbers.count * MemoryLayout<UInt16>.stride, options: .storageModeShared) else {
            throw Failure.noMetal
        }
        self.numbers = numbers
        self.list = list
        sheets = try PuppetSheets(on: device, corners: 16_384)

        func paint(_ fragment: String, over: Bool) throws -> MTLRenderPipelineState {
            let plan = MTLRenderPipelineDescriptor()
            plan.vertexFunction = library.makeFunction(name: "puppetCorner")
            plan.fragmentFunction = library.makeFunction(name: fragment)
            guard plan.vertexFunction != nil, plan.fragmentFunction != nil else { throw Failure.noFunction(fragment) }
            plan.rasterSampleCount = Self.looks
            let target = plan.colorAttachments[0]!
            target.pixelFormat = .bgra8Unorm
            target.isBlendingEnabled = over
            if over {
                // A color that is already multiplied by its alpha, laid over what is there.
                target.sourceRGBBlendFactor = .one
                target.sourceAlphaBlendFactor = .one
                target.destinationRGBBlendFactor = .oneMinusSourceAlpha
                target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try device.makeRenderPipelineState(descriptor: plan)
        }
        platePaint = try paint("puppetPlate", over: false)
        overPaint = try paint("puppetPaint", over: true)
        filmPaint = try paint("puppetFilm", over: true)
    }

    /// A picture's pixels, four bytes each, its color already multiplied by how solid it is: what
    /// the blending wants. Drawn in the picture's own colors, so its numbers stay as they are
    /// (the phone shows them that way too).
    private static func pixels(of url: URL) throws -> (bytes: [UInt8], width: Int, height: Int) {
        let name = url.lastPathComponent
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw Failure.noPicture(name) }
        let width = image.width, height = image.height
        guard width > 0, height > 0 else { throw Failure.noPicture(name) }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let own = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil }
        let spaces = [own, CGColorSpace(name: CGColorSpace.sRGB)].compactMap { $0 }
        let drawn = bytes.withUnsafeMutableBytes { raw -> Bool in
            for space in spaces {
                guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                              bytesPerRow: width * 4, space: space,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
                context.interpolationQuality = .none
                context.setBlendMode(.copy)
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            return false
        }
        guard drawn else { throw Failure.noPicture(name) }
        return (bytes, width, height)
    }

    private static func texture(_ picture: (bytes: [UInt8], width: Int, height: Int), on device: MTLDevice) throws -> MTLTexture {
        let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: picture.width, height: picture.height, mipmapped: true)
        guard let texture = device.makeTexture(descriptor: plan) else { throw Failure.noMetal }
        texture.replace(region: MTLRegionMake2D(0, 0, picture.width, picture.height), mipmapLevel: 0,
                        withBytes: picture.bytes, bytesPerRow: picture.width * 4)
        return texture
    }

    /// Something that comes up together with one of the painting's pictures: it paints on canvases of its
    /// own, in the picture's own commands, and says whether it did.
    typealias Companion = (MTLCommandBuffer) -> Bool

    /// Paints the next picture and brings it up. A phone that can't keep up skips one.
    /// - Parameters:
    ///   - items: what the scene shows at this moment (`PuppetScene.frame(at:)`).
    ///   - lies: where the painting lies in the view (`PuppetDrawList.placement`).
    ///   - along: what comes up with it. If this picture is skipped, so is that.
    /// - Returns: whether this picture is being painted.
    @discardableResult
    func paint(_ items: [PuppetItem], lies: SIMD4<Float>, on surface: CAMetalLayer, along: Companion? = nil) -> Bool {
        guard free.wait(timeout: .now()) == .success else { return false }
        desk.async { [self] in
            PuppetDrawList.build(items, art: art, numbers: numbers, plate: plate, into: &moment)
            guard let canvas = surface.nextDrawable(), let rough = roughCanvas(like: canvas.texture),
                  let commands = queue.makeCommandBuffer(), let sheet = sheets.write(moment) else {
                free.signal()
                return
            }

            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = rough
            pass.colorAttachments[0].resolveTexture = canvas.texture
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            pass.colorAttachments[0].storeAction = .multisampleResolve
            guard let brush = commands.makeRenderCommandEncoder(descriptor: pass) else {
                free.signal()
                return
            }
            var lies = lies
            brush.setVertexBuffer(sheet.memory, offset: 0, index: 0)
            brush.setVertexBytes(&lies, length: MemoryLayout<SIMD4<Float>>.stride, index: 1)
            var onPlate: Bool?
            var shown = -1
            for draw in moment.draws {
                if let picture = draw.picture {
                    guard let shows = films[draw.texture].take(picture, until: commands) else { continue }
                    brush.setRenderPipelineState(filmPaint)
                    brush.setFragmentTexture(shows.light, index: 0)
                    brush.setFragmentTexture(shows.color, index: 1)
                    sheet.draw(draw, list: list, with: brush)
                    (onPlate, shown) = (nil, -1)
                    continue
                }
                let isPlate = draw.texture == plate
                if isPlate != onPlate {
                    brush.setRenderPipelineState(isPlate ? platePaint : overPaint)
                    onPlate = isPlate
                }
                if draw.texture != shown {
                    brush.setFragmentTexture(textures[draw.texture], index: 0)
                    shown = draw.texture
                }
                sheet.draw(draw, list: list, with: brush)
            }
            brush.endEncoding()
            commands.present(canvas)
            // From here on nothing can keep these commands from being sent off.
            _ = along?(commands)
            // Last of all, so what comes along has given back its own place when the next picture may start.
            commands.addCompletedHandler { [free] _ in free.signal() }
            commands.commit()
        }
        return true
    }

    /// A canvas as large as the screen's with a color for each of a pixel's `looks`, which the chip mixes
    /// into one when the picture is done. It never leaves the chip, so on a phone it takes no memory.
    private func roughCanvas(like canvas: MTLTexture) -> MTLTexture? {
        if let rough, rough.width == canvas.width, rough.height == canvas.height { return rough }
        let plan = MTLTextureDescriptor()
        plan.textureType = .type2DMultisample
        plan.pixelFormat = canvas.pixelFormat
        plan.width = canvas.width
        plan.height = canvas.height
        plan.sampleCount = Self.looks
        plan.usage = .renderTarget
        #if targetEnvironment(simulator)
        plan.storageMode = .private
        #else
        plan.storageMode = .memoryless
        #endif
        rough = device.makeTexture(descriptor: plan)
        return rough
    }
}
