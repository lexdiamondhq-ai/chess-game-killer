import ChessKit
import Foundation

/// How a finished game is shown on its board, whatever ended it (mate, the clock, a resignation,
/// a draw): the losing king goes over and stays down, or, with nobody the winner, both kings
/// keep their feet in a soft light. Every board acts it out, so no game just stops.
enum BoardEnding: Equatable {
    /// One side lost: its king falls.
    case fallen(loser: Piece.Color)
    /// Nobody won.
    case drawn

    /// The side whose king goes over. Nil for a draw.
    var loser: Piece.Color? {
        if case .fallen(let loser) = self { return loser }
        return nil
    }

    /// The kings the ending is about, among the pieces on the board: the one that falls, or
    /// both in a draw.
    func kings(among pieces: [PlacedPiece]) -> [PlacedPiece] {
        pieces.filter { placed in
            guard placed.piece.kind == .king else { return false }
            guard let loser else { return true }
            return placed.piece.color == loser
        }
    }

    /// How far the lights go down, 0 to 1: all the way for a king that has fallen, halfway for
    /// a draw.
    var hush: Double {
        switch self {
        case .fallen: return 1
        case .drawn: return 0.5
        }
    }
}
