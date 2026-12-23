import Foundation

/// The rivals' openings from the statistics that ship with the app (`OpeningStats`): Lichess games
/// by rating, and the masters' for the Ashen King. No network, so no wait and no key: Lichess's
/// explorer no longer answers for its players' games without one.
final class BundledCrowdBook: CrowdBookSource {
    static let shared = BundledCrowdBook(masters: LichessCrowdBook.shared)

    private let stats: OpeningStats?
    /// Goes on with the masters' games where the shipped ones end. Those Lichess still answers for.
    private let masters: CrowdBookSource?

    /// `stats` for tests; nil reads the app's own the first time it is asked.
    init(stats: OpeningStats? = nil, masters: CrowdBookSource? = nil) {
        self.stats = stats
        self.masters = masters
    }

    func position(fen: String, source: CrowdSource) async -> CrowdPosition? {
        let shipped = shippedPosition(fen: fen, source: source)
        guard source == .masters, let masters,
              (shipped?.games ?? 0) < CrowdBook.minimumGames(for: source) else { return shipped }
        return await masters.position(fen: fen, source: source) ?? shipped
    }

    private func shippedPosition(fen: String, source: CrowdSource) -> CrowdPosition? {
        let book: OpeningStats.Book
        switch source {
        case .masters:
            book = .masters
        case .lichess(let ratings):
            let rating = ratings.first ?? 0
            book = .band(OpeningStats.Band.allCases.last { rating >= $0.floor } ?? .under1200)
        }
        guard let entry = (stats ?? .shared).entry(fen: fen, book: book) else { return nil }
        let moves = entry.moves.compactMap { move in
            Notation.san(of: move.uci, fen: fen).map {
                CrowdPosition.Move(uci: move.uci, san: $0, games: move.games)
            }
        }
        return moves.isEmpty ? nil : CrowdPosition(moves: moves)
    }
}
