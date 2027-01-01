import ChessKit
import Metal
import SceneKit
import UIKit
import simd

/// One of the coach's suggested moves on the 3D board. The best one is in a spotlight: the
/// other squares dim, the piece's square glows and its target has a breathing ring.
struct SculptedHint: Equatable {
    let from: Square
    let to: Square
    let isBest: Bool
}

/// One of the coach's squares in a lesson or drill: the square glows in its color, ringed, as
/// on the flat training board. The color is 0xRRGGBB.
struct SculptedCoachMark: Hashable {
    let square: Square
    let color: UInt32
}

/// One of the coach's arrows in a lesson or drill, lying on the stone in its color (0xRRGGBB):
/// solid, or dashed for a maybe or a threat, as on the flat training board. Analysis's arrows are
/// flight paths that rise off the stone and land on the target, as on the flat analysis board.
struct SculptedCoachArrow: Hashable {
    let from: Square
    let to: Square
    let color: UInt32
    var dashed = false
    var analysis = false
    /// For analysis: the best move's fuller arrow, or the next best's.
    var best = true
    /// A game's hint: the gold arrow from the hinted piece to the edge of its target's ring.
    var hint = false

    var proportions: ArrowOutline.Proportions {
        hint ? .hint : analysis ? .analysis(best: best) : .coach(dashed: dashed)
    }
}

/// Someone at the table: a rival's own light, from across the board. It turns with the camera
/// like the studio's lights, so it always stands on the far side, and it tints the stone and
/// catches the pieces' edges in the rival's color.
struct SculptedPresence: Equatable {
    var color: UIColor
    /// 0 to 1: how strongly it lights the board.
    var strength: Float = 1
    /// Where it stands, as if the camera were in White's chair: across the board and above it.
    var position = SIMD3<Float>(0.6, 1.2, -0.8)
    /// How far its light reaches before it is gone.
    var reach: Float = 10

    /// Over the home's board window: just across the middle of the board, so its pool of light
    /// falls on the squares right under the orb floating in the window's top, and it rims the
    /// pieces in front of it.
    static func window(_ color: UIColor, strength: Float = 1) -> SculptedPresence {
        SculptedPresence(color: color, strength: strength)
    }

    /// In a game: low behind the rival's own back rank, a quiet edge of color on its pieces
    /// that leaves the squares as they were. Kept low, so its gleam on the polished board
    /// falls beyond the far edge rather than on the squares in play.
    static func game(_ color: UIColor) -> SculptedPresence {
        SculptedPresence(color: color, strength: 0.4, position: SIMD3(0, 1.3, -7.5), reach: 10)
    }
}

/// The end of a decided game: the losing king, which tips over while the camera leans in.
struct SculptedFinale: Equatable {
    let kingID: Int
    let square: Square
    /// The game was over before this board was drawn (a finished game opened again): the king
    /// is shown already down, with no fall to watch.
    var settled = false

    /// The same king going over on the same square, acted out or not.
    func isSameEnding(as other: SculptedFinale?) -> Bool {
        other?.kingID == kingID && other?.square == square
    }
}

/// The end of a drawn game: nobody's king falls. Both keep their feet, each in a soft warm
/// light, and the studio dims halfway.
struct SculptedTruce: Equatable {
    /// The two kings' squares.
    let squares: [Square]
    /// The game was over before this board was drawn: its light is simply there.
    var settled = false
}

/// Everything the 3D board shows, copied out of the game so the scene can tell what changed.
struct SculptedBoardState: Equatable {
    var pieces: [PlacedPiece] = []
    var selected: Square?
    var targets: Set<Square> = []
    var lastMove: LastMove?
    /// How much later than its king the rook sets off when the last move castles (`PlayedMove.rookWait`).
    var rookWait = 0.0
    var checkedKing: Square?
    var hints: [SculptedHint] = []
    var flipped = false
    /// The files and ranks engraved in the frame (the Coordinates setting).
    var showsCoordinates = true
    /// The newest capture, so a piece that leaves the board can tip over rather than fade.
    var lastCapture: CaptureEvent?
    /// The Heirloom Set: each army piece's history on the piece itself, by piece id.
    var heirlooms: [Int: Heirloom] = [:]
    /// Set once the game is decided.
    var finale: SculptedFinale?
    /// Set once the game is drawn.
    var truce: SculptedTruce?
    /// Seen from the player's chair, or from above with each piece inside its square (Flat).
    var framing: SculptedCamera.Framing = .standing
    /// The board hangs in the open with nothing under or around it (the King's hall): no glass
    /// frame, no line around the squares, and no shadow on whatever is behind the view.
    var floating = false
    /// Frameless architectural solid-walnut slab: replaces the black glass rails with a beveled
    /// oiled-walnut wood body, soft warm contact shadow, and inlaid walnut/maple wood squares.
    var walnutSlab = false
    /// The pieces come without lasting ids (an earlier position of the game, a preview):
    /// the scene matches them to the pieces on the board so each one moves rather than fades.
    var matchesPieces = false
    /// A lesson's or drill's own marks: the coach's glowing squares and arrows.
    var coachMarks: [SculptedCoachMark] = []
    var coachArrows: [SculptedCoachArrow] = []

    /// The parts that decide the marks on the stone.
    fileprivate var marks: [String] {
        let occupied = Set(pieces.map(\.square))
        return [
            lastMove.map { "\($0.from)\($0.to)" } ?? "-",
            selected.map { "\($0)" } ?? "-",
            checkedKing.map { "\($0)" } ?? "-",
            targets.map { "\($0)\(occupied.contains($0) ? "x" : "")" }.sorted().joined(),
            hints.map { "\($0.from)\($0.to)\($0.isBest ? "!" : "")" }.sorted().joined(),
            finale.map { "\($0.square)" } ?? "-",
        ]
    }
}

/// The SceneKit view, telling the scene its size whenever it is laid out.
final class SculptedSceneKitView: SCNView {
    var onLayout: ((CGSize) -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?(bounds.size)
    }
}

/// The real 3D board: the sculpted pieces on stone, lit like a studio, moving like objects.
///
/// It owns its SceneKit view. `apply(_:animated:)` takes a copy of the game and animates
/// whatever changed: moves glide (knights hop), captured pieces tip over and shrink away,
/// a promoted pawn turns into its new piece, and the camera walks around the board when it flips.
/// Legal moves and the coach's hints are marks on the stone, never arrows.
final class SculptedBoardScene {
    static let pieceCategory = 1 << 1
    /// Where the key light hangs, seen from White's side: high on the player's left, a little
    /// toward the player. It turns with the camera (`rig`).
    static let keyPosition = SIMD3<Float>(-6, 9, 5)

    let view: SculptedSceneKitView
    private let scene = SCNScene()
    private let assets: SculptedAssets
    let look: SculptedLook

    /// The camera as it will be once any walk around the board is over.
    private(set) var camera = SculptedCamera()
    private let cameraNode = SCNNode()
    /// The lights, turned with the camera so the light always falls from the player's left.
    private let rig = SCNNode()
    private let piecesNode = SCNNode()
    private let marksNode = SCNNode()
    private let staticMarksNode = SCNNode()
    private let selectionMarksNode = SCNNode()
    private let labelsNode = SCNNode()
    /// All there is around the squares: the glass frame, the fine line inside it, and the
    /// board's shadows on whatever is behind the view. A floating board has none of it.
    private let surroundNode = SCNNode()
    var showsSurround: Bool { !surroundNode.isHidden }
    /// The frameless solid-walnut architectural slab and its warm contact shadow (Playing a Friend).
    private let walnutSlabNode = SCNNode()
    var showsWalnutSlab: Bool { !walnutSlabNode.isHidden }
    private var squaresNode: SCNNode?
    /// Dust puffs and other passing effects.
    private let effectsNode = SCNNode()
    private var keyLight: SCNLight?
    private var rimLight: SCNLight?
    /// Someone at the table's light, made the first time there is one.
    private var presenceNode: SCNNode?
    /// The fine metal line round the squares, and its own glow, which the flat view brightens.
    private var inlay: SCNMaterial?
    private var inlayGlow: Any?
    /// Lit by the studio seen from straight above, the flat view's, with its dark ceiling.
    private(set) var litFromAbove = false
    /// The finale's glow under the fallen king.
    private var finaleGlow: SCNNode?
    /// The king lying on its side, stood back up when the finale ends.
    private var fallenID: Int?
    /// How that king lies: tipped about the edge of its foot.
    private var fallenLie: Lie?
    /// The king getting back on its feet, so a walk home that starts in the same breath carries
    /// the rise with it rather than snapping the king upright.
    private var rising: (id: Int, lie: Lie, began: TimeInterval)?

    /// A piece tipped over about a point on the rim of its foot.
    private struct Lie {
        let pivot: SIMD3<Float>
        let axis: SIMD3<Float>
        let reach: Float

        /// How long the king takes to stand back up.
        static let riseTime: TimeInterval = 0.25

        /// The tip left at `time` into the rise: all of it at first, none once `within` has passed.
        func lean(at time: TimeInterval, within: TimeInterval = Lie.riseTime) -> simd_float4x4 {
            let u = Float(min(max(time / max(within, 0.001), 0), 1))
            let turn = simd_quatf(angle: reach * (1 - Ease.smooth(u)), axis: axis)
            return SculptedBoardScene.translation(pivot) * simd_float4x4(turn) * SculptedBoardScene.translation(-pivot)
        }
    }
    /// How far the studio is dimmed now (`dim`), so a cut-out piece dressed in the meantime
    /// is as dim as the rest.
    private var hush: CGFloat = 0
    /// The soft lights under the two kings of a drawn game.
    private var truceGlows: [SCNNode] = []
    /// Counts the draws shown and ended, so a light still waiting for its moment when the board
    /// has been set up again stays off.
    private var truceTurn = 0
    /// Where the finale's camera leans in, kept through a resize.
    private(set) var leanPoint: SIMD3<Float>?
    /// When the red under a king in check shows: as the checking piece lands.
    private var checkShowsAt: Date?
    /// When the red under a mated king gives way to the finale's glow.
    private var checkFadesAt: Date?
    /// Key representing static marks (lastMove, hints, check, coach marks/arrows) so selection taps
    /// only touch `selectionMarksNode` instead of restarting breathing rings.
    private var staticMarksKey: String?
    private var lastShiveredCheckMove: LastMove?

    private var nodes: [Int: PieceNode] = [:]
    private var state: SculptedBoardState?
    private var size: CGSize = .zero

    init(look: SculptedLook = .gilded, assets: SculptedAssets = .shared) {
        self.look = look
        self.assets = assets
        view = SculptedSceneKitView(frame: CGRect(x: 0, y: 0, width: 320, height: 320), options: nil)
        view.scene = scene
        view.backgroundColor = .clear
        view.isOpaque = false
        // No jittering: it keeps redrawing a still board, which takes the CPU and GPU
        // from Stockfish while the computer thinks. 60 frames a second is smooth enough,
        // and 30 with lighter smoothing on a hot phone or in Low Power Mode (see applyPower).
        view.isJitteringEnabled = false
        applyPower()
        watchPower()
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        view.autoenablesDefaultLighting = false

        scene.background.contents = UIColor.clear
        scene.lightingEnvironment.contents = assets.environment(look)
        scene.lightingEnvironment.intensity = look.environment

        scene.rootNode.addChildNode(surroundNode)
        walnutSlabNode.isHidden = true
        scene.rootNode.addChildNode(walnutSlabNode)
        buildCamera()
        buildLights()
        buildBoard()
        marksNode.addChildNode(staticMarksNode)
        marksNode.addChildNode(selectionMarksNode)
        for node in [piecesNode, marksNode, labelsNode, effectsNode] {
            scene.rootNode.addChildNode(node)
        }
        buildLabels(flipped: false)
        view.onLayout = { [weak self] size in self?.layout(size) }
    }

    deinit {
        for observer in powerObservers { NotificationCenter.default.removeObserver(observer) }
    }

    // MARK: Power

    private var powerObservers: [NSObjectProtocol] = []

    /// Draws at 60 frames a second with 4x smoothing, or at 30 with 2x when the phone should
    /// hold back. `PowerPolicy` says which; the scene follows the same notifications it does.
    func applyPower(constrained: Bool = PowerPolicy.systemConstrained()) {
        motionEnds = nil
        view.preferredFramesPerSecond = PowerPolicy.framesPerSecond(constrained: constrained)
        view.antialiasingMode = constrained ? .multisampling2X : .multisampling4X
    }

    /// When the moves under way have all settled, while the board draws at the screen's full rate.
    private var motionEnds: ContinuousClock.Instant?

    /// A piece in motion draws at the screen's full rate (120 frames a second on a ProMotion
    /// phone) until it settles; then the board goes back to its usual rate. A still board, and
    /// a phone that should hold back, never draw faster.
    private func boostFrameRate(for duration: Double) {
        guard duration > 0, !PowerPolicy.systemConstrained() else { return }
        let ends = ContinuousClock.now.advanced(by: .seconds(duration))
        if let current = motionEnds, current > ends {
            // An earlier move is still in the air longer: its own reset comes later.
        } else {
            motionEnds = ends
        }
        view.preferredFramesPerSecond = PowerPolicy.motionFramesPerSecond
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.05) { [weak self] in
            guard let self, let ends = self.motionEnds, ContinuousClock.now >= ends else { return }
            self.applyPower()
        }
    }

    private func watchPower() {
        for name in [ProcessInfo.thermalStateDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange] {
            powerObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.applyPower()
            })
        }
    }

    // MARK: Reading the view

    /// The square under a point of the view. With a piece picked up, a move mark there comes
    /// first, even one seen through a piece standing in front of it. Then the piece there when
    /// a piece is in the way (its head can stand in front of the square behind it), otherwise the stone.
    func square(at point: CGPoint) -> Square? {
        let size = view.bounds.size
        if let state, state.selected != nil {
            for target in state.targets {
                // About the mark's own size, as the camera sees it.
                let frame = camera.frame(of: target, in: size)
                let mark = camera.screenPoint(SculptedCamera.position(of: target), in: size)
                let dx = (point.x - mark.x) / max(frame.width * 0.2, 1)
                let dy = (point.y - mark.y) / max(frame.height * 0.2, 1)
                if dx * dx + dy * dy <= 1 { return target }
            }
        }
        if !framing.lying {
            let hits = view.hitTest(point, options: [
                .searchMode: SCNHitTestSearchMode.closest.rawValue,
                .categoryBitMask: Self.pieceCategory,
                .ignoreHiddenNodes: true,
            ])
            if let hit = hits.first, let id = Self.pieceID(of: hit.node),
               let placed = state?.pieces.first(where: { $0.id == id }) {
                return placed.square
            }
        }
        return camera.square(at: point, in: size)
    }

    /// Square directly under `point` on the `y = 0` board plane, ignoring standing piece meshes
    /// so drag hover and drop target the underlying square accurately.
    func dropSquare(at point: CGPoint) -> Square? {
        camera.square(at: point, in: view.bounds.size)
    }

    /// Intersects a screen-space view point with the `y = 0` board plane for live piece dragging.
    func boardPoint(at point: CGPoint) -> SIMD3<Float>? {
        let near = SIMD3<Float>(view.unprojectPoint(SCNVector3(Float(point.x), Float(point.y), 0)))
        let far = SIMD3<Float>(view.unprojectPoint(SCNVector3(Float(point.x), Float(point.y), 1)))
        let dir = far - near
        guard abs(dir.y) > 0.0001 else { return nil }
        let t = -near.y / dir.y
        guard t > 0 else { return nil }
        let hit = near + dir * t
        return SIMD3<Float>(min(max(hit.x, -4.4), 4.4), 0, min(max(hit.z, -4.4), 4.4))
    }

    /// Moves a piece live under the user's finger while dragging across the 3D board.
    func updateDrag(pieceAt square: Square, to viewPoint: CGPoint) {
        guard let placed = state?.pieces.first(where: { $0.square == square }),
              let node = nodes[placed.id],
              let hit = boardPoint(at: viewPoint) else { return }
        finishArriving(node)
        node.root.removeAction(forKey: "pose")
        node.root.removeAction(forKey: "travel")
        node.root.removeAction(forKey: "shiver")
        node.root.simdPosition = hit
        let y: Float = Self.travelLift + (node.flat ? 0.10 : 0.18)
        node.model.simdTransform = Self.pose(y: y, axis: SIMD3(1, 0, 0), angle: 0, scale: 1, yaw: node.rest)
        if node.flat, let shadow = node.model.childNode(withName: SculptedFlatSet.shadowName, recursively: false) {
            shadow.simdPosition.y = SculptedFlatSet.shadowRestY - y
            shadow.opacity = 0.42
        }
        node.contact.opacity = 0.38
        boostFrameRate(for: 0.2)
    }

    /// Ends a live drag: leaves position in place when committed so `animateMove` glides straight
    /// into the destination, or springs cleanly home when dropped off-target.
    func endDrag(pieceAt square: Square, committed: Bool) {
        guard let placed = state?.pieces.first(where: { $0.square == square }),
              let node = nodes[placed.id] else { return }
        node.root.removeAction(forKey: "shiver")
        if committed {
            node.root.removeAction(forKey: "pose")
            return
        }
        let home = SculptedCamera.position(of: square)
        let start = node.root.simdPosition
        let duration = 0.14
        let back = SCNAction.customAction(duration: duration) { root, elapsed in
            let u = Ease.slowEnd(Float(Double(elapsed) / duration))
            root.simdPosition = start + (home - start) * u
        }
        node.root.runAction(.sequence([back, .run { $0.simdPosition = home }]), forKey: "travel")
        settle(node, lifted: node.lifted)
        boostFrameRate(for: duration + 0.05)
    }

    /// The picture as it is now, for tests and screenshots.
    func snapshot() -> UIImage {
        view.snapshot()
    }

    /// A still picture from any camera, drawn off screen at `scale` pixels per point.
    /// The home screen's hero uses it, so the board can be faded and moved like any image.
    func still(from camera: SculptedCamera, size: CGSize, scale: CGFloat, antialiased: Bool = true) -> UIImage? {
        guard size.width > 1, size.height > 1, let device = MTLCreateSystemDefaultDevice() else { return nil }
        let lens = SCNCamera()
        lens.fieldOfView = CGFloat(camera.fieldOfView * 180 / .pi)
        lens.projectionDirection = .horizontal
        lens.zNear = 1
        lens.zFar = 120
        let eye = SCNNode()
        eye.camera = lens
        eye.simdPosition = camera.eye
        eye.simdLook(at: camera.target, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
        scene.rootNode.addChildNode(eye)
        let turned = rig.simdOrientation
        rig.simdOrientation = simd_quatf(angle: camera.azimuth, axis: SculptedCamera.up)
        defer {
            eye.removeFromParentNode()
            rig.simdOrientation = turned
        }
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = eye
        renderer.autoenablesDefaultLighting = false
        let pixels = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let image = renderer.snapshot(atTime: 0, with: pixels, antialiasingMode: antialiased ? .multisampling4X : .none)
        guard let cgImage = image.cgImage else { return image }
        return UIImage(cgImage: cgImage, scale: scale, orientation: .up)
    }

    /// Where a piece stands on the board now, by its id: for tests.
    func standingPoint(ofPiece id: Int) -> SIMD3<Float>? {
        nodes[id]?.root.simdPosition
    }

    private static func pieceID(of node: SCNNode) -> Int? {
        var current: SCNNode? = node
        while let candidate = current {
            if let name = candidate.name, name.hasPrefix("piece-") {
                return Int(name.dropFirst(6))
            }
            current = candidate.parent
        }
        return nil
    }

    // MARK: Updating

    func apply(_ incoming: SculptedBoardState, animated: Bool) {
        var new = incoming
        if new.matchesPieces {
            new.pieces = Self.carryIdentity(new.pieces.map(\.piece), from: state?.pieces ?? [], nextID: &nextLooseID)
        }
        let isFirst = state == nil
        let animate = animated && state != nil
        let old = state ?? SculptedBoardState()
        guard state != new else { return }
        state = new

        // The finale ends before the pieces move, so a fallen king stands up and then walks home.
        if old.finale != nil, new.finale == nil {
            // A board about to turn around walks the camera itself.
            endFinale(animated: animate && old.flipped == new.flipped)
        }
        // A draw's hush lifts the same way.
        if old.truce != nil, new.truce == nil {
            endTruce(animated: animate)
        }
        labelsNode.isHidden = !new.showsCoordinates
        surroundNode.isHidden = new.floating || new.walnutSlab
        walnutSlabNode.isHidden = new.floating || !new.walnutSlab
        if isFirst && new.walnutSlab || old.walnutSlab != new.walnutSlab {
            applyWalnutSlab(new.walnutSlab)
        }
        if old.framing != new.framing {
            reframe(new.framing, animated: animate && old.flipped == new.flipped)
        }
        if old.flipped != new.flipped {
            orbit(flipped: new.flipped, animated: animate && old.flipped != new.flipped)
        }
        let landing = updatePieces(from: old, to: new, animated: animate)
        if let finale = new.finale, !finale.isSameEnding(as: old.finale) {
            // Once the last move has landed. A game that was over already is only shown.
            let acted = animate && !finale.settled
            playFinale(finale, after: acted ? Self.finaleWait(afterLanding: landing) : 0, animated: acted)
        } else if let finale = new.finale, old.framing != new.framing, let king = nodes[finale.kingID] {
            // Dressed for the other view, the king stays down.
            topple(king, after: 0, animated: false)
        }
        if let truce = new.truce, old.truce?.squares != truce.squares {
            // As the last move lands.
            let acted = animate && !truce.settled
            playTruce(truce, after: acted ? landing : 0, animated: acted)
        }
        if new.checkedKing == nil || old.checkedKing != new.checkedKing || old.lastMove != new.lastMove {
            // A new check shows as the checking piece lands.
            checkShowsAt = new.checkedKing != nil && animate && landing > 0 ? Date().addingTimeInterval(landing) : nil
        }
        if old.marks != new.marks || old.coachMarks != new.coachMarks || old.coachArrows != new.coachArrows
            || old.pieces.isEmpty || (old.framing != new.framing && !new.coachArrows.isEmpty) {
            updateMarks(new)
        }
        if old.heirlooms != new.heirlooms || old.pieces != new.pieces {
            updateHeirlooms(new)
        }
    }

    /// Stretches every move, so a test can photograph one in flight. 1 in the app.
    static var motionScale: Double = 1

    // MARK: Timing, for sounds and haptics

    /// Seconds from a move being played until the moving piece touches down on the 3D board,
    /// so its sound and haptic can wait for it. Same timing as the animation.
    static func landingDelay(for move: PlayedMove, in game: GameModel) -> TimeInterval {
        guard let squares = Notation.squares(of: move.uci) else { return 0 }
        let byPerson = game.humanColors.contains(move.color)
        let promotion = move.uci.count == 5
        // A pawn that waited on the last rank for the picker: its new piece rises in its place.
        // One played in one go (the computer's, or Leo's for the person) walks there first.
        if promotion, game.promotedInPlace { return riseDelay + riseTime }
        return touchdown(from: squares.from, to: squares.to,
                         knight: !promotion && game.piece(at: squares.to)?.kind == .knight,
                         taken: move.isCapture ? game.captureEvents.last?.piece.kind : nil, lifted: byPerson)
    }

    /// Seconds from one piece starting its move until it touches down on the 3D board: a knight
    /// hops, a capture (`taken`, the piece it takes) slows down, a queen or rook taken most, and a
    /// piece already lifted by the person sets off sooner. Same timing as the animation.
    static func touchdown(from: Square, to: Square, knight: Bool, taken: Piece.Kind?, lifted: Bool) -> TimeInterval {
        MoveTiming(from: from, to: to, knight: knight, capturing: taken != nil, lifted: lifted,
                   dramatic: taken == .queen || taken == .rook).touchdown
    }

    /// Seconds from a mating move being played until the fallen king has settled.
    static func finaleDelay(for move: PlayedMove, in game: GameModel) -> TimeInterval {
        finaleDelay(afterLanding: landingDelay(for: move, in: game))
    }

    /// Seconds until the fallen king has settled, when the last move touches down `landing`
    /// seconds from now: 0 for a game decided off the board, by the clock or a resignation.
    static func finaleDelay(afterLanding landing: TimeInterval) -> TimeInterval {
        finaleWait(afterLanding: landing) + fallTime(reduced: UIAccessibility.isReduceMotionEnabled)
    }

    /// The finale starts once the last move has landed and settled a moment.
    private static func finaleWait(afterLanding landing: TimeInterval) -> TimeInterval {
        max(0.75 * motionScale, landing + 0.3 * motionScale)
    }

    /// How long the losing king takes to go over.
    private static func fallTime(reduced: Bool) -> TimeInterval {
        reduced ? 0.01 : 1.15 * motionScale
    }

    /// A promoted pawn's new piece starts to rise this long after the player's choice, and
    /// stands at full height `riseTime` later: the gap between a promotion's two taps in the
    /// hand (`MoveFeel.riseGap`).
    static let riseDelay = 0.14
    static let riseTime = 0.15

    private var nextLooseID = 1_000_000

    /// Gives each piece the id of the piece it most likely is: the same piece on the same
    /// square first, then the nearest one of its kind and color, else a new id.
    static func carryIdentity(_ pieces: [Piece], from current: [PlacedPiece], nextID: inout Int) -> [PlacedPiece] {
        var unmatched = current
        var result: [PlacedPiece] = []
        var moved: [Piece] = []
        for piece in pieces {
            if let i = unmatched.firstIndex(where: { $0.piece == piece }) {
                result.append(PlacedPiece(id: unmatched[i].id, piece: piece))
                unmatched.remove(at: i)
            } else {
                moved.append(piece)
            }
        }
        for piece in moved {
            let candidates = unmatched.indices.filter {
                unmatched[$0].piece.kind == piece.kind && unmatched[$0].piece.color == piece.color
            }
            let distance = { (i: Int) -> Int in
                let other = unmatched[i].square
                let dx = other.fileIndex - piece.square.fileIndex
                let dz = other.rankIndex - piece.square.rankIndex
                return dx * dx + dz * dz
            }
            if let i = candidates.min(by: { distance($0) < distance($1) }) {
                result.append(PlacedPiece(id: unmatched[i].id, piece: piece))
                unmatched.remove(at: i)
            } else {
                result.append(PlacedPiece(id: nextID, piece: piece))
                nextID += 1
            }
        }
        return result.sorted { $0.id < $1.id }
    }

    /// A camera set from outside, such as the home screen's hero turning with the scroll.
    /// While it is set the board no longer fits itself to the view; only the shape is kept up to date.
    var heldCamera: SculptedCamera? {
        didSet {
            guard var held = heldCamera else { return }
            if size.width > 1, size.height > 1 { held.aspect = Float(size.width / size.height) }
            // Close-ups come nearer the pieces than the game's camera ever does.
            cameraNode.camera?.zNear = 0.5
            // The lens follows the held camera too, so the view matches its framing math and its stills.
            cameraNode.camera?.fieldOfView = CGFloat(held.fieldOfView * 180 / .pi)
            cameraNode.removeAction(forKey: "orbit")
            camera = held
            place(held)
        }
    }

    /// A faceted stone stage under the board, in two steps, for the stage home. Nil takes it away.
    var plinth: UIColor? {
        didSet {
            guard plinth != oldValue else { return }
            fadeShadowsPastFrame()
            plinthNode?.removeFromParentNode()
            plinthNode = nil
            guard let color = plinth else { return }
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.diffuse.contents = Self.stone(color)
            material.roughness.contents = 0.9
            material.metalness.contents = 0.0
            let holder = SCNNode()
            // The top step: its face just under the shadow catcher, so the board's shadow falls on it.
            let top = SCNCone(topRadius: 6.5, bottomRadius: 7.1, height: 2.0)
            top.radialSegmentCount = 9
            top.materials = [material]
            let topNode = SCNNode(geometry: top)
            topNode.simdPosition = SIMD3(0, -0.145 - 1.0, 0)
            holder.addChildNode(topNode)
            let base = SCNCone(topRadius: 8.0, bottomRadius: 9.2, height: 1.4)
            base.radialSegmentCount = 10
            base.materials = [material]
            let baseNode = SCNNode(geometry: base)
            baseNode.simdPosition = SIMD3(0, -0.145 - 2.0 - 0.7, 0)
            baseNode.simdEulerAngles = SIMD3(0, 0.3, 0)
            holder.addChildNode(baseNode)
            holder.enumerateHierarchy { node, _ in
                node.castsShadow = false
                node.renderingOrder = -10
            }
            scene.rootNode.addChildNode(holder)
            plinthNode = holder
        }
    }

    /// The floor that shows the board's and pieces' shadows on whatever is behind the view.
    private var shadowCatcher: SCNMaterial?

    /// The pieces' long shadows fade out just past the frame, so the edge of the view never cuts
    /// them off in a straight line. On the stone stage the whole floor is in view, so they stay.
    private func fadeShadowsPastFrame() {
        shadowCatcher?.shaderModifiers = plinth != nil ? nil : [.fragment: """
        float4 world = scn_frame.inverseViewTransform * float4(_surface.position, 1.0);
        float2 p = abs(world.xz);
        float d = pow(pow(p.x, 6.0) + pow(p.y, 6.0), 1.0 / 6.0);
        _output.color *= smoothstep(4.85, 4.4, d);
        """]
    }

    /// Stone: the color, flecked lighter and darker.
    private static func stone(_ color: UIColor) -> UIImage {
        let size = CGSize(width: 256, height: 256)
        return UIGraphicsImageRenderer(size: size).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            var generator = SystemRandomNumberGenerator()
            for _ in 0..<4200 {
                let light = Bool.random(using: &generator)
                let alpha = CGFloat.random(in: 0.04...0.22, using: &generator)
                (light ? UIColor.white : UIColor.black).withAlphaComponent(alpha).setFill()
                let side = CGFloat.random(in: 1...3, using: &generator)
                let x = CGFloat.random(in: 0..<size.width, using: &generator)
                let y = CGFloat.random(in: 0..<size.height, using: &generator)
                context.fill(CGRect(x: x, y: y, width: side, height: side))
            }
        }
    }

    private var plinthNode: SCNNode?

    private func layout(_ newSize: CGSize) {
        guard newSize.width > 1, newSize.height > 1, newSize != size else { return }
        size = newSize
        if var held = heldCamera {
            held.aspect = Float(newSize.width / newSize.height)
            camera = held
            place(held)
            return
        }
        let flipped = state?.flipped ?? false
        camera = .fitted(aspect: Float(newSize.width / newSize.height), flipped: flipped, framing: framing)
        cameraNode.removeAction(forKey: "orbit")
        place(camera)
        if let point = leanPoint {
            // The finale keeps its close view through a resize, without moving again.
            cameraNode.removeAction(forKey: "finale")
            let pose = Self.leaned(camera, toward: point)
            cameraNode.simdPosition = pose.eye
            cameraNode.simdLook(at: pose.target, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
        }
    }

    // MARK: Pieces

    private final class PieceNode {
        let id: Int
        var piece: Piece
        /// Stands on the square, turned to face the player.
        let root = SCNNode()
        /// The sculpture itself: lifted, leaned and tipped by the animations. On the flat
        /// board it is the flat piece instead.
        var model: SCNNode
        /// Shows the flat piece (SculptedFlatSet) rather than the carved one.
        var flat = false
        /// A soft shadow on the stone, darkest right under the foot.
        let contact: SCNNode
        /// The history it shows now, and the parts of the model it changed for it.
        var heirloom: Heirloom?
        var heirloomUndo: [(node: SCNNode, geometry: SCNGeometry?)] = []
        var heirloomParts: [SCNNode] = []
        /// Turned about its own axis so it reads best (the knight nearly side-on).
        let yaw: Float
        /// The piece at rest in its own frame: turned by `yaw`, and in Flat laid down
        /// on its side. Every pose of the model ends with it.
        var rest: simd_float4x4
        /// Seen flat from above: no tipping over at the end of the game.
        var lies = false
        let baseRadius: Float
        /// Raised for the selection.
        var lifted = false

        init(id: Int, piece: Piece, model: SCNNode, contact: SCNNode) {
            self.id = id
            self.piece = piece
            self.model = model
            self.contact = contact
            switch piece.kind {
            // Nearly side-on, so the head reads as a horse at a glance.
            case .knight: yaw = 6 * .pi / 180
            case .bishop: yaw = -112 * .pi / 180
            default: yaw = 0
            }
            rest = matrix_identity_float4x4
            // The bases' radii, at the game's 1.1 scale (scripts/sculpted/pieces.py and gilded.py),
            // so the contact shadow ends at the foot and a falling piece tips over its rim.
            switch piece.kind {
            case .king: baseRadius = 0.34
            case .queen, .rook: baseRadius = 0.33
            case .knight: baseRadius = 0.32
            case .bishop: baseRadius = 0.315
            case .pawn: baseRadius = 0.285
            }
        }
    }

    private static let selectionLift: Float = 0.12
    private static let travelLift: Float = 0.16

    private func makeNode(for placed: PlacedPiece) -> PieceNode {
        let model = assets.makePiece(placed.piece.kind, color: placed.piece.color, look: look)
        let contact = SCNNode(geometry: Self.contactGeometry)
        contact.simdPosition = SIMD3(0, 0.0012, 0)
        contact.simdOrientation = Self.flat
        contact.renderingOrder = 5
        contact.castsShadow = false
        let node = PieceNode(id: placed.id, piece: placed.piece, model: model, contact: contact)
        node.root.name = "piece-\(placed.id)"
        node.root.addChildNode(contact)
        node.root.addChildNode(model)
        node.root.simdPosition = SculptedCamera.position(of: placed.square)
        node.root.simdOrientation = simd_quatf(angle: (state?.flipped ?? false) ? .pi : 0, axis: SculptedCamera.up)
        layDown(node, framing: framing)
        setPose(node, y: 0)
        piecesNode.addChildNode(node.root)
        nodes[placed.id] = node
        return node
    }

    /// Moves, removes and adds pieces. Returns the seconds until the move's piece touches
    /// down, 0 when nothing was played.
    @discardableResult
    private func updatePieces(from old: SculptedBoardState, to new: SculptedBoardState, animated: Bool) -> Double {
        let oldByID = Dictionary(old.pieces.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let newIDs = Set(new.pieces.map(\.id))

        var moved = new.pieces.filter { placed in oldByID[placed.id].map { $0.square != placed.square } ?? false }
        var added = new.pieces.filter { oldByID[$0.id] == nil }
        var removed = old.pieces.filter { !newIDs.contains($0.id) }

        guard animated else {
            snap(to: new)
            return 0
        }

        // A pawn the computer promotes leaves its square as its new piece appears on the last
        // rank: the pawn walks there first, then turns into it as it lands.
        var promotion: (pawnID: Int, successor: PlacedPiece)?
        if let last = new.lastMove, last != old.lastMove,
           let pawn = removed.first(where: { $0.square == last.from && $0.piece.kind == .pawn }),
           let successor = added.first(where: { $0.square == last.to && $0.piece.color == pawn.piece.color }) {
            removed.removeAll { $0.id == pawn.id }
            added.removeAll { $0.id == successor.id }
            moved.append(PlacedPiece(id: pawn.id, piece: Piece(.pawn, color: pawn.piece.color, square: last.to)))
            promotion = (pawn.id, successor)
        }

        // A new game or a position set up by hand: everything glides home together.
        let bulk = moved.count > 2 || added.count + removed.count > 2
        let lead = moved.first { $0.square == new.lastMove?.to } ?? moved.first
        let leadOrigin = lead.flatMap { oldByID[$0.id] }.map { SculptedCamera.position(of: $0.square) }
        var leadTiming = MoveTiming.quick
        var touchdown = 0.0
        // Taking a rook or a queen is a big moment: the move slows down and the board shakes.
        let bigCapture = !bulk && removed.contains {
            isCapture($0, in: new, old: old) && ($0.piece.kind == .queen || $0.piece.kind == .rook)
        }

        let isCastle = !bulk && moved.count == 2 && moved.contains { placed in
            placed.piece.kind == .king && oldByID[placed.id].map { abs(placed.square.fileIndex - $0.square.fileIndex) == 2 } ?? false
        }

        for placed in moved {
            guard let node = nodes[placed.id], let before = oldByID[placed.id] else { continue }
            let capturing = placed.id == lead?.id && removed.contains { isCapture($0, in: new, old: old) }
            var timing = bulk ? MoveTiming.bulk : MoveTiming(
                from: before.square, to: placed.square, knight: placed.piece.kind == .knight,
                capturing: capturing, lifted: node.lifted, dramatic: capturing && bigCapture
            )
            let isCastlingRook = isCastle && placed.piece.kind == .rook
            if isCastlingRook, old.rookWait > 0,
               simd_distance(node.root.simdPosition, SculptedCamera.position(of: placed.square)) < 0.001 {
                // Castling taken back while the rook still waited for its hand: it never left its square.
                node.piece = placed.piece
                node.root.removeAction(forKey: "travel")
                node.contact.removeAction(forKey: "contact")
                settle(node, lifted: false)
                continue
            }
            if isCastlingRook, !UIAccessibility.isReduceMotionEnabled {
                timing.hop = 0.32
            }
            let delay = isCastlingRook && !UIAccessibility.isReduceMotionEnabled ? max(0.12, new.rookWait) : 0
            let promoting = placed.id == promotion?.pawnID
            // A pawn about to turn into its new piece doesn't rock as it lands.
            if promoting { timing.wobble = 0 }
            if placed.id == lead?.id {
                leadTiming = timing
                touchdown = timing.touchdown
            }
            node.piece = placed.piece
            node.lifted = false
            animateMove(node, to: placed.square, timing: timing,
                        dust: bulk ? 0 : (capturing ? (bigCapture ? 1.6 : 1.2) : 1),
                        delay: delay)
            if promoting, let successor = promotion?.successor {
                nodes[placed.id] = nil
                vanish(node, after: timing.touchdown, duration: 0.14, key: "promotion")
                appear(makeNode(for: successor), after: timing.touchdown)
            }
        }
        if bigCapture {
            shake(after: leadTiming.touchdown, strength: 0.05)
        }

        for gone in removed {
            guard let node = nodes[gone.id] else { continue }
            nodes[gone.id] = nil
            if let successor = added.first(where: { $0.square == gone.square && $0.piece.color == gone.piece.color }), !bulk {
                // The player's promotion: the pawn sinks away and its new piece rises in its place.
                vanish(node, after: 0, duration: 0.18)
                appear(makeNode(for: successor), after: Self.riseDelay)
                touchdown = max(touchdown, Self.riseDelay + Self.riseTime)
            } else if !bulk, isCapture(gone, in: new, old: old) {
                if old.rookWait > 0, gone.piece.kind == .rook {
                    // A castled rook that still waited for its hand is taken where it belongs.
                    node.root.removeAction(forKey: "travel")
                    node.root.simdPosition = SculptedCamera.position(of: gone.square)
                }
                let origin = leadOrigin ?? SculptedCamera.position(of: gone.square) + SIMD3(0, 0, 1)
                topple(node, awayFrom: origin, timing: leadTiming)
            } else {
                vanish(node, after: 0, duration: 0.2)
            }
        }

        for placed in added where nodes[placed.id] == nil {
            // A piece brought back by an undo waits for the piece leaving its square.
            appear(makeNode(for: placed), after: bulk ? 0.1 : 0.22)
        }

        // The selected piece rises a little; the one let go of settles back.
        for placed in new.pieces {
            guard let node = nodes[placed.id], !moved.contains(where: { $0.id == placed.id }),
                  !added.contains(where: { $0.id == placed.id }) else { continue }
            let wantsLift = new.selected == placed.square
            if wantsLift != node.lifted {
                node.lifted = wantsLift
                settle(node, lifted: wantsLift)
            }
        }
        return bulk ? 0 : touchdown
    }

    /// Whether a piece left the board because it was taken in the move just played.
    private func isCapture(_ gone: PlacedPiece, in new: SculptedBoardState, old: SculptedBoardState) -> Bool {
        guard let capture = new.lastCapture, capture.id != old.lastCapture?.id else { return false }
        return capture.piece == gone.piece
    }

    /// Puts every piece where it belongs at once.
    private func snap(to new: SculptedBoardState) {
        let keep = Set(new.pieces.map(\.id))
        for (id, node) in nodes where !keep.contains(id) {
            node.root.removeFromParentNode()
            nodes[id] = nil
        }
        for placed in new.pieces {
            let node = nodes[placed.id] ?? makeNode(for: placed)
            node.root.removeAllActions()
            node.piece = placed.piece
            node.root.simdPosition = SculptedCamera.position(of: placed.square)
            node.root.opacity = 1
            node.lifted = new.selected == placed.square
            setPose(node, y: node.lifted ? Self.selectionLift : 0)
        }
    }

    /// How long each part of a move takes, in seconds.
    private struct MoveTiming {
        var lift: Double
        var travel: Double
        var land: Double
        var wobble: Double
        var hop: Float
        var lean: Float
        /// A big capture: the arc peaks late and comes down hard instead of setting down softly.
        var slam = false

        static let quick = MoveTiming(lift: 0.1, travel: 0.25, land: 0.08, wobble: 0.34, hop: 0, lean: 0)
        static let bulk = MoveTiming(lift: 0.06, travel: 0.42, land: 0.08, wobble: 0, hop: 0.12, lean: 0)

        init(lift: Double, travel: Double, land: Double, wobble: Double, hop: Float, lean: Float) {
            self.lift = lift
            self.travel = travel
            self.land = land
            self.wobble = wobble
            self.hop = hop
            self.lean = lean
        }

        /// Longer moves take a little longer, growing with the square root of the distance.
        /// Knights hop in an arc. A capture slows the move so the taken piece can fall first.
        init(from: Square, to: Square, knight: Bool, capturing: Bool, lifted: Bool, dramatic: Bool = false) {
            let dx = Double(to.fileIndex - from.fileIndex)
            let dz = Double(to.rankIndex - from.rankIndex)
            let distance = (dx * dx + dz * dz).squareRoot()
            lift = lifted ? 0.06 : 0.1
            travel = (0.16 + 0.075 * distance.squareRoot()) * (capturing ? 1.35 : 1) * (dramatic ? 1.7 : 1)
            land = dramatic ? 0.06 : 0.08
            wobble = 0.34
            // Knights jump in an arc; a big capture rises high and slams down.
            hop = knight ? 0.58 : (dramatic ? 0.3 : 0)
            lean = (knight ? 6 : (dramatic ? 5 : 2)) * .pi / 180
            slam = dramatic
            if UIAccessibility.isReduceMotionEnabled {
                hop = 0
                lean = 0
                wobble = 0
                slam = false
            }
            let stretch = SculptedBoardScene.motionScale
            lift *= stretch
            travel *= stretch
            land *= stretch
            wobble *= stretch
        }

        var total: Double { lift + travel + land + wobble }
        /// When the piece touches down, before it rocks to rest.
        var touchdown: Double { lift + travel + land }
        /// The whole time in the air: the lift, the travel and the set-down are one movement.
        var flight: Double { touchdown }
    }

    private func animateMove(_ node: PieceNode, to square: Square, timing: MoveTiming, dust: Float = 1, delay: Double = 0) {
        finishArriving(node)
        node.root.removeAction(forKey: "shiver")
        let start = node.root.simdPosition
        let end = SculptedCamera.position(of: square)
        let startY = node.model.simdPosition.y
        let offset = end - start
        let flat = SIMD3<Float>(offset.x, 0, offset.z)
        let direction = simd_length(flat) > 0.001 ? simd_normalize(flat) : SIMD3<Float>(0, 0, -1)
        // Leaning into the move: the top runs ahead along the way it travels.
        let axis = local(simd_cross(SculptedCamera.up, direction), in: node)
        let yaw = node.rest
        let model = node.model
        let isFlatPiece = node.flat
        let flatShadow = isFlatPiece ? model.childNode(withName: SculptedFlatSet.shadowName, recursively: false) : nil
        let lift = Self.travelLift
        let t = timing
        // A king that began to stand up this very moment keeps rising as it is carried home.
        let lie: Lie? = rising.flatMap { nodes[$0.id] === node && CACurrentMediaTime() - $0.began < 0.1 ? $0.lie : nil }
        if lie != nil { rising = nil }
        let riseTime = min(Lie.riseTime, t.total)

        let peak = lift + t.hop
        let flight = t.flight
        let travel = SCNAction.customAction(duration: flight) { root, elapsed in
            let u = Float(min(Double(elapsed) / max(flight, 0.001), 1))
            root.simdPosition = start + offset * Ease.smoother(u)
        }
        let travelSeq = SCNAction.sequence(
            (delay > 0 ? [.wait(duration: delay)] : []) + [travel, .run { $0.simdPosition = end }]
        )
        node.root.runAction(travelSeq, forKey: "travel")
        let action = SCNAction.customAction(duration: t.total) { _, elapsed in
            let time = Double(elapsed)
            var y: Float = 0
            var tilt: Float = 0
            if time < flight {
                let u = Float(time / flight)
                let arch = t.slam ? sin(.pi * pow(u, 1.6)) : pow(max(0, sin(.pi * u)), 1.3)
                y = startY * (1 - Ease.smooth(u)) + peak * arch
                tilt = isFlatPiece ? 0 : t.lean * sin(.pi * u)
            } else if !isFlatPiece {
                let u = Float((time - flight) / max(t.wobble, 0.001))
                tilt = 2.2 * .pi / 180 * exp(-4 * u) * sin(3 * .pi * u)
            }
            let pose = Self.pose(y: y, axis: axis, angle: tilt, scale: 1, yaw: yaw)
            model.simdTransform = lie.map { $0.lean(at: time, within: riseTime) * pose } ?? pose
            if let flatShadow {
                flatShadow.simdPosition.y = SculptedFlatSet.shadowRestY - y
                flatShadow.opacity = CGFloat(max(0.45, 1.0 - y * 1.4))
            }
        }
        let poseSeq = delay > 0 ? SCNAction.sequence([.wait(duration: delay), action]) : action
        node.root.runAction(poseSeq, forKey: "pose")
        let contactSeq = SCNAction.sequence(
            (delay > 0 ? [.wait(duration: delay)] : []) + [
                .fadeOpacity(to: 0.45, duration: flight * 0.35),
                .wait(duration: flight * 0.25),
                .fadeOpacity(to: 1, duration: flight * 0.4),
            ]
        )
        node.contact.runAction(contactSeq, forKey: "contact")
        boostFrameRate(for: delay + t.total)
        if dust > 0 {
            // A soft puff of dust as it touches down.
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + t.touchdown) { [weak self] in
                // Unless it was taken back meanwhile.
                guard node.piece.square == square else { return }
                self?.puff(at: end, strength: dust, radius: node.baseRadius)
            }
        }
    }

    /// A ring of dust that spreads from a piece's foot and fades.
    private func puff(at position: SIMD3<Float>, strength: Float, radius: Float) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let node = SCNNode(geometry: dustMark)
        node.simdPosition = position + SIMD3(0, 0.004, 0)
        node.simdOrientation = Self.flat
        node.renderingOrder = 9
        node.castsShadow = false
        let from = radius * 2.2
        let to = radius * (3.2 + 1.4 * strength)
        node.scale = SCNVector3(from, from, 1)
        node.opacity = CGFloat(min(0.55 + 0.25 * strength, 1))
        let duration = 0.42 * Self.motionScale
        let grow = SCNAction.customAction(duration: duration) { node, elapsed in
            let u = Ease.slowEnd(Float(Double(elapsed) / duration))
            let s = from + (to - from) * u
            node.scale = SCNVector3(s, s, 1)
        }
        node.runAction(.sequence([.group([grow, .fadeOut(duration: duration)]), .removeFromParentNode()]))
        effectsNode.addChildNode(node)
    }

    /// The camera shudders, as if the board took a blow.
    private func shake(after delay: Double, strength: Float) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let resting = camera
        let duration = 0.4 * Self.motionScale
        let jolt = SCNAction.customAction(duration: duration) { node, elapsed in
            let u = Float(Double(elapsed) / duration)
            let amount = strength * exp(-5 * u)
            let offset = SIMD3<Float>(sin(u * 46) * amount, cos(u * 38) * amount * 0.6, sin(u * 29) * amount * 0.4)
            node.simdPosition = resting.eye + offset
            node.simdLook(at: resting.target + offset * 0.3, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
        }
        let settle = SCNAction.run { node in
            node.simdPosition = resting.eye
            node.simdLook(at: resting.target, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
        }
        cameraNode.runAction(.sequence([.wait(duration: delay), jolt, settle]), forKey: "shake")
    }

    // MARK: The finale

    /// The losing king tips over slowly and stays down, the studio dims, a warm glow
    /// gathers under the king and, from the player's chair, the camera leans in.
    private func playFinale(_ finale: SculptedFinale, after delay: Double, animated: Bool) {
        guard let node = nodes[finale.kingID] else { return }
        fallenID = finale.kingID
        let reduce = UIAccessibility.isReduceMotionEnabled || !animated
        let fallTime = Self.fallTime(reduced: reduce)
        // The red under the king gives way to the glow as it goes over; a king already down has none.
        checkFadesAt = animated ? Date().addingTimeInterval(delay + fallTime * 0.3) : Date.distantPast
        topple(node, after: delay, animated: animated)

        // A warm glow on the stone where the king lies.
        finaleGlow?.removeFromParentNode()
        let glow = SCNNode(geometry: Self.mark(size: 2.6, color: look.finaleGlow, alpha: 0.85, mask: MarkImages.glow))
        glow.simdPosition = SculptedCamera.position(of: finale.square) + SIMD3(0, 0.0025, 0)
        glow.simdOrientation = Self.flat
        glow.renderingOrder = 7
        glow.castsShadow = false
        glow.opacity = 0
        // It gathers as the king lands, breathes twice and then rests.
        let breath = SCNAction.sequence([.fadeOpacity(to: 0.5, duration: 1.2), .fadeOpacity(to: 0.9, duration: 1.2)])
        glow.runAction(.sequence([
            .wait(duration: delay + fallTime * 0.6),
            .fadeOpacity(to: 0.9, duration: 0.6),
            SCNAction.repeat(breath, count: 2),
            .fadeOpacity(to: 0.75, duration: 1.0),
        ]))
        effectsNode.addChildNode(glow)
        finaleGlow = glow

        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.fallenID == finale.kingID else { return }
            self.dim(1, duration: reduce ? 0 : 1.0)
            // A board turning around keeps its walk. Seen from straight above the camera stays
            // where it is, as over a flat board: a lean from there turned the whole board
            // around under the player, upside down for a king on the near side (straight down
            // has no "up" for the camera to keep).
            if !reduce, !self.framing.lying, self.cameraNode.action(forKey: "orbit") == nil {
                let point = SculptedCamera.position(of: finale.square)
                self.leanPoint = point
                self.leanIn(toward: point)
            }
        }
    }

    /// How far over the king goes.
    private static let fallReach: Float = 84 * .pi / 180

    /// Lays the losing king down, `delay` seconds from now. The carved king tips over sideways
    /// about the edge of its foot, so the crown falls across the player's view. The cut-out king,
    /// seen from straight above, can't tip up off the board: it turns onto its side where it
    /// stands, crown to the player's right, as a king laid down is drawn in a chess book.
    private func topple(_ node: PieceNode, after delay: Double, animated: Bool) {
        let fallTime = Self.fallTime(reduced: UIAccessibility.isReduceMotionEnabled || !animated)
        // Slow to start, then down, with a small bounce as it hits the stone.
        let progress: (CGFloat) -> Float = { elapsed in
            let u = Float(Double(elapsed) / fallTime)
            let drop = Ease.slowStart(min(u / 0.82, 1))
            let bounce: Float = u > 0.82 ? 0.06 * sin(.pi * (u - 0.82) / 0.18) : 0
            return drop - bounce
        }
        let fall: SCNAction
        if node.flat {
            // The picture and its shadow turn in place; the shadow stays where the light throws it.
            fallenLie = nil
            node.model.removeAction(forKey: "lie")
            let parts = node.model.childNodes
            let reach = Self.fallReach
            fall = SCNAction.customAction(duration: fallTime) { _, elapsed in
                let turn = simd_quatf(angle: -reach * progress(elapsed), axis: SculptedCamera.up)
                for part in parts { part.simdOrientation = turn * Self.flat }
            }
        } else {
            let away = SIMD3<Float>(camera.azimuth == 0 ? 1 : -1, 0, 0)
            let direction = local(away, in: node)
            let axis = local(simd_cross(SculptedCamera.up, away), in: node)
            let pivot = direction * node.baseRadius
            let yaw = node.rest
            // A king already lying flat stays down rather than tipping up off the board.
            let reach: Float = node.lies ? 0 : Self.fallReach
            fallenLie = Lie(pivot: pivot, axis: axis, reach: reach)
            let model = node.model
            fall = SCNAction.customAction(duration: fallTime) { _, elapsed in
                let turn = simd_quatf(angle: reach * progress(elapsed), axis: axis)
                model.simdTransform = Self.translation(pivot) * simd_float4x4(turn) * Self.translation(-pivot)
                    * yaw
            }
        }
        node.root.runAction(.sequence([.wait(duration: delay), fall]), forKey: "pose")
        node.contact.runAction(.sequence([.wait(duration: delay), .fadeOpacity(to: 0.4, duration: fallTime)]), forKey: "contact")
    }

    /// Back to the full studio and the usual camera, with the king on its feet.
    private func endFinale(animated: Bool) {
        finaleGlow?.removeAllActions()
        finaleGlow?.runAction(.sequence([.fadeOut(duration: 0.2), .removeFromParentNode()]))
        finaleGlow = nil
        if let id = fallenID, let node = nodes[id] {
            node.root.removeAction(forKey: "pose")
            node.contact.opacity = 1
            if node.flat {
                // The cut-out king turns back upright where it stands.
                let parts = node.model.childNodes
                if animated, !UIAccessibility.isReduceMotionEnabled, let from = parts.first?.simdOrientation {
                    let upright = SCNAction.customAction(duration: Lie.riseTime) { _, elapsed in
                        let turn = simd_slerp(from, Self.flat, Ease.smooth(Float(Double(elapsed) / Lie.riseTime)))
                        for part in parts { part.simdOrientation = turn }
                    }
                    node.model.runAction(upright, forKey: "lie")
                } else {
                    node.model.removeAction(forKey: "lie")
                    for part in parts { part.simdOrientation = Self.flat }
                }
                setPose(node, y: 0)
            } else if animated, !UIAccessibility.isReduceMotionEnabled, let lie = fallenLie, lie.reach > 0 {
                // The king gets up over a quarter of a second rather than in one frame. A walk
                // home that starts right now (a rematch) takes the rise over: see `animateMove`.
                rising = (id, lie, CACurrentMediaTime())
                let model = node.model
                let yaw = node.rest
                let stand = SCNAction.customAction(duration: Lie.riseTime) { _, elapsed in
                    model.simdTransform = lie.lean(at: Double(elapsed))
                        * Self.pose(y: 0, axis: SIMD3(1, 0, 0), angle: 0, scale: 1, yaw: yaw)
                }
                node.root.runAction(stand, forKey: "pose")
            } else {
                setPose(node, y: 0)
            }
        }
        fallenID = nil
        fallenLie = nil
        leanPoint = nil
        checkFadesAt = nil
        dim(0, duration: animated ? 0.4 : 0)
        cameraNode.removeAction(forKey: "finale")
        let resting = camera
        if animated, !UIAccessibility.isReduceMotionEnabled {
            let from = cameraNode.simdPosition
            let duration = 0.5
            let back = SCNAction.customAction(duration: duration) { node, elapsed in
                let u = Ease.smooth(Float(Double(elapsed) / duration))
                node.simdPosition = from + (resting.eye - from) * u
                node.simdLook(at: resting.target, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
            }
            cameraNode.runAction(back, forKey: "finale")
        } else {
            place(resting)
        }
    }

    /// The studio for the framing. From straight above, the board mirrors whatever is overhead,
    /// so it takes the studio with a dark ceiling: the stone keeps the deep color it shows tilted,
    /// instead of a milky veil. The fine line round the squares glows brighter (`SculptedFlatSet.glow`).
    private func light(for framing: SculptedCamera.Framing) {
        litFromAbove = framing.lying
        scene.lightingEnvironment.contents = assets.environment(look, above: litFromAbove)
        inlay?.emission.contents = litFromAbove ? SculptedFlatSet.glow(look) : inlayGlow
        applyPresence()
    }

    // MARK: Someone at the table

    /// A rival's light from across the board, or nil for none. Seen from above (the flat view)
    /// there is no across, so it is left out there.
    var presence: SculptedPresence? {
        didSet {
            guard presence != oldValue else { return }
            applyPresence()
        }
    }

    /// How bright the presence is at full strength. An omni light comes out about as bright as
    /// the key's spot for the same number (see `SculptedLook.lit`).
    static let presenceIntensity: Float = 520

    private func applyPresence() {
        guard let presence, presence.strength > 0.001, !litFromAbove else {
            presenceNode?.isHidden = true
            return
        }
        let node = presenceNode ?? makePresenceNode()
        node.isHidden = false
        node.simdPosition = presence.position
        guard let light = node.light else { return }
        light.color = presence.color
        light.intensity = CGFloat(Self.presenceIntensity * min(presence.strength, 1.5))
        light.attenuationEndDistance = CGFloat(presence.reach)
    }

    /// The light, in the rig with the studio's own, so it stays across from the camera.
    private func makePresenceNode() -> SCNNode {
        let light = SCNLight()
        light.type = .omni
        light.castsShadow = false
        light.attenuationStartDistance = 0.5
        light.attenuationFalloffExponent = 1.6
        let node = SCNNode()
        node.light = light
        rig.addChildNode(node)
        presenceNode = node
        return node
    }

    /// The studio lights down to a warm hush for the game's ending, or back up: all the way down
    /// (`level` 1) for a fallen king, halfway for a draw, 0 for the full studio.
    private func dim(_ level: CGFloat, duration: Double) {
        hush = level
        SCNTransaction.begin()
        SCNTransaction.animationDuration = duration
        let baseKey: CGFloat = state?.walnutSlab == true ? Self.walnutSlabKeyIntensity : look.key
        let baseEnv: CGFloat = state?.walnutSlab == true ? max(look.environment, 0.85) : look.environment
        keyLight?.intensity = baseKey * (1 - 0.5 * level)
        rimLight?.intensity = look.rim * (1 - 0.4 * level)
        scene.lightingEnvironment.intensity = baseEnv * (1 - 0.45 * level)
        // The cut-out pieces light themselves, so this board's follow by hand.
        for node in nodes.values where node.flat { SculptedFlatSet.dim(node.model, to: level) }
        SCNTransaction.commit()
    }

    // MARK: A drawn game

    /// How far the studio dims for a draw: half of a fallen king's hush (`BoardEnding.hush`).
    private static let truceHush: CGFloat = 0.5

    /// Nobody won: `delay` seconds from now a soft warm light gathers under each king and the
    /// studio dims halfway. No king falls, and the camera stays where it is.
    private func playTruce(_ truce: SculptedTruce, after delay: Double, animated: Bool) {
        truceGlows.forEach { $0.removeFromParentNode() }
        truceGlows = []
        truceTurn += 1
        let turn = truceTurn
        let reduce = UIAccessibility.isReduceMotionEnabled || !animated
        for square in truce.squares {
            let glow = SCNNode(geometry: Self.mark(size: 2.2, color: look.finaleGlow, alpha: 0.85, mask: MarkImages.glow))
            glow.simdPosition = SculptedCamera.position(of: square) + SIMD3(0, 0.0025, 0)
            glow.simdOrientation = Self.flat
            glow.renderingOrder = 7
            glow.castsShadow = false
            glow.opacity = 0
            glow.runAction(.sequence([.wait(duration: delay), .fadeOpacity(to: 0.6, duration: reduce ? 0 : 0.8)]))
            effectsNode.addChildNode(glow)
            truceGlows.append(glow)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            // A board set up again in the meantime keeps its full studio.
            guard let self, self.truceTurn == turn else { return }
            self.dim(Self.truceHush, duration: reduce ? 0 : 1.0)
        }
    }

    /// Back to the full studio, the kings' lights gone.
    private func endTruce(animated: Bool) {
        truceTurn += 1
        for glow in truceGlows {
            glow.removeAllActions()
            glow.runAction(.sequence([.fadeOut(duration: 0.2), .removeFromParentNode()]))
        }
        truceGlows = []
        dim(0, duration: animated ? 0.4 : 0)
    }

    /// The camera drifts closer, its gaze moving toward the fallen king.
    private func leanIn(toward point: SIMD3<Float>) {
        let resting = camera
        let pose = Self.leaned(resting, toward: point)
        let duration = 1.6 * Self.motionScale
        boostFrameRate(for: duration)
        let lean = SCNAction.customAction(duration: duration) { node, elapsed in
            let u = Ease.smooth(Float(Double(elapsed) / duration))
            node.simdPosition = resting.eye + (pose.eye - resting.eye) * u
            let look = resting.target + (pose.target - resting.target) * u
            node.simdLook(at: look, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
        }
        // A shudder still settling would snap the camera back.
        cameraNode.removeAction(forKey: "shake")
        cameraNode.runAction(lean, forKey: "finale")
    }

    /// Where the camera ends up leaning in from `resting`: a little nearer, looking mostly at the point.
    private static func leaned(_ resting: SculptedCamera, toward point: SIMD3<Float>) -> (eye: SIMD3<Float>, target: SIMD3<Float>) {
        let leaned = resting.leaned(toward: point)
        return (leaned.eye, leaned.target)
    }

    /// The taken piece tips away from the attacker about the far edge of its foot,
    /// slides a little and shrinks to nothing before the attacker lands. Flat cut-outs slide
    /// away cleanly in-plane instead of clipping through the board.
    private func topple(_ node: PieceNode, awayFrom origin: SIMD3<Float>, timing: MoveTiming) {
        finishArriving(node)
        let offset = node.root.simdPosition - origin
        let flat = SIMD3<Float>(offset.x, 0, offset.z)
        let away = simd_length(flat) > 0.001 ? simd_normalize(flat) : SIMD3<Float>(0, 0, -1)
        let direction = local(away, in: node)
        let axis = local(simd_cross(SculptedCamera.up, away), in: node)
        let pivot = direction * node.baseRadius
        let yaw = node.rest
        let model = node.model
        let isFlatPiece = node.flat
        let start = timing.lift + timing.travel * 0.12
        let tip = max(timing.travel * 0.55, 0.16)
        let shrinkFrom = timing.travel * 0.3
        let shrink = max(timing.travel * 0.55, 0.16)
        let total = max(tip, shrinkFrom + shrink)
        boostFrameRate(for: start + total)

        let fall = SCNAction.customAction(duration: total) { _, elapsed in
            let time = Double(elapsed)
            let u = Ease.slowStart(Float(min(time / tip, 1)))
            let s = 1 - Ease.smooth(Float(min(max((time - shrinkFrom) / shrink, 0), 1)))
            if isFlatPiece {
                let slide = 0.24 * u
                let spin = 0.32 * u
                var transform = Self.translation(direction * slide)
                transform = transform * simd_float4x4(simd_quatf(angle: spin, axis: SculptedCamera.up))
                transform = transform * Self.scale(max(0.55 + 0.45 * s, 0.0001)) * yaw
                model.simdTransform = transform
                model.opacity = CGFloat(s)
            } else {
                let angle = 70 * .pi / 180 * u
                let slide = 0.12 * u
                let turn = simd_quatf(angle: angle, axis: axis)
                var transform = matrix_identity_float4x4
                transform = Self.translation(pivot) * simd_float4x4(turn) * Self.translation(-pivot)
                transform = transform * Self.translation(direction * slide)
                transform = transform * Self.scale(max(s, 0.0001)) * yaw
                model.simdTransform = transform
            }
        }
        node.root.runAction(.sequence([.wait(duration: start), fall, .removeFromParentNode()]), forKey: "pose")
        node.contact.runAction(.sequence([.wait(duration: start), .fadeOut(duration: tip * 0.8)]))
    }

    /// Fades a piece out where it stands, sinking a touch. A key of its own lets it run
    /// beside a move that is still landing.
    private func vanish(_ node: PieceNode, after delay: Double, duration: Double, key: String = "pose") {
        if delay > 0 { finishArriving(node) } else { node.root.removeAction(forKey: "arrive") }
        let model = node.model
        let yaw = node.rest
        let sink = SCNAction.customAction(duration: duration) { _, elapsed in
            let u = Ease.smooth(Float(Double(elapsed) / duration))
            model.simdTransform = Self.pose(y: 0, axis: SIMD3(1, 0, 0), angle: 0, scale: 1 - 0.35 * u, yaw: yaw)
        }
        node.root.runAction(.sequence([
            .wait(duration: delay),
            .group([sink, .fadeOut(duration: duration)]),
            .removeFromParentNode(),
        ]), forKey: key)
    }

    /// A piece arriving on the board: it rises out of the stone and settles. Its fade has a key
    /// of its own, so a move or a lift that takes over the pose never leaves the piece unseen.
    private func appear(_ node: PieceNode, after delay: Double) {
        let model = node.model
        let yaw = node.rest
        node.root.opacity = 0
        setPose(node, y: 0, scale: 0.6)
        let grow = SCNAction.customAction(duration: 0.3) { _, elapsed in
            let u = Float(Double(elapsed) / 0.3)
            // A little overshoot, then rest.
            let s = 0.6 + 0.4 * Ease.slowEnd(u) + 0.04 * sin(.pi * u)
            model.simdTransform = Self.pose(y: 0, axis: SIMD3(1, 0, 0), angle: 0, scale: s, yaw: yaw)
        }
        node.root.runAction(.sequence([
            .wait(duration: delay),
            grow,
            .run { _ in model.simdTransform = Self.pose(y: 0, axis: SIMD3(1, 0, 0), angle: 0, scale: 1, yaw: yaw) },
        ]), forKey: "pose")
        node.root.runAction(.sequence([.wait(duration: delay), .fadeIn(duration: 0.2)]), forKey: "arrive")
    }

    /// A piece still fading in that is moved, lifted, dragged or taken shows at once.
    private func finishArriving(_ node: PieceNode) {
        guard node.root.action(forKey: "arrive") != nil else { return }
        node.root.removeAction(forKey: "arrive")
        // No key: a drag calls this many times a second, and the fade must not start over.
        node.root.runAction(.fadeIn(duration: 0.1))
    }

    /// The squares whose piece can't be fully seen, for tests.
    var hiddenPieceSquares: [Square] {
        nodes.values.filter { $0.root.opacity < 0.99 }.map(\.piece.square)
    }

    /// Raises the selected piece or sets it back down.
    private func settle(_ node: PieceNode, lifted: Bool) {
        finishArriving(node)
        let from = node.model.simdPosition.y
        let to = lifted ? Self.selectionLift : 0
        let model = node.model
        let yaw = node.rest
        let isFlatPiece = node.flat
        let flatShadow = isFlatPiece ? model.childNode(withName: SculptedFlatSet.shadowName, recursively: false) : nil
        let duration = lifted ? 0.14 : 0.12
        let action = SCNAction.customAction(duration: duration) { _, elapsed in
            let u = Float(Double(elapsed) / duration)
            let e = lifted ? Ease.slowEnd(u) : Ease.smooth(u)
            let y = from + (to - from) * e
            model.simdTransform = Self.pose(y: y, axis: SIMD3(1, 0, 0), angle: 0, scale: 1, yaw: yaw)
            if let flatShadow {
                flatShadow.simdPosition.y = SculptedFlatSet.shadowRestY - y
                flatShadow.opacity = CGFloat(max(0.45, 1.0 - y * 1.4))
            }
        }
        if lifted, !UIAccessibility.isReduceMotionEnabled {
            // A held piece hovers, bobbing gently, until it is played or let go.
            let period = 1.5
            let bob = SCNAction.customAction(duration: period) { _, elapsed in
                let y = to + 0.022 * sin(Float(Double(elapsed) / period) * 2 * .pi)
                model.simdTransform = Self.pose(y: y, axis: SIMD3(1, 0, 0), angle: 0, scale: 1, yaw: yaw)
                if let flatShadow {
                    flatShadow.simdPosition.y = SculptedFlatSet.shadowRestY - y
                    flatShadow.opacity = CGFloat(max(0.45, 1.0 - y * 1.4))
                }
            }
            node.root.runAction(.sequence([action, .repeatForever(bob)]), forKey: "pose")
        } else {
            node.root.runAction(action, forKey: "pose")
        }
        node.contact.runAction(.fadeOpacity(to: lifted ? 0.55 : 1, duration: duration), forKey: "contact")
    }

    private func setPose(_ node: PieceNode, y: Float, scale: Float = 1) {
        node.model.simdTransform = Self.pose(y: y, axis: SIMD3(1, 0, 0), angle: 0, scale: scale, yaw: node.rest)
        if node.flat, let flatShadow = node.model.childNode(withName: SculptedFlatSet.shadowName, recursively: false) {
            flatShadow.simdPosition.y = SculptedFlatSet.shadowRestY - y
            flatShadow.opacity = CGFloat(max(0.45, 1.0 - y * 1.4))
        }
    }

    /// A direction on the board turned into the piece's own frame.
    private func local(_ vector: SIMD3<Float>, in node: PieceNode) -> SIMD3<Float> {
        node.root.simdWorldOrientation.inverse.act(vector)
    }

    /// `yaw` is the piece's rest (`PieceNode.rest`): its turn, and in Flat its lying down.
    private static func pose(y: Float, axis: SIMD3<Float>, angle: Float, scale s: Float, yaw: simd_float4x4) -> simd_float4x4 {
        translation(SIMD3(0, y, 0))
            * simd_float4x4(simd_quatf(angle: angle, axis: simd_normalize(axis)))
            * scale(s)
            * yaw
    }

    /// Dresses a piece for the framing: the carved piece standing, turned by its yaw, or on the
    /// flat board the flat piece, cut to read from above.
    private func layDown(_ node: PieceNode, framing: SculptedCamera.Framing) {
        node.lies = framing.lying
        if node.flat != framing.lying {
            let kind = node.piece.kind, color = node.piece.color
            let flatModel = framing.lying ? SculptedFlatSet.makePiece(kind, color: color, look: look) : nil
            if let flatModel { SculptedFlatSet.dim(flatModel, to: hush) }
            let model = flatModel ?? assets.makePiece(kind, color: color, look: look)
            node.root.replaceChildNode(node.model, with: model)
            node.model = model
            node.flat = flatModel != nil
            // The history marks belong to the carved piece; they come back with it.
            node.heirloom = nil
            node.heirloomUndo = []
            node.heirloomParts = []
        }
        // The flat pieces cast their own shadow, off to the side, as they hover.
        node.contact.isHidden = node.flat
        if framing.lying {
            node.rest = matrix_identity_float4x4
            let half = (node.flat ? SculptedFlatSet.extent(of: node.piece.kind).reach : node.baseRadius) * 1.24
            node.contact.scale = SCNVector3(half / 0.33, half / 0.33, 1)
        } else {
            node.rest = simd_float4x4(simd_quatf(angle: node.yaw, axis: SculptedCamera.up))
            node.contact.scale = SCNVector3(node.baseRadius / 0.33, node.baseRadius / 0.33, 1)
        }
    }

    private static func translation(_ v: SIMD3<Float>) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(v.x, v.y, v.z, 1)
        return m
    }

    private static func scale(_ s: Float) -> simd_float4x4 {
        simd_float4x4(diagonal: SIMD4(s, s, s, 1))
    }

    // MARK: Hint halo

    /// The piece the hint would move wears a thin gold halo round its shape, so it is easy to find;
    /// every other piece takes its halo off.
    private func updateHintHalo(_ new: SculptedBoardState) {
        let best = new.hints.first(where: \.isBest)
        let wanted = best.flatMap { best in new.pieces.first(where: { $0.square == best.from })?.id }
        for (id, node) in nodes where id != wanted {
            for halo in node.model.childNodes where halo.name == Self.haloName {
                halo.name = nil
                halo.runAction(.sequence([.fadeOut(duration: 0.25), .removeFromParentNode()]))
            }
        }
        guard let wanted, let node = nodes[wanted],
              node.model.childNode(withName: Self.haloName, recursively: false) == nil else { return }
        let halo = node.flat ? SculptedFlatSet.halo(of: node.model) : Self.carvedHalo(of: node.model)
        halo.name = Self.haloName
        halo.opacity = 0
        node.model.addChildNode(halo)
        halo.runAction(.fadeIn(duration: 0.35))
    }

    private static let haloName = "hint-halo"

    /// The squares of the pieces wearing the hint's halo now, for the tests.
    var haloSquares: [Square] {
        guard let state else { return [] }
        return state.pieces.compactMap { placed in
            nodes[placed.id]?.model.childNode(withName: Self.haloName, recursively: false) == nil ? nil : placed.square
        }
    }

    /// A carved piece's halo: its own shape again in plain gold, pushed out a little along its
    /// surface and seen only from inside, so just a thin gold rim shows round its outline.
    private static func carvedHalo(of model: SCNNode) -> SCNNode {
        let halo = SCNNode()
        for child in model.childNodes {
            guard let geometry = child.geometry?.copy() as? SCNGeometry else { continue }
            geometry.materials = [haloMaterial]
            let part = SCNNode(geometry: geometry)
            part.simdTransform = child.simdTransform
            part.castsShadow = false
            part.categoryBitMask = pieceCategory
            halo.addChildNode(part)
        }
        return halo
    }

    private static let haloMaterial: SCNMaterial = {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = HintSpotlight.uiGold
        material.cullMode = .front
        material.shaderModifiers = [.geometry: """
        _geometry.position.xyz += _geometry.normal * \(HintSpotlight.haloWidth3D);

        """]
        return material
    }()

    // MARK: Heirloom Set

    /// Dresses each army piece in its history (and undresses one that no longer should be).
    private func updateHeirlooms(_ new: SculptedBoardState) {
        for (id, node) in nodes {
            let wanted = node.flat ? nil : new.heirlooms[id].flatMap { $0.isEmpty ? nil : $0 }
            guard node.heirloom != wanted else { continue }
            for undo in node.heirloomUndo { undo.node.geometry = undo.geometry }
            node.heirloomUndo = []
            node.heirloomParts.forEach { $0.removeFromParentNode() }
            node.heirloomParts = []
            node.heirloom = wanted
            guard let wanted else { continue }
            let kind = node.piece.kind, color = node.piece.color
            let body = assets.material(.body, for: color, look: look)
            if wanted.seams > 0 || wanted.patina >= 0.05 {
                let dressed = assets.heirloomMaterial(wanted, kind: kind, color: color, look: look)
                for child in node.model.childNodes where child.geometry?.firstMaterial === body {
                    // The geometry is shared with every other piece of its kind: this one gets its own copy.
                    guard let own = child.geometry?.copy() as? SCNGeometry else { continue }
                    node.heirloomUndo.append((child, child.geometry))
                    own.materials = [dressed]
                    child.geometry = own
                }
            }
            for part in assets.heirloomParts(wanted, kind: kind, look: look) {
                node.model.addChildNode(part)
                node.heirloomParts.append(part)
            }
        }
    }

    // MARK: Marks on the stone

    private func updateMarks(_ new: SculptedBoardState) {
        let best = new.hints.first(where: \.isBest)
        let newStaticKey = [
            new.lastMove.map { "\($0.from)\($0.to)" } ?? "-",
            new.checkedKing.map { "\($0)" } ?? "-",
            new.hints.map { "\($0.from)\($0.to)\($0.isBest ? "!" : "")" }.sorted().joined(),
            new.coachMarks.map { "\($0.square)\($0.color)" }.sorted().joined(),
            new.coachArrows.map { "\($0.from)\($0.to)\($0.color)\($0.dashed)\($0.analysis)\($0.best)\($0.hint)" }.sorted().joined(),
            new.finale == nil ? "live" : "end",
            new.framing.lying ? "flat" : "stand",
        ].joined(separator: "|")

        if newStaticKey != staticMarksKey {
            staticMarksKey = newStaticKey
            staticMarksNode.childNodes.forEach { $0.removeFromParentNode() }
            // While a hint shows, the last move steps back: only the hint draws the eye.
            if best == nil, let last = new.lastMove {
                for square in [last.from, last.to] {
                    addMark(lastMoveMark, at: square, height: 0.0015, to: staticMarksNode)
                }
            }
            let spotlightKey = best.map { "\($0.from)\($0.to)" }
            let spotlightIsNew = spotlightKey != shownSpotlight
            shownSpotlight = spotlightKey
            if let best {
                for index in 0..<64 {
                    guard let square = Square(rawValue: index), square != best.from, square != best.to else { continue }
                    addMark(spotlightDimMark, at: square, height: 0.0016, fade: spotlightIsNew, fadeTime: 0.35, to: staticMarksNode)
                }
                addMark(spotlightGlowMark, at: best.from, height: 0.00165, fade: spotlightIsNew, fadeTime: 0.35, to: staticMarksNode)
                addMark(spotlightGlowMark, at: best.to, height: 0.00165, fade: spotlightIsNew, fadeTime: 0.35, to: staticMarksNode)
                let ring = addMark(spotlightRingMark, at: best.to, height: 0.0025, order: 16, to: staticMarksNode)
                if !UIAccessibility.isReduceMotionEnabled {
                    ring.runAction(.repeatForever(.sequence([
                        .fadeOpacity(to: 0.55, duration: 0.9),
                        .fadeOpacity(to: 1, duration: 0.9),
                    ])))
                }
            }
            if let king = new.checkedKing {
                let shows = max(checkShowsAt?.timeIntervalSinceNow ?? 0, 0)
                let fades: TimeInterval? = new.finale == nil ? nil : (checkFadesAt?.timeIntervalSinceNow ?? 0)
                if fades.map({ $0 > shows }) ?? true {
                    let glow = addMark(checkMark, at: king, height: 0.0019, to: staticMarksNode)
                    let ring = addMark(checkRingMark, at: king, height: 0.0021, to: staticMarksNode)
                    let marks: [(node: SCNNode, low: CGFloat, beat: TimeInterval)] = [(glow, 0.35, 0.42), (ring, 0.55, 0.7)]
                    for mark in marks {
                        var steps: [SCNAction] = []
                        if shows > 0 {
                            mark.node.opacity = 0
                            steps.append(.wait(duration: shows))
                            steps.append(.fadeIn(duration: 0.14))
                        }
                        if let fades {
                            steps.append(.wait(duration: max(fades - shows - (shows > 0 ? 0.14 : 0), 0)))
                            steps.append(.fadeOut(duration: 0.5))
                        } else if !UIAccessibility.isReduceMotionEnabled {
                            steps.append(.repeatForever(.sequence([
                                .fadeOpacity(to: mark.low, duration: mark.beat),
                                .fadeOpacity(to: 1, duration: mark.beat),
                            ])))
                        }
                        if !steps.isEmpty {
                            mark.node.runAction(.sequence(steps))
                        }
                    }
                    if new.finale == nil, !UIAccessibility.isReduceMotionEnabled,
                       new.lastMove != lastShiveredCheckMove,
                       let kingPlaced = new.pieces.first(where: { $0.square == king }),
                       let kingNode = nodes[kingPlaced.id],
                       new.selected != king {
                        lastShiveredCheckMove = new.lastMove
                        let base = SculptedCamera.position(of: king)
                        let amp: CGFloat = 0.032
                        let shiver = SCNAction.sequence([
                            .wait(duration: shows),
                            .moveBy(x: amp, y: 0, z: 0, duration: 0.04),
                            .moveBy(x: -amp * 2, y: 0, z: 0, duration: 0.06),
                            .moveBy(x: amp * 1.6, y: 0, z: 0, duration: 0.06),
                            .moveBy(x: -amp * 0.6, y: 0, z: 0, duration: 0.05),
                            .run { $0.simdPosition = base },
                        ])
                        kingNode.root.runAction(shiver, forKey: "shiver")
                    }
                }
            } else {
                lastShiveredCheckMove = nil
                for node in nodes.values where node.root.action(forKey: "shiver") != nil {
                    node.root.removeAction(forKey: "shiver")
                    node.root.simdPosition = SculptedCamera.position(of: node.piece.square)
                }
            }
            addCoachMarks(new)
        }

        selectionMarksNode.childNodes.forEach { $0.removeFromParentNode() }
        let occupied = Set(new.pieces.map(\.square))
        updateHintHalo(new)
        if let selected = new.selected {
            addMark(selectedMark, at: selected, height: 0.0017, to: selectionMarksNode)
        }
        let selectedPiece = new.selected.flatMap { sel in new.pieces.first(where: { $0.square == sel })?.piece }
        var hintedTargets: [Square: Bool] = [:]
        if let best, best.from == new.selected {
            hintedTargets[best.to] = true
        }
        for target in new.targets {
            let isEnPassant = selectedPiece?.kind == .pawn
                && new.selected.map { target.fileIndex != $0.fileIndex } ?? false
                && !occupied.contains(target)
            let kind = TargetKind(capture: occupied.contains(target) || isEnPassant, hint: hintedTargets[target])
            for (index, layer) in targetLayers(kind).enumerated() {
                addMark(layer, at: target, height: 0.0023, order: 11 + index, fade: true, to: selectionMarksNode)
            }
        }
    }

    // MARK: The coach's squares and arrows

    /// The coach's squares and arrows shown last time, so only new ones fade in.
    private var shownCoachMarks: Set<SculptedCoachMark> = []
    private var shownCoachArrows: Set<SculptedCoachArrow> = []

    /// A lesson's or drill's squares and arrows. A square glows in its color with a ring round
    /// it, under the move marks. An arrow lies on the stone over every other mark; a piece
    /// standing in front of it hides it, and a faint copy drawn over that piece keeps it whole.
    private func addCoachMarks(_ new: SculptedBoardState) {
        var seenMarks: Set<SculptedCoachMark> = []
        for mark in new.coachMarks where seenMarks.insert(mark).inserted {
            let fresh = !shownCoachMarks.contains(mark)
            let layers = coachSquareLayers(mark.color)
            addMark(layers.fill, at: mark.square, height: 0.0018, fade: fresh, fadeTime: 0.25, to: staticMarksNode)
            addMark(layers.ring, at: mark.square, height: 0.0018, fade: fresh, fadeTime: 0.25, to: staticMarksNode)
        }
        var seenArrows: Set<SculptedCoachArrow> = []
        for arrow in new.coachArrows where seenArrows.insert(arrow).inserted && arrow.from != arrow.to {
            let fresh = !shownCoachArrows.contains(arrow)
            let layers = coachArrowLayers(arrow, lying: new.framing.lying)
            // Its shadow on the stone, its edge, then the arrow over it, then the
            // faint copy over the pieces.
            for (index, parts) in [layers.ground, layers.edge, layers.stone, layers.through].enumerated() {
                for part in parts {
                    let node = SCNNode(geometry: part.geometry)
                    node.simdPosition = SIMD3(0, 0.003, 0)
                    node.simdOrientation = Self.flat
                    node.renderingOrder = 15 + index
                    node.castsShadow = false
                    // How see-through each part is rides on its node: the phone drew the parts'
                    // own material transparency as solid (Alex, 2026-11-25: the shadow showed as a
                    // second, black arrow and the arrow lay solid over the bishop).
                    if fresh {
                        node.opacity = 0
                        node.runAction(.fadeOpacity(to: part.alpha, duration: 0.25))
                    } else {
                        node.opacity = part.alpha
                    }
                    staticMarksNode.addChildNode(node)
                }
            }
        }
        shownCoachMarks = seenMarks
        shownCoachArrows = seenArrows
    }

    private var coachSquares: [UInt32: (fill: SCNGeometry, ring: SCNGeometry)] = [:]

    private func coachSquareLayers(_ hex: UInt32) -> (fill: SCNGeometry, ring: SCNGeometry) {
        if let layers = coachSquares[hex] { return layers }
        let color = Self.color(hex)
        let layers = (fill: Self.mark(size: 1, color: color, alpha: 0.32, mask: nil),
                      ring: Self.mark(size: 1, color: color, alpha: 0.95, mask: MarkImages.squareRing))
        coachSquares[hex] = layers
        return layers
    }

    /// An arrow's layers: its shadow on the stone, its edge, the arrow fading from
    /// its tail color to its own, and the faint copy shown over a piece in front.
    /// Each part is a shape and how solid it is (0 to 1), which its node carries as its opacity.
    struct ArrowLayers {
        typealias Part = (geometry: SCNGeometry, alpha: CGFloat)
        let ground: [Part]
        let edge: [Part]
        let stone: [Part]
        let through: [Part]
    }

    private struct ArrowKey: Hashable {
        let arrow: SculptedCoachArrow
        let lying: Bool
    }

    /// Each arrow's shapes, made once: a lesson shows the same few over and over.
    private var coachArrowShapes: [ArrowKey: ArrowLayers] = [:]

    private func coachArrowLayers(_ arrow: SculptedCoachArrow, lying: Bool) -> ArrowLayers {
        let key = ArrowKey(arrow: arrow, lying: lying)
        if let layers = coachArrowShapes[key] { return layers }
        if coachArrowShapes.count > 64 { coachArrowShapes.removeAll() }
        let layers = Self.arrowLayers(arrow, lying: lying)
        coachArrowShapes[key] = layers
        return layers
    }

    /// `lying`: the board seen flat from straight above. The arrow then lies on the stone, with no
    /// rise and no shadow: from above, a raised arrow drifts away from its own shadow.
    static func arrowLayers(_ arrow: SculptedCoachArrow, lying: Bool = false) -> ArrowLayers {
        // Together solid, as the flat board's crisp arrow; over a piece in front, only the faint one.
        // The next best analysis arrow is quieter, as on the flat board.
        // Analysis's are nearly solid with the same thin white edge; their parts only touch, so none
        // shows darker where they would overlap.
        let strength: CGFloat = arrow.analysis
            ? CGFloat(arrow.best ? ArrowColors.seeThrough.best : ArrowColors.seeThrough.next) : 0.97
        let seen: CGFloat = min(0.35, strength * 0.5)
        var p = arrow.proportions
        if lying { p.rise = 0 }
        let outlines = arrowOutline(from: arrow.from, to: arrow.to, dashed: arrow.dashed, proportions: p,
                                    seamless: arrow.analysis)
        let (tail, tip) = ArrowOutline.ends(from: middle(arrow.from), to: middle(arrow.to), unit: 1, proportions: p)
        let tailColor = rgb(ArrowColors.tail(of: arrow.color))
        let headColor = rgb(arrow.color)
        let edgeColor = rgb(ArrowColors.edge)
        func faded(_ point: CGPoint) -> SIMD3<Float> {
            let t = Float(ArrowOutline.along(point, tail: tail, tip: tip))
            return tailColor + (headColor - tailColor) * t
        }
        func rise(_ point: CGPoint) -> Float {
            Float(ArrowOutline.height(of: point, tail: tail, tip: tip, proportions: p))
        }
        // A solid arrow's middle outline is its shaft, one strip down the curve.
        let strips = outlines.indices.map { !arrow.dashed && outlines.count == 3 && $0 == 1 }
        let edges = outlines.map { ArrowOutline.grown($0, by: 0.03) }
        let stone = (strength - seen) / (1 - seen)
        var ground: [ArrowLayers.Part] = []
        if p.rise > 0 {
            // The flight's shadow, straight on the stone beneath it, soft at its edges.
            for (width, alpha) in [(p.shaft * 1.6, 0.06), (p.shaft * 0.9, 0.09)] as [(CGFloat, CGFloat)] {
                let shadow = ArrowOutline.outlines(from: tail, to: tip, unit: 1, dashed: false,
                                                   proportions: .init(shaft: width, headLength: 0, headWidth: 0,
                                                                      startInset: 0, tipInset: 0))[1]
                ground.append((polygon(shadow, colors: { _ in SIMD3(0, 0, 0) }, throughPieces: false, strip: true), alpha))
            }
        }
        return ArrowLayers(
            ground: ground,
            edge: edges.indices.map { (polygon(edges[$0], colors: { _ in edgeColor }, throughPieces: false,
                                               strip: strips[$0], height: rise), 0.92) },
            stone: outlines.indices.map { (polygon(outlines[$0], colors: faded, throughPieces: false,
                                                   strip: strips[$0], height: rise), stone) },
            through: outlines.indices.map { (polygon(outlines[$0], colors: faded, throughPieces: true,
                                                     strip: strips[$0], height: rise), seen) })
    }

    /// A flat shape in the board's plane, each corner in its own color (blended between) and at its
    /// own height over the stone. Convex shapes are cut into a fan from the first corner; a `strip`
    /// (one side's corners, then the other side's back) into a quad between each pair.
    private static func polygon(_ outline: [CGPoint], colors: (CGPoint) -> SIMD3<Float>,
                                throughPieces: Bool, strip: Bool = false,
                                height: (CGPoint) -> Float = { _ in 0 }) -> SCNGeometry {
        let vertices = outline.map { SCNVector3(Float($0.x), Float($0.y), height($0)) }
        let tints = outline.map { colors($0) }
        let colorData = tints.withUnsafeBufferPointer { Data(buffer: $0) }
        let colorSource = SCNGeometrySource(data: colorData, semantic: .color, vectorCount: tints.count,
                                            usesFloatComponents: true, componentsPerVector: 3,
                                            bytesPerComponent: MemoryLayout<Float>.size, dataOffset: 0,
                                            dataStride: MemoryLayout<SIMD3<Float>>.stride)
        let normals = Array(repeating: SCNVector3(0, 0, 1), count: outline.count)
        var indices: [UInt16] = []
        if strip {
            let count = outline.count, half = count / 2
            for i in 0..<max(half - 1, 0) {
                let a = UInt16(i), b = UInt16(i + 1), c = UInt16(count - 2 - i), d = UInt16(count - 1 - i)
                indices += [a, b, c, a, c, d]
            }
        } else {
            for i in 1..<max(outline.count - 1, 1) {
                indices += [0, UInt16(i), UInt16(i + 1)]
            }
        }
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals),
                                             colorSource],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = UIColor.white
        // Solid here: how see-through the part is rides on its node's opacity.
        material.transparencyMode = .aOne
        material.transparency = 1
        material.writesToDepthBuffer = false
        material.readsFromDepthBuffer = !throughPieces
        material.blendMode = .alpha
        material.isDoubleSided = true
        geometry.materials = [material]
        return geometry
    }

    /// A hex color as SceneKit vertex color. SceneKit reads vertex colors as linear light, so the
    /// sRGB hex is converted first; passed as is, every 3D arrow came out lighter and more washed
    /// out than the color picked for it.
    private static func rgb(_ hex: UInt32) -> SIMD3<Float> {
        func linear(_ byte: UInt32) -> Float {
            let v = Float(byte & 0xFF) / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return SIMD3(linear(hex >> 16), linear(hex >> 8), linear(hex))
    }

    /// A square's middle on the board, in squares: a1's at (-3.5, -3.5), h8's at (3.5, 3.5).
    private static func middle(_ square: Square) -> CGPoint {
        CGPoint(x: CGFloat(square.fileIndex) - 3.5, y: CGFloat(square.rankIndex) - 3.5)
    }

    /// The arrow as outlines on the board, in squares (a square is 1 wide): the flat board's arrow,
    /// from just past the middle of its square to a point short of the middle of the target.
    /// Dashed, the shaft is a row of short bars. The last outline is the head. The board's y runs
    /// up, so a flight path is told to bow the other way, to bow as it does on the flat board.
    static func arrowOutline(from: Square, to: Square, dashed: Bool,
                             proportions: ArrowOutline.Proportions? = nil, seamless: Bool = false) -> [[CGPoint]] {
        ArrowOutline.outlines(from: middle(from), to: middle(to), unit: 1, dashed: dashed,
                              proportions: proportions ?? .coach(dashed: dashed), side: -1, seamless: seamless)
    }

    private static func color(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    @discardableResult
    private func addMark(_ geometry: SCNGeometry, at square: Square, height: Float, order: Int = 10, fade: Bool = false,
                         fadeTime: TimeInterval = 0.14, to parent: SCNNode? = nil) -> SCNNode {
        let node = SCNNode(geometry: geometry)
        node.simdPosition = SculptedCamera.position(of: square) + SIMD3(0, height, 0)
        node.simdOrientation = Self.flat
        node.renderingOrder = order
        node.castsShadow = false
        if fade {
            node.opacity = 0
            node.runAction(.fadeIn(duration: fadeTime))
        }
        (parent ?? staticMarksNode).addChildNode(node)
        return node
    }

    /// A move mark: on a piece to take or on an empty square, and whether it is one of the
    /// coach's moves (true for its best).
    private struct TargetKind: Hashable {
        let capture: Bool
        let hint: Bool?
    }

    private var targetMarks: [TargetKind: [SCNGeometry]] = [:]

    /// A move mark's layers, made the first time each kind is needed: its dark rim and the mark
    /// on the stone, hidden by a piece standing in front, then both again, faint, over that piece.
    /// Where nothing is in the way both show, so the first two make up the rest.
    private func targetLayers(_ kind: TargetKind) -> [SCNGeometry] {
        if let layers = targetMarks[kind] { return layers }
        let images = MarkImages.target(capture: kind.capture, hint: kind.hint)
        let strength: CGFloat = kind.hint == true ? 0.95 : 0.92
        let seen: CGFloat = 0.4
        let rim: CGFloat = 0.35
        let rimSeen: CGFloat = 0.15
        let layers = [
            Self.mark(size: 1, color: .black, alpha: (rim - rimSeen) / (1 - rimSeen), mask: images.rim),
            Self.mark(size: 1, color: look.accent, alpha: (strength - seen) / (1 - seen), mask: images.mark),
            Self.mark(size: 1, color: .black, alpha: rimSeen, mask: images.rim, throughPieces: true),
            Self.mark(size: 1, color: look.accent, alpha: seen, mask: images.through, throughPieces: true),
        ]
        targetMarks[kind] = layers
        return layers
    }

    private static let flat = simd_quatf(angle: -.pi / 2, axis: SIMD3(1, 0, 0))

    /// A flat mark on the stone. One drawn `throughPieces` shows over a piece standing in front of it.
    private static func mark(size: CGFloat, color: UIColor, alpha: CGFloat, mask: UIImage?,
                             throughPieces: Bool = false) -> SCNGeometry {
        let plane = SCNPlane(width: size, height: size)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = color
        if let mask { material.transparent.contents = mask }
        material.transparencyMode = .aOne
        material.transparency = alpha
        material.writesToDepthBuffer = false
        material.readsFromDepthBuffer = !throughPieces
        material.blendMode = .alpha
        plane.materials = [material]
        return plane
    }

    private lazy var lastMoveMark = Self.mark(size: 1, color: look.lastMove, alpha: look.lastMoveAlpha, mask: nil)
    private lazy var selectedMark = Self.mark(size: 1, color: look.accent, alpha: 0.3, mask: nil)
    private lazy var checkMark = Self.mark(size: 1.5, color: look.check, alpha: 0.9, mask: MarkImages.glow)
    private lazy var checkRingMark = Self.mark(size: 1, color: look.check, alpha: 1, mask: MarkImages.squareRing)
    private lazy var dustMark = Self.mark(size: 1, color: UIColor(white: 0.93, alpha: 1), alpha: 0.5, mask: MarkImages.contact)
    private lazy var spotlightDimMark = Self.mark(size: 1, color: .black, alpha: CGFloat(HintSpotlight.dim3D), mask: nil)
    private lazy var spotlightGlowMark = Self.mark(size: 1, color: HintSpotlight.uiGold, alpha: 0.7, mask: MarkImages.squareGlow)
    private lazy var spotlightRingMark = Self.mark(size: 1, color: HintSpotlight.uiGold, alpha: 1, mask: MarkImages.spotlightRing)
    /// The squares lit last time the marks were drawn, so a lit board only fades in once.
    private var shownSpotlight: String?
    private static let contactGeometry = mark(size: 1, color: .black, alpha: 0.5, mask: MarkImages.contact)

    // MARK: Camera and light

    private func buildCamera() {
        let lens = SCNCamera()
        lens.fieldOfView = CGFloat(camera.fieldOfView * 180 / .pi)
        lens.projectionDirection = .horizontal
        lens.zNear = 6
        lens.zFar = 80
        cameraNode.camera = lens
        scene.rootNode.addChildNode(cameraNode)
        view.pointOfView = cameraNode
        camera = .fitted(aspect: 1, flipped: false)
        place(camera)
    }

    private func place(_ camera: SculptedCamera) {
        cameraNode.camera?.fieldOfView = CGFloat(camera.fieldOfView * 180 / .pi)
        cameraNode.simdPosition = camera.eye
        cameraNode.simdLook(at: camera.target, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
        rig.simdOrientation = simd_quatf(angle: camera.azimuth, axis: SculptedCamera.up)
    }

    /// Walks the camera around to the other side, and turns the pieces and labels with it
    /// so they keep facing the player.
    private func orbit(flipped: Bool, animated: Bool) {
        let target = SculptedCamera.fitted(aspect: camera.aspect, flipped: flipped, framing: framing)
        let turn: Float = flipped ? .pi : 0
        camera = target
        // The walk takes over from any lean toward a fallen king.
        leanPoint = nil
        cameraNode.removeAction(forKey: "finale")
        guard animated, !UIAccessibility.isReduceMotionEnabled else {
            cameraNode.removeAction(forKey: "orbit")
            labelsNode.removeAction(forKey: "labels")
            labelsNode.opacity = 1
            place(target)
            for node in nodes.values {
                node.root.simdOrientation = simd_quatf(angle: turn, axis: SculptedCamera.up)
            }
            buildLabels(flipped: flipped)
            return
        }
        let duration = 0.85
        boostFrameRate(for: duration)
        let from = flipped ? Float(0) : .pi
        let rig = rig
        let walk = SCNAction.customAction(duration: duration) { node, elapsed in
            var step = target
            step.azimuth = from + (turn - from) * Ease.smooth(Float(Double(elapsed) / duration))
            node.simdPosition = step.eye
            node.simdLook(at: step.target, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
            rig.simdOrientation = simd_quatf(angle: step.azimuth, axis: SculptedCamera.up)
        }
        cameraNode.runAction(walk, forKey: "orbit")
        for node in nodes.values {
            let spin = SCNAction.rotateTo(x: 0, y: CGFloat(turn), z: 0, duration: duration, usesShortestUnitArc: false)
            spin.timingMode = .easeInEaseOut
            node.root.runAction(spin, forKey: "turn")
        }
        labelsNode.removeAction(forKey: "labels")
        labelsNode.runAction(.sequence([
            .fadeOut(duration: duration * 0.3),
            .run { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self, self.state?.flipped == flipped else { return }
                    self.buildLabels(flipped: flipped)
                }
            },
            .wait(duration: duration * 0.5),
            .fadeIn(duration: duration * 0.3),
        ]), forKey: "labels")
    }

    /// How the board is seen now.
    private var framing: SculptedCamera.Framing { state?.framing ?? .standing }

    /// Moves the camera to the new framing and dresses the pieces for it: from above with the
    /// flat pieces, or back to the player's chair with the carved pieces standing.
    private func reframe(_ framing: SculptedCamera.Framing, animated: Bool) {
        light(for: framing)
        for node in nodes.values {
            // A piece still arriving or on its way is simply there, on its square.
            for key in ["pose", "arrive", "travel", "shiver"] { node.root.removeAction(forKey: key) }
            node.root.opacity = 1
            node.root.simdPosition = SculptedCamera.position(of: node.piece.square)
            node.model.removeAllActions()
            layDown(node, framing: framing)
            setPose(node, y: node.lifted ? Self.selectionLift : 0)
            if node.lifted {
                settle(node, lifted: true)
            }
        }
        if let state {
            updateHeirlooms(state)
            // The flat and carved pieces each wear their own halo.
            updateHintHalo(state)
        }
        guard heldCamera == nil else { return }
        let from = camera
        let target = SculptedCamera.fitted(aspect: camera.aspect, flipped: state?.flipped ?? false, framing: framing)
        camera = target
        leanPoint = nil
        cameraNode.removeAction(forKey: "finale")
        cameraNode.removeAction(forKey: "orbit")
        guard animated, !UIAccessibility.isReduceMotionEnabled else {
            place(target)
            return
        }
        let duration = 0.45
        boostFrameRate(for: duration)
        let lens = cameraNode.camera
        let move = SCNAction.customAction(duration: duration) { node, elapsed in
            let u = Ease.smooth(Float(Double(elapsed) / duration))
            var step = target
            step.elevation = from.elevation + (target.elevation - from.elevation) * u
            step.fieldOfView = from.fieldOfView + (target.fieldOfView - from.fieldOfView) * u
            step.distance = from.distance + (target.distance - from.distance) * u
            step.focus = from.focus + (target.focus - from.focus) * u
            lens?.fieldOfView = CGFloat(step.fieldOfView * 180 / .pi)
            node.simdPosition = step.eye
            node.simdLook(at: step.target, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
        }
        cameraNode.runAction(move, forKey: "orbit")
    }

    private func buildLights() {
        scene.rootNode.addChildNode(rig)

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
        key.shadowMapSize = CGSize(width: 2048, height: 2048)
        key.shadowColor = UIColor(white: 0, alpha: look.shadowAlpha)
        let keyNode = SCNNode()
        keyNode.light = key
        keyLight = key
        keyNode.simdPosition = Self.keyPosition
        keyNode.simdLook(at: .zero, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
        rig.addChildNode(keyNode)

        // A cool light from behind on the right, for a bright edge down the far side of each piece.
        let rim = SCNLight()
        rim.type = .directional
        rim.intensity = look.rim
        rim.color = look.rimColor
        let rimNode = SCNNode()
        rimNode.light = rim
        rimLight = rim
        rimNode.simdPosition = SIMD3(7, 4, -6)
        rimNode.simdLook(at: .zero, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
        rig.addChildNode(rimNode)

        // The board's own shadow on whatever is behind the view.
        let floor = SCNNode(geometry: SCNPlane(width: 40, height: 40))
        let catcher = SCNMaterial()
        catcher.lightingModel = .shadowOnly
        floor.geometry?.materials = [catcher]
        floor.simdOrientation = Self.flat
        floor.simdPosition = SIMD3(0, -0.14, 0)
        floor.castsShadow = false
        shadowCatcher = catcher
        fadeShadowsPastFrame()
        surroundNode.addChildNode(floor)

        let ground = SCNNode(geometry: Self.mark(size: 10.2, color: .black, alpha: 0.55, mask: MarkImages.boardShadow))
        ground.simdOrientation = Self.flat
        ground.simdPosition = SIMD3(0, -0.139, 0)
        ground.castsShadow = false
        ground.renderingOrder = -5
        surroundNode.addChildNode(ground)
    }

    // MARK: The board

    private static let walnutSlabKeyIntensity: CGFloat = 660

    private func buildBoard() {
        let board = SCNNode()
        let squares = SCNNode(geometry: SCNPlane(width: 8, height: 8))
        squares.geometry?.materials = [assets.squaresMaterial(look)]
        squares.simdOrientation = Self.flat
        squaresNode = squares
        board.addChildNode(squares)

        // Frameless solid oiled-walnut architectural slab + soft warm contact shadow (Playing a Friend).
        // A thick oiled-walnut block with a thin rim round the squares (Alex's mockup, 2026-12-05).
        let slabBox = SCNBox(width: 8.24, height: 0.40, length: 8.24, chamferRadius: 0.04)
        slabBox.chamferSegmentCount = 4
        slabBox.materials = [assets.walnutEdgeMaterial()]
        let slab = SCNNode(geometry: slabBox)
        slab.simdPosition = SIMD3(0, -0.201, 0)
        walnutSlabNode.addChildNode(slab)

        let slabShadow = SCNNode(
            geometry: Self.mark(
                size: 8.8,
                color: UIColor(red: 0.16, green: 0.10, blue: 0.05, alpha: 1),
                alpha: 0.34,
                mask: MarkImages.walnutSlabShadow
            )
        )
        slabShadow.simdOrientation = Self.flat
        slabShadow.simdPosition = SIMD3(0, -0.402, 0.10)
        slabShadow.castsShadow = false
        slabShadow.renderingOrder = -5
        walnutSlabNode.addChildNode(slabShadow)

        // Four glass rails with rounded edges that catch the light, standing a hair above the stone.
        let frame = assets.frameMaterial(look)
        let width: Float = 0.55
        let height: Float = 0.14
        let rails: [(x: Float, z: Float, width: Float, length: Float)] = [
            (0, -4 - width / 2, 8 + 2 * width, width),
            (0, 4 + width / 2, 8 + 2 * width, width),
            (4 + width / 2, 0, width, 8),
            (-4 - width / 2, 0, width, 8),
        ]
        for rail in rails {
            let box = SCNBox(width: CGFloat(rail.width), height: CGFloat(height), length: CGFloat(rail.length), chamferRadius: 0.045)
            box.chamferSegmentCount = 6
            box.materials = [frame]
            let node = SCNNode(geometry: box)
            node.simdPosition = SIMD3(rail.x, 0.005 - height / 2, rail.z)
            surroundNode.addChildNode(node)
        }

        // A fine metal line around the squares: its own copy, as the flat view makes it glow.
        let shared = assets.inlayMaterial(look)
        let metal = shared.copy() as? SCNMaterial ?? shared
        inlay = metal
        inlayGlow = metal.emission.contents
        let gap: Float = 0.03
        let line: Float = 0.012
        let span = 8 + 2 * gap + line
        let inlay: [(x: Float, z: Float, width: Float, length: Float)] = [
            (0, -4 - gap, span, line), (0, 4 + gap, span, line),
            (4 + gap, 0, line, span), (-4 - gap, 0, line, span),
        ]
        for strip in inlay {
            let box = SCNBox(width: CGFloat(strip.width), height: 0.003, length: CGFloat(strip.length), chamferRadius: 0)
            box.materials = [metal]
            let node = SCNNode(geometry: box)
            node.simdPosition = SIMD3(strip.x, 0.0062, strip.z)
            node.castsShadow = false
            surroundNode.addChildNode(node)
        }
        scene.rootNode.addChildNode(board)
    }

    /// Switches between the standard glass-framed stone board and the frameless hand-rubbed
    /// walnut & warm ivory-maple architectural slab with even studio daylight.
    private func applyWalnutSlab(_ enabled: Bool) {
        if enabled {
            squaresNode?.geometry?.materials = [assets.walnutSquaresMaterial()]
            keyLight?.type = .directional
            keyLight?.intensity = Self.walnutSlabKeyIntensity * (1 - 0.5 * hush)
            keyLight?.color = UIColor(red: 1.0, green: 0.975, blue: 0.935, alpha: 1)
            keyLight?.shadowColor = UIColor(red: 0.18, green: 0.12, blue: 0.07, alpha: 0.26)
            scene.lightingEnvironment.intensity = max(look.environment, 0.85) * (1 - 0.45 * hush)
        } else {
            squaresNode?.geometry?.materials = [assets.squaresMaterial(look)]
            if let spot = look.spot {
                keyLight?.type = .spot
                keyLight?.spotInnerAngle = spot.inner
                keyLight?.spotOuterAngle = spot.outer
            } else {
                keyLight?.type = .directional
            }
            keyLight?.intensity = look.key * (1 - 0.5 * hush)
            keyLight?.color = look.keyColor
            keyLight?.shadowColor = UIColor(white: 0, alpha: look.shadowAlpha)
            scene.lightingEnvironment.intensity = look.environment * (1 - 0.45 * hush)
        }
    }

    /// The files and ranks in the corners of the edge squares, as most boards show them, upright
    /// for the player: each letter in the bottom-right corner of its file's square on the near
    /// rank, each number in the top-left corner of its rank's square on the left file. From
    /// Black's side the near rank and the left file are the other ones, and the letters run h to a.
    private func buildLabels(flipped: Bool) {
        labelsNode.childNodes.forEach { $0.removeFromParentNode() }
        let turn = Self.labelOrientation(flipped: flipped)
        for label in Self.labelPlacements(flipped: flipped) {
            addLabel(label.text, at: label.position, onLightSquare: (label.square.fileIndex + label.square.rankIndex) % 2 == 1, orientation: turn)
        }
    }

    /// Lying on the squares, the tops of the letters toward the far side of the board.
    static func labelOrientation(flipped: Bool) -> simd_quatf {
        simd_quatf(angle: flipped ? .pi : 0, axis: SculptedCamera.up) * flat
    }

    /// Where each file letter and rank number sits, a hair above the squares, and on which square.
    static func labelPlacements(flipped: Bool) -> [(text: String, position: SIMD3<Float>, square: Square)] {
        // Toward the player: White's side of the board, or Black's.
        let near: Float = flipped ? -1 : 1
        let inset = SculptedCamera.labelInset
        let height: Float = 0.004
        let files = Array("abcdefgh")
        var placements: [(text: String, position: SIMD3<Float>, square: Square)] = []
        for index in 0..<8 {
            // The near rank's square under each file, and the left file's square beside each rank.
            let bottom = Square(file: index, rank: flipped ? 7 : 0)
            let left = Square(file: flipped ? 7 : 0, rank: index)
            let file = Float(index) - 3.5
            let rank = 3.5 - Float(index)
            // The player's right is +x for White and -x for Black; the far side -z for White, +z for Black.
            placements.append((String(files[index]),
                               SIMD3(file + (0.5 - inset) * near, height, (4 - inset) * near), bottom))
            placements.append(("\(index + 1)",
                               SIMD3(-(4 - inset) * near, height, rank - (0.5 - inset) * near), left))
        }
        return placements
    }

    /// A letter or number on a square, in the other squares' color so it never matches the
    /// square under it (Alex, 2026-11-07): the dark squares' stone on a light square, the light
    /// squares' on a dark one. Settings, Coordinates, takes them all away.
    private func addLabel(_ text: String, at position: SIMD3<Float>, onLightSquare: Bool, orientation: simd_quatf) {
        let inks = Self.labelInks(squares: look.squares)
        let node = SCNNode(geometry: Self.mark(size: 0.26, color: onLightSquare ? inks.onLight : inks.onDark, alpha: 0.95,
                                               mask: MarkImages.label(text)))
        node.simdPosition = position
        node.simdOrientation = orientation
        node.castsShadow = false
        node.renderingOrder = 8
        labelsNode.addChildNode(node)
    }
}

extension SculptedBoardScene {
    /// The colors for the files and ranks on a look's squares: the average of the dark squares
    /// for the light ones, and of the light squares for the dark ones. Where the two stones are
    /// too close to tell apart, near-black and near-white instead.
    static func labelInks(squares name: String) -> (onLight: UIColor, onDark: UIColor) {
        if let cached = labelInkCache[name] { return cached }
        let fallback = (onLight: UIColor(white: 0.1, alpha: 1), onDark: UIColor(white: 0.95, alpha: 1))
        var inks = fallback
        if let image = UIImage(named: name)?.cgImage, let averages = squareAverages(image) {
            let (light, dark) = averages
            if luminance(light) - luminance(dark) > 0.25 {
                inks = (onLight: color(dark), onDark: color(light))
            }
        }
        labelInkCache[name] = inks
        return inks
    }

    private static var labelInkCache: [String: (onLight: UIColor, onDark: UIColor)] = [:]

    /// The average color of the light squares and of the dark ones, the board's picture drawn
    /// down to 4 pixels a square; whichever group is brighter is the light one.
    static func squareAverages(_ image: CGImage) -> (light: SIMD3<Float>, dark: SIMD3<Float>)? {
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        var sums = [SIMD3<Float>(repeating: 0), SIMD3<Float>(repeating: 0)]
        var counts = [0, 0]
        let cell = side / 8
        for y in 0..<side {
            for x in 0..<side {
                // Only each square's middle, clear of the blur at its edges.
                let inX = x % cell, inY = y % cell
                guard (1...2).contains(inX), (1...2).contains(inY) else { continue }
                let group = (x / cell + y / cell) % 2
                let i = (y * side + x) * 4
                sums[group] += SIMD3(Float(pixels[i]), Float(pixels[i + 1]), Float(pixels[i + 2])) / 255
                counts[group] += 1
            }
        }
        guard counts[0] > 0, counts[1] > 0 else { return nil }
        let a = sums[0] / Float(counts[0]), b = sums[1] / Float(counts[1])
        return luminance(a) >= luminance(b) ? (a, b) : (b, a)
    }

    static func luminance(_ c: SIMD3<Float>) -> Float { 0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z }

    private static func color(_ c: SIMD3<Float>) -> UIColor {
        UIColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
    }
}

/// Easing curves for the motion, from 0 to 1.
enum Ease {
    static func slowEnd(_ t: Float) -> Float {
        let c = min(max(t, 0), 1)
        return 1 - (1 - c) * (1 - c) * (1 - c)
    }

    static func slowStart(_ t: Float) -> Float {
        let c = min(max(t, 0), 1)
        return c * c * c
    }

    static func smooth(_ t: Float) -> Float {
        let c = min(max(t, 0), 1)
        return c * c * (3 - 2 * c)
    }

    /// Smootherstep: starts and stops with no jolt at all (no sudden change of speed or of
    /// acceleration), for a piece carried across the board.
    static func smoother(_ t: Float) -> Float {
        let c = min(max(t, 0), 1)
        return c * c * c * (c * (c * 6 - 15) + 10)
    }
}

/// The soft shapes drawn on the stone, as white-on-clear masks.
enum MarkImages {
    /// A rounded square outline just inside a square's edge.
    static let squareRing = draw(256) { context, size in
        let line = size * 0.06
        let rect = CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: size * 0.04 + line / 2, dy: size * 0.04 + line / 2)
        context.setLineWidth(line)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: size * 0.1, cornerHeight: size * 0.1, transform: nil))
        context.strokePath()
    }

    /// The hint spotlight's ring around its target square: bolder than the check's.
    static let spotlightRing = draw(256) { context, size in
        let line = size * 0.09
        let rect = CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: size * 0.03 + line / 2, dy: size * 0.03 + line / 2)
        context.setLineWidth(line)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: size * 0.12, cornerHeight: size * 0.12, transform: nil))
        context.strokePath()
    }

    /// A soft glow filling a square, brightest in the middle: a lit square of the hint spotlight.
    static let squareGlow = radial(256, stops: [(0, 0.85), (0.6, 0.45), (1, 0.12)])

    /// A move mark's masks.
    struct Target {
        /// The mark itself.
        let mark: UIImage
        /// The part seen through a piece standing in front: all of it but the coach's soft wash.
        let through: UIImage
        /// The dark edge around it.
        let rim: UIImage
    }

    /// How wide the dark edge around a move mark is, as a share of a square.
    static let rimWidth: CGFloat = 0.03

    /// A move mark, as on the flat boards: a dot, or four wedges in the corners of a square with
    /// a piece to take. The coach's moves add a halo ring around the dot, or a soft wash under
    /// the wedges; both fainter for its second choice.
    static func target(capture: Bool, hint: Bool?) -> Target {
        let choice = hint.map { $0 ? "best" : "second" } ?? "plain"
        let key = "\(capture ? "capture" : "move") \(choice)"
        if let cached = targets[key] { return cached }
        let mark = draw(256) { context, size in
            drawTarget(context, size: size, capture: capture, hint: hint, grow: 0, wash: true)
        }
        var through = mark
        if capture, hint != nil {
            through = draw(256) { context, size in
                drawTarget(context, size: size, capture: capture, hint: hint, grow: 0, wash: false)
            }
        }
        // The shape grown by the rim's width, less the shape: an edge that never lies under the mark.
        let rim = draw(256) { context, size in
            drawTarget(context, size: size, capture: capture, hint: hint, grow: rimWidth, wash: false, solid: true)
            context.setBlendMode(.clear)
            drawTarget(context, size: size, capture: capture, hint: hint, grow: 0, wash: false, solid: true)
        }
        let target = Target(mark: mark, through: through, rim: rim)
        targets[key] = target
        return target
    }

    private static var targets: [String: Target] = [:]

    /// Draws a move mark's shapes grown by `grow` of a square, with the coach's wash if `wash`.
    /// `solid` draws the second choice's halo at full strength, for the rim.
    private static func drawTarget(_ context: CGContext, size: CGFloat, capture: Bool, hint: Bool?,
                                   grow: CGFloat, wash: Bool, solid: Bool = false) {
        func circle(radius: CGFloat) -> CGRect {
            CGRect(x: size / 2 - radius * size, y: size / 2 - radius * size, width: radius * size * 2, height: radius * size * 2)
        }
        if capture {
            if wash, let hint {
                context.setFillColor(UIColor(white: 1, alpha: hint ? 0.24 : 0.14).cgColor)
                context.fillEllipse(in: circle(radius: 0.42))
                context.setFillColor(UIColor.white.cgColor)
            }
            // Growing a wedge moves its long side out by `grow`; the short sides stay on the edges.
            let leg = ((hint == nil ? 0.22 : 0.26) + grow * 1.414) * size
            let corners: [(x: CGFloat, y: CGFloat, dx: CGFloat, dy: CGFloat)] = [
                (0, 0, 1, 1), (size, 0, -1, 1), (size, size, -1, -1), (0, size, 1, -1),
            ]
            for (x, y, dx, dy) in corners {
                context.move(to: CGPoint(x: x, y: y))
                context.addLine(to: CGPoint(x: x + leg * dx, y: y))
                context.addLine(to: CGPoint(x: x, y: y + leg * dy))
                context.closePath()
            }
            context.fillPath()
        } else {
            context.fillEllipse(in: circle(radius: 0.17 + grow))
            if let hint {
                let line: CGFloat = hint ? 0.05 : 0.04
                // Drawn twice where nothing stands in front, the second choice's 0.46 shows as
                // the flat boards' 0.55.
                context.setStrokeColor(UIColor(white: 1, alpha: hint || solid ? 1 : 0.46).cgColor)
                context.setLineWidth((line + grow * 2) * size)
                context.strokeEllipse(in: circle(radius: 0.33 - line / 2))
                context.setStrokeColor(UIColor.white.cgColor)
            }
        }
    }

    static let glow = radial(256, stops: [(0, 1), (0.35, 0.75), (1, 0)])
    static let contact = radial(128, stops: [(0, 1), (0.42, 0.7), (0.62, 0.25), (1, 0)])
    /// The spark at the tip of a DNA strand, as bright as it should look: a small bright heart in
    /// a halo that fades away without an edge.
    static let spark = radial(128, stops: [
        (0, 1), (0.07, 0.95), (0.14, 0.7), (0.22, 0.42), (0.34, 0.24), (0.5, 0.13), (0.68, 0.055), (0.85, 0.014), (1, 0),
    ])
    /// A speck of gold dust, as bright as it should look: soft only at its edge.
    static let speck = radial(32, stops: [(0, 1), (0.45, 0.9), (1, 0)])

    /// A dark rectangle with soft edges, under the whole board.
    static let boardShadow = draw(256) { context, size in
        let inset = size * 0.05
        context.setShadow(offset: .zero, blur: size * 0.035, color: UIColor.white.cgColor)
        context.fill(CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2))
    }

    /// Soft architectural contact shadow under the frameless solid-walnut slab.
    static let walnutSlabShadow = draw(256) { context, size in
        let inset = size * 0.085
        context.setShadow(offset: .zero, blur: size * 0.05, color: UIColor.white.cgColor)
        context.fill(CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2))
    }

    static func label(_ text: String) -> UIImage {
        if let cached = labels[text] { return cached }
        let image = draw(192) { _, size in
            let font = UIFont.systemFont(ofSize: size * 0.8, weight: .semibold)
            let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor.white])
            let bounds = string.size()
            string.draw(at: CGPoint(x: (size - bounds.width) / 2, y: (size - bounds.height) / 2))
        }
        labels[text] = image
        return image
    }

    private static var labels: [String: UIImage] = [:]

    private static func draw(_ pixels: CGFloat, _ body: (CGContext, CGFloat) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: pixels, height: pixels), format: format).image { renderer in
            let context = renderer.cgContext
            context.setFillColor(UIColor.white.cgColor)
            context.setStrokeColor(UIColor.white.cgColor)
            body(context, pixels)
        }
    }

    private static func radial(_ pixels: CGFloat, stops: [(CGFloat, CGFloat)]) -> UIImage {
        draw(pixels) { context, size in
            let colors = stops.map { UIColor(white: 1, alpha: $0.1).cgColor } as CFArray
            let locations = stops.map(\.0)
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: locations) else { return }
            let center = CGPoint(x: size / 2, y: size / 2)
            context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: size / 2, options: [])
        }
    }
}
