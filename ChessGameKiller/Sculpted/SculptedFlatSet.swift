import ChessKit
import SceneKit
import UIKit
import simd

/// The pieces for the flat board, seen from straight above: Floating Cut-outs, Alex's pick of
/// the bold looks (2026-11-07). Each piece is a bold paper-cut shape that hovers a little above
/// its square and casts a long soft shadow off to the side, so it reads as standing up even from
/// straight above, and the square's color shows all round it. White is warm paper with dark
/// lines; Black is near-black with gold detail and a thin gold edge, so it reads on a dark square.
///
/// Each piece is two pictures (scripts/sculpted/flat/cutouts.js) on planes: the shape, lit to
/// follow the board's light (`light`), and under it its shadow, set off toward the player's right.
/// The shape's clear pixels are cut away, so the board's marks show through them and an arrow on
/// the stone still passes under the piece.
///
/// Sizes are in squares, the piece's square at the origin, y up, the top of the piece toward -z
/// (away from White), like the carved sets.
enum SculptedFlatSet {
    /// How far across a square the pictures reach on the small still boards (CutoutStillBoard):
    /// the 45-unit box the pieces are drawn in.
    static let span: CGFloat = 0.92

    /// How much bigger each piece is drawn on the game board than on the still boards (Alex's
    /// pick C, 2026-12-07: the pieces filled only about two thirds of a square and the board
    /// felt small next to other apps). Each grows as far as its bold picture can without leaving
    /// its square: the queen and king are the widest, so they grow least.
    static func growth(of kind: Piece.Kind) -> CGFloat {
        switch kind {
        case .king: return 1.13
        case .queen: return 1.10
        case .rook, .knight: return 1.22
        case .bishop, .pawn: return 1.19
        }
    }

    /// How far across a square a piece's pictures reach on the game board.
    static func boardSpan(of kind: Piece.Kind) -> CGFloat {
        span * growth(of: kind)
    }

    /// How high the shape hovers over the stone.
    static let hover: Float = 0.05

    /// Where the shadow falls from under the shape: toward the player's right and toward them.
    static let shadowOffset = SIMD2<Float>(0.075, 0.1)

    /// How far each shape reaches from its square's center on the game board, bold edge and
    /// all, read off its bold picture at `boardSpan`.
    static func half(of kind: Piece.Kind) -> Float {
        switch kind {
        case .king: return 0.445
        case .queen: return 0.463
        case .rook: return 0.465
        case .bishop: return 0.465
        case .knight: return 0.465
        case .pawn: return 0.465
        }
    }

    /// How far the piece reaches from its square's center across the board, and how high it
    /// hovers, in squares.
    static func extent(of kind: Piece.Kind) -> (reach: Float, height: Float) {
        (half(of: kind), hover)
    }

    /// The shape's picture's name in the asset catalog, as the still boards draw it.
    static func pictureName(_ kind: Piece.Kind, color: Piece.Color) -> String {
        "cutout-\(color == .white ? "w" : "b")\(kind.letter)"
    }

    /// The game board's picture: the same shape with a thicker edge, dark ink round White and
    /// gold round Black (scripts/sculpted/flat/bolder.py), so it stands out on the marble.
    static func boardPictureName(_ kind: Piece.Kind, color: Piece.Color) -> String {
        "cutout-bold-\(color == .white ? "w" : "b")\(kind.letter)"
    }

    /// The shadow's picture's name: one for both colors.
    static func shadowName(_ kind: Piece.Kind) -> String {
        "cutout-shadow-\(kind.letter)"
    }

    static func makePiece(_ kind: Piece.Kind, color: Piece.Color, look: SculptedLook) -> SCNNode {
        let node = SCNNode()

        let width = boardSpan(of: kind)
        let grown = Float(growth(of: kind))
        let shadow = SCNNode(geometry: SCNPlane(width: width, height: width))
        shadow.geometry?.materials = [shadowMaterial(kind)]
        shadow.eulerAngles.x = -.pi / 2
        shadow.position = SCNVector3(shadowOffset.x * grown, 0.0018, shadowOffset.y * grown)
        // With the contact shadows: under the board's marks and every piece.
        shadow.renderingOrder = 5

        let shape = SCNNode(geometry: SCNPlane(width: width, height: width))
        // Its own copy of the picture's material: a board dims its pieces for a game's ending
        // (`dim`), and the same pieces on another board must not follow.
        let material = picture(kind, color: color, look: look)
        shape.geometry?.materials = [(material.copy() as? SCNMaterial) ?? material]
        shape.name = shapeName
        shape.eulerAngles.x = -.pi / 2
        shape.position = SCNVector3(0, hover, 0)
        // Over the board's marks, which show through its clear pixels, and under the arrows.
        shape.renderingOrder = 14

        for part in [shadow, shape] {
            part.castsShadow = false
            part.categoryBitMask = SculptedBoardScene.pieceCategory
            node.addChildNode(part)
        }
        return node
    }

    /// The hint's gold halo for a piece made by `makePiece`: a gold copy of its shape, a little
    /// larger, just under it, so a thin gold rim shows all round the piece.
    static func halo(of piece: SCNNode) -> SCNNode {
        let halo = SCNNode()
        guard let shape = piece.childNode(withName: shapeName, recursively: false),
              let picture = shape.geometry?.firstMaterial?.diffuse.contents else { return halo }
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = picture
        material.diffuse.mipFilter = .linear
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.shaderModifiers = [.fragment: """
        if (_output.color.a < 0.04) { discard_fragment(); }
        _output.color = float4(float3(1.0, 0.84, 0.47) * _output.color.a, _output.color.a);

        """]
        let drawn = (shape.geometry as? SCNPlane)?.width ?? span
        let width = drawn * HintSpotlight.haloScaleFlat
        let gold = SCNNode(geometry: SCNPlane(width: width, height: width))
        gold.geometry?.materials = [material]
        gold.eulerAngles.x = -.pi / 2
        gold.position = SCNVector3(0, hover - 0.0004, 0)
        // Just under the shape (14), over the board's marks.
        gold.renderingOrder = 13
        gold.castsShadow = false
        gold.categoryBitMask = SculptedBoardScene.pieceCategory
        halo.addChildNode(gold)
        return halo
    }

    /// The shape's node inside a piece made by `makePiece`.
    private static let shapeName = "cutout-shape"

    /// Dims one piece's picture with its board's studio for a game's ending
    /// (`SculptedBoardScene.dim`): the pictures light themselves, so they follow by hand, about
    /// as much as the board does. `level` runs from 0, as drawn, to 1, the hush around a fallen
    /// king. Every piece has its own material, so only the board that asks dims its pieces:
    /// one shared by every board left the next board's pieces dark after a game had ended.
    static func dim(_ piece: SCNNode, to level: CGFloat) {
        piece.childNode(withName: shapeName, recursively: false)?.geometry?.firstMaterial?.multiply.contents =
            UIColor(white: dimmedWhite(level), alpha: 1)
    }

    /// How bright a picture is drawn at `level`: 1 as drawn, down to about half.
    static func dimmedWhite(_ level: CGFloat) -> CGFloat {
        1 - 0.47 * min(max(level, 0), 1)
    }

    /// The glow of the fine line round the squares in the flat view. From straight above the line
    /// faces the studio's dark ceiling (`SculptedLook.studioAbove`) and reflects little, so a
    /// brighter glow than the tilted view's keeps it gold, or platinum, rather than a dull brown
    /// or grey.
    static func glow(_ look: SculptedLook) -> UIColor {
        guard let glow = look.metalGlow else { return scaled(look.platinum, by: 0.5) }
        return scaled(glow, by: 1.6)
    }

    private static var pictures: [String: SCNMaterial] = [:]
    private static var shadows: [Piece.Kind: SCNMaterial] = [:]

    private static func picture(_ kind: Piece.Kind, color: Piece.Color, look: SculptedLook) -> SCNMaterial {
        let name = boardPictureName(kind, color: color)
        let key = "\(look.name)-\(name)"
        if let made = pictures[key] { return made }
        let material = SCNMaterial()
        // The picture is drawn as it is, then brightened or dimmed with the board's light where
        // the piece stands. Its clear pixels are cut away, so they hide nothing beneath.
        material.lightingModel = .constant
        material.diffuse.contents = UIImage(named: name)
        material.diffuse.mipFilter = .linear
        material.blendMode = .alpha
        var fragment = cut
        if let spot = look.spot { fragment += light(spot) }
        material.shaderModifiers = [.fragment: fragment]
        pictures[key] = material
        return material
    }

    /// Drops the shape's clear pixels, so they write no depth and the marks under them show.
    private static let cut = """
    if (_output.color.a < 0.04) { discard_fragment(); }

    """

    private static func shadowMaterial(_ kind: Piece.Kind) -> SCNMaterial {
        if let made = shadows[kind] { return made }
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = UIImage(named: shadowName(kind))
        material.diffuse.mipFilter = .linear
        material.blendMode = .alpha
        material.transparency = 0.42
        material.writesToDepthBuffer = false
        shadows[kind] = material
        return material
    }

    /// The board's light where the piece stands, relative to the middle of the board, where the
    /// pictures look as drawn. The looks with a spot key light the board in a pool, brightest
    /// toward the player's left: the light the squares take there is the key's (falling off with
    /// distance and toward the rim of its cone) plus an even share from the studio and the rim
    /// light. Its strengths were read off the Gilded board's squares in the app, which they match
    /// within 1%; every look with a spot key has the same lights. The key turns with the camera,
    /// so it is placed from the side the camera looks from.
    private static func light(_ spot: (inner: CGFloat, outer: CGFloat)) -> String {
        let key = SculptedBoardScene.keyPosition
        let inner = cos(Double(spot.inner) / 2 * .pi / 180)
        let outer = cos(Double(spot.outer) / 2 * .pi / 180)
        let even = 0.501
        let strength = 115.6
        // At the middle of the board, the key shines straight down its cone.
        let middle = even + strength * Double(key.y) / Double(simd_length_squared(key)) / Double(simd_length(key))
        return """
        float4x4 flatCamera = scn_frame.inverseViewTransform;
        float3 flatPoint = (flatCamera * float4(_surface.position, 1.0)).xyz;
        float2 flatSide = flatCamera[2].xz;
        flatSide = length(flatSide) > 0.0001 ? normalize(flatSide) : float2(0.0, 1.0);
        float3 flatKey = float3(\(key.x) * flatSide.y + \(key.z) * flatSide.x, \(key.y),
                                 \(-key.x) * flatSide.x + \(key.z) * flatSide.y);
        float3 flatToKey = flatKey - flatPoint;
        float flatDistance2 = dot(flatToKey, flatToKey);
        float3 flatL = flatToKey * rsqrt(flatDistance2);
        float flatCone = saturate((dot(-flatL, normalize(-flatKey)) - \(outer)) / \(inner - outer));
        float flatLight = \(even) + \(strength) * max(flatL.y, 0.0) * flatCone / flatDistance2;
        _output.color.rgb *= flatLight / \(middle);
        """
    }

    private static func scaled(_ color: UIColor, by factor: CGFloat) -> UIColor {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return UIColor(red: min(red * factor, 1), green: min(green * factor, 1), blue: min(blue * factor, 1), alpha: alpha)
    }
}

private extension Piece.Kind {
    /// The letter the pictures are named by.
    var letter: String {
        switch self {
        case .king: return "K"
        case .queen: return "Q"
        case .rook: return "R"
        case .bishop: return "B"
        case .knight: return "N"
        case .pawn: return "P"
        }
    }
}
