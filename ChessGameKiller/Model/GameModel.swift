import ChessKit
import Foundation
import Observation

/// A piece with a stable identity, so the board can animate it sliding
/// from square to square instead of popping in and out.
/// How many of one kind of piece a side has captured.
struct CapturedCount: Identifiable, Equatable {
    let kind: Piece.Kind
    let count: Int

    var id: Piece.Kind { kind }
}

struct PlacedPiece: Identifiable, Equatable {
    let id: Int
    let piece: Piece

    var square: Square { piece.square }
}

struct LastMove: Equatable {
    let from: Square
    let to: Square
}

/// A captured piece, so the board can show it falling where it stood.
struct CaptureEvent: Identifiable, Equatable {
    let id: Int
    let piece: Piece
    /// Where the capturing piece came from, so the taken one falls away from it.
    var from: Square? = nil
}

/// The move that was just completed, with what the coach and sounds need.
struct PlayedMove: Equatable {
    /// Engine notation, like "e2e4".
    let uci: String
    /// Standard notation, like "Nf3" or "exd5+".
    let san: String
    let color: Piece.Color
    /// The position before the move, as FEN.
    let fenBefore: String
    let isCapture: Bool
    let isCastle: Bool
    let givesCheck: Bool
    /// How much later than the king a castled rook sets off on the board. Only where a hand is seen making
    /// the move (the rival's, in a hall played sideways): it sets the king down and goes back for the rook.
    /// 0 everywhere else, where the two go together.
    var rookWait: TimeInterval = 0

    /// A pawn reached the last rank and became a piece ("e7e8q").
    var isPromotion: Bool { uci.count == 5 }

    /// The piece that moved: a promotion's is the pawn.
    var mover: Piece.Kind? {
        Notation.squares(of: uci).flatMap { Position(fen: fenBefore)?.piece(at: $0.from)?.kind }
    }

    /// The piece that stood where this one landed. Nil after a quiet move, and after en passant,
    /// whose pawn stood beside that square.
    var taken: Piece.Kind? {
        guard isCapture else { return nil }
        return Notation.squares(of: uci).flatMap { Position(fen: fenBefore)?.piece(at: $0.to)?.kind }
    }
}

/// One game of chess. The rules come from ChessKit; this adds selection,
/// move hints, promotion, undo and the text shown above the board.
@Observable
final class GameModel {
    private(set) var board = Board()
    private(set) var pieces: [PlacedPiece] = []
    private(set) var selected: Square?
    private(set) var targets: Set<Square> = []
    private(set) var lastMove: LastMove?
    /// Set while the player is choosing what a pawn becomes.
    private(set) var pendingPromotion: Move?
    /// Bumps on every completed move. Drives haptics.
    private(set) var moveCount = 0
    private(set) var lastPlayed: PlayedMove?
    /// Recent captures, newest last. Old ones are dropped.
    private(set) var captureEvents: [CaptureEvent] = []
    /// Every move played so far in standard notation, like ["e4", "e5", "Nf3"].
    private(set) var moves: [String] = []
    /// The same moves in engine notation, like ["e2e4", "e7e5", "g1f3"]: enough to play the
    /// game again from its start (`MatchController.pickUp`).
    @ObservationIgnored private(set) var playedUCIs: [String] = []
    /// Where each piece started and what it did this game, for the player's army.
    /// Nil when the game began from a set-up position.
    private(set) var ledger: PieceLedger?
    /// Colors a person moves by tapping. The computer's color is left out.
    var humanColors: Set<Piece.Color> = [.white, .black]
    /// The check last called out over the board (by `moveCount`), and when its callout comes
    /// and goes. It is kept with the game, so a board drawn again never calls a check twice.
    @ObservationIgnored var checkCallout: (move: Int, from: Date, until: Date)?
    /// The last move was a promotion finished from the picker, its pawn already on the last rank.
    /// On the 3D board its new piece rises in place; a promotion played in one go walks there.
    @ObservationIgnored private(set) var promotedInPlace = false

    /// Snapshots taken before each move, for undo.
    private var history: [Snapshot] = []
    private var nextPieceID = 0
    private var nextEventID = 0
    private var fenBeforePendingMove: String?
    /// State computed explicitly when ChessKit's own `board.state` is incomplete:
    /// at start-of-game (ChessKit evaluates the waiting side rather than sideToMove)
    /// and after rebuilding the board from a sanitized FEN (such as after en passant).
    private var overrideState: Board.State?
    /// How many of each piece each side began with, so the rails show only what was taken.
    private var startCounts: [Piece.Color: [Piece.Kind: Int]] = [:]
    /// Castling rights ChessKit keeps after the rook was captured on its home square,
    /// as FEN letters. Rights never come back, so a home square without its own rook
    /// settles it for good.
    private var lostCastling: Set<Character> = []

    private struct Snapshot {
        let board: Board
        let lastMove: LastMove?
        let ledger: PieceLedger?
        let lostCastling: Set<Character>
        let overrideState: Board.State?
    }

    /// Starts from the standard position, or any other (useful for lessons and tests).
    init(position: Position = .standard) {
        board = Board(position: position)
        ledger = PieceLedger(startingFrom: position)
        startCounts = Self.counts(in: position)
        noteLostCastling()
        overrideState = Self.stateAtStart(of: board, lostCastling: lostCastling)
        syncPieces()
    }

    // MARK: Reading the position

    var sideToMove: Piece.Color { board.position.sideToMove }

    /// Whose turn it is as a player sees it: the promoting side until it has chosen a piece.
    var activeColor: Piece.Color { pendingPromotion?.piece.color ?? sideToMove }

    /// The position as FEN, without the castling rights ChessKit keeps for a rook
    /// that was captured on its home square.
    var fen: String {
        Self.fen(from: board.position.fen, lostCastling: lostCastling)
    }

    private static func fen(from raw: String, lostCastling: Set<Character>) -> String {
        guard !lostCastling.isEmpty else { return raw }
        var fields = raw.split(separator: " ").map(String.init)
        guard fields.count == 6 else { return raw }
        fields[2].removeAll { lostCastling.contains($0) }
        if fields[2].isEmpty { fields[2] = "-" }
        return fields.joined(separator: " ")
    }

    func piece(at square: Square) -> Piece? {
        board.position.piece(at: square)
    }

    /// The board's state, with starting or sanitized positions judged for the side to move.
    var state: Board.State { overrideState ?? board.state }

    /// Legal destination squares for `square`, excluding any castling rights whose rook was captured.
    func legalMoves(forPieceAt square: Square) -> [Square] {
        guard piece(at: square)?.color == sideToMove else { return [] }
        return board.legalMoves(forPieceAt: square).filter { !isLostCastling(from: square, to: $0) }
    }

    var isGameOver: Bool {
        switch state {
        case .checkmate, .draw: return true
        default: return false
        }
    }

    /// The winner, if the game ended in checkmate.
    var winner: Piece.Color? {
        if case .checkmate(let loser) = state { return loser.opposite }
        return nil
    }

    private static let pieceValues: [Piece.Kind: Int] = [.pawn: 1, .knight: 3, .bishop: 3, .rook: 5, .queen: 9]

    /// What `color` has taken: each kind of the opponent's pieces missing from the
    /// board with how many are gone, biggest first. Kinds with none taken are left out.
    /// A side with more of a kind than it started with has promoted pawns, and those
    /// pawns were not taken.
    func captured(by color: Piece.Color) -> [CapturedCount] {
        let start = startCounts[color.opposite] ?? [:]
        var onBoard: [Piece.Kind: Int] = [:]
        for placed in pieces where placed.piece.color == color.opposite {
            onBoard[placed.piece.kind, default: 0] += 1
        }
        let promoted = onBoard.reduce(0) { $0 + max(0, $1.value - (start[$1.key] ?? 0)) }
        let order: [Piece.Kind] = [.queen, .rook, .bishop, .knight, .pawn]
        return order.compactMap { kind in
            var count = (start[kind] ?? 0) - (onBoard[kind] ?? 0)
            if kind == .pawn { count -= promoted }
            return count > 0 ? CapturedCount(kind: kind, count: count) : nil
        }
    }

    /// How far ahead `color` is in material, in pawns. Negative when behind.
    func materialLead(for color: Piece.Color) -> Int {
        pieces.reduce(0) { $0 + (Self.pieceValues[$1.piece.kind] ?? 0) * ($1.piece.color == color ? 1 : -1) }
    }

    var canUndo: Bool { !history.isEmpty }

    /// Every position of the game as FEN, the start first and the current one last,
    /// so the player can look back through the game.
    var positionFENs: [String] {
        history.map { Self.fen(from: $0.board.position.fen, lostCastling: $0.lostCastling) } + [fen]
    }

    /// Number of moves played (by both sides) that can be taken back.
    var plyCount: Int { history.count }

    /// Whether a person is the one to move now.
    var isHumanTurn: Bool { humanColors.contains(sideToMove) }

    /// The square of the king that is in check, if any.
    var checkedKing: Square? {
        let color: Piece.Color
        switch state {
        case .check(let c), .checkmate(let c): color = c
        default: return nil
        }
        return board.position.pieces.first { $0.kind == .king && $0.color == color }?.square
    }

    var status: String { status(white: "White", black: "Black") }

    /// Whose turn it is or how the game ended, using the theme's names for the sides.
    func status(white: String, black: String) -> String {
        func name(_ color: Piece.Color) -> String { color == .white ? white : black }
        switch state {
        case .checkmate(let loser):
            return "Checkmate. \(name(loser.opposite)) wins"
        case .draw(let reason):
            return "Draw by \(reason.displayName)"
        case .check(let color):
            return "\(name(color)) is in check"
        case .promotion:
            return "Choose a piece"
        case .active:
            return "\(name(sideToMove)) to move"
        }
    }

    // MARK: Playing

    /// Handles a tap on a square: select a piece, move it, or clear the selection.
    func tap(_ square: Square) {
        guard pendingPromotion == nil, !isGameOver else { return }
        guard isHumanTurn else {
            // The other side is still thinking. The person may pick a piece of theirs up early:
            // it waits in hand, with nowhere to go yet, and its moves show the moment the
            // other side has moved (see `play`). A tap anywhere else puts it down.
            if let piece = piece(at: square), humanColors.contains(piece.color), selected != square {
                selected = square
                targets = []
            } else {
                clearSelection()
            }
            return
        }

        if let from = selected, targets.contains(square) {
            play(from: from, to: square, promotion: nil)
            return
        }

        if let piece = piece(at: square), piece.color == sideToMove, selected != square {
            pickUp(square)
        } else {
            clearSelection()
        }
    }

    private func pickUp(_ square: Square) {
        selected = square
        targets = Set(legalMoves(forPieceAt: square))
    }

    private static let promotionKinds: Set<Piece.Kind> = [.queen, .rook, .bishop, .knight]

    private static func promotionKind(_ letter: Character) -> Piece.Kind? {
        guard let kind = Piece.Kind(rawValue: letter.uppercased()), promotionKinds.contains(kind) else {
            return nil
        }
        return kind
    }

    /// Finishes a pawn promotion started by `tap`.
    func promote(to kind: Piece.Kind) {
        guard let move = pendingPromotion, Self.promotionKinds.contains(kind) else { return }
        let completed = board.completePromotion(of: move, to: kind)
        pendingPromotion = nil
        promotedInPlace = true
        finishMove(completed)
    }

    /// Plays a move given in engine notation ("e2e4", "e7e8q"). Returns false if it isn't legal.
    /// - Parameter rookWait: when it is castling, how much later the rook sets off (`PlayedMove.rookWait`).
    @discardableResult
    func playEngineMove(_ uci: String, rookWait: TimeInterval = 0) -> Bool {
        guard (uci.count == 4 || uci.count == 5), pendingPromotion == nil, !isGameOver else { return false }
        guard let squares = Notation.squares(of: uci) else { return false }
        let from = squares.from
        let to = squares.to
        guard
            piece(at: from)?.color == sideToMove, board.canMove(pieceAt: from, to: to),
            !isLostCastling(from: from, to: to)
        else { return false }

        var promotion: Piece.Kind = .queen
        if uci.count == 5 {
            guard let letter = uci.last, let kind = Self.promotionKind(letter) else { return false }
            promotion = kind
        }
        guard play(from: from, to: to, promotion: promotion) else { return false }
        // A rook that gives check goes with its king: the check is called as he lands.
        if rookWait > 0, let played = lastPlayed, played.isCastle, !played.givesCheck {
            lastPlayed?.rookWait = rookWait
        }
        return true
    }

    /// Takes back the last move, or cancels a promotion in progress.
    func undo() {
        guard let snapshot = history.popLast() else { return }
        board = snapshot.board
        lastMove = snapshot.lastMove
        ledger = snapshot.ledger
        lostCastling = snapshot.lostCastling
        overrideState = snapshot.overrideState
        lastPlayed = nil
        if pendingPromotion == nil {
            _ = moves.popLast()
            _ = playedUCIs.popLast()
        }
        pendingPromotion = nil
        clearSelection()
        syncPieces()
    }

    /// Starts again from the standard position, or any other (like one set up from a photo).
    func newGame(from position: Position = .standard) {
        history.removeAll()
        board = Board(position: position)
        ledger = PieceLedger(startingFrom: position)
        startCounts = Self.counts(in: position)
        lostCastling = []
        noteLostCastling()
        overrideState = Self.stateAtStart(of: board, lostCastling: lostCastling)
        lastMove = nil
        lastPlayed = nil
        pendingPromotion = nil
        captureEvents = []
        moves = []
        playedUCIs = []
        // A mate's callout stays up for good; it mustn't carry over to a game that starts in check.
        checkCallout = nil
        promotedInPlace = false
        clearSelection()
        syncPieces()
    }

    // MARK: Private

    /// Plays a move. `promotion` is used right away when given; otherwise the
    /// player is asked to choose.
    @discardableResult
    private func play(from: Square, to: Square, promotion: Piece.Kind?) -> Bool {
        let before = Snapshot(
            board: board,
            lastMove: lastMove,
            ledger: ledger,
            lostCastling: lostCastling,
            overrideState: overrideState
        )
        let fenBefore = fen
        guard let move = board.move(pieceAt: from, to: to) else {
            clearSelection()
            return false
        }
        overrideState = nil
        history.append(before)
        promotedInPlace = false
        lastMove = LastMove(from: from, to: to)
        fenBeforePendingMove = fenBefore
        // A piece the person picked up while the other side was thinking stays in hand.
        let heldEarly = humanColors.contains(move.piece.color) ? nil : selected
        clearSelection()

        if case .promotion(let pawnMove) = board.state {
            if let promotion {
                finishMove(board.completePromotion(of: pawnMove, to: promotion))
            } else {
                pendingPromotion = pawnMove
                syncPieces()
            }
        } else {
            finishMove(move)
        }
        // Their move is made: the piece in hand shows where it can go, unless it was just taken.
        if let heldEarly, !isGameOver, isHumanTurn, pendingPromotion == nil,
           self.piece(at: heldEarly)?.color == sideToMove {
            pickUp(heldEarly)
        }
        return true
    }

    private func finishMove(_ move: Move) {
        var isCapture = false
        var isCastle = false
        switch move.result {
        case .capture(let captured):
            isCapture = true
            let id = nextEventID
            nextEventID += 1
            captureEvents.append(CaptureEvent(id: id, piece: captured, from: lastMove?.from))
            if captureEvents.count > 6 { captureEvents.removeFirst(captureEvents.count - 6) }
            // The fall is over in under a second. After that the event only costs
            // drawing time, and would play again if the board were rebuilt. Ids never
            // repeat, so a removal that lands after a new game finds nothing.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1.2))
                self?.captureEvents.removeAll { $0.id == id }
            }
        case .castle:
            isCastle = true
        case .move:
            break
        }

        let wasEnPassant = move.piece.kind == .pawn
            && move.start.file != move.end.file
            && history.last?.board.position.piece(at: move.end) == nil
        noteLostCastling()
        if wasEnPassant {
            // ChessKit 0.17.0 leaves the en passant target square and stale halfmove clock intact
            // after an en passant capture; rebuild from a clean FEN and recompute state.
            var fields = board.position.fen.split(separator: " ").map(String.init)
            if fields.count == 6 {
                fields[3] = "-"
                fields[4] = "0"
                if let cleanPosition = Position(fen: fields.joined(separator: " ")) {
                    board = Board(position: cleanPosition)
                    overrideState = Self.stateAtStart(of: board, lostCastling: lostCastling)
                }
            }
        } else if !lostCastling.isEmpty,
                  board.state == .active || board.state == .check(color: sideToMove) {
            let computed = Self.stateAtStart(of: board, lostCastling: lostCastling)
            switch computed {
            case .checkmate, .draw(reason: .stalemate):
                overrideState = computed
            default:
                break
            }
        }

        lastPlayed = PlayedMove(
            uci: move.lan,
            san: move.san,
            color: move.piece.color,
            fenBefore: fenBeforePendingMove ?? fen,
            isCapture: isCapture,
            isCastle: isCastle,
            givesCheck: move.checkState == .check || move.checkState == .checkmate
        )
        fenBeforePendingMove = nil
        if let before = history.last?.board.position {
            var mate = false
            if case .checkmate = state { mate = true }
            ledger?.record(from: before, to: board.position, endedInMate: mate)
        }
        moves.append(move.san)
        playedUCIs.append(move.lan)
        moveCount += 1
        syncPieces()
    }

    /// Plays a whole game's moves again, in engine notation, as when a game is put back on the
    /// board after the app was closed. `each` hears of every move once it is on the board.
    /// Nothing falls for captures made long ago. False, with the board left wherever the moves
    /// stopped, when one of them can't be played.
    @discardableResult
    func replay(_ ucis: [String], each: ((String) -> Void)? = nil) -> Bool {
        for uci in ucis {
            guard playEngineMove(uci) else { return false }
            each?(uci)
        }
        captureEvents = []
        return true
    }

    /// Lets go of the selected piece, so no piece is lifted and no move is marked.
    func clearSelection() {
        selected = nil
        targets = []
    }

    /// The home square of each castling right's rook, by FEN letter.
    private static let rookHomes: [(letter: Character, square: Square, color: Piece.Color)] = [
        ("K", .h1, .white), ("Q", .a1, .white), ("k", .h8, .black), ("q", .a8, .black),
    ]

    /// Marks the castling rights whose rook is no longer on its home square. ChessKit
    /// only drops a right when the king or that rook moves, not when the rook is taken.
    private func noteLostCastling() {
        for home in Self.rookHomes
        where board.position.piece(at: home.square) != Piece(.rook, color: home.color, square: home.square) {
            lostCastling.insert(home.letter)
        }
    }

    /// Whether a king move is a castling ChessKit still offers although that rook was taken.
    private func isLostCastling(from: Square, to: Square) -> Bool {
        Self.isLostCastling(piece: piece(at: from), from: from, to: to, lostCastling: lostCastling)
    }

    private static func isLostCastling(
        piece: Piece?,
        from: Square,
        to: Square,
        lostCastling: Set<Character>
    ) -> Bool {
        guard piece?.kind == .king else { return false }
        switch (from, to) {
        case (.e1, .g1): return lostCastling.contains("K")
        case (.e1, .c1): return lostCastling.contains("Q")
        case (.e8, .g8): return lostCastling.contains("k")
        case (.e8, .c8): return lostCastling.contains("q")
        default: return false
        }
    }

    /// How many of each piece each side has in `position`.
    private static func counts(in position: Position) -> [Piece.Color: [Piece.Kind: Int]] {
        var counts: [Piece.Color: [Piece.Kind: Int]] = [:]
        for piece in position.pieces {
            counts[piece.color, default: [:]][piece.kind, default: 0] += 1
        }
        return counts
    }

    /// The state of a position handed to the board whole or rebuilt from a sanitized FEN.
    /// ChessKit evaluates the side that just moved rather than `sideToMove`, so check,
    /// mate, stalemate, 50-move draw, and insufficient material are evaluated here in order.
    private static func stateAtStart(of board: Board, lostCastling: Set<Character>) -> Board.State {
        let position = board.position
        let side = position.sideToMove
        let hasMoves = position.pieces.contains { piece in
            piece.color == side && board.legalMoves(forPieceAt: piece.square).contains {
                !isLostCastling(piece: piece, from: piece.square, to: $0, lostCastling: lostCastling)
            }
        }
        let inCheck = PositionDraft(fen: position.fen)?.isInCheck(side) ?? false
        if !hasMoves { return inCheck ? .checkmate(color: side) : .draw(reason: .stalemate) }
        if position.clock.halfmoves >= 100 { return .draw(reason: .fiftyMoves) }
        if position.hasInsufficientMaterial { return .draw(reason: .insufficientMaterial) }
        return inCheck ? .check(color: side) : .active
    }

    /// Matches the board's pieces to the ones already on screen so each
    /// keeps its identity: unmoved pieces by square, moved pieces by kind
    /// and color (one move never moves two pieces of the same kind and color).
    private func syncPieces() {
        var unmatched = pieces
        var result: [PlacedPiece] = []
        var moved: [Piece] = []

        for piece in board.position.pieces {
            if let i = unmatched.firstIndex(where: { $0.piece == piece }) {
                result.append(PlacedPiece(id: unmatched[i].id, piece: piece))
                unmatched.remove(at: i)
            } else {
                moved.append(piece)
            }
        }
        for piece in moved {
            if let i = unmatched.firstIndex(where: { $0.piece.kind == piece.kind && $0.piece.color == piece.color }) {
                result.append(PlacedPiece(id: unmatched[i].id, piece: piece))
                unmatched.remove(at: i)
            } else {
                result.append(PlacedPiece(id: nextPieceID, piece: piece))
                nextPieceID += 1
            }
        }
        pieces = result.sorted { $0.id < $1.id }
    }
}

extension Piece.Color {
    var displayName: String { self == .white ? "White" : "Black" }
}

extension Board.State.DrawReason {
    var displayName: String {
        switch self {
        case .agreement: return "agreement"
        case .fiftyMoves: return "the 50-move rule"
        case .insufficientMaterial: return "insufficient material"
        case .repetition: return "threefold repetition"
        case .stalemate: return "stalemate"
        }
    }
}

extension Piece {
    /// Name of the vector image in Assets.xcassets/Pieces, e.g. "wK" or "bP".
    var assetName: String {
        color.rawValue + (kind == .pawn ? "P" : kind.rawValue)
    }

    /// Spoken name for VoiceOver, e.g. "white knight".
    var spokenName: String {
        "\(color.displayName.lowercased()) \(String(describing: kind))"
    }
}

extension Square {
    /// Square from zero-based file (a = 0) and rank (rank 1 = 0) indexes.
    init(file: Int, rank: Int) {
        self.init(rawValue: rank * 8 + file)!
    }

    var fileIndex: Int { rawValue % 8 }
    var rankIndex: Int { rawValue / 8 }
}
