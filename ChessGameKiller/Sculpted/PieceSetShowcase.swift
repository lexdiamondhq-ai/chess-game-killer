import SceneKit
import Metal
import SwiftUI
import UIKit
import ChessKit

/// One piece set on show in Settings > Pieces: a single knight of the set, standing on a small round
/// of the board's stone, slowly turning (Alex, 2026-11-30: "it shouldn't be all of the pieces. It
/// should just be like one major piece", in a tile the size of the App icon ones).
final class PieceSetShowcaseScene {
    /// The piece each tile shows.
    static let piece: Piece.Kind = .knight
    /// One full turn, in seconds: slow enough to read as a display, not a spin.
    static let turnTime: TimeInterval = 20

    let view: ShowcaseSCNView
    let look: SculptedLook
    private let scene = SCNScene()
    private let turntable = SCNNode()
    private let eye = SCNNode()

    /// Whether the tile wants to turn; it only does while it is on screen and motion is welcome.
    private var wantsTurning = false

    init(look: SculptedLook, assets: SculptedAssets = .shared) {
        self.look = look
        view = ShowcaseSCNView(frame: CGRect(x: 0, y: 0, width: 200, height: 200), options: nil)
        // Off screen it holds still; back on screen it turns again if it should.
        view.onWindow = { [weak self] in
            guard let self else { return }
            self.setTurning(self.wantsTurning)
        }
        view.scene = scene
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isJitteringEnabled = false
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 30
        // Swipes go to the fan around it.
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        view.autoenablesDefaultLighting = false

        scene.background.contents = UIColor.clear
        scene.lightingEnvironment.contents = assets.environment(look)
        scene.lightingEnvironment.intensity = look.environment
        scene.rootNode.addChildNode(turntable)

        let height = buildPiece(assets)
        buildStand(assets)
        buildCamera(height: height)
        buildLights()
        turntable.simdOrientation = simd_quatf(angle: -0.5, axis: SculptedCamera.up)
        turntable.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: Self.turnTime)), forKey: "turn")
        setTurning(false)
    }

    /// Under tests the tiles hold still: a turn that never ends would keep the snapshot tests'
    /// pictures waiting on it.
    static let mayTurn = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil

    /// The turn is a SceneKit action, so the view draws while it runs and stops when the scene
    /// is paused, as the game board does. With Reduce Motion on, and off screen, it holds still.
    func setTurning(_ turning: Bool) {
        wantsTurning = turning
        let on = turning && Self.mayTurn && !UIAccessibility.isReduceMotionEnabled && view.window != nil
        if scene.isPaused == on { scene.isPaused = !on }
    }

    /// The picture as it is now, for tests.
    func snapshot() -> UIImage { view.snapshot() }

    /// The tile drawn off screen, with no view: the tiles fanned behind the front one, and every
    /// tile under tests. Kept per look, so each is drawn once.
    func still(side: CGFloat, scale: CGFloat) -> UIImage? {
        guard side > 1, let device = MTLCreateSystemDefaultDevice() else { return nil }
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = eye
        renderer.autoenablesDefaultLighting = false
        let pixels = CGSize(width: (side * scale).rounded(), height: (side * scale).rounded())
        let image = renderer.snapshot(atTime: 0, with: pixels, antialiasingMode: .multisampling4X)
        guard let cgImage = image.cgImage else { return image }
        return UIImage(cgImage: cgImage, scale: scale, orientation: .up)
    }

    private static var stills: [String: UIImage] = [:]

    /// Fast cache-only lookup safe for `View.body` (never runs Metal rendering synchronously).
    static func cachedStill(of look: SculptedLook, side: CGFloat, scale: CGFloat) -> UIImage? {
        stills["\(look.name)-\(Int(side * scale))"]
    }

    /// A still of `look`'s tile, drawn once and kept.
    static func still(of look: SculptedLook, side: CGFloat, scale: CGFloat) -> UIImage? {
        let key = "\(look.name)-\(Int(side * scale))"
        if let kept = stills[key] { return kept }
        guard SculptedAssets.shared.isLoaded,
              let image = PieceSetShowcaseScene(look: look).still(side: side, scale: scale) else { return nil }
        stills[key] = image
        return image
    }

    private static let radius: Float = 0.62

    /// The knight, light side, turned to show its head side-on to start. Returns its height.
    private func buildPiece(_ assets: SculptedAssets) -> Float {
        let piece = assets.makePiece(Self.piece, color: .white, look: look)
        turntable.addChildNode(piece)
        let (low, high) = piece.boundingBox
        return max(Float(high.y - low.y), 0.5)
    }

    /// A small round of the board's stone, rimmed in its metal, for the piece to stand on.
    private func buildStand(_ assets: SculptedAssets) {
        let height: CGFloat = 0.08
        let disc = SCNCylinder(radius: CGFloat(Self.radius), height: height)
        disc.radialSegmentCount = 72
        let stone = assets.squaresMaterial(look).copy() as? SCNMaterial ?? assets.squaresMaterial(look)
        // The baked picture is the whole 8x8 board; the round shows its middle at full size.
        let share = Self.radius * 2 / 8
        stone.diffuse.contentsTransform = SCNMatrix4Mult(
            SCNMatrix4MakeScale(share, share, 1),
            SCNMatrix4MakeTranslation((1 - share) / 2, (1 - share) / 2, 0))
        let metal = assets.inlayMaterial(look)
        disc.materials = [metal, stone, metal]
        let node = SCNNode(geometry: disc)
        node.simdPosition = SIMD3(0, -Float(height) / 2, 0)
        turntable.addChildNode(node)
    }

    /// Framed so the knight fills the tile from a little above, the round under it.
    private func buildCamera(height: Float) {
        let lens = SCNCamera()
        lens.fieldOfView = 30
        lens.projectionDirection = .vertical
        lens.zNear = 0.1
        lens.zFar = 40
        lens.wantsHDR = false
        eye.camera = lens
        let elevation: Float = 16 * .pi / 180
        let target = SIMD3<Float>(0, height * 0.46, 0)
        // Far enough that the knight and the round fit the frame's height with a little air.
        let span = height * 1.3
        let distance = span / 2 / tan(15 * .pi / 180)
        eye.simdPosition = target + distance * SIMD3(0, sin(elevation), cos(elevation))
        eye.simdLook(at: target, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
        scene.rootNode.addChildNode(eye)
        view.pointOfView = eye
    }

    /// The board's own studio light, fixed while the piece turns under it.
    private func buildLights() {
        let key = SCNLight()
        if let spot = look.spot {
            key.type = .spot
            key.spotInnerAngle = spot.inner
            key.spotOuterAngle = spot.outer
        } else {
            key.type = .directional
        }
        key.intensity = look.key
        key.color = look.keyColor
        key.castsShadow = true
        key.shadowMode = .forward
        key.shadowSampleCount = 16
        key.shadowRadius = 3
        key.shadowMapSize = CGSize(width: 512, height: 512)
        key.shadowColor = UIColor(white: 0, alpha: look.shadowAlpha)
        let keyNode = SCNNode()
        keyNode.light = key
        keyNode.simdPosition = SculptedBoardScene.keyPosition
        keyNode.simdLook(at: .zero, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
        scene.rootNode.addChildNode(keyNode)

        let rim = SCNLight()
        rim.type = .directional
        rim.intensity = look.rim
        rim.color = look.rimColor
        let rimNode = SCNNode()
        rimNode.light = rim
        rimNode.simdPosition = SIMD3(7, 4, -6)
        rimNode.simdLook(at: .zero, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
        scene.rootNode.addChildNode(rimNode)
    }
}

/// Tells its scene when it is put in a window or taken out of one.
final class ShowcaseSCNView: SCNView {
    var onWindow: (() -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        onWindow?()
    }
}

/// The showcase as a SwiftUI view. A new look (another set, or another board under it) makes a new scene.
struct PieceSetShowcaseView: UIViewRepresentable {
    let look: SculptedLook
    var turning: Bool

    final class Coordinator {
        var scene: PieceSetShowcaseScene?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let host = UIView()
        host.backgroundColor = .clear
        host.isUserInteractionEnabled = false
        install(in: host, context: context)
        return host
    }

    func updateUIView(_ host: UIView, context: Context) {
        if context.coordinator.scene?.look.name != look.name {
            host.subviews.forEach { $0.removeFromSuperview() }
            install(in: host, context: context)
        }
        context.coordinator.scene?.setTurning(turning)
    }

    static func dismantleUIView(_ host: UIView, coordinator: Coordinator) {
        coordinator.scene?.setTurning(false)
        coordinator.scene = nil
    }

    private func install(in host: UIView, context: Context) {
        let scene = PieceSetShowcaseScene(look: look)
        scene.view.frame = host.bounds
        scene.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(scene.view)
        scene.setTurning(turning)
        context.coordinator.scene = scene
    }
}
