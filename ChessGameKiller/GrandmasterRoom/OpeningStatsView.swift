import ChessKit
import SwiftUI

/// "How people play here": the moves masters, or players at your level, choose in the
/// position on the board, how often, and how each one scored. Counted from the Lichess
/// databases and shipped with the app (see OpeningStats).
struct OpeningStatsPanel: View {
    /// The position on the board.
    let fen: String
    /// The line's next move here, marked in the list. Nil when the line is over.
    let lineMove: String?
    let theme: BoardTheme
    var stats: OpeningStats = .shared
    @Environment(PuzzleStore.self) private var puzzles: PuzzleStore?
    /// "m" for masters, "level" for players at the chosen band.
    @AppStorage("openingStats.book") private var bookCode = "m"
    /// The chosen band, or -1 to follow the player's puzzle rating.
    @AppStorage("openingStats.band") private var bandCode = -1

    private var band: OpeningStats.Band {
        if let chosen = OpeningStats.Band(rawValue: bandCode) { return chosen }
        return OpeningStats.Band.forPuzzleRating(puzzles?.progress.rating ?? 1300)
    }

    /// "Your level" is Premium's; free players see the masters.
    private var levelOpen: Bool { Premium.shared.opens(.masterGames) }
    @State private var offer: PremiumFeature?

    private var book: OpeningStats.Book { bookCode == "m" || !levelOpen ? .masters : .band(band) }

    private var mover: Piece.Color { TrainingChess.sideToMove(fen) ?? .white }

    /// The line's move, when it fits this position (not for a moment after a wrong move).
    private var marked: String? {
        guard let lineMove, Notation.san(of: lineMove, fen: fen) != nil else { return nil }
        return lineMove
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if let entry = stats.entry(fen: fen, book: book) {
                VStack(spacing: 6) {
                    OpeningStatsColumns()
                    ForEach(entry.moves.prefix(4), id: \.uci) { move in
                        OpeningStatsRow(move: move, total: entry.total, fen: fen, mover: mover,
                                        isLine: move.uci == marked, theme: theme)
                    }
                }
                Text(footnote(entry))
                    .font(.app(.caption2))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(stats.isEmpty ? "Game statistics come with the next content update."
                     : "Too few \(book == .masters ? "master games" : "games at this level") reached this position to count.")
                    .font(.app(.footnote))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .trainingCard(theme)
        .onChange(of: bookCode) { _, code in
            if code != "m", !levelOpen {
                bookCode = "m"
                offer = .masterGames
            }
        }
        .premiumOffer($offer)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("HOW PEOPLE PLAY HERE")
                    .eyebrow()
                    .foregroundStyle(theme.trainingAccent)
                Spacer(minLength: 4)
                if bookCode != "m", levelOpen {
                    bandMenu
                }
            }
            GildedSegments(title: "Whose games", selection: $bookCode,
                           options: [(value: "m", label: "Masters"), (value: "level", label: "Your level")],
                           theme: theme)
        }
    }

    private var bandMenu: some View {
        Menu {
            ForEach(OpeningStats.Band.allCases) { option in
                Button("Players \(option.range)") { bandCode = option.rawValue }
            }
        } label: {
            HStack(spacing: 3) {
                Text("Players \(band.range)")
                Image(systemName: "chevron.down").font(.app(.caption2, weight: .bold))
            }
            .font(.app(.caption, weight: .semibold))
            .frame(minHeight: 44)
        }
        .accessibilityLabel("Rating band: players \(band.range)")
    }

    private func footnote(_ entry: OpeningStats.Entry) -> String {
        let games = entry.total.formatted()
        let whose = book == .masters ? "\(games) games between players rated 2400+" : "\(games) Lichess games, players \(band.range)"
        guard let lineMove = marked else { return whose + "." }
        let share = entry.share(of: lineMove)
        let san = Notation.san(of: lineMove, fen: fen) ?? lineMove
        if share == 0 {
            return whose + ". This line's move, \(san), is rare here."
        }
        let top = entry.moves.first?.uci == lineMove
        return whose + (top ? ". \(san) is the most played move." : ". \(san) is played \(Int((share * 100).rounded()))% of the time.")
    }
}

/// What each column counts, in small words over the first move.
private struct OpeningStatsColumns: View {
    static let moveWidth: CGFloat = 70
    static let shareWidth: CGFloat = 40
    static let scoreWidth: CGFloat = 32

    var body: some View {
        HStack(spacing: 10) {
            Text("Move").frame(width: Self.moveWidth, alignment: .leading)
            Text("Played").frame(width: Self.shareWidth, alignment: .trailing)
            // The bar's three parts, left to right.
            HStack(spacing: 4) {
                Text("White")
                Spacer(minLength: 0)
                Text("Draw")
                Spacer(minLength: 0)
                Text("Black")
            }
            Text("Score").frame(width: Self.scoreWidth, alignment: .trailing)
        }
        .font(.app(.caption2, weight: .medium))
        .foregroundStyle(Color.quietInk)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        // Each move reads its own numbers out in words.
        .accessibilityHidden(true)
    }
}

/// One move: its notation, how often it's played, and a white–draw–black result bar.
private struct OpeningStatsRow: View {
    let move: OpeningStats.Move
    let total: Int
    let fen: String
    let mover: Piece.Color
    let isLine: Bool
    let theme: BoardTheme

    var body: some View {
        let san: String = Notation.san(of: move.uci, fen: fen) ?? move.uci
        let share: Int = total == 0 ? 0 : Int((Double(move.games) / Double(total) * 100).rounded())
        let score: Int = Int((move.score(for: mover) * 100).rounded())
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Text(san)
                    .font(.app(.subheadline, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if isLine {
                    Circle()
                        .fill(theme.trainingAccent)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: OpeningStatsColumns.moveWidth, alignment: .leading)
            Text("\(share)%")
                .font(.app(.caption, weight: .semibold).monospacedDigit())
                .frame(width: OpeningStatsColumns.shareWidth, alignment: .trailing)
            ResultBar(white: move.whiteShare, draw: move.drawShare, dark: theme.screenIsDark)
                .frame(height: 8)
            Text("\(score)%")
                .font(.app(.caption2).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: OpeningStatsColumns.scoreWidth, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(san)\(isLine ? ", this line's move" : ""): played \(share) percent, scores \(score) percent for \(mover.displayName)")
    }
}

/// White wins, draws and black wins, left to right.
private struct ResultBar: View {
    let white: Double
    let draw: Double
    /// The page is dark. On cream the white part needs an ivory fill and a warm rim to be seen.
    let dark: Bool

    var body: some View {
        GeometryReader { geo in
            let width: CGFloat = geo.size.width
            let whiteWidth: CGFloat = width * CGFloat(white)
            let drawWidth: CGFloat = width * CGFloat(draw)
            let whiteFill: Color = dark ? Color(white: 0.92) : Color(hex: 0xFFFCF4)
            let rim: Color = dark ? Color.white.opacity(0.18) : Polish.track(dark: false, strong: true)
            let rimWidth: CGFloat = dark ? 0.5 : 0.75
            HStack(spacing: 0) {
                Rectangle().fill(whiteFill).frame(width: whiteWidth)
                Rectangle().fill(Color(white: 0.55)).frame(width: drawWidth)
                Rectangle().fill(Color(white: 0.16))
            }
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(rim, lineWidth: rimWidth))
        }
    }
}

/// Master games that went down this line, to play through in Guess the Move.
struct OpeningModelGames: View {
    let games: [ClassicGame]
    let theme: BoardTheme
    let onPick: (ClassicGame) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TrainSectionTitle(text: "Masters who played this line")
            GuessGameRows(games: games, theme: theme, onPick: onPick)
        }
    }
}
