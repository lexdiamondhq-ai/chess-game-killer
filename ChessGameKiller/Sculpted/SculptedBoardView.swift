import ChessKit
import SceneKit
import SwiftUI

/// Holds one board's 3D scene, made the first time the board is drawn, and made again
/// in the new look when the player picks another.
final class SculptedStage {
    private var made: SculptedBoardScene?

    func scene(for look: SculptedLook) -> SculptedBoardScene {
        if let made, made.look.name == look.name { return made }
        let scene = SculptedBoardScene(look: look)
        made = scene
        return scene
    }
}

/// The SceneKit view inside SwiftUI. Taps are read by the SwiftUI layer laid over it.
/// Callers give it `.id(look.name)`, so a new look brings a new view.
struct SculptedSceneView: UIViewRepresentable {
    let stage: SculptedStage
    let look: SculptedLook
    let state: SculptedBoardState
    /// Someone at the table: the rival's light from across the board, if any.
    var presence: SculptedPresence? = nil

    @AppStorage(BoardTheme.coordinatesKey) private var showsCoordinates = true

    /// The state with the Coordinates setting, which every 3D board follows.
    private var shown: SculptedBoardState {
        var shown = state
        // A board can take them away for itself (the Coordinates game), never add them back.
        shown.showsCoordinates = showsCoordinates && state.showsCoordinates
        return shown
    }

    func makeUIView(context: Context) -> SculptedSceneKitView {
        let scene = stage.scene(for: look)
        scene.apply(shown, animated: false)
        scene.presence = presence
        return scene.view
    }

    func updateUIView(_ view: SculptedSceneKitView, context: Context) {
        let scene = stage.scene(for: look)
        scene.apply(shown, animated: !context.transaction.disablesAnimations)
        if scene.presence != presence { scene.presence = presence }
    }
}

/// The game board in real 3D: tap a piece to lift it and see its moves, tap a dot to play.
/// The same jobs as the flat `BoardView`: the coach's hints, check, promotion, the army's
/// glows, haptics, a VoiceOver square for every square, and the game's ending acted out
/// (`BoardEnding`). The ending's tap in the hand comes from `BoardView`, for both boards.
struct SculptedBoardView: View {
    let match: MatchController
    let theme: BoardTheme
    /// An earlier position the player is looking back at; the pieces walk back to it.
    var browsing: Position?
    /// Called when the player taps the board while looking back.
    var endBrowsing: (() -> Void)?
    /// Seen from the player's chair, or from above with the flat pieces (Flat).
    var framing: SculptedCamera.Framing = .standing
    /// Nothing around the squares: no frame, and no shadow behind the board (the King's hall).
    var floating = false
    /// Frameless solid-walnut architectural slab with inlaid wood squares (Playing a Friend).
    var walnutSlab = false

    /// Width over height: the board seen at an angle is wider than it is tall.
    static let aspect: CGFloat = SculptedCamera.Framing.standing.aspect

    @AppStorage("haptics") private var hapticsOn = true
    @Environment(ArmyStore.self) private var army: ArmyStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Heirloom.settingKey) private var showsHeirloom = true
    @State private var stage = SculptedStage()
    @State private var draggingSquare: Square?
    @State private var dragHoverSquare: Square?
    @GestureState private var isDragging = false

    private var game: GameModel { match.game }
    private var flipped: Bool { match.isBoardFlipped }
    /// The pieces chosen in Settings; a change there brings the board back in them.
    @AppStorage(PieceSet.storageKey) private var pieceSet = PieceSet.stone
    private var look: SculptedLook { pieceSet.dress(theme.sculptedLook ?? .gilded) }
    /// Someone at the table: the rival sits across the board as its own soft light, the same
    /// light the home's window shows before the game.
    private var presence: SculptedPresence? {
        guard match.setup.opponent == .computer else { return nil }
        return .game(match.setup.rival.lightUI)
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let camera = SculptedCamera.fitted(aspect: Float(size.width / max(size.height, 1)), flipped: flipped, framing: framing)
            ZStack(alignment: .topLeading) {
                SculptedSceneView(stage: stage, look: look, state: boardState, presence: presence)
                    .id(look.name)
                    .frame(width: size.width, height: size.height)
                    .accessibilityHidden(true)
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .updating($isDragging) { _, state, _ in state = true }
                            .onChanged { value in handleDragChanged(value) }
                            .onEnded { value in handleDragEnded(value) }
                    )
                    .onChange(of: isDragging) { _, active in
                        if !active {
                            DispatchQueue.main.async {
                                if !isDragging { cancelActiveDrag() }
                            }
                        }
                    }
                    .onChange(of: match.gameNumber) { _, _ in cancelActiveDrag() }
                    .onChange(of: browsing != nil) { _, isBrowsing in if isBrowsing { cancelActiveDrag() } }
                    .onChange(of: game.pendingPromotion != nil) { _, promoting in if promoting { cancelActiveDrag() } }
                    .onDisappear { cancelActiveDrag() }
                    .accessibilityHidden(true)
                if let hover = dragHoverSquare, game.targets.contains(hover) {
                    let frame = camera.frame(of: hover, in: size)
                    RoundedRectangle(cornerRadius: frame.width * 0.14, style: .continuous)
                        .strokeBorder(theme.hint, lineWidth: max(2, frame.width * 0.06))
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                        .allowsHitTesting(false)
                }
                if browsing == nil {
                    squareElements(camera: camera, size: size)
                    // Called once the checking piece has landed, with the red under the king.
                    CheckCalloutLayer(game: game, color: theme.check, landing: { game in
                        game.lastPlayed.map { SculptedBoardScene.landingDelay(for: $0, in: game) } ?? 0
                    }, anchor: { square in
                        calloutPoint(over: square, camera: camera, size: size)
                    })
                    // Each game starts with a fresh layer: the move count runs on across games.
                    .id(match.gameNumber)
                    .frame(width: size.width, height: size.height)
                    // The fallen king says it all: no "Checkmate" over it.
                    .opacity(match.ending == nil ? 1 : 0)
                    // A checkmate: the torch on the fallen king (`TorchFinale`), seen through
                    // the camera as it ends up once it has leaned in on him (seated, from above,
                    // it stays put).
                    if !floating, let finale = match.torchFinale {
                        let view = framing.lying ? camera : camera.leaned(toward: SculptedCamera.position(of: finale.king))
                        let kingPos = SculptedCamera.position(of: finale.king)
                        let dynamicLean = !framing.lying && !reduceMotion && match.endingIsLive
                        TorchFinaleLayer(
                            finale: finale,
                            delay: match.finaleStart,
                            unit: view.frame(of: finale.king, in: size).width,
                            project: { point in
                                view.screenPoint(SIMD3(Float(point.x) - 4, 0, 4 - Float(point.y)), in: size)
                            },
                            projectAt: dynamicLean ? { point, time in
                                let leanFrac = Float(min(max((0.8 + time) / 1.6, 0), 1))
                                let u = leanFrac * leanFrac * (3 - 2 * leanFrac)
                                let cam = camera.leaned(toward: kingPos, amount: u)
                                return cam.screenPoint(SIMD3(Float(point.x) - 4, 0, 4 - Float(point.y)), in: size)
                            } : nil,
                            skip: { [match] in match.skipFinale() }
                        )
                        .id(match.gameNumber)
                        .frame(width: size.width, height: size.height)
                        .transition(.opacity)
                    }
                } else {
                    Color.clear
                        .allowsHitTesting(false)
                        .accessibilityElement()
                        .accessibilityLabel("An earlier position. Tap to go back to the game.")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { endBrowsing?() }
                }
                // A flag that falls mid-promotion puts the pawn back; the picker never outlives the game.
                if browsing == nil, let promotion = game.pendingPromotion, !match.isOver {
                    PromotionPicker(
                        color: promotion.piece.color, theme: theme, squareSize: min(size.width / 8, size.height / 6),
                        cancel: { withAnimation(.snappy(duration: 0.2)) { match.cancelPromotion() } }
                    ) { kind in
                        withAnimation(.snappy(duration: 0.2)) { match.promote(to: kind) }
                    }
                    .frame(width: size.width, height: size.height)
                    .accessibilityAddTraits(.isModal)
                    .transition(.opacity)
                }
            }
        }
        // Flat from above it keeps its one shape; standing it may be taller, and the camera tips higher to fill it.
        .modifier(AspectRange(range: framing == .standing ? SculptedCamera.standingAspects : Float(framing.aspect)...Float(framing.aspect)))
        // Each move in the hand as its piece touches down: firmer for a capture, a heavy thud as
        // a rook or queen falls and the board shakes, a sharp knock for a check against the
        // player, and the big moves with a feel of their own (`MoveFeel`).
        .modifier(MoveTaps(game: game, threeD: true) { move, game in
            SculptedBoardScene.landingDelay(for: move, in: game)
        })
        .sensoryFeedback(.selection, trigger: game.selected) { _, new in hapticsOn && new != nil }
    }

    /// Once the game is decided, on the board, by the clock or by a resignation, in a game with
    /// a rival or with a person: the losing king. A game that was over before it was opened
    /// shows it already down.
    private var finale: SculptedFinale? {
        guard browsing == nil, let ending = match.ending, ending.loser != nil,
              let king = ending.kings(among: game.pieces).first
        else { return nil }
        return SculptedFinale(kingID: king.id, square: king.square, settled: !match.endingIsLive)
    }

    /// Once the game is drawn: both kings, which keep their feet in a soft light.
    private var truce: SculptedTruce? {
        guard browsing == nil, match.ending == .drawn else { return nil }
        let kings = BoardEnding.drawn.kings(among: game.pieces).map(\.square).sorted { $0.rawValue < $1.rawValue }
        return SculptedTruce(squares: kings, settled: !match.endingIsLive)
    }

    /// The game, copied for the scene.
    private var boardState: SculptedBoardState {
        if let browsing {
            var state = SculptedBoardState(pieces: browsing.pieces.map { PlacedPiece(id: 0, piece: $0) },
                                           flipped: flipped, matchesPieces: true)
            state.framing = framing
            state.floating = floating
            state.walnutSlab = walnutSlab
            return state
        }
        var state = SculptedBoardState(
            pieces: game.pieces,
            // A move waiting for its ✓ stays lifted on its new square, gold beneath it.
            selected: game.selected ?? match.heldSquare,
            targets: game.targets,
            lastMove: game.lastMove,
            rookWait: game.lastPlayed?.rookWait ?? 0,
            checkedKing: game.checkedKing,
            // Only the best move is lit: one thing to look at.
            hints: match.bestHint.map { [SculptedHint(from: $0.from, to: $0.to, isBest: true)] } ?? [],
            flipped: flipped,
            lastCapture: game.captureEvents.last,
            heirlooms: heirlooms,
            finale: finale,
            truce: truce
        )
        // The hint's gold arrow, from the piece to its square (Alex, 2027-01-01, option A).
        if let best = match.bestHint, finale == nil {
            state.coachArrows = [SculptedCoachArrow(from: best.from, to: best.to, color: HintSpotlight.arrowHex, hint: true)]
        }
        state.framing = framing
        state.floating = floating
        state.walnutSlab = walnutSlab
        return state
    }

    /// Each army piece's history on the piece, when the player keeps "Piece history" on.
    private var heirlooms: [Int: Heirloom] {
        guard showsHeirloom, let army else { return [:] }
        var result: [Int: Heirloom] = [:]
        for placed in game.pieces {
            guard let slot = army.slot(of: placed, in: match) else { continue }
            let heirloom = army.heirloom(for: slot)
            if !heirloom.isEmpty { result[placed.id] = heirloom }
        }
        return result
    }

    private func tap(at point: CGPoint) {
        if browsing != nil {
            endBrowsing?()
            return
        }
        guard let square = stage.scene(for: look).square(at: point) else { return }
        withAnimation(.snappy(duration: 0.22)) { match.tap(square) }
    }

    private func handleDragChanged(_ value: DragGesture.Value) {
        guard browsing == nil, !match.isOver, game.pendingPromotion == nil else { return }
        let scene = stage.scene(for: look)
        if draggingSquare == nil {
            guard hypot(value.translation.width, value.translation.height) >= 10 else { return }
            guard let start = scene.square(at: value.startLocation),
                  let piece = game.piece(at: start),
                  piece.color == game.sideToMove,
                  game.humanColors.contains(piece.color) else { return }
            draggingSquare = start
            if game.selected != start {
                match.tap(start)
            }
        }
        if let active = draggingSquare {
            scene.updateDrag(pieceAt: active, to: value.location)
            dragHoverSquare = scene.dropSquare(at: value.location)
        }
    }

    private func handleDragEnded(_ value: DragGesture.Value) {
        let scene = stage.scene(for: look)
        guard let active = draggingSquare else {
            tap(at: value.location)
            return
        }
        draggingSquare = nil
        dragHoverSquare = nil
        if let drop = scene.dropSquare(at: value.location), game.targets.contains(drop) {
            scene.endDrag(pieceAt: active, committed: true)
            withAnimation(.snappy(duration: 0.22)) { match.tap(drop) }
        } else {
            scene.endDrag(pieceAt: active, committed: false)
        }
    }

    private func cancelActiveDrag() {
        guard let active = draggingSquare else { return }
        draggingSquare = nil
        dragHoverSquare = nil
        stage.scene(for: look).endDrag(pieceAt: active, committed: false)
    }

    // MARK: VoiceOver

    /// One element over each square's outline, read and tapped like the flat board's squares.
    private func squareElements(camera: SculptedCamera, size: CGSize) -> some View {
        ForEach(0..<64, id: \.self) { index in
            let square = Square(file: index % 8, rank: index / 8)
            let frame = camera.frame(of: square, in: size)
            Color.clear
                .frame(width: frame.width, height: frame.height)
                // The element is made on the square's own frame, before `.position` (which takes the
                // whole board's room): VoiceOver's focus box and touch then sit on the square.
                .accessibilityElement()
                .accessibilityLabel(accessibilityLabel(square))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { match.tap(square) }
                .position(x: frame.midX, y: frame.midY)
        }
        .allowsHitTesting(false)
    }

    private func accessibilityLabel(_ square: Square) -> String {
        let occupant = game.piece(at: square)
        var parts = [square.notation]
        if let occupant { parts.append(occupant.spokenName) }
        if game.targets.contains(square) { parts.append(occupant == nil ? "move here" : "capture") }
        if let best = match.bestHint, best.from == square {
            parts.append("hint: \(HintWords.phrase(for: best, in: game))")
        }
        return parts.joined(separator: ", ")
    }

    /// Where the check callout floats: over the king's cross, or in front of its foot
    /// when the far edge of the view is too close.
    private func calloutPoint(over square: Square, camera: SculptedCamera, size: CGSize) -> CGPoint {
        let foot = SculptedCamera.position(of: square)
        let height = framing.lying ? 0.3 : SculptedAssets.shared.height(of: .king) + 0.2
        let top = camera.screenPoint(foot + SIMD3(0, height + 0.16, 0), in: size)
        let below = camera.screenPoint(foot + SIMD3(0, 0, flipped ? -0.62 : 0.62), in: size)
        return top.y - 14 >= 14 ? CGPoint(x: top.x, y: top.y - 12) : below
    }
}

/// A 3D board that is not for playing, such as the Settings preview: a position, a piece
/// shown as tapped with its moves, and the coach's hints.
struct SculptedStillBoard: View {
    let position: Position
    var look: SculptedLook = .gilded
    var hints: [SculptedHint] = []
    var selected: Square?
    var targets: Set<Square> = []
    /// Seen from the player's chair, or from above (the Board view setting).
    var framing: SculptedCamera.Framing = .standing

    @State private var stage = SculptedStage()

    var body: some View {
        SculptedSceneView(stage: stage, look: look, state: state)
            .id(look.name)
            .aspectRatio(framing.aspect, contentMode: .fit)
            .allowsHitTesting(false)
    }

    private var state: SculptedBoardState {
        var state = SculptedBoardState(
            pieces: position.pieces.map { PlacedPiece(id: 0, piece: $0) },
            selected: selected,
            targets: targets,
            hints: hints,
            matchesPieces: true
        )
        state.framing = framing
        return state
    }
}

/// Fits a view inside what it is offered at a shape within `range` (width over height): as
/// `aspectRatio(_:contentMode: .fit)` does for one shape, for a range of them.
struct AspectRange: ViewModifier {
    let range: ClosedRange<Float>

    func body(content: Content) -> some View {
        AspectRangeLayout(low: CGFloat(range.lowerBound), high: CGFloat(range.upperBound)) { content }
    }
}

struct AspectRangeLayout: Layout {
    let low: CGFloat
    let high: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 390
        let height = proposal.height ?? width / high
        guard width > 0, height > 0 else { return .zero }
        let shape = width / height
        if shape > high { return CGSize(width: height * high, height: height) }
        if shape < low { return CGSize(width: width, height: width / low) }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            subview.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                          proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
        }
    }
}
