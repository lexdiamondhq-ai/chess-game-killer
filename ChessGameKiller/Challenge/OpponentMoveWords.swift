import ChessKit
import Foundation

/// What VoiceOver hears when the other player moves in a friend, online or daily game:
/// "Maria played knight to f3", "Maria played queen takes the rook on a8, check", "Maria castled
/// kingside". The move's words are the coach's (`HintWords`), as against a rival.
enum OpponentMoveWords {
    /// The move alone, after the player's name.
    static func move(by name: String, san: String, mover: Piece.Kind?, taken: Piece.Kind?) -> String {
        let phrase = HintWords.phrase(san: san, mover: mover, taken: taken, spoken: true)
        let castle = "Castle "
        if phrase.hasPrefix(castle) {
            return "\(name) castled \(phrase.dropFirst(castle.count))"
        }
        return "\(name) played \(phrase.prefix(1).lowercased())\(phrase.dropFirst())"
    }

    /// The whole announcement: the move, the way the game ended, or both in one breath (two
    /// announcements at once would cut each other off). Nil when there is nothing new to say.
    static func announcement(move: String?, result: String?) -> String? {
        let parts = [move, result].compactMap { $0 }.filter { !$0.isEmpty }
        guard !parts.isEmpty else { return nil }
        return parts.map { part in
            part.hasSuffix(".") || part.hasSuffix("!") || part.hasSuffix("?") ? part : part + "."
        }
        .joined(separator: " ")
    }
}
