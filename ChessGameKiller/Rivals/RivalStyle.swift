import ChessKit
import Foundation

/// The part of a game a position is in, read off what is left on the board. A rival may play
/// one part better than another.
enum GameStage: String, CaseIterable, Sendable {
    case opening, middle, end

    /// Both sides' pieces without pawns and kings, in pawns (a queen 9, a rook 5, a bishop or
    /// a knight 3): at or under this the game is an endgame.
    static let endgameMaterial = 26
    /// The last move number that still counts as the opening.
    static let openingMoves = 12

    static func of(_ position: Position, moveNumber: Int) -> GameStage {
        let heavy: Int = position.pieces.reduce(0) { total, piece in
            piece.kind == .pawn ? total : total + MoveTraits.value(piece.kind)
        }
        if heavy <= endgameMaterial { return .end }
        return moveNumber <= openingMoves ? .opening : .middle
    }

    /// The stage of the position `fen` describes. Nil when it can't be read.
    static func of(fen: String) -> GameStage? {
        guard let position = Position(fen: fen) else { return nil }
        return of(position, moveNumber: MoveTraits.moveNumber(of: fen))
    }
}

/// A kind of move a rival's style can like or shun.
enum MoveTrait: String, CaseIterable, Sendable {
    case capture, check, castle
    /// The piece that moves.
    case pawn, knight, queen, king
    /// A piece (not a pawn, not the king) steps back without taking anything.
    case retreat
    /// A piece ends nearer the other king than it started.
    case approach
    /// A piece or pawn lands within two squares of the other king.
    case nearKing
    /// A pawn thrown at the other king: on his side of the board, on its fourth rank or beyond.
    case storm
    /// A pawn moved from in front of its own castled king.
    case loosensKing
    /// A pawn to one of the middle squares.
    case centerPawn
    /// A knight or bishop off the back rank, early.
    case develops
    /// The queen out in the first ten moves.
    case queenEarly
    /// The search expects the piece to be taken where it lands, for less than it is worth.
    case sacrifice
    /// It takes a piece and expects to be taken back, like for like.
    case trade
    /// It takes something and keeps what it took, or takes more than it gives.
    case winsMaterial
}

/// What a move is like, read off the position, the move, and the reply the search expects.
///
/// `scripts/rival-bench/rivalsim.py` reads the same things the same way, and plays thousands of
/// games with them, a rival with a style against the same rival without one, to see that the
/// style shows on the board and leaves the rival his strength. Change the two together
/// (`rank` is only for his page's words, and the bench has no use for it).
struct MoveTraits: Equatable, Sendable {
    var kinds: Set<MoveTrait> = []
    /// Ranks gained toward the other side. Negative for a step back.
    var advance = 0
    /// The rank it lands on, as its own side counts it: 0 is its back rank.
    var rank = 0
    /// The piece that moved, and what it took.
    var piece: Piece.Kind = .pawn
    var taken: Piece.Kind?

    func has(_ kind: MoveTrait) -> Bool { kinds.contains(kind) }

    static func value(_ kind: Piece.Kind) -> Int {
        switch kind {
        case .pawn: return 1
        case .knight, .bishop: return 3
        case .rook: return 5
        case .queen: return 9
        case .king: return 0
        }
    }

    /// The move number a position's notation carries (its last field); 1 when it has none.
    static func moveNumber(of fen: String) -> Int {
        fen.split(separator: " ").last.flatMap { Int($0) } ?? 1
    }

    /// The traits of `uci` played from `fen`, with `reply` the answer the search expects (the
    /// second move of its line), if it gave one. Nil when the move isn't legal there.
    static func of(move uci: String, reply: String?, fen: String) -> MoveTraits? {
        guard let position = Position(fen: fen), let squares = Notation.squares(of: uci),
              let piece = position.piece(at: squares.from), piece.color == position.sideToMove else { return nil }
        let me: Piece.Color = position.sideToMove
        guard let theirKing = position.pieces.first(where: { $0.kind == .king && $0.color != me })?.square,
              let myKing = position.pieces.first(where: { $0.kind == .king && $0.color == me })?.square else { return nil }
        var board = Board(position: position)
        guard var move = board.move(pieceAt: squares.from, to: squares.to) else { return nil }
        if case .promotion(let pawnMove) = board.state {
            move = board.completePromotion(of: pawnMove, to: Notation.promotionKind(uci))
        }

        var traits = MoveTraits()
        traits.piece = piece.kind
        var capture = false
        var takenValue = 0
        if case .capture(let captured) = move.result {
            capture = true
            takenValue = value(captured.kind)
            traits.taken = captured.kind
            traits.kinds.insert(.capture)
        }
        let given: Int = value(piece.kind)
        if move.checkState == .check || move.checkState == .checkmate { traits.kinds.insert(.check) }
        if case .castle = move.result { traits.kinds.insert(.castle) }
        switch piece.kind {
        case .pawn: traits.kinds.insert(.pawn)
        case .knight: traits.kinds.insert(.knight)
        case .queen: traits.kinds.insert(.queen)
        case .king: traits.kinds.insert(.king)
        case .bishop, .rook: break
        }

        let from: Square = squares.from
        let to: Square = squares.to
        let isPiece: Bool = piece.kind != .pawn && piece.kind != .king
        traits.rank = rank(to, for: me)
        traits.advance = traits.rank - rank(from, for: me)
        if isPiece, traits.advance < 0, !capture { traits.kinds.insert(.retreat) }
        let before: Int = distance(from, theirKing)
        let after: Int = distance(to, theirKing)
        if isPiece, after < before { traits.kinds.insert(.approach) }
        if piece.kind != .king, after <= 2 { traits.kinds.insert(.nearKing) }
        if piece.kind == .pawn {
            if abs(to.fileIndex - theirKing.fileIndex) <= 2, rank(to, for: me) >= 3,
               rank(theirKing, for: me.opposite) <= 1 {
                traits.kinds.insert(.storm)
            }
            let kingIsCastled: Bool = rank(myKing, for: me) == 0 && myKing.fileIndex != 3 && myKing.fileIndex != 4
            if kingIsCastled, abs(from.fileIndex - myKing.fileIndex) <= 1, rank(from, for: me) == 1 {
                traits.kinds.insert(.loosensKing)
            }
            if (2...5).contains(to.fileIndex), (3...4).contains(rank(to, for: me)) {
                traits.kinds.insert(.centerPawn)
            }
        }
        let number: Int = Self.moveNumber(of: fen)
        if piece.kind == .knight || piece.kind == .bishop, rank(from, for: me) == 0, number <= 14 {
            traits.kinds.insert(.develops)
        }
        if piece.kind == .queen, number <= 10 { traits.kinds.insert(.queenEarly) }

        // The search expects the piece to be taken where it lands.
        let retaken: Bool = reply.flatMap { Notation.squares(of: $0) }.map { $0.to == to } ?? false
        if retaken, given - takenValue >= 2 { traits.kinds.insert(.sacrifice) }
        if capture, retaken, given == takenValue { traits.kinds.insert(.trade) }
        if capture, !retaken || takenValue > given { traits.kinds.insert(.winsMaterial) }
        return traits
    }

    /// A square's rank as its own side counts it: 0 is the side's back rank.
    private static func rank(_ square: Square, for color: Piece.Color) -> Int {
        color == .white ? square.rankIndex : 7 - square.rankIndex
    }

    /// King's moves between two squares.
    private static func distance(_ a: Square, _ b: Square) -> Int {
        max(abs(a.fileIndex - b.fileIndex), abs(a.rankIndex - b.rankIndex))
    }
}

/// How a rival likes to play. His strength is his search (see `MatchController.Level`): its
/// skill, and how far ahead it looks. The search weighs a handful of moves and settles on one;
/// the style looks at the ones that score close to that choice and plays the one the rival
/// likes best. So the Berserker gives check where the Lionheart castles, and neither plays
/// better or worse chess for it: the moves he chooses among are ones he might have played
/// anyway.
struct RivalStyle: Equatable, Sendable {
    /// How much he likes each kind of move. Below zero he shuns it.
    var likes: [MoveTrait: Double] = [:]
    /// How much he likes each rank gained toward the other side.
    var likesAdvance: Double = 0
    /// How far below and above the search's own choice (in centipawns) a move may score and
    /// still be played. He never walks into a lost game, or out of a won one, for style.
    var down = 0
    var up = 0
    /// More room below for the kinds of move he lives for.
    var leeway: [MoveTrait: Int] = [:]
    /// How much more he must like a move than the search's choice to play it instead.
    var edge: Double = 0
    /// His skill and how far he looks ahead where a stage of the game changes them.
    var skill: [GameStage: Int] = [:]
    var depth: [GameStage: Int] = [:]

    /// How many moves the search is asked to weigh. With its skill under 20 Stockfish weighs
    /// four anyway, so asking to see them changes nothing about the move it settles on.
    static let lines = 4

    func liking(of traits: MoveTraits) -> Double {
        var total: Double = likesAdvance * Double(traits.advance)
        for kind in traits.kinds {
            total += likes[kind] ?? 0
        }
        return total
    }

    /// A line's score as one number: centipawns, with mates far out and a sooner mate further.
    static func score(_ evaluation: Evaluation) -> Int {
        switch evaluation {
        case .centipawns(let cp): return cp
        case .mate(let n): return (100_000 - abs(n) * 100) * (n > 0 ? 1 : -1)
        }
    }

    /// The move he plays from `fen`: `pick` is the search's own choice and `lines` what it
    /// weighed, best first. Of the moves near the choice, the one he likes best, when he likes
    /// it clearly more; the search's order breaks a tie.
    func choose(pick: String, lines: [EngineLine], fen: String) -> String {
        guard !likes.isEmpty || likesAdvance != 0 else { return pick }
        guard let own = lines.first(where: { $0.firstMove == pick }),
              let ownTraits = MoveTraits.of(move: pick, reply: own.moves.dropFirst().first, fen: fen) else { return pick }
        let ownScore: Int = Self.score(own.evaluation)
        var top: (move: String, liking: Double)?
        for line in lines {
            guard let move = line.firstMove, move != pick,
                  let traits = MoveTraits.of(move: move, reply: line.moves.dropFirst().first, fen: fen) else { continue }
            let score: Int = Self.score(line.evaluation)
            let room: Int = down + (leeway.filter { traits.has($0.key) }.map(\.value).max() ?? 0)
            if score < ownScore - room || score > ownScore + up { continue }
            let liked: Double = liking(of: traits)
            if let best = top, liked <= best.liking { continue }
            top = (move, liked)
        }
        if let top, top.liking > liking(of: ownTraits) + edge { return top.move }
        return pick
    }
}
