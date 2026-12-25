import Foundation
import Metal

/// Both players of a living painting at one moment, for whoever has to stay behind them: the weather
/// (`BroadcastWeatherPainter`). Films have their players' shapes traced beforehand
/// (`BroadcastShapes`); here everybody leans and reaches as the game goes, so their shape is drawn
/// from the painting's own items.
struct PuppetFigures {
    let kit: PuppetKit
    /// What the painting's latest picture was drawn from (`PuppetScene.frame(at:)`).
    let items: [PuppetItem]
}

/// Draws where both players, their hands and their animals are: a small picture of the whole
/// painting, as large as the films' shapes and read the same way: white where they are, black where
/// they are not, half gray at an edge.
///
/// - While everybody is at rest it is the still's own mask, to the gray: what each body, painted arm
///   and animal has of that mask moves along with its picture (`PuppetCover`).
/// - An arm that is out, and its hand, hide what they cover.
/// - In the Hunter's camp the weather paints the whole wood anew, his table too, with the pieces of
///   the still. The real game is played there, so there the table and its pieces hide it as well.
///
/// The graphics chip draws it in the weather's own round, just before the weather that reads it: no
/// waiting, nothing read back, no second clock. It belongs to the weather's desk alone.
final class PuppetShape: @unchecked Sendable {
    let kit: PuppetKit
    /// Its place among what is drawn: no texture of the kit's has this number.
    private static let still = -1
    private static let lies: SIMD4<Float> = {
        let whole = PuppetDrawList.placement(frame: (x: 0, y: 0, width: 1, height: 1), view: (width: 1, height: 1))
        return [whole.scaleX, whole.scaleY, whole.offsetX, whole.offsetY]
    }()
    /// The still's own mask, and what of it never moves.
    private let mask: MTLTexture
    private let fixed: MTLTexture
    private let canvas: MTLTexture
    /// Whether the weather's own picture lies over the table here.
    private let overTable: Bool
    private let stillPaint: MTLRenderPipelineState
    private let paintedPaint: MTLRenderPipelineState
    private let wholePaint: MTLRenderPipelineState
    /// Used again and again, so that drawing asks for no new memory: one sheet for each picture of
    /// the weather that can be under way, and one more.
    private var corners: [Float] = []
    private var draws: [PuppetDraw] = []
    private var sheets: [MTLBuffer]
    private var turn = 0

    /// Takes a moment: made away from the main thread.
    /// - Parameter shapes: the hall's own masks.
    init(kit: PuppetKit, shapes: BroadcastShapes) throws {
        self.kit = kit
        let width = BroadcastShapes.width, height = BroadcastShapes.height
        let (device, _, library) = try PuppetKit.shop.get()

        var fixed = PuppetCover.still(rest: shapes.rest, covered: kit.covered, width: width, height: height)
        let table = Self.table(of: kit.hall, playedIn: kit.playArea)
        overTable = Self.isPaintedOver(table, by: shapes.mask("ours"))
        if overTable {
            let small = Double(width) / Double(BroadcastLayout.scene.width)
            PuppetCover.add(box: (x: table.minX * small, y: table.minY * small, width: table.width * small, height: table.height * small),
                            soft: 3, to: &fixed, width: width, height: height)
        }

        func texture(_ pixels: [UInt8]?) throws -> MTLTexture {
            let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: width, height: height, mipmapped: false)
            // The canvas is the chip's own; the other two are only read.
            plan.usage = pixels == nil ? [.renderTarget, .shaderRead] : .shaderRead
            if pixels == nil { plan.storageMode = .private }
            guard let texture = device.makeTexture(descriptor: plan) else { throw PuppetKit.Failure.noMetal }
            if let pixels {
                texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: pixels, bytesPerRow: width)
            }
            return texture
        }
        mask = try texture(shapes.rest)
        self.fixed = try texture(fixed)
        canvas = try texture(nil)

        func paint(_ fragment: String) throws -> MTLRenderPipelineState {
            let plan = MTLRenderPipelineDescriptor()
            plan.vertexFunction = library.makeFunction(name: "puppetCorner")
            plan.fragmentFunction = library.makeFunction(name: fragment)
            guard plan.vertexFunction != nil, plan.fragmentFunction != nil else { throw PuppetKit.Failure.noFunction(fragment) }
            let target = plan.colorAttachments[0]!
            target.pixelFormat = .r8Unorm
            target.isBlendingEnabled = true
            target.sourceRGBBlendFactor = .one
            target.sourceAlphaBlendFactor = .one
            target.destinationRGBBlendFactor = .oneMinusSourceAlpha
            target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try device.makeRenderPipelineState(descriptor: plan)
        }
        stillPaint = try paint("puppetHidesStill")
        paintedPaint = try paint("puppetHidesPainted")
        wholePaint = try paint("puppetHidesWhole")

        let room = 8_192 * PuppetDrawList.floatsPerVertex * MemoryLayout<Float>.stride
        sheets = try (0..<3).map { _ -> MTLBuffer in
            guard let sheet = device.makeBuffer(length: room, options: .storageModeShared) else { throw PuppetKit.Failure.noMetal }
            return sheet
        }
    }

    /// The little board with its pieces, the still's and the real game's, in the painting's pixels.
    /// What stands higher than the still's pieces hides the weather by its own picture.
    static func table(of hall: BroadcastHall, playedIn area: CGRect) -> CGRect {
        let still = hall.table
        let left = min(still.minX, area.minX), right = max(still.maxX, area.maxX)
        return CGRect(x: left, y: still.minY, width: right - left, height: max(still.maxY, area.maxY) - still.minY)
    }

    /// Whether the weather's own picture covers most of a box of the painting.
    static func isPaintedOver(_ box: CGRect, by ours: (width: Int, height: Int, pixels: [UInt8])?) -> Bool {
        guard let ours, ours.width > 1, ours.height > 1, ours.pixels.count == ours.width * ours.height else { return false }
        let wide = Double(ours.width) / Double(BroadcastLayout.scene.width), high = Double(ours.height) / Double(BroadcastLayout.scene.height)
        var sum = 0, count = 0
        for y in stride(from: max(0, Int(box.minY * high)), to: min(ours.height, Int(box.maxY * high)), by: 2) {
            for x in stride(from: max(0, Int(box.minX * wide)), to: min(ours.width, Int(box.maxX * wide)), by: 2) {
                sum += Int(ours.pixels[y * ours.width + x])
                count += 1
            }
        }
        return count > 0 && sum > count * 127
    }

    /// Draws them as they are in these items.
    /// - Returns: their shape, ready for whatever comes later in the same commands. Nil when it can't
    ///   be drawn; then the still's mask has to do.
    func draw(_ items: [PuppetItem], with commands: MTLCommandBuffer) -> MTLTexture? {
        PuppetDrawList.buildShape(items, art: kit.art, still: Self.still, pieces: overTable, vertices: &corners, draws: &draws)
        let bytes = corners.count * MemoryLayout<Float>.stride
        turn = (turn + 1) % sheets.count
        if sheets[turn].length < bytes {
            guard let larger = kit.device.makeBuffer(length: bytes + bytes / 2, options: .storageModeShared) else { return nil }
            sheets[turn] = larger
        }
        let sheet = sheets[turn]
        corners.withUnsafeBytes { raw in
            if let from = raw.baseAddress { sheet.contents().copyMemory(from: from, byteCount: raw.count) }
        }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = canvas
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let brush = commands.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        var lies = Self.lies
        brush.setVertexBuffer(sheet, offset: 0, index: 0)
        brush.setVertexBytes(&lies, length: MemoryLayout<SIMD4<Float>>.stride, index: 1)
        brush.setFragmentTexture(mask, index: 1)
        for draw in draws {
            if draw.texture == Self.still {
                brush.setRenderPipelineState(stillPaint)
                brush.setFragmentTexture(fixed, index: 0)
            } else {
                brush.setFragmentTexture(kit.textures[draw.texture], index: 0)
                if var cut = draw.cut {
                    brush.setRenderPipelineState(paintedPaint)
                    brush.setFragmentBytes(&cut, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
                } else {
                    brush.setRenderPipelineState(wholePaint)
                }
            }
            brush.drawIndexedPrimitives(type: .triangle, indexCount: draw.indexCount, indexType: .uint16, indexBuffer: kit.numbers,
                                        indexBufferOffset: draw.indexStart * MemoryLayout<UInt16>.stride, instanceCount: 1,
                                        baseVertex: draw.baseVertex, baseInstance: 0)
        }
        brush.endEncoding()
        return canvas
    }
}
