import ChessKit
import Foundation
import SceneKit
import UIKit

/// The sets made in Blender: six meshes each, their finishes, the stone squares and the
/// studio light. Loaded once and shared by every 3D board; each look's finishes are made the
/// first time a board in that look is drawn.
///
/// The meshes come from the asset catalog, written by the Blender export script in
/// scripts/sculpted: `sculpted-pieces` is the classic carved set, and a look can name another
/// (the black-and-gold gilded set), loaded the first time a board in that look is drawn. Sizes are in squares,
/// with y up, the piece's foot at the origin and black's side of the board toward -z.
final class SculptedAssets {
    static let shared = SculptedAssets()

    /// What a part of a piece is made of.
    enum Finish: UInt8 {
        case body = 0, metal = 1, gem = 2, pearl = 3
        /// The floor inside the rook's tower, which the studio light never reaches.
        case shade = 4
        /// The long cross of the first kings: the ivory king's in its own stone, the dark king's in
        /// metal. The crowned king's cross is plain metal; a set exported before it still reads this.
        case cross = 5
    }

    struct Part {
        let finish: Finish
        let geometry: SCNGeometry
    }

    /// Each kind's parts in the classic set: the turned body, then its platinum, sapphires and pearls.
    let parts: [Piece.Kind: [Part]]
    /// How tall each kind stands, in squares. The sets share their heights.
    let heights: [Piece.Kind: Float]

    /// Every set loaded so far, by asset name.
    private var sets: [String: [Piece.Kind: [Part]]] = [:]
    private var templates: [String: SCNNode] = [:]
    private var materials: [String: SCNMaterial] = [:]
    /// The Heirloom Set's bodies and the measurements its parts are placed by (SculptedHeirloom.swift).
    var heirloomMaterials: [String: SCNMaterial] = [:]
    var silhouettes: [String: PieceSilhouette] = [:]

    init(assetName: String = "sculpted-pieces") {
        let parts = Self.loadMeshes(named: assetName) ?? [:]
        var heights: [Piece.Kind: Float] = [:]
        for (kind, list) in parts {
            heights[kind] = list.map { Float($0.geometry.boundingBox.max.y) }.max() ?? 1
        }
        self.parts = parts
        self.heights = heights
        sets[assetName] = parts
    }

    /// True when all six pieces loaded. The board falls back to the flat look otherwise.
    var isLoaded: Bool { parts.count == 6 }

    /// The set a look plays with. A set that is missing or incomplete falls back to the classic one.
    func parts(for look: SculptedLook) -> [Piece.Kind: [Part]] {
        if let set = sets[look.pieces] { return set }
        let loaded = Self.loadMeshes(named: look.pieces).flatMap { $0.count == 6 ? $0 : nil } ?? parts
        sets[look.pieces] = loaded
        return loaded
    }

    func height(of kind: Piece.Kind) -> Float {
        heights[kind] ?? 1
    }

    /// A new piece: one child node per part, sharing geometry and materials with every
    /// other piece of the same kind, color and look.
    func makePiece(_ kind: Piece.Kind, color: Piece.Color, look: SculptedLook) -> SCNNode {
        let key = "\(look.name)-\(color.rawValue)\(kind)"
        if let template = templates[key] { return template.clone() }
        let node = SCNNode()
        for part in parts(for: look)[kind] ?? [] {
            guard let geometry = part.geometry.copy() as? SCNGeometry else { continue }
            geometry.materials = [material(part.finish, for: color, look: look)]
            let child = SCNNode(geometry: geometry)
            child.categoryBitMask = SculptedBoardScene.pieceCategory
            node.addChildNode(child)
        }
        templates[key] = node
        return node.clone()
    }

    // MARK: Finishes

    /// Ivory or ebony for the body and its shade. The gems are the same on both sides; the metal and
    /// pearls too, unless the look darkens them on the ivory (`ivoryMetal`, `ivoryPearl`).
    func material(_ finish: Finish, for color: Piece.Color, look: SculptedLook) -> SCNMaterial {
        if finish == .cross { return material(color == .white ? .body : .metal, for: color, look: look) }
        let darkMarks = color == .white && ((finish == .metal && look.ivoryMetal != nil) || (finish == .pearl && look.ivoryPearl != nil))
        let sided = finish == .body || finish == .shade || darkMarks
        let key = "\(look.name)-" + (sided ? "\(finish)-\(color.rawValue)" : "\(finish)")
        if let cached = materials[key] { return cached }
        let made: SCNMaterial
        switch finish {
        case .body where color == .white:
            made = Self.pbr(look.ivory, polish: look.ivoryPolish, metalness: look.ivoryMetalness)
            var surface = look.ivoryEdge > 0 ? Self.edgeShading(look.ivoryEdge) : ""
            if look.nacre > 0 { surface += Self.nacreShading(look.nacre) }
            if !surface.isEmpty { made.shaderModifiers = [.surface: surface] }
            Self.finishBody(made, glow: look.ivoryGlow, clarity: look.clarity)
        case .body:
            made = Self.pbr(look.ebony, polish: look.ebonyPolish, metalness: look.ebonyMetalness)
            if look.nacre > 0 { made.shaderModifiers = [.surface: Self.nacreShading(look.nacre)] }
            Self.finishBody(made, glow: look.ebonyGlow, clarity: look.clarity, smoked: true)
        case .metal where darkMarks:
            made = Self.pbr(look.ivoryMetal ?? look.platinum, roughness: 0.28, metalness: look.ivoryMarkMetalness, coat: 0.6, coatRoughness: 0.05)
        case .pearl where darkMarks:
            made = Self.pbr(look.ivoryPearl ?? look.pearl, roughness: 0.15, coat: 1, coatRoughness: 0.03)
        case .metal:
            made = Self.pbr(look.platinum, roughness: look.metalRoughness, metalness: 1)
            if let glow = look.metalGlow { made.emission.contents = glow }
        case .gem:
            made = Self.pbr(look.sapphire, roughness: 0.06, metalness: 0.35, coat: 1, coatRoughness: 0.02)
            if let glow = look.gemGlow { made.emission.contents = glow }
        case .pearl:
            made = Self.pbr(look.pearl, roughness: 0.2, coat: 1, coatRoughness: 0.05)
        case .cross:
            made = Self.pbr(look.platinum, roughness: look.metalRoughness, metalness: 1)  // never reached: see above
        case .shade:
            // Matte and dark: the scene has no ambient occlusion, so the rook's well would light up like its top.
            made = Self.pbr(color == .white ? look.ivoryShade : look.ebonyShade, roughness: 0.7)
        }
        materials[key] = made
        return made
    }

    /// The stone squares: the baked marble with a polished coat. `calm` softens the veins, for
    /// the flat game board, where they fought the pieces for the eye (Alex's pick C, 2026-12-07).
    func squaresMaterial(_ look: SculptedLook, calm: Bool = false) -> SCNMaterial {
        let material = Self.pbr(.white, roughness: look.stoneRoughness, coat: look.stoneCoat, coatRoughness: 0.05)
        let picture = calm ? calmSquares(look.squares) : UIImage(named: look.squares)
        material.diffuse.contents = picture ?? UIColor(white: 0.45, alpha: 1)
        material.diffuse.mipFilter = .linear
        material.diffuse.maxAnisotropy = 8
        return material
    }

    /// How far the calm squares lean toward each square's own even color: a little under half,
    /// so the veins stay, only quieter.
    static let calmVeins: CGFloat = 0.45

    private var calmCache: [String: UIImage] = [:]

    /// The squares' picture with its veins softened: each square drawn over with its own average
    /// color at `calmVeins`, so the marble stays marble but stops competing with the pieces.
    func calmSquares(_ name: String) -> UIImage? {
        if let made = calmCache[name] { return made }
        guard let image = UIImage(named: name), let cgImage = image.cgImage else { return nil }
        // The average of each square, from the middle of its cell in the picture drawn down to
        // 8 pixels a square: drawn straight down to one pixel a square, Core Graphics blurs the
        // squares into each other and the light and dark squares wash toward grey.
        let side = 64, cell = side / 8
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        // The bitmap's first row is the picture's top row.
        var averages = [[UIColor]](repeating: [], count: 8)
        for row in 0..<8 {
            for column in 0..<8 {
                var sum = SIMD3<Double>(repeating: 0)
                var count = 0.0
                for y in (row * cell + 2)..<(row * cell + cell - 2) {
                    for x in (column * cell + 2)..<(column * cell + cell - 2) {
                        let i = (y * side + x) * 4
                        sum += SIMD3(Double(pixels[i]), Double(pixels[i + 1]), Double(pixels[i + 2])) / 255
                        count += 1
                    }
                }
                let mean = sum / count
                averages[row].append(UIColor(red: mean.x, green: mean.y, blue: mean.z, alpha: 1))
            }
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = true
        let square = CGSize(width: image.size.width / 8, height: image.size.height / 8)
        let made = UIGraphicsImageRenderer(size: image.size, format: format).image { renderer in
            image.draw(at: .zero)
            for row in 0..<8 {
                for column in 0..<8 {
                    averages[row][column].withAlphaComponent(Self.calmVeins).setFill()
                    renderer.fill(CGRect(x: CGFloat(column) * square.width, y: CGFloat(row) * square.height,
                                         width: square.width, height: square.height), blendMode: .normal)
                }
            }
        }
        calmCache[name] = made
        return made
    }

    /// Hand-rubbed American walnut & warm sunlit ivory-maple inlaid wood squares for the
    /// frameless architectural slab used in Playing a Friend.
    func walnutSquaresMaterial() -> SCNMaterial {
        let key = "walnut-slab-squares"
        if let cached = materials[key] { return cached }
        let material = Self.pbr(.white, roughness: 0.54, coat: 0.14, coatRoughness: 0.24)
        material.diffuse.contents = Self.walnutSquaresImage()
        material.diffuse.mipFilter = .linear
        material.diffuse.maxAnisotropy = 8
        materials[key] = material
        return material
    }

    /// Solid oiled dark-walnut wood finish for the beveled side and front edge of the frameless slab.
    func walnutEdgeMaterial() -> SCNMaterial {
        let key = "walnut-slab-edge"
        if let cached = materials[key] { return cached }
        let material = Self.pbr(.white, roughness: 0.44, coat: 0.24, coatRoughness: 0.20)
        material.diffuse.contents = Self.walnutEdgeImage()
        material.diffuse.mipFilter = .linear
        material.diffuse.maxAnisotropy = 8
        materials[key] = material
        return material
    }

    /// Procedural 1024×1024 inlaid American black walnut and warm ivory-maple wood-grain board.
    static func walnutSquaresImage() -> UIImage {
        let pixels: CGFloat = 1024
        let sq: CGFloat = pixels / 8
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: pixels, height: pixels), format: format).image { renderer in
            let ctx = renderer.cgContext
            for row in 0..<8 {
                for col in 0..<8 {
                    let isLight = (row + col).isMultiple(of: 2)
                    let rect = CGRect(x: CGFloat(col) * sq, y: CGFloat(row) * sq, width: sq, height: sq)
                    ctx.saveGState()
                    ctx.clip(to: rect)

                    // Deterministic per-square wood variation so every inlaid block feels bespoke.
                    let seed = Double((row * 17 + col * 31 + 13) % 97) / 97.0
                    let shade = CGFloat((seed - 0.5) * 0.045)
                    let colors: [CGColor] = isLight
                        ? [
                            UIColor(red: 0.91 + shade, green: 0.87 + shade, blue: 0.80 + shade, alpha: 1).cgColor,
                            UIColor(red: 0.86 + shade, green: 0.81 + shade, blue: 0.72 + shade, alpha: 1).cgColor,
                        ]
                        : [
                            UIColor(red: 0.48 + shade, green: 0.33 + shade, blue: 0.22 + shade, alpha: 1).cgColor,
                            UIColor(red: 0.38 + shade, green: 0.25 + shade, blue: 0.16 + shade, alpha: 1).cgColor,
                        ]
                    if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                        ctx.drawLinearGradient(grad, start: CGPoint(x: rect.minX, y: rect.minY),
                                               end: CGPoint(x: rect.maxX, y: rect.maxY), options: [])
                    }

                    // Flowing wood-grain ribbons clipped cleanly to the inlaid square.
                    let bands = isLight ? 24 : 30
                    let freq = 0.025 + seed * 0.022
                    let phase = seed * 6.2832
                    for band in 0..<bands {
                        let yBase = rect.minY + (CGFloat(band) + 0.5) * (sq / CGFloat(bands))
                        let isDarkGrain = (band + row + col).isMultiple(of: 2)
                        let strokeColor: UIColor = isLight
                            ? (isDarkGrain ? UIColor(red: 0.76, green: 0.68, blue: 0.56, alpha: 0.18)
                                           : UIColor(red: 0.97, green: 0.94, blue: 0.88, alpha: 0.16))
                            : (isDarkGrain ? UIColor(red: 0.22, green: 0.13, blue: 0.07, alpha: 0.30)
                                           : UIColor(red: 0.58, green: 0.42, blue: 0.28, alpha: 0.22))
                        ctx.setStrokeColor(strokeColor.cgColor)
                        ctx.setLineWidth(isLight ? 1.4 : (band % 5 == 0 ? 2.8 : 1.7))
                        ctx.beginPath()
                        let steps = 16
                        for step in 0...steps {
                            let t = CGFloat(step) / CGFloat(steps)
                            let x = rect.minX + t * sq
                            let wave = sin(Double(x) * freq + phase + Double(band) * 0.38) * (isLight ? 2.6 : 4.2)
                            let y = yBase + CGFloat(wave)
                            if step == 0 { ctx.move(to: CGPoint(x: x, y: y)) } else { ctx.addLine(to: CGPoint(x: x, y: y)) }
                        }
                        ctx.strokePath()
                    }

                    // Subtle marquetry joinery seam along each inlaid wood block.
                    ctx.setStrokeColor(UIColor(red: 0.16, green: 0.09, blue: 0.04, alpha: 0.16).cgColor)
                    ctx.setLineWidth(1)
                    ctx.stroke(rect.insetBy(dx: 0.5, dy: 0.5))
                    ctx.restoreGState()
                }
            }
        }
    }

    /// Oiled dark-walnut grain texture for the solid wood slab edges.
    private static func walnutEdgeImage() -> UIImage {
        let size = CGSize(width: 512, height: 64)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let ctx = renderer.cgContext
            let colors = [
                UIColor(red: 0.34, green: 0.22, blue: 0.14, alpha: 1).cgColor,
                UIColor(red: 0.21, green: 0.13, blue: 0.08, alpha: 1).cgColor,
            ]
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                ctx.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
            for band in 0..<18 {
                let yBase = (CGFloat(band) + 0.5) * (size.height / 18)
                let dark = band.isMultiple(of: 2)
                ctx.setStrokeColor((dark ? UIColor(red: 0.13, green: 0.07, blue: 0.04, alpha: 0.34)
                                         : UIColor(red: 0.44, green: 0.30, blue: 0.19, alpha: 0.20)).cgColor)
                ctx.setLineWidth(dark ? 1.8 : 1.2)
                ctx.beginPath()
                for step in 0...24 {
                    let x = CGFloat(step) / 24.0 * size.width
                    let y = yBase + CGFloat(sin(Double(x) * 0.02 + Double(band) * 0.6) * 2.0)
                    if step == 0 { ctx.move(to: CGPoint(x: x, y: y)) } else { ctx.addLine(to: CGPoint(x: x, y: y)) }
                }
                ctx.strokePath()
            }
        }
    }

    /// The frame around the squares: glass on every look.
    func frameMaterial(_ look: SculptedLook) -> SCNMaterial {
        Self.glass()
    }

    /// Smoked polished glass: a faint dark body that shows what is behind it, a mirror-smooth coat
    /// that picks up the studio's light along every edge.
    static func glass() -> SCNMaterial {
        // Smoked: a dark body, so the polished faces show the light and never turn milky white.
        let material = pbr(UIColor(white: 0.1, alpha: 1), roughness: 0.04, coat: 1, coatRoughness: 0.02)
        material.transparency = 0.6
        material.transparencyMode = .dualLayer
        material.blendMode = .alpha
        return material
    }

    /// The fine metal line around the squares: platinum, or the look's own metal.
    func inlayMaterial(_ look: SculptedLook) -> SCNMaterial {
        guard let inlay = look.inlay else { return material(.metal, for: .black, look: look) }
        return Self.pbr(inlay, roughness: 0.2, metalness: 1)
    }

    /// The studio light the pieces reflect, the same from every side; from straight above, the
    /// one with a dark ceiling (`SculptedLook.studioAbove`).
    func environment(_ look: SculptedLook, above: Bool = false) -> UIImage? {
        UIImage(named: above ? look.studioAbove : look.studio)
    }

    /// Darkens a surface toward its silhouette, where it turns away from the eye, so a light piece
    /// keeps a clear outline on light stone.
    static func edgeShading(_ amount: CGFloat) -> String {
        """
        float facing = saturate(dot(normalize(_surface.normal), normalize(_surface.view)));
        _surface.diffuse.rgb *= 1.0 - \(Float(amount)) * pow(1.0 - facing, 2.0);
        """
    }

    static func pbr(_ color: UIColor, polish: SculptedLook.Polish, metalness: CGFloat = 0) -> SCNMaterial {
        pbr(color, roughness: polish.roughness, metalness: metalness, coat: polish.coat, coatRoughness: polish.coatRoughness)
    }

    /// Mother-of-pearl: where the surface turns from the eye, its color drifts through rose, gold
    /// and green, as nacre does under a light.
    static func nacreShading(_ amount: CGFloat) -> String {
        """
        float turn = 1.0 - saturate(dot(normalize(_surface.normal), normalize(_surface.view)));
        float3 shimmer = 0.5 + 0.5 * cos(6.2832 * (turn * 1.4 + float3(0.0, 0.33, 0.67)));
        _surface.diffuse.rgb = mix(_surface.diffuse.rgb, _surface.diffuse.rgb * (0.75 + 0.5 * shimmer), \(Float(amount)) * turn);
        """
    }

    /// A body's own faint glow, so polished metal never reflects the dark studio to black and jade
    /// seems lit from inside; and for crystal, a body the board shows through. The dark side is
    /// smoked glass, so `smoked` makes it far less clear than the other: it has to stay dark on a
    /// cream square, where a clearer body turned as pale as the other side's.
    static func finishBody(_ material: SCNMaterial, glow: UIColor?, clarity: CGFloat, smoked: Bool = false) {
        if let glow { material.emission.contents = glow }
        guard clarity > 0 else { return }
        // Just under solid, so the body is drawn after the stone and blended over it; how solid
        // each point is comes from `glassShading`.
        material.transparency = 0.999
        material.blendMode = .alpha
        var modifiers = material.shaderModifiers ?? [:]
        modifiers[.fragment] = glassShading(smoked ? clarity * 0.25 : clarity)
        material.shaderModifiers = modifiers
    }

    /// Glass: clear where a body faces the eye, so the stone shows through its middle, and solid
    /// toward its outline, where glass turns the light back. A bright glint stays solid anywhere.
    static func glassShading(_ clarity: CGFloat) -> String {
        """
        #pragma transparent
        #pragma body
        float glassFacing = saturate(abs(dot(normalize(_surface.normal), normalize(_surface.view))));
        float glassSolid = mix(\(Float(1 - clarity)), 1.0, pow(1.0 - glassFacing, 1.5));
        float glassGlint = max(_output.color.r, max(_output.color.g, _output.color.b));
        glassSolid = max(glassSolid, saturate(glassGlint - 1.0));
        _output.color = float4(_output.color.rgb * glassSolid, _output.color.a * glassSolid);
        """
    }

    static func pbr(
        _ color: UIColor, roughness: CGFloat, metalness: CGFloat = 0, coat: CGFloat = 0, coatRoughness: CGFloat = 0.05
    ) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.roughness.contents = NSNumber(value: Double(roughness))
        material.metalness.contents = NSNumber(value: Double(metalness))
        if coat > 0 {
            material.clearCoat.contents = NSNumber(value: Double(coat))
            material.clearCoatRoughness.contents = NSNumber(value: Double(coatRoughness))
        }
        return material
    }

    // MARK: Loading

    /// Reads the export: "SCLP", version 1, the number of pieces; for each piece its letter and
    /// part count; for each part its finish, vertex and index counts, then positions, normals
    /// (three floats each) and triangle indices (UInt32). The whole file is raw-deflated.
    static func loadMeshes(named name: String) -> [Piece.Kind: [Part]]? {
        guard let asset = NSDataAsset(name: name),
              let data = try? (asset.data as NSData).decompressed(using: .zlib) as Data
        else { return nil }
        var reader = ByteReader(data: data)
        guard reader.bytes(4) == Data("SCLP".utf8), reader.uint32() == 1 else { return nil }
        let count = Int(reader.uint32())
        var result: [Piece.Kind: [Part]] = [:]
        for _ in 0..<count {
            let letter = reader.uint8()
            let partCount = Int(reader.uint8())
            reader.skip(2)
            var list: [Part] = []
            for _ in 0..<partCount {
                let finish = Finish(rawValue: reader.uint8()) ?? .body
                reader.skip(3)
                let vertexCount = Int(reader.uint32())
                let indexCount = Int(reader.uint32())
                let positions = reader.bytes(vertexCount * 12)
                let normals = reader.bytes(vertexCount * 12)
                let indices = reader.bytes(indexCount * 4)
                guard !reader.overran, vertexCount > 0, indexCount >= 3 else { return nil }
                let geometry = SCNGeometry(
                    sources: [
                        SCNGeometrySource(data: positions, semantic: .vertex, vectorCount: vertexCount,
                                          usesFloatComponents: true, componentsPerVector: 3,
                                          bytesPerComponent: 4, dataOffset: 0, dataStride: 12),
                        SCNGeometrySource(data: normals, semantic: .normal, vectorCount: vertexCount,
                                          usesFloatComponents: true, componentsPerVector: 3,
                                          bytesPerComponent: 4, dataOffset: 0, dataStride: 12),
                    ],
                    elements: [
                        SCNGeometryElement(data: indices, primitiveType: .triangles,
                                           primitiveCount: indexCount / 3, bytesPerIndex: 4),
                    ]
                )
                list.append(Part(finish: finish, geometry: geometry))
            }
            if let kind = kind(letter: letter) { result[kind] = list }
        }
        return result
    }

    private static func kind(letter: UInt8) -> Piece.Kind? {
        switch letter {
        case UInt8(ascii: "K"): return .king
        case UInt8(ascii: "Q"): return .queen
        case UInt8(ascii: "R"): return .rook
        case UInt8(ascii: "B"): return .bishop
        case UInt8(ascii: "N"): return .knight
        case UInt8(ascii: "P"): return .pawn
        default: return nil
        }
    }
}

/// Reads little-endian numbers and byte runs from the front of a buffer.
private struct ByteReader {
    let data: Data
    private var offset = 0
    private(set) var overran = false

    init(data: Data) {
        self.data = data
    }

    mutating func bytes(_ count: Int) -> Data {
        guard count >= 0, offset + count <= data.count else {
            overran = true
            return Data()
        }
        let start = data.startIndex + offset
        offset += count
        return data.subdata(in: start..<(start + count))
    }

    mutating func skip(_ count: Int) {
        _ = bytes(count)
    }

    mutating func uint8() -> UInt8 {
        bytes(1).first ?? 0
    }

    mutating func uint32() -> UInt32 {
        let run = bytes(4)
        guard run.count == 4 else { return 0 }
        return run.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }.littleEndian
    }
}

/// The colors and light levels of the sculpted board. One place, so the look is tuned together.
struct SculptedLook {
    /// How a stone is finished: its roughness, and the clear coat over it.
    struct Polish {
        var roughness: CGFloat
        var coat: CGFloat
        var coatRoughness: CGFloat
    }

    /// Also the key its finishes are cached under, so every look needs its own.
    var name = "Sculpted"
    /// The piece meshes in the asset catalog: the classic carved set unless the look has its own.
    var pieces = "sculpted-pieces"
    /// The baked stone squares in the asset catalog.
    var squares = "sculpted-squares"
    var stoneRoughness: CGFloat = 0.24
    var stoneCoat: CGFloat = 0.45

    var ivory = UIColor(red: 0.925, green: 0.9, blue: 0.85, alpha: 1)
    var ebony = UIColor(red: 0.15, green: 0.143, blue: 0.138, alpha: 1)
    var ivoryPolish = Polish(roughness: 0.34, coat: 0.35, coatRoughness: 0.08)
    /// How much the ivory darkens toward its silhouette; 0 for none.
    var ivoryEdge: CGFloat = 0
    /// The floor of the rook's well, in each color: dark, so its top reads as a tower, never as a ball.
    var ivoryShade = UIColor(red: 0.24, green: 0.21, blue: 0.18, alpha: 1)
    var ebonyShade = UIColor(white: 0.05, alpha: 1)
    /// How dark the pieces' shadows fall on the stone.
    var shadowAlpha: CGFloat = 0.62
    var ebonyPolish = Polish(roughness: 0.36, coat: 0.45, coatRoughness: 0.2)
    /// The pieces' metal: platinum on most looks, gold on the gilded set.
    var platinum = UIColor(red: 0.93, green: 0.93, blue: 0.945, alpha: 1)
    var metalRoughness: CGFloat = 0.16
    /// A faint glow of the metal's own, so it never reflects to black; nil for none.
    var metalGlow: UIColor?
    var sapphire = UIColor(red: 0.12, green: 0.26, blue: 0.8, alpha: 1)
    /// A glow of the gems' own, such as the gilded knight's amber eyes; nil for none.
    var gemGlow: UIColor?
    var pearl = UIColor(red: 0.965, green: 0.95, blue: 0.93, alpha: 1)
    /// The marks on the ivory pieces (cross, crown, mitre core, merlon caps, mane) in a dark metal
    /// and onyx, so they read against the white as the platinum does on the black; nil keeps the
    /// look's metal on both sides (the gilded set's gold).
    var ivoryMetal: UIColor? = UIColor(red: 0.09, green: 0.09, blue: 0.1, alpha: 1)
    var ivoryPearl: UIColor? = UIColor(red: 0.02, green: 0.02, blue: 0.024, alpha: 1)
    var lacquer = UIColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 1)
    var lacquerRoughness: CGFloat = 0.42
    var lacquerCoat: CGFloat = 0.18
    /// The line around the squares; nil is platinum.
    var inlay: UIColor?

    // A piece set (PieceSet.swift) can change what the bodies are made of; these leave them as stone.
    /// Metal bodies, such as the Sovereign set's gold and silver: 0 is stone, 1 is metal.
    var ivoryMetalness: CGFloat = 0
    var ebonyMetalness: CGFloat = 0
    /// A glow of the body's own, as `metalGlow` is for the metal; nil for none.
    var ivoryGlow: UIColor?
    var ebonyGlow: UIColor?
    /// How much the board shows through the bodies: 0 for stone, more for crystal.
    var clarity: CGFloat = 0
    /// Mother-of-pearl's shimmer toward the outline; 0 for none.
    var nacre: CGFloat = 0
    /// How metallic the ivory pieces' dark marks are: 1 is metal, 0 a glaze (the Porcelain set's cobalt).
    var ivoryMarkMetalness: CGFloat = 1

    /// The studio the pieces reflect: a soft light tent, or a dark room with a few soft boxes.
    var studio = "sculpted-env"
    /// The same studio for the flat view, seen from straight above. There the polished stone and
    /// glass mirror whatever is overhead, and the soft box over the board turned them milky: here its
    /// light moves out to a ring around the camera, as much light from above, under a dark ceiling.
    var studioAbove = "sculpted-env-above"
    /// How bright the studio is, and the key light that casts the shadows.
    var environment: CGFloat = 2.0
    var key: CGFloat = 1100
    var rim: CGFloat = 300
    var keyColor = UIColor.white
    var rimColor = UIColor(red: 0.9, green: 0.94, blue: 1, alpha: 1)
    /// A key that falls as a pool of light, brightest in the middle of the board, rather than
    /// lighting it evenly. The angles are where the pool starts to fade and where it ends, in degrees.
    var spot: (inner: CGFloat, outer: CGFloat)?

    /// The marks drawn on the stone: legal moves, best-move arrows.
    var accent = UIColor(red: 0.37, green: 0.56, blue: 1.0, alpha: 1)
    var check = UIColor(red: 1.0, green: 0.23, blue: 0.3, alpha: 1)
    var platinumMark = UIColor(red: 0.86, green: 0.88, blue: 0.93, alpha: 1)
    /// A gold wash on the last move's squares, strong enough to show on cream stone too.
    var lastMove = UIColor(red: 0.851, green: 0.663, blue: 0.169, alpha: 1)
    var lastMoveAlpha: CGFloat = 0.4
    /// The warm glow under a fallen king.
    var finaleGlow = UIColor(red: 0.96, green: 0.78, blue: 0.43, alpha: 1)
}

extension SculptedLook {
    /// The first 3D look: grey and black marble under an even light tent.
    static let classic = SculptedLook()

    /// Every look a theme can play in.
    static let all: [SculptedLook] = [.gilded, .portoro, .noir, .classic, .bordeaux, .midnight]

    /// A dark studio, a warm key falling as a pool of light and a cool rim: deep color and crisp
    /// highlights. Spot lights come out about pi times brighter than directional ones in SceneKit,
    /// so the key is set to light the middle of the board about 1.5 times its stone color.
    private static func lit(_ look: SculptedLook) -> SculptedLook {
        var look = look
        look.studio = "sculpted-env-studio"
        look.studioAbove = "sculpted-env-studio-above"
        look.environment = 1.2
        look.key = 410
        look.rim = 540
        look.keyColor = UIColor(red: 1, green: 0.95, blue: 0.88, alpha: 1)
        look.rimColor = UIColor(red: 0.8, green: 0.87, blue: 1, alpha: 1)
        look.spot = (inner: 36, outer: 110)
        // Ivory well brighter than the cream squares, darker toward its outline and casting a
        // deeper shadow, so the white pieces stand out on the light squares from either side.
        look.ivory = UIColor(red: 0.88, green: 0.84, blue: 0.76, alpha: 1)
        look.ivoryEdge = 0.35
        look.shadowAlpha = 0.75
        look.ebony = UIColor(red: 0.1, green: 0.095, blue: 0.09, alpha: 1)
        // Polished platinum reflects the dark studio as near black: a faint glow of its own keeps
        // the king's cross and the bishop's cut bright against the dark frame on the far side.
        look.metalGlow = UIColor(red: 0.28, green: 0.28, blue: 0.29, alpha: 1)
        look.stoneRoughness = 0.22
        look.stoneCoat = 0.5
        look.lacquerRoughness = 0.28
        look.lacquerCoat = 0.7
        return look
    }

    /// The default: polished onyx and bright ivory with gold bands and crowns, and a knight with
    /// a striped gold mane and a glowing amber eye, on cream marble and rich brown marble with
    /// black veins, ruled in gold.
    static let gilded: SculptedLook = {
        var look = lit(SculptedLook())
        look.name = "Gilded"
        look.pieces = "gilded-pieces"
        look.squares = "sculpted-squares-gilded"
        look.lacquer = UIColor(red: 0.04, green: 0.04, blue: 0.045, alpha: 1)
        // Onyx polished to a mirror.
        look.ebony = UIColor(red: 0.06, green: 0.06, blue: 0.066, alpha: 1)
        look.ivoryPolish = Polish(roughness: 0.3, coat: 0.6, coatRoughness: 0.05)
        look.ebonyPolish = Polish(roughness: 0.22, coat: 1, coatRoughness: 0.04)
        // Satin gold with a faint glow of its own: in the dark studio polished gold reflects the
        // room and reads as dark lines on the ivory; this keeps every band and stripe gold.
        look.platinum = UIColor(red: 1, green: 0.84, blue: 0.58, alpha: 1)
        look.metalRoughness = 0.3
        look.metalGlow = UIColor(red: 0.42, green: 0.3, blue: 0.12, alpha: 1)
        look.sapphire = UIColor(red: 1, green: 0.62, blue: 0.22, alpha: 1)
        look.gemGlow = UIColor(red: 1, green: 0.5, blue: 0.1, alpha: 1)
        look.pearl = look.platinum
        look.ivoryMetal = nil
        look.ivoryPearl = nil
        look.inlay = UIColor(red: 0.95, green: 0.74, blue: 0.45, alpha: 1)
        look.platinumMark = UIColor(red: 0.95, green: 0.8, blue: 0.58, alpha: 1)
        return look
    }()

    /// The gilded set on cream marble and black Portoro marble with fine gold veins.
    static let portoro: SculptedLook = {
        var look = gilded
        look.name = "Portoro"
        look.squares = "sculpted-squares-portoro"
        return look
    }()

    /// Deep cream and black marble, a champagne line and a black lacquer frame.
    static let noir: SculptedLook = {
        var look = lit(SculptedLook())
        look.name = "Noir"
        look.squares = "sculpted-squares-noir"
        look.lacquer = UIColor(red: 0.04, green: 0.04, blue: 0.045, alpha: 1)
        look.inlay = UIColor(red: 0.8, green: 0.72, blue: 0.56, alpha: 1)
        look.platinumMark = UIColor(red: 0.86, green: 0.79, blue: 0.64, alpha: 1)
        return look
    }()

    /// Deep cream and wine-red marble, a black frame and platinum; the marks in warm gold.
    static let bordeaux: SculptedLook = {
        var look = lit(SculptedLook())
        look.name = "Bordeaux"
        look.squares = "sculpted-squares-bordeaux"
        look.lacquer = UIColor(red: 0.05, green: 0.04, blue: 0.04, alpha: 1)
        look.accent = UIColor(red: 0.92, green: 0.7, blue: 0.34, alpha: 1)
        // Yellow-green, so the last move doesn't read as one of the gold marks.
        look.lastMove = UIColor(red: 0.725, green: 0.761, blue: 0.29, alpha: 1)
        look.lastMoveAlpha = 0.45
        return look
    }()

    /// Home's turning board (Alex, 2026-11-07: "like the clay pieces"): the carved set in matte
    /// clay, warm cream and deep umber with soft brass marks, on the gilded stone. Home only.
    static let clay: SculptedLook = {
        var look = gilded
        look.name = "Clay"
        look.ivory = UIColor(red: 0.9, green: 0.84, blue: 0.76, alpha: 1)
        look.ebony = UIColor(red: 0.3, green: 0.22, blue: 0.17, alpha: 1)
        look.ivoryPolish = Polish(roughness: 0.82, coat: 0.05, coatRoughness: 0.6)
        look.ebonyPolish = Polish(roughness: 0.8, coat: 0.05, coatRoughness: 0.6)
        look.metalRoughness = 0.55
        // Honed stone and an even light: no bright pool or glare in the middle of the board.
        look.stoneRoughness = 0.6
        look.stoneCoat = 0.06
        look.spot = nil
        look.key = 560
        return look
    }()

    /// Deep cream and ink-blue stone, a black frame and platinum; the marks in warm gold.
    static let midnight: SculptedLook = {
        var look = lit(SculptedLook())
        look.name = "Midnight"
        look.squares = "sculpted-squares-midnight"
        look.lacquer = UIColor(red: 0.04, green: 0.045, blue: 0.06, alpha: 1)
        look.accent = UIColor(red: 0.95, green: 0.74, blue: 0.36, alpha: 1)
        // Yellow-green, so the last move doesn't read as one of the gold marks.
        look.lastMove = UIColor(red: 0.725, green: 0.761, blue: 0.29, alpha: 1)
        look.lastMoveAlpha = 0.45
        return look
    }()
}
