import ChessKit
import SwiftUI
import UIKit

/// The interactive board: tap a piece to see its moves, tap a dot to play.
/// With hints on, the coach's best move is in a spotlight: the rest of the board dims and
/// the piece and its square stay lit (`HintSpotlight`). A taken piece tips over and falls away.
/// However a game ends, the board acts it out (`BoardEnding`): the losing king goes over and
/// the board dims around it, or, in a draw, both kings stand in a soft light.
struct BoardView: View {
    let match: MatchController
    var theme: BoardTheme = .neon
    /// An earlier position the player is looking back at. Only the 3D board shows it
    /// itself; the flat board has it laid over the top instead.
    var browsing: Position?
    var endBrowsing: (() -> Void)?
    /// How the 3D board is seen: Flat looks from above, each piece inside its square.
    var framing: SculptedCamera.Framing = .standing
    /// The 3D board with nothing around its squares, so it hangs in whatever is behind it.
    var floating = false
    /// Frameless solid-walnut architectural slab with inlaid wood squares (Playing a Friend).
    var walnutSlab = false
    /// The ink for the letters and numbers in the flat board's frame, where the page behind the
    /// board can be light (a friend game in Light). Nil keeps the look's pale ink, as in a game
    /// against the computer, whose screen is always dark.
    var frameLabel: Color?

    @AppStorage("haptics") private var hapticsOn = true
    /// The player's army, so its pieces can show their history.
    @Environment(ArmyStore.self) private var army: ArmyStore?

    /// The sculpted looks play on a real 3D board unless the player asked for them flat.
    @AppStorage("sculpted3D") private var sculpted3D = true
    @AppStorage(Heirloom.settingKey) private var showsHeirloom = true
    @AppStorage(BoardTheme.coordinatesKey) private var showsCoordinates = true
    /// The ending the flat board shows now: set a beat after the game ends, once the last move
    /// has landed, and nil while a game is going.
    @State private var shownEnding: BoardEnding?
    /// How close the flat board has come in on a mated king (`TorchFinale.zoom`); 1 otherwise.
    @State private var torchZoom: CGFloat = 1
    @State private var draggingSquare: Square?
    @State private var dragPoint: CGPoint?
    @State private var dragHoverSquare: Square?
    @GestureState private var isFlatDragging = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var game: GameModel { match.game }
    private var flipped: Bool { match.isBoardFlipped }

    var body: some View {
        Group {
            if Self.playsIn3D(theme, setting: sculpted3D) {
                SculptedBoardView(match: match, theme: theme, browsing: browsing, endBrowsing: endBrowsing,
                                  framing: framing, floating: floating, walnutSlab: walnutSlab)
            } else {
                flatBoard
            }
        }
        // The end of the game in the hand, on either board, once it has been seen.
        .modifier(EndingFeel(match: match))
        // The better move the person missed, for a moment after they tap the coach's verdict.
        .overlay {
            if let missed = match.missedMove {
                MissedMoveBoard(
                    missed: missed, theme: theme, flipped: flipped,
                    in3D: Self.playsIn3D(theme, setting: sculpted3D), framing: framing,
                    close: { match.hideMissedMove() }
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.5), value: match.missedMove?.id)
        // A new move, or a new game, brings the live board back.
        .onChange(of: game.plyCount) { _, _ in match.hideMissedMove() }
    }

    /// Whether this look plays on the real 3D board. The setting was the "3D pieces" switch; it
    /// has left Settings and is on for every player (see `SculptedSetting`).
    static func playsIn3D(_ theme: BoardTheme, setting: Bool) -> Bool {
        theme.sculptedLook != nil && setting && SculptedAssets.shared.isLoaded
    }

    /// Seconds until a move's piece has arrived on a flat board. The other side's piece glides
    /// in for about a third of a second, and its knock, buzz and Check tag wait for it, as they
    /// wait for touchdown on the 3D board. The person's own move stays instant under the finger.
    static func flatLandingDelay(for move: PlayedMove, in game: GameModel) -> TimeInterval {
        game.humanColors.contains(move.color) || UIAccessibility.isReduceMotionEnabled ? 0 : 0.3
    }

    /// On a flat board the losing king starts to go over this long after the last move has landed...
    static let flatFallBeat: TimeInterval = 0.25
    /// ...and takes this long to come to rest.
    static let flatFallTime: TimeInterval = 0.6

    /// Seconds until the losing king has come to rest on a flat board, when the last move lands
    /// `landing` seconds from now (0 for a game decided off the board). With Reduce Motion it
    /// doesn't fall: it is simply down.
    static func flatFinaleDelay(afterLanding landing: TimeInterval) -> TimeInterval {
        landing + flatFallBeat + (UIAccessibility.isReduceMotionEnabled ? 0 : flatFallTime)
    }

    /// Width over height of the board: the 3D board, seen at an angle, is wider than tall
    /// (less so seen from above, as in Flat).
    static func aspect(_ theme: BoardTheme, setting: Bool, framing: SculptedCamera.Framing = .standing) -> CGFloat {
        playsIn3D(theme, setting: setting) ? framing.aspect : 1
    }

    /// The tallest shape the board can take (width over height): a standing 3D board can grow
    /// into spare height, its camera tipping higher; every other board keeps its one shape.
    static func tallestAspect(_ theme: BoardTheme, setting: Bool, framing: SculptedCamera.Framing = .standing) -> CGFloat {
        guard playsIn3D(theme, setting: setting), framing == .standing else { return aspect(theme, setting: setting, framing: framing) }
        return CGFloat(SculptedCamera.standingAspects.lowerBound)
    }

    private var flatBoard: some View {
        GeometryReader { geo in
            flatBoard(side: min(geo.size.width, geo.size.height))
        }
        .aspectRatio(1, contentMode: .fit)
        // Each move in the hand as its piece lands: firmer for a capture, a sharp knock for a
        // check against the player, and the big moves with a feel of their own (`MoveFeel`).
        .modifier(MoveTaps(game: game) { move, game in Self.flatLandingDelay(for: move, in: game) })
        .sensoryFeedback(.selection, trigger: game.selected) { _, new in hapticsOn && new != nil }
        // A board drawn on a game already over shows its ending as it stands; one that sees the
        // game end acts it out.
        .onChange(of: match.ending, initial: true) { old, ending in
            showEnding(ending, acted: old != ending && match.endingIsLive)
        }
    }

    /// Shows the game's ending on the flat board. Acted out, the last move lands first; then the
    /// losing king goes over and the squares dim around it (in a draw they dim half as far, and
    /// both kings keep their feet). A new game stands the king back up.
    private func showEnding(_ ending: BoardEnding?, acted: Bool) {
        guard let ending else {
            withAnimation(.easeOut(duration: 0.25)) {
                shownEnding = nil
                torchZoom = 1
            }
            return
        }
        guard acted else {
            shownEnding = ending
            return
        }
        // A checkmate: the board closes in slowly on the king as he goes over.
        if match.torchFinale != nil, !reduceMotion {
            let start = match.finaleStart
            let number = match.gameNumber
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(start))
                guard match.gameNumber == number, match.ending == ending else { return }
                withAnimation(.easeInOut(duration: TorchFinale.zoomTime)) { torchZoom = TorchFinale.zoom }
            }
        }
        // A game decided off the board (a resignation, the clock) has no piece in the air.
        var landing: TimeInterval = 0
        if match.outcome == nil, let last = game.lastPlayed {
            landing = Self.flatLandingDelay(for: last, in: game)
        }
        let wait: TimeInterval = landing + (ending.loser == nil ? 0 : Self.flatFallBeat)
        let number = match.gameNumber
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(wait))
            // A new game started in the meantime has nothing to show.
            guard match.gameNumber == number, match.ending == ending else { return }
            withAnimation(reduceMotion ? nil : .easeIn(duration: Self.flatFallTime)) { shownEnding = ending }
        }
    }

    // The flat board is built from small typed pieces: one long SwiftUI expression here is
    // too slow for the newer Swift type checker, which then gives up.

    private func flatBoard(side: CGFloat) -> some View {
        let inset: CGFloat = theme.frameInset(side: side, coordinates: showsCoordinates)
        let sq: CGFloat = (side - inset * 2) / 8
        let corner = RoundedRectangle(cornerRadius: sq * 0.12, style: .continuous)
        return ZStack(alignment: .topLeading) {
            // Only the board itself is cut to its rounded corners: a tall piece on the far
            // rank may rise a little above the frame, as it would on a real board.
            boardSurface
                .frame(width: side, height: side)
                .clipShape(corner)
            boardContent(size: sq)
                .frame(width: sq * 8, height: sq * 8)
                .padding(inset)
            if theme.boardArt != nil, showsCoordinates {
                FrameCoordinates(flipped: flipped, inset: inset, squareSize: sq, color: frameLabel ?? theme.labelOnDark)
            }
        }
        .frame(width: side, height: side)
        .overlay { boardEdge(corner) }
        // Falling pieces sit outside the clip, so one on the edge can fall past it.
        .overlay(alignment: .topLeading) { captures(size: sq).padding(inset) }
        .background { boardGlow(corner, size: sq) }
        // A checkmate: the board closes in on the fallen king, cut to its own square while it
        // does, and the torch lights him over it (`TorchFinale`).
        .scaleEffect(torchZoom, anchor: torchAnchor(side: side, inset: inset, size: sq))
        .clipShape(TorchZoomClip(on: torchZoom > 1.001))
        .overlay(alignment: .topLeading) { torchFinale(side: side, inset: inset, size: sq) }
    }

    @ViewBuilder private var boardSurface: some View {
        ZStack {
            if let art = theme.boardArt {
                BoardArt(name: art, flipped: flipped, coordinates: showsCoordinates)
            }
            if let surface = theme.surface {
                LinearGradient(colors: surface, startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
    }

    private func boardContent(size sq: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            squares(size: sq)
            pieces(size: sq)
            hintArrow(size: sq)
            if theme.spritePieces {
                dotsOverPieces(size: sq)
            }
            checkCallout(size: sq)
                // The fallen king says it all, as on the 3D board: no "Checkmate" over it.
                .opacity(match.ending == nil ? 1 : 0)
            // A flag that falls mid-promotion puts the pawn back; this just makes sure
            // the picker never outlives the game.
            if let promotion = game.pendingPromotion, !match.isOver {
                promotionPicker(color: promotion.piece.color, size: sq)
            }
        }
    }

    private func checkCallout(size sq: CGFloat) -> some View {
        CheckCalloutLayer(game: game, color: calloutColor, landing: { game in
            game.lastPlayed.map { Self.flatLandingDelay(for: $0, in: game) } ?? 0
        }, anchor: { (square: Square) -> CGPoint in
            calloutPoint(over: square, size: sq)
        })
        // Each game starts with a fresh layer: the move count runs on across games.
        .id(match.gameNumber)
        .frame(width: sq * 8, height: sq * 8)
    }

    /// A checkmate: the torch over the flat board, drawn outside its zoom so the words keep
    /// their size (`TorchFinale`). The king is the zoom's anchor, so he stays where he was.
    @ViewBuilder private func torchFinale(side: CGFloat, inset: CGFloat, size sq: CGFloat) -> some View {
        if let finale = match.torchFinale {
            let flipped = flipped
            TorchFinaleLayer(finale: finale, delay: match.finaleStart, unit: sq * TorchFinale.zoom, project: { point in
                CGPoint(x: inset + (flipped ? 8 - point.x : point.x) * sq, y: inset + (flipped ? point.y : 8 - point.y) * sq)
            }, skip: { [match] in match.skipFinale() })
            .id(match.gameNumber)
            .frame(width: side, height: side)
            .transition(.opacity)
        }
    }

    /// Where the mated king's square sits on the flat board, 0 to 1 both ways: the zoom's anchor.
    private func torchAnchor(side: CGFloat, inset: CGFloat, size sq: CGFloat) -> UnitPoint {
        guard side > 0, let king = match.torchFinale?.king else { return .center }
        let column = CGFloat(flipped ? 7 - king.fileIndex : king.fileIndex)
        let row = CGFloat(flipped ? king.rankIndex : 7 - king.rankIndex)
        return UnitPoint(x: (inset + (column + 0.5) * sq) / side, y: (inset + (row + 0.5) * sq) / side)
    }

    private func promotionPicker(color: Piece.Color, size sq: CGFloat) -> some View {
        PromotionPicker(
            color: color, theme: theme, squareSize: sq,
            cancel: { withAnimation(.snappy(duration: 0.2)) { match.cancelPromotion() } },
            choose: { (kind: Piece.Kind) in
                withAnimation(.snappy(duration: 0.2)) { match.promote(to: kind) }
            }
        )
        .transition(.opacity)
    }

    @ViewBuilder private func boardEdge(_ corner: RoundedRectangle) -> some View {
        if let edge = theme.boardEdge {
            corner.strokeBorder(edge, lineWidth: 1)
        }
    }

    /// Soft shadow or colored glow (Neon) around the board.
    private func boardGlow(_ corner: RoundedRectangle, size sq: CGFloat) -> some View {
        let dark: Bool = theme.isDark
        return ForEach(Array(theme.boardShadows.enumerated()), id: \.offset) { (index: Int, color: Color) in
            let blur: CGFloat = dark ? sq * (0.3 + 0.35 * CGFloat(index)) : sq * 0.25
            corner.fill(color)
                .blur(radius: blur)
                .offset(y: dark ? 0 : sq * 0.08)
        }
    }

    // MARK: Layout

    /// Where a square is drawn: column 0 is the left edge, row 0 the top.
    private func cell(of square: Square) -> (column: Int, row: Int) {
        flipped
            ? (7 - square.fileIndex, square.rankIndex)
            : (square.fileIndex, 7 - square.rankIndex)
    }

    private func center(of square: Square, size: CGFloat) -> CGPoint {
        BoardTapResolver.center(of: square, squareSize: size, flipped: flipped)
    }

    private func square(column: Int, row: Int) -> Square {
        flipped
            ? Square(file: 7 - column, rank: row)
            : Square(file: column, rank: 7 - row)
    }

    // MARK: Squares, highlights and hints

    /// Where the selected piece's best move lands, if the coach's best move is that piece's.
    private var hintedTargets: [Square: Bool] {
        guard let best = match.bestHint, best.from == game.selected else { return [:] }
        return [best.to: true]
    }

    /// The squares the ending on show is about: the fallen king's, or both kings' in a draw.
    private var endingSquares: Set<Square> {
        guard let shownEnding else { return [] }
        return Set(shownEnding.kings(among: game.pieces).map(\.square))
    }

    private func squares(size: CGFloat) -> some View {
        let lit: Set<Square> = endingSquares
        return VStack(spacing: 0) {
            ForEach(0..<8, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { column in
                        squareView(square(column: column, row: row), column: column, row: row, size: size, lit: lit)
                    }
                }
            }
        }
        // One tap or drag for the whole board, read where the finger landed: a tall piece's head
        // is drawn over the square behind it.
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($isFlatDragging) { _, state, _ in state = true }
                .onChanged { value in handleFlatDragChanged(value, size: size) }
                .onEnded { value in handleFlatDragEnded(value, size: size) }
        )
        .onChange(of: isFlatDragging) { _, active in
            if !active {
                DispatchQueue.main.async {
                    if !isFlatDragging { cancelFlatDrag() }
                }
            }
        }
        .onChange(of: match.gameNumber) { _, _ in cancelFlatDrag() }
        .onChange(of: browsing != nil) { _, isBrowsing in if isBrowsing { cancelFlatDrag() } }
        .onChange(of: game.pendingPromotion != nil) { _, promoting in if promoting { cancelFlatDrag() } }
        .onDisappear { cancelFlatDrag() }
    }

    private func handleFlatDragChanged(_ value: DragGesture.Value, size: CGFloat) {
        guard browsing == nil, !match.isOver, game.pendingPromotion == nil else { return }
        if draggingSquare == nil {
            guard hypot(value.translation.width, value.translation.height) >= 8 else { return }
            guard let start = tappedSquare(at: value.startLocation, size: size),
                  let piece = game.piece(at: start),
                  piece.color == game.sideToMove,
                  game.humanColors.contains(piece.color) else { return }
            draggingSquare = start
            if game.selected != start {
                match.tap(start)
            }
        }
        if draggingSquare != nil {
            dragPoint = value.location
            dragHoverSquare = boardSquare(at: value.location, size: size)
        }
    }

    private func handleFlatDragEnded(_ value: DragGesture.Value, size: CGFloat) {
        guard browsing == nil else {
            let wasDragging = draggingSquare != nil
            cancelFlatDrag()
            if !wasDragging { endBrowsing?() }
            return
        }
        guard draggingSquare != nil else {
            guard let tapped = tappedSquare(at: value.location, size: size) else { return }
            withAnimation(.snappy(duration: 0.22)) { match.tap(tapped) }
            return
        }
        let drop = boardSquare(at: value.location, size: size)
        withAnimation(.snappy(duration: 0.22)) {
            draggingSquare = nil
            dragPoint = nil
            dragHoverSquare = nil
            if let drop, game.targets.contains(drop) {
                match.tap(drop)
            }
        }
    }

    private func cancelFlatDrag() {
        draggingSquare = nil
        dragPoint = nil
        dragHoverSquare = nil
    }

    private func boardSquare(at point: CGPoint, size: CGFloat) -> Square? {
        guard size > 0 else { return nil }
        let col = Int(floor(point.x / size))
        let row = Int(floor(point.y / size))
        guard (0..<8).contains(col), (0..<8).contains(row) else { return nil }
        return square(column: col, row: row)
    }

    private func squareView(_ square: Square, column: Int, row: Int, size: CGFloat, lit: Set<Square>) -> some View {
        let isLight = (square.fileIndex + square.rankIndex) % 2 == 1
        let labelColor = isLight ? theme.labelOnLight : theme.labelOnDark
        let occupant = game.piece(at: square)
        let isTarget = game.targets.contains(square)
        let hintedTarget = isTarget ? hintedTargets[square] : nil
        let ringWidth = size * 0.035
        let best = match.bestHint

        return ZStack {
            Rectangle().fill(theme.squareFill(isLight: isLight))

            if let gridLine = theme.gridLine {
                Rectangle().strokeBorder(gridLine, lineWidth: 0.5)
            }
            // While a hint shows, the last move steps back: only the hint draws the eye.
            if best == nil, let last = game.lastMove, last.from == square || last.to == square {
                Rectangle().fill(theme.lastMove)
                if let ring = theme.lastMoveRing {
                    Rectangle().strokeBorder(ring, lineWidth: ringWidth)
                }
            }
            // ...and every other square dims, under the selection, dots and check.
            if let best, square != best.from, square != best.to {
                Rectangle().fill(Color.black.opacity(HintSpotlight.dim))
                    .transition(.opacity)
            }
            if game.selected == square {
                Rectangle().fill(theme.selected)
                if let ring = theme.selectedRing {
                    Rectangle().strokeBorder(ring, lineWidth: ringWidth)
                        .shadow(color: theme.glows ? ring : .clear, radius: size * 0.08)
                }
            }
            // The red under a mated king gives way to the ending's light as the king goes over.
            if game.checkedKing == square, shownEnding == nil {
                CheckSquareMark(color: theme.check, size: size)
            }
            endingMark(lit: lit.contains(square), size: size)
            // The coach's best move in a spotlight: its two squares glow.
            if let best, square == best.from || square == best.to {
                SpotlightMark(size: size, isTarget: square == best.to)
                    .transition(.opacity)
            }

            // Coordinates in the corners, like a printed board. A board picture has them in its frame.
            if theme.boardArt == nil, showsCoordinates {
                if column == 0 {
                    coordinate("\(square.rankIndex + 1)", size: size, color: labelColor, alignment: .topLeading)
                }
                if row == 7 {
                    coordinate(square.file.rawValue, size: size, color: labelColor, alignment: .bottomTrailing)
                }
            }

            // Where the selected piece can go: a dot on empty squares, corner wedges on captures (including en passant).
            if isTarget {
                let isEnPassant = game.selected.flatMap { sel in
                    game.piece(at: sel)?.kind == .pawn && sel.fileIndex != square.fileIndex && occupant == nil
                } ?? false
                MoveDot(occupied: occupant != nil || isEnPassant, hint: hintedTarget,
                        color: theme.hint, glow: theme.hintGlow, size: size)
            }
            if isTarget && dragHoverSquare == square {
                RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
                    .strokeBorder(theme.hint, lineWidth: max(2, size * 0.06))
                    .allowsHitTesting(false)
            }
        }
        .frame(width: size, height: size)
        .animation(.easeInOut(duration: 0.35), value: best)
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel(square, occupant: occupant, isTarget: isTarget, hinted: hintedTarget))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            withAnimation(.snappy(duration: 0.22)) { match.tap(square) }
        }
    }

    /// How dark the squares get once a king has fallen; a draw dims them half as far.
    private static let endingDim: Double = 0.42

    /// A finished game on one square: the board goes quiet (`BoardEnding.hush`), and the square
    /// under a king the ending is about (`lit`) keeps a warm light instead, as the 3D board's stone does.
    @ViewBuilder private func endingMark(lit: Bool, size: CGFloat) -> some View {
        if let shownEnding {
            if lit {
                let gold = HintSpotlight.gold
                RadialGradient(colors: [gold.opacity(0.5 * shownEnding.hush), gold.opacity(0)],
                               center: .center, startRadius: 0, endRadius: size * 0.7)
            } else {
                Rectangle().fill(Color.black.opacity(Self.endingDim * shownEnding.hush))
            }
        }
    }

    private func coordinate(_ text: String, size: CGFloat, color: Color, alignment: Alignment) -> some View {
        Text(text)
            .font(.app(size: size * 0.2, weight: .semibold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .padding(size * 0.05)
    }

    private func accessibilityLabel(_ square: Square, occupant: Piece?, isTarget: Bool, hinted: Bool?) -> String {
        var parts = [square.notation]
        if let occupant { parts.append(occupant.spokenName) }
        if isTarget { parts.append(occupant == nil ? "move here" : "capture") }
        if hinted != nil { parts.append("the coach's best move") }
        if let best = match.bestHint, best.from == square {
            parts.append("hint: \(HintWords.phrase(for: best, in: game))")
        }
        return parts.joined(separator: ", ")
    }

    /// The square a tap on the squares means: see `BoardTapResolver`.
    private func tappedSquare(at point: CGPoint, size: CGFloat) -> Square? {
        var isSolid: ((Piece, CGPoint) -> Bool)?
        if theme.spritePieces {
            let theme = theme
            isSolid = { piece, offset in SpriteMasks.shared.isSolid(piece, in: theme, at: offset) }
        }
        return BoardTapResolver.square(
            at: point, squareSize: size, flipped: flipped,
            selected: game.selected, targets: game.targets,
            piece: { game.piece(at: $0) }, isSolid: isSolid
        )
    }

    /// The hint's gold arrow, over the pieces, from the piece that moves to its square. It waits
    /// while a piece is being dragged, and once the game is over.
    @ViewBuilder private func hintArrow(size sq: CGFloat) -> some View {
        if let best = match.bestHint, draggingSquare == nil, shownEnding == nil {
            HintArrow(from: center(of: best.from, size: sq), to: center(of: best.to, size: sq), squareSize: sq)
                .frame(width: sq * 8, height: sq * 8)
                .id("\(best.from)\(best.to)")
                .transition(.opacity.animation(.easeInOut(duration: 0.3)))
        }
    }

    // MARK: Pieces

    /// Pieces sit in their own layer so they can slide between squares.
    private func pieces(size: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(game.pieces) { placed in
                let place = cell(of: placed.square)
                let lean = fallPose(of: placed, column: place.column)
                let isDragged = draggingSquare == placed.square
                let dragPos = dragPoint.map { CGPoint(x: $0.x, y: $0.y - size * 0.24) }
                PieceImage(piece: placed.piece, theme: theme, size: size, onBoard: true, heirloom: heirloom(of: placed))
                    // Once the game is decided, the losing king lies on its side.
                    .rotationEffect(lean.angle, anchor: lean.pivot)
                    .scaleEffect(isDragged ? 1.18 : (game.selected == placed.square || match.heldSquare == placed.square ? PieceImage.liftedScale : 1))
                    .shadow(color: isDragged ? .black.opacity(0.32) : .clear, radius: size * 0.14, y: size * 0.12)
                    // A move waiting for its ✓ stands there faintly, not yet played.
                    .opacity(match.heldSquare == placed.square ? 0.6 : 1)
                    // The piece the hint would move rises in a thin gold halo.
                    .modifier(HintHalo(on: match.bestHint?.from == placed.square && match.heldSquare != placed.square && !isDragged,
                                       size: size))
                    .position(isDragged ? (dragPos ?? center(of: placed.square, size: size)) : center(of: placed.square, size: size))
                    .modifier(LateRook(wait: rookWait(of: placed), square: placed.square))
                    // Nearer rows draw last, so tall 3D pieces overlap the ones behind them, and
                    // left to right within a row, so each soft shadow falls on the board, not on a piece.
                    .zIndex(isDragged ? 200 : Double(place.row) * 8 + Double(place.column))
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.6)),
                        removal: .identity
                    ))
            }
        }
        .frame(width: size * 8, height: size * 8)
        // The computer's moves arrive without a tap, so animate every change here: the same
        // smooth glide, with no bounce at the end, as the other boards (`PieceGlide`).
        .animation(draggingSquare == nil ? PieceGlide.move : nil, value: game.pieces)
        .animation(nil, value: dragPoint)
        .animation(.snappy(duration: 0.45), value: flipped)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// How much later than its king this piece sets off: a rook of the side that has just castled.
    private func rookWait(of placed: PlacedPiece) -> TimeInterval {
        guard placed.piece.kind == .rook, let last = game.lastPlayed, last.color == placed.piece.color else { return 0 }
        return last.rookWait
    }

    /// How a piece stands or lies: the losing king, once the ending is on show, tipped over about
    /// the edge of its foot toward the middle of the board, as a taken piece tips (`CaptureFall`);
    /// every other piece upright. A king's pivot never changes, so only its angle moves.
    private func fallPose(of placed: PlacedPiece, column: Int) -> (angle: Angle, pivot: UnitPoint) {
        guard placed.piece.kind == .king else { return (.zero, .center) }
        let turn: CGFloat = column < 4 ? 1 : -1
        let footY: CGFloat = theme.spritePieces ? 0.5 + SpriteFrame.of(theme.imageName(for: placed.piece)).lift : 0.9
        let fallen = shownEnding?.loser == placed.piece.color
        return (.degrees(fallen ? Double(80 * turn) : 0), UnitPoint(x: 0.5 + 0.2 * turn, y: footY))
    }

    /// The move dots again, faintly over the pieces, so a dot behind a tall piece's head
    /// still shows through it.
    private func dotsOverPieces(size: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(game.targets), id: \.self) { target in
                let occupant = game.piece(at: target)
                let isEnPassant = game.selected.flatMap { sel in
                    game.piece(at: sel)?.kind == .pawn && sel.fileIndex != target.fileIndex && occupant == nil
                } ?? false
                MoveDot(occupied: occupant != nil || isEnPassant, hint: hintedTargets[target], color: theme.hint, size: size)
                    .frame(width: size, height: size)
                    .position(center(of: target, size: size))
            }
        }
        .frame(width: size * 8, height: size * 8)
        .opacity(0.4)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Army

    /// The piece's history on it, when the player keeps "Piece history" on.
    private func heirloom(of placed: PlacedPiece) -> Heirloom? {
        guard showsHeirloom, let army, let slot = army.slot(of: placed, in: match) else { return nil }
        return army.heirloom(for: slot)
    }

    // MARK: Check

    /// The callout's color: the check's red, or the look's own accent when the player gave mate.
    private var calloutColor: Color {
        if game.isCheckmate, let winner = game.winner, game.humanColors.contains(winner) {
            return theme.accent ?? theme.hint
        }
        return theme.check
    }

    /// Where the check callout floats: just over the king's head, or under its foot on the top row.
    private func calloutPoint(over square: Square, size: CGFloat) -> CGPoint {
        let middle = center(of: square, size: size)
        if cell(of: square).row == 0 {
            return CGPoint(x: middle.x, y: middle.y + size * 0.85)
        }
        // The callout is about 24 points tall: its middle sits 15 points over the head.
        return CGPoint(x: middle.x, y: pieceTop(on: square, size: size) - 15)
    }

    /// The top of the piece standing on a square: measured from its picture on the 3D sprites,
    /// the square's top edge for the flat pieces, which stay inside their squares.
    private func pieceTop(on square: Square, size: CGFloat) -> CGFloat {
        let middle = center(of: square, size: size)
        guard theme.spritePieces, let piece = game.piece(at: square),
              let top = SpriteMasks.shared.mask(named: theme.imageName(for: piece))?.top
        else { return middle.y - size * 0.5 }
        let rect = PieceImage.boardRect(of: theme.imageName(for: piece), squareSize: size)
        let scale = game.selected == square ? PieceImage.liftedScale : 1
        return middle.y + (rect.minY + top * rect.height) * scale
    }

    // MARK: Captures

    /// Each taken piece falls where it stood, away from the piece that took it.
    private func captures(size: CGFloat) -> some View {
        let strikeDelay = (game.lastPlayed.map { Self.flatLandingDelay(for: $0, in: game) } ?? 0) * 0.45
        return ZStack(alignment: .topLeading) {
            ForEach(game.captureEvents) { event in
                let isLatest = event.id == game.captureEvents.last?.id
                CaptureFall(piece: event.piece, theme: theme, size: size, seed: event.id,
                            away: CaptureFall.direction(of: event, flipped: flipped),
                            delay: isLatest ? strikeDelay : 0)
                    .position(center(of: event.piece.square, size: size))
            }
        }
        .frame(width: size * 8, height: size * 8)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A castled rook that glides to its square some time after its king (`PlayedMove.rookWait`): every
/// other piece glides as it always does.
private struct LateRook: ViewModifier {
    let wait: TimeInterval
    let square: Square

    func body(content: Content) -> some View {
        content.transaction(value: square) { change in
            if wait > 0, let glide = change.animation { change.animation = glide.delay(wait) }
        }
    }
}

/// How a game's ending feels in the hand, once it has been seen: the bright rise of a win, one
/// low thud for a loss, two even taps for a draw.
enum EndFeel: Equatable {
    case won, lost, drawn

    /// The ending from the side of `player`.
    init(_ ending: BoardEnding, player: Piece.Color) {
        switch ending {
        case .fallen(let loser): self = loser == player ? .lost : .won
        case .drawn: self = .drawn
        }
    }

    /// What is felt, one tap after another, `echoGap` apart.
    var taps: [HandTap] {
        switch self {
        case .won: return [.success]
        case .lost: return [.heavy]
        case .drawn: return [.medium, .medium]
        }
    }

    /// A draw's second tap comes this long after its first.
    static let echoGap: TimeInterval = 0.13
}

/// The end of a game felt in the hand, the moment its ending has been seen on the board
/// (`MatchController.endingDelay`): on the flat board and the 3D one alike, for a win, a loss
/// and a draw. A game that was already over when it was opened is not felt again.
private struct EndingFeel: ViewModifier {
    let match: MatchController

    @AppStorage("haptics") private var hapticsOn = true

    func body(content: Content) -> some View {
        content
            .onChange(of: match.ending) { _, ending in
                guard let ending, match.endingIsLive, hapticsOn else { return }
                let taps = EndFeel(ending, player: match.setup.playerColor).taps
                let wait = match.endingDelay
                let number = match.gameNumber
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(wait))
                    for (index, tap) in taps.enumerated() {
                        if index > 0 { try? await Task.sleep(for: .seconds(EndFeel.echoGap)) }
                        // A new game started in the meantime is not this one.
                        guard match.gameNumber == number, match.ending == ending else { return }
                        tap.play()
                    }
                }
            }
    }
}

extension MatchController {
    /// Tells the match which board it is drawn on, so what is heard and felt lands with what is
    /// seen: the 3D board's pieces take a moment to touch down and its king a while to fall, the
    /// flat board's are quicker. The clocks for a move landing, a mated king falling and an
    /// ending decided off the board (`landingDelay`, `finaleDelay`, `restDelay`).
    func keepTime(threeD: Bool) {
        let game = self.game
        if threeD {
            landingDelay = { move in SculptedBoardScene.landingDelay(for: move, in: game) }
            finaleDelay = { move in SculptedBoardScene.finaleDelay(for: move, in: game) }
            restDelay = { decisive in decisive ? SculptedBoardScene.finaleDelay(afterLanding: 0) : MatchController.drawBeat }
        } else {
            landingDelay = { move in BoardView.flatLandingDelay(for: move, in: game) }
            finaleDelay = { move in BoardView.flatFinaleDelay(afterLanding: BoardView.flatLandingDelay(for: move, in: game)) }
            restDelay = { decisive in decisive ? BoardView.flatFinaleDelay(afterLanding: 0) : MatchController.drawBeat }
        }
    }
}

/// Centers its one child over a point, shifted inward as far as needed to keep
/// the whole child within the bounds. A child wider than the bounds is centered.
struct NameTagPlacement: Layout {
    var x: CGFloat
    var y: CGFloat

    private static let margin: CGFloat = 2

    /// The point animates, so the child slides when it moves to another square.
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(x, y) }
        set { x = newValue.first; y = newValue.second }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let tag = subviews.first else { return }
        let half = tag.sizeThatFits(.unspecified).width / 2
        let lowest = bounds.minX + half + Self.margin
        let highest = bounds.maxX - half - Self.margin
        let centerX = lowest <= highest ? min(max(bounds.minX + x, lowest), highest) : bounds.midX
        tag.place(at: CGPoint(x: centerX, y: bounds.minY + y), anchor: .center, proposal: .unspecified)
    }
}

/// A move's flight path from one square to another: the best move fuller and bolder; the
/// runner-up slimmer and quieter.
struct MoveArrow: View {
    let from: CGPoint
    let to: CGPoint
    let squareSize: CGFloat
    let isBest: Bool
    let color: Color
    let glow: Color?

    var body: some View {
        CrispArrow(from: from, to: to, squareSize: squareSize, dashed: !isBest, color: color,
                   proportions: .analysis(best: isBest), glow: glow, edge: .white,
                   opacity: isBest ? ArrowColors.seeThrough.best : ArrowColors.seeThrough.next, rim: ArrowColors.rim)
    }
}

/// Where the selected piece can go: a dot on an empty square, and four wedges in the
/// corners of a square with a piece it can take, which that piece never covers. The coach's
/// pick gets a halo ring and its capture a soft wash (fainter for the runner-up), so it
/// stands out without an arrow across the board. A thin dark rim keeps every mark clear
/// on light squares.
struct MoveDot: View {
    let occupied: Bool
    /// Nil for an ordinary move; true for the coach's best move, false for its second choice.
    var hint: Bool? = nil
    let color: Color
    var glow: Color? = nil
    let size: CGFloat

    private static let rim = Color.black.opacity(0.32)

    var body: some View {
        let rim = max(1, size * 0.03)
        ZStack {
            if occupied {
                if let hint {
                    Circle().fill(color.opacity(hint ? 0.24 : 0.14)).padding(size * 0.08)
                }
                let leg = size * (hint == nil ? 0.22 : 0.26)
                // The rim runs along each wedge's long side; the others lie on the square's edges.
                CaptureCorners(leg: leg, band: rim * 1.414).fill(Self.rim)
                CaptureCorners(leg: leg).fill(color)
            } else {
                if let hint {
                    let line = size * (hint ? 0.05 : 0.04)
                    let halo = size * 0.66
                    Circle().strokeBorder(Self.rim, lineWidth: rim)
                        .frame(width: halo + rim * 2, height: halo + rim * 2)
                    Circle().strokeBorder(color.opacity(hint ? 1 : 0.55), lineWidth: line)
                        .frame(width: halo, height: halo)
                    Circle().strokeBorder(Self.rim, lineWidth: rim)
                        .frame(width: halo - line * 2, height: halo - line * 2)
                }
                let dot = size * 0.3
                Circle().strokeBorder(Self.rim, lineWidth: rim)
                    .frame(width: dot + rim * 2, height: dot + rim * 2)
                Circle().fill(color).frame(width: dot, height: dot)
            }
        }
        .shadow(color: glow ?? .clear, radius: glow == nil ? 0 : size * 0.1)
        .transition(.opacity.combined(with: .scale(scale: 0.6)))
        .accessibilityHidden(true)
    }
}

/// Four right triangles in a square's corners, their two short sides `leg` long along the
/// square's edges. With `band`, only the strip along each long side, from `leg` out to
/// `leg + band` (measured along the edges): the dark rim drawn under the wedges.
struct CaptureCorners: Shape {
    var leg: CGFloat
    var band: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let inner = band > 0 ? leg : 0
        let outer = band > 0 ? leg + band : leg
        let corners: [(x: CGFloat, y: CGFloat, dx: CGFloat, dy: CGFloat)] = [
            (rect.minX, rect.minY, 1, 1), (rect.maxX, rect.minY, -1, 1),
            (rect.maxX, rect.maxY, -1, -1), (rect.minX, rect.maxY, 1, -1),
        ]
        var path = Path()
        for corner in corners {
            path.move(to: CGPoint(x: corner.x + inner * corner.dx, y: corner.y))
            path.addLine(to: CGPoint(x: corner.x + outer * corner.dx, y: corner.y))
            path.addLine(to: CGPoint(x: corner.x, y: corner.y + outer * corner.dy))
            path.addLine(to: CGPoint(x: corner.x, y: corner.y + inner * corner.dy))
            path.closeSubpath()
        }
        return path
    }
}

/// A taken piece leaving the board: it tips over away from the piece that took it,
/// slides a touch and fades, and a soft ring of dust spreads where it stood.
/// Lessons and drills use it too. Every frame is worked out from the time since it began,
/// so a board still settling its layout never drags the fall along.
struct CaptureFall: View {
    let piece: Piece
    let theme: BoardTheme
    let size: CGFloat
    /// Picks the side it falls to when `away` doesn't say.
    let seed: Int
    /// Which way it falls on screen: 1 to the right, -1 to the left.
    var away: CGFloat? = nil
    /// Delay before impact/fall begins, matching a sliding attacker's strike on the flat board.
    var delay: TimeInterval = 0
    /// Holds the fall this many seconds in, for pictures of it; nil plays it.
    var frozenAt: TimeInterval? = nil

    @State private var start = Date()
    /// Set once the fall is over, so the timeline rests.
    @State private var done = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where the foot meets the square, as a fraction of the square: the renders stand
    /// below the middle, as their picture's frame says, the flat pieces at the bottom.
    private var footY: CGFloat {
        theme.spritePieces ? 0.5 + SpriteFrame.of(theme.imageName(for: piece)).lift : 0.9
    }

    var body: some View {
        if let frozenAt {
            pose(at: frozenAt)
        } else {
            TimelineView(.animation(minimumInterval: nil, paused: done)) { timeline in
                pose(at: timeline.date.timeIntervalSince(start) - delay)
            }
            .task {
                // The dust has settled 0.76 s after impact.
                try? await Task.sleep(for: .seconds(delay + (reduceMotion ? 0.2 : 0.76)))
                done = true
            }
        }
    }

    /// Which way a taken piece falls on screen: away from the side the capture came from.
    /// Nil for a capture straight up or down the board.
    static func direction(of event: CaptureEvent, flipped: Bool) -> CGFloat? {
        guard let from = event.from else { return nil }
        let dx = event.piece.square.fileIndex - from.fileIndex
        guard dx != 0 else { return nil }
        return (dx > 0) != flipped ? 1 : -1
    }

    /// The fall `t` seconds in. It tips over for 0.26 s, slow at first, and hits the board at
    /// 0.19 s, where it slides a touch, shrinks and fades for 0.26 s. With Reduce Motion it
    /// only fades, for 0.2 s.
    private func pose(at t: TimeInterval) -> some View {
        let turn = away ?? (seed % 2 == 0 ? 1 : -1)
        // The far edge of the foot, which the piece pivots on as it goes over.
        let pivot = UnitPoint(x: 0.5 + 0.2 * turn, y: footY)
        let motion = !reduceMotion
        let tip = motion ? Self.progress(.easeIn, t, from: 0, length: 0.26) : 0
        let gone = Self.progress(.easeOut, t, from: motion ? 0.19 : 0, length: motion ? 0.26 : 0.2)
        return ZStack {
            if motion {
                dust(at: t)
            }
            PieceImage(piece: piece, theme: theme, size: size, onBoard: true)
                .rotationEffect(.degrees(Double(80 * turn * tip)), anchor: pivot)
                .offset(x: motion ? turn * size * 0.12 * gone : 0)
                .scaleEffect(motion ? 1 - 0.14 * gone : 1, anchor: pivot)
                .opacity(Double(1 - gone))
        }
        .frame(width: size * 3, height: size * 3)
    }

    /// A soft ring of dust on the board around the foot, seen at the same slant as the pieces.
    /// It rises in 0.07 s as the piece hits the board, then spreads and fades for 0.5 s.
    /// A rook or a queen lands harder.
    private func dust(at t: TimeInterval) -> some View {
        let heavy = piece.kind == .queen || piece.kind == .rook
        let spread: CGFloat = heavy ? 2.1 : 1.7
        let peak: CGFloat = heavy ? 0.75 : 0.55
        let rise: CGFloat = Self.progress(.easeOut, t, from: 0.19, length: 0.07)
        let settle: CGFloat = Self.progress(.easeOut, t, from: 0.26, length: 0.5)
        // Worked out one by one: as a single expression this took the type checker seconds.
        let line: CGFloat = size * (0.06 - 0.045 * settle)
        let scale: CGFloat = 0.75 + (spread - 0.75) * settle
        let fade: Double = Double(peak * rise * (1 - settle))
        let drop: CGFloat = size * (footY - 0.5)
        return Ellipse()
            .strokeBorder(Color.white.opacity(0.55), lineWidth: line)
            .frame(width: size * 0.8, height: size * 0.34)
            .scaleEffect(scale)
            .opacity(fade)
            .blur(radius: size * 0.02)
            .offset(y: drop)
    }

    /// How far along a step `length` seconds long, starting `start` seconds in, is at `t`, eased.
    private static func progress(_ curve: UnitCurve, _ t: TimeInterval, from start: TimeInterval,
                                 length: TimeInterval) -> CGFloat {
        CGFloat(curve.value(at: min(max((t - start) / length, 0), 1)))
    }
}

/// One piece drawn in the theme's style: a colored glow on Neon,
/// a 3D sprite standing on its square on the pre-rendered themes.
struct PieceImage: View {
    let piece: Piece
    let theme: BoardTheme
    let size: CGFloat
    /// On a board, a 3D sprite stands on its square, centered across it; elsewhere it is fitted into `size`.
    var onBoard = false
    /// The marks of an army piece's history (the Heirloom Set), drawn on the piece itself.
    var heirloom: Heirloom? = nil

    /// How much larger a picked-up piece is drawn, about its square's center.
    static let liftedScale: CGFloat = 1.08

    /// Where the named sprite picture stands on the board, relative to its square's center, for a
    /// square `squareSize` wide: as `sprite` draws it. The taps and the check callout take it from here.
    static func boardRect(of name: String, squareSize size: CGFloat) -> CGRect {
        boardRect(SpriteFrame.of(name), squareSize: size)
    }

    /// Where a picture with this frame stands on the board, relative to its square's center.
    static func boardRect(_ frame: SpriteFrame, squareSize size: CGFloat) -> CGRect {
        let width = size * frame.width * frame.boardScale
        let height = size * frame.height * frame.boardScale
        return CGRect(x: size * frame.shift - width / 2, y: size * frame.boardOffset - height / 2,
                      width: width, height: height)
    }

    var body: some View {
        if theme.spritePieces {
            sprite
        } else {
            flat
        }
    }

    /// The render, set so the piece's foot stands just below the square's center, centered across
    /// the square (on a board), or so a king fills the frame (anywhere else).
    private var sprite: some View {
        let name = theme.imageName(for: piece)
        let frame = SpriteFrame.of(name)
        let scale = onBoard ? frame.boardScale : frame.fittedScale
        return Color.clear
            .frame(width: size, height: size)
            .overlay {
                BoardSprite.image(name, onBoard: onBoard)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .frame(width: size * frame.width * scale, height: size * frame.height * scale)
                    .heirloomMarks(heirloom, imageName: name, piece: piece)
                    .lightPieceEdge(onBoard && piece.color == .white, size: size)
                    .offset(x: onBoard ? size * frame.shift : 0,
                            y: size * (onBoard ? frame.boardOffset : frame.fittedOffset))
            }
    }

    @ViewBuilder
    private var flat: some View {
        let glow = piece.color == .white ? theme.whiteGlow : theme.blackGlow
        Image(theme.imageName(for: piece))
            .resizable()
            .interpolation(.high)
            .antialiased(true)
            .scaledToFit()
            .padding(size * 0.04)
            .frame(width: size, height: size)
            .shadow(color: glow?.opacity(0.95) ?? .black.opacity(0.18),
                    radius: glow == nil ? size * 0.02 : size * 0.025,
                    y: glow == nil ? size * 0.02 : 0)
            .shadow(color: glow?.opacity(0.6) ?? .clear, radius: glow == nil ? 0 : size * 0.09)
    }
}

extension View {
    /// The Heirloom marks over a piece picture, cut to the piece's own outline.
    @ViewBuilder
    func heirloomMarks(_ heirloom: Heirloom?, imageName: String, piece: Piece) -> some View {
        if let heirloom, !heirloom.isEmpty {
            overlay {
                HeirloomOverlay(heirloom: heirloom, imageName: imageName, piece: piece)
                    .mask { BoardSprite.image(imageName, onBoard: true).resizable() }
            }
        } else {
            self
        }
    }

    /// On a board, a fine dark edge around a light piece keeps its outline crisp on the light squares,
    /// where ivory on cream would otherwise melt in. About half a point on a phone.
    @ViewBuilder
    func lightPieceEdge(_ on: Bool, size: CGFloat) -> some View {
        if on {
            shadow(color: .black.opacity(0.8), radius: size * 0.014)
        } else {
            self
        }
    }
}

/// A sprite as a board draws it: without the soft shadow baked in down and to the right of the
/// piece, which made a piece set dead center in its square still look low and off to one side.
@MainActor
enum BoardSprite {
    /// The baked shadow is never more opaque than this (out of 255); the piece's body is, all but
    /// its very edge.
    nonisolated static let shadowAlpha: UInt8 = 215

    private static var clean: [String: UIImage] = [:]

    /// The named picture; on a board, with its shadow taken out.
    static func image(_ name: String, onBoard: Bool) -> Image {
        guard onBoard else { return Image(name) }
        if let image = clean[name] { return Image(uiImage: image) }
        guard let source = UIImage(named: name), let image = withoutShadow(source) else { return Image(name) }
        clean[name] = image
        return Image(uiImage: image)
    }

    /// The picture with every pixel no more opaque than the shadow cleared, and the body's edge
    /// stretched back to full range so it stays smooth.
    static func withoutShadow(_ source: UIImage) -> UIImage? {
        guard let cg = source.cgImage else { return nil }
        let width = cg.width, height = cg.height
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let data = context.data else { return nil }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        let floor = Int(shadowAlpha)
        let span = 255 - floor
        for i in stride(from: 0, to: width * height * 4, by: 4) {
            let alpha = Int(pixels[i + 3])
            guard alpha < 255 else { continue }
            guard alpha > floor else {
                pixels[i] = 0; pixels[i + 1] = 0; pixels[i + 2] = 0; pixels[i + 3] = 0
                continue
            }
            // Premultiplied: the color scales with the new alpha.
            let kept = (alpha - floor) * 255 / span
            for c in 0..<3 {
                pixels[i + c] = UInt8(min(255, Int(pixels[i + c]) * kept / alpha))
            }
            pixels[i + 3] = UInt8(kept)
        }
        guard let out = context.makeImage() else { return nil }
        return UIImage(cgImage: out, scale: source.scale, orientation: .up)
    }
}

/// Where the piece stands in a sprite picture, so it can be set on its square or fitted into a frame.
/// Lengths are in squares, as rendered (400 pixels to a square).
struct SpriteFrame: Equatable {
    /// The picture's size.
    let width: CGFloat
    let height: CGFloat
    /// How far below the picture's top edge the piece's foot is.
    let foot: CGFloat
    /// On a board: how much larger than the square the piece is drawn, and how far below the
    /// square's center its foot stands.
    let boardScale: CGFloat
    let lift: CGFloat
    /// Off the board, the tallest piece fills the frame: its reach above its foot and below it.
    let reach: CGFloat
    let below: CGFloat
    /// On a board: how far right of the square's center the picture's center is, in squares, so the
    /// piece itself (not its picture) is centered across the square.
    var shift: CGFloat = 0

    /// The picture's center on a board, from the square's center.
    var boardOffset: CGFloat { lift - (foot - height / 2) * boardScale }
    /// How far the tallest piece on the far rank rises above the board's outer edge: its square's
    /// center is a square below that edge (half a square, then the frame's half square).
    var boardRise: CGFloat { max(0, reach * boardScale - lift - 1) }
    /// Fitted into a frame one square tall.
    var fittedScale: CGFloat { 1 / (reach + below) }
    var fittedOffset: CGFloat { -fittedScale * ((foot - height / 2) + (below - reach) / 2) }

    /// The side-on renders (560 x 760, seen from 28 degrees up), where every piece reads by its outline.
    /// Every set's king, cross included, stays within 1.2 squares above its foot and 0.15 below it.
    static let sideOn = SpriteFrame(width: 1.4, height: 1.9, foot: 1.5, boardScale: 1.2, lift: 0.24, reach: 1.2, below: 0.15)
    /// The earlier renders (520 x 568, seen from higher up).
    static let fromAbove = SpriteFrame(width: 1.3, height: 1.42, foot: 1.0, boardScale: 1.22, lift: 0.15, reach: 0.964, below: 0.24)

    /// This frame with the piece's body (`solid`, as fractions of the picture) centered across its
    /// square. Every piece keeps the set's size and stands on the set's one line, a little above the
    /// square's bottom edge, so a row of pieces is level and the tall ones rise above their squares.
    func placed(solid: CGRect) -> SpriteFrame {
        guard solid.width > 0 else { return self }
        let shift = (0.5 - solid.midX) * width * boardScale
        return SpriteFrame(width: width, height: height, foot: foot, boardScale: boardScale, lift: lift,
                           reach: reach, below: below, shift: shift)
    }

    @MainActor private static var known: [String: SpriteFrame] = [:]

    /// The frame of the named picture, told by its shape: the side-on renders are much taller than
    /// wide. On a board the piece's body is centered across its square.
    @MainActor static func of(_ name: String) -> SpriteFrame {
        if let frame = known[name] { return frame }
        let size = UIImage(named: name)?.size ?? .zero
        var frame = size.width > 0 && size.height / size.width > 1.25 ? sideOn : fromAbove
        if let solid = SpriteMasks.shared.mask(named: name)?.solid {
            frame = frame.placed(solid: solid)
        }
        known[name] = frame
        return frame
    }
}

/// The pre-rendered board picture's squares, set in a glass frame. The picture is
/// turned around when the board is flipped, which keeps the light and dark squares where they belong.
struct BoardArt: View {
    let name: String
    let flipped: Bool
    /// Whether the frame holds the coordinates (half a square wide) or is a thin rim.
    var coordinates = true

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let inset = side * (coordinates ? 1 / 18 : BoardTheme.thinRim)
            // The picture is 9 squares wide: half a square of frame on each side. It is
            // scaled so its squares fill the space inside the frame, whatever its width.
            let picture = (side - inset * 2) * 9 / 8
            ZStack {
                BoardGlass()
                Image(name)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .rotationEffect(.degrees(flipped ? 180 : 0))
                    .frame(width: picture, height: picture)
                    .frame(width: side, height: side)
                    .mask { Rectangle().padding(inset) }
                    // The stone sits in the glass, a little below its surface.
                    .shadow(color: .black.opacity(0.5), radius: side * 0.012, y: side * 0.004)
                // A fine bright line where the glass meets the stone.
                Rectangle()
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.75)
                    .padding(max(0, inset - min(side * 0.007, inset * 0.4)))
            }
            .frame(width: side, height: side)
        }
        .accessibilityHidden(true)
    }
}

/// Clear glass around the board: the app's own glass, as the player lines and the dock use it,
/// only clearer, so the backdrop's light shows through the frame.
struct BoardGlass: View {
    var body: some View {
        GlassSurface(shape: Rectangle(), weight: .clear)
    }
}

/// Files along the bottom and ranks up the left side, printed in the glass frame around a
/// board picture, as on the 3D board, so no piece or shadow ever sits on them.
struct FrameCoordinates: View {
    let flipped: Bool
    /// The frame's width on each side.
    let inset: CGFloat
    let squareSize: CGFloat
    let color: Color

    private static let files = Array("abcdefgh")

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<8, id: \.self) { index in
                // Column `index` from the left, row `index` from the top.
                Text(String(Self.files[flipped ? 7 - index : index]))
                    .position(x: inset + (CGFloat(index) + 0.5) * squareSize, y: inset * 1.5 + squareSize * 8)
                Text("\(flipped ? index + 1 : 8 - index)")
                    .position(x: inset / 2, y: inset + (CGFloat(index) + 0.5) * squareSize)
            }
        }
        .font(.app(size: inset * 0.5, weight: .semibold))
        .foregroundStyle(color)
        .frame(width: inset * 2 + squareSize * 8, height: inset * 2 + squareSize * 8)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Lets the player choose what a pawn becomes on the last rank: the Gold Card (Alex's pick,
/// 2026-12-09). The board fades and blurs behind a dark card with a gold rim, so the four
/// choices never sit on the real pieces. Each piece stands on its own ivory coin with its name
/// under it; the queen, the usual pick, glows a little. The pieces match the board: the flat
/// cut-outs on the 3D board seen flat from above, the look's own pieces anywhere else.
/// Tapping beside the card is a change of mind: `cancel` puts the pawn back.
struct PromotionPicker: View {
    let color: Piece.Color
    let theme: BoardTheme
    let squareSize: CGFloat
    var cancel: (() -> Void)? = nil
    let choose: (Piece.Kind) -> Void

    @AppStorage("sculpted3D") private var sculpted3D = true
    @AppStorage(BoardTilt.storageKey) private var tilt = BoardTilt.tilted
    @AppStorage("haptics") private var hapticsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    private let kinds: [(kind: Piece.Kind, name: String)] = [
        (.queen, "Queen"), (.rook, "Rook"), (.bishop, "Bishop"), (.knight, "Knight"),
    ]

    private static let gold = Color(hex: 0xE9CF8F)
    private static let rim = Color(hex: 0xC9A95C)

    private var accentColor: Color { theme.glows ? (theme.accent ?? Self.gold) : Self.gold }
    private var rimColor: Color { theme.glows ? accentColor.opacity(0.68) : Self.rim }

    /// The 3D board, flat from above: its pieces are the cut-outs, so the card's are too.
    private var cutouts: Bool {
        BoardView.playsIn3D(theme, setting: sculpted3D) && tilt == .flat
    }

    /// A light 3D piece melts into ivory, so it stands on a dark coin instead; the flat
    /// cut-outs have dark lines and read on ivory in both colors.
    private var darkCoin: Bool { color == .white && !cutouts }

    /// One coin across, in points: four of them and their gaps fill the card on any board.
    private var coin: CGFloat { squareSize * 1.42 }

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color(red: 0.02, green: 0.02, blue: 0.03).opacity(0.72))
                .environment(\.colorScheme, .dark)
                .contentShape(Rectangle())
                .onTapGesture { cancel?() }
                .accessibilityElement()
                .accessibilityLabel("Cancel")
                .accessibilityHint("Puts the pawn back")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { cancel?() }
                .accessibilityHidden(cancel == nil)
            card
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityAddTraits(.isModal)
        .onAppear {
            revealed = true
        }
    }

    private var card: some View {
        VStack(spacing: squareSize * 0.2) {
            Text("PROMOTE TO")
                .font(.carved(fixed: squareSize * 0.27))
                .tracking(squareSize * 0.06)
                .foregroundStyle(accentColor)
                .accessibilityHidden(true)
            HStack(spacing: squareSize * 0.24) {
                ForEach(Array(kinds.enumerated()), id: \.element.kind) { index, choice in
                    let animated = !Welcome.isUnderTest && !reduceMotion
                    Button {
                        if hapticsOn { HandTap.light.play() }
                        choose(choice.kind)
                    } label: {
                        slot(choice.kind, name: choice.name)
                    }
                    .buttonStyle(PromotionChoiceStyle())
                    .opacity(revealed || !animated ? 1 : 0)
                    .offset(y: (revealed || !animated) ? 0 : squareSize * 0.14)
                    .animation(animated ? Motion.stagger(index, base: 0.04) : nil, value: revealed)
                    .accessibilityLabel("Promote to \(choice.name)")
                    .accessibilityAction(.escape) { cancel?() }
                }
            }
        }
        .padding(.top, squareSize * 0.26)
        .padding(.bottom, squareSize * 0.3)
        .padding(.horizontal, squareSize * 0.34)
        .background {
            RoundedRectangle(cornerRadius: squareSize * 0.38, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x1D1C20), Color(hex: 0x121114)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay {
                    RoundedRectangle(cornerRadius: squareSize * 0.38, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.28), rimColor, rimColor.opacity(0.45)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1.4
                        )
                }
                .shadow(color: .black.opacity(0.7), radius: squareSize * 0.5, y: squareSize * 0.2)
        }
        // A tap on the card between two coins is a near miss, not a change of mind.
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    private func slot(_ kind: Piece.Kind, name: String) -> some View {
        let first = kind == .queen
        return VStack(spacing: squareSize * 0.1) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: darkCoin ? [Color(hex: 0x3A3530), Color(hex: 0x16140F)]
                                                          : [Color(hex: 0xFBF3DF), Color(hex: 0xD9C79D)],
                                         center: UnitPoint(x: 0.4, y: 0.3), startRadius: 0, endRadius: coin * 0.62))
                Circle()
                    .strokeBorder(first ? accentColor : rimColor, lineWidth: first ? 2.5 : 1.5)
                piece(kind)
            }
            .frame(width: coin, height: coin)
            .shadow(color: first ? accentColor.opacity(0.55) : .black.opacity(0.5),
                    radius: first ? squareSize * 0.22 : squareSize * 0.1, y: first ? 0 : squareSize * 0.05)
            Text(name)
                .font(.app(size: squareSize * 0.24, weight: .medium))
                .foregroundStyle(Color(hex: 0xEADFC6))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(width: coin)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func piece(_ kind: Piece.Kind) -> some View {
        if cutouts {
            Image(SculptedFlatSet.pictureName(kind, color: color))
                .resizable()
                .interpolation(.high)
                .antialiased(true)
                .scaledToFit()
                .frame(width: coin * 0.82, height: coin * 0.82)
        } else {
            // The 3D pieces are fitted so a king fills the frame, which leaves the rest small:
            // drawn larger, they fill their coin as the cut-outs do.
            PieceImage(piece: Piece(kind, color: color, square: .a1), theme: theme, size: coin * 1.02)
                .shadow(color: .black.opacity(0.35), radius: coin * 0.03, y: coin * 0.015)
        }
    }
}

/// A chosen piece dips a little under the finger.
private struct PromotionChoiceStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

#Preview("Neon") {
    BoardView(match: MatchController(engine: nil, sounds: nil), theme: .neon)
        .padding()
        .background(NeonBackdrop())
}
