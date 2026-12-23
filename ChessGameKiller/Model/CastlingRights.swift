import Foundation

/// The castling rights a position can really have. ChessKit goes on writing a right whose rook
/// was taken on its own corner, and Stockfish then looks for that rook along the board: with none
/// there it runs off the edge and takes the app down. So a position is cleaned here before it is
/// kept or handed to the engine. (A game being played drops these rights itself: `GameModel`.)
enum CastlingRights {
    /// `fen` without the rights whose king or rook is no longer at home. Text that isn't a
    /// position comes back as it was.
    static func cleaned(_ fen: String) -> String {
        var fields = fen.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard fields.count >= 3, fields[2] != "-" else { return fen }
        let ranks = fields[0].split(separator: "/", omittingEmptySubsequences: false).map(squares)
        guard ranks.count == 8, ranks.allSatisfy({ $0.count == 8 }) else { return fen }
        // A position is written from the 8th rank down.
        let black = ranks[0], white = ranks[7]
        let kept = fields[2].filter { right in
            switch right {
            case "K": return white[4] == "K" && white[7] == "R"
            case "Q": return white[4] == "K" && white[0] == "R"
            case "k": return black[4] == "k" && black[7] == "r"
            case "q": return black[4] == "k" && black[0] == "r"
            default: return false
            }
        }
        guard kept != fields[2] else { return fen }
        fields[2] = kept.isEmpty ? "-" : kept
        return fields.joined(separator: " ")
    }

    /// One rank as its eight squares, the a-file first; "." stands for an empty one.
    private static func squares(_ rank: Substring) -> [Character] {
        rank.flatMap { letter -> [Character] in
            guard let empty = letter.wholeNumberValue else { return [letter] }
            return Array(repeating: ".", count: empty)
        }
    }
}
