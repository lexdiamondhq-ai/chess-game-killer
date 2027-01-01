import ChessKit
import SwiftUI
import UIKit

/// Move hints as a spotlight: the rest of the board dims, the piece the coach would move and
/// the square it should go to stay lit, and the move is said in words under the board.
/// Only the best move is ever lit, so there is one thing to look at. The piece to move also
/// lifts a little and wears a thin gold halo round its own shape (`HintHalo`), so the eye finds
/// the piece, not only where it goes, and a thin gold arrow runs from it to its square (`HintArrow`).
/// While a hint shows, the last move's squares step back, so only the hint draws the eye.
enum HintSpotlight {
    /// The warm light on the two lit squares, the same on every look.
    static let gold = Color(red: 1, green: 0.84, blue: 0.47)
    static let uiGold = UIColor(red: 1, green: 0.84, blue: 0.47, alpha: 1)
    /// How dark the unlit squares get.
    static let dim: Double = 0.5
    /// The 3D board's lit stone reads brighter, so it dims a little more.
    static let dim3D: Double = 0.62
    /// One beat of the target's breathing, in seconds.
    static let beat: Double = 0.9
    /// How far the hinted piece rises on the flat board, in squares.
    static let haloLift: CGFloat = 0.07
    /// How far the 3D board's gold halo stands out round the carved piece, in squares.
    static let haloWidth3D: Float = 0.018
    /// How much larger the gold copy behind a flat piece (3D board, seen from above) is drawn.
    static let haloScaleFlat: CGFloat = 1.12
    /// The gold arrow from the hinted piece to its square, 0xRRGGBB: the spotlight's own gold.
    /// The glow alone didn't show where the piece goes (Alex, 2027-01-01: "I can't determine
    /// where the hint is bringing me"), so a thin gold arrow points there, on every board.
    static let arrowHex: UInt32 = 0xFFD678
    /// How solid the flat board's hint arrow is.
    static let arrowOpacity: Double = 0.94
}

/// The hint's gold arrow on the flat board, from just past the hinted piece to its target's ring.
struct HintArrow: View {
    let from: CGPoint
    let to: CGPoint
    let squareSize: CGFloat

    var body: some View {
        CrispArrow(from: from, to: to, squareSize: squareSize, dashed: false, color: HintSpotlight.gold,
                   proportions: .hint, edge: .white, opacity: HintSpotlight.arrowOpacity, rim: ArrowColors.rim)
            .shadow(color: HintSpotlight.gold.opacity(0.55), radius: squareSize * 0.06)
            .accessibilityHidden(true)
    }
}

/// The hinted piece on the flat board: it rises a little and wears a thin gold halo round its
/// shape. Off, it is the piece as drawn.
struct HintHalo: ViewModifier {
    let on: Bool
    let size: CGFloat

    func body(content: Content) -> some View {
        let gold = HintSpotlight.gold
        content
            // Two tight gold shadows make the crisp rim; a wide one is the glow round it.
            .shadow(color: on ? gold : .clear, radius: on ? size * 0.012 : 0)
            .shadow(color: on ? gold : .clear, radius: on ? size * 0.012 : 0)
            .shadow(color: on ? gold.opacity(0.75) : .clear, radius: on ? size * 0.07 : 0)
            .offset(y: on ? -size * HintSpotlight.haloLift : 0)
            .animation(.easeInOut(duration: 0.35), value: on)
    }
}

/// The coach's move in plain words: "Knight takes the queen", "Pawn to e4, check",
/// "Castle kingside".
enum HintWords {
    /// `spoken` when nothing on screen shows the square: "Knight from the B file to d7", "Queen takes the rook on a8".
    static func phrase(san: String, mover: Piece.Kind?, taken: Piece.Kind?, spoken: Bool = false) -> String {
        var ending = ""
        if san.hasSuffix("#") {
            ending = ", checkmate"
        } else if san.hasSuffix("+") {
            ending = ", check"
        }
        if san.hasPrefix("O-O-O") { return "Castle queenside" + ending }
        if san.hasPrefix("O-O") { return "Castle kingside" + ending }

        let name = (mover.map(Self.name) ?? "piece").capitalized + (spoken ? Self.origin(in: san) : "")
        let square = Self.destination(in: san)
        var words: String
        if san.contains("x") {
            // En passant takes a pawn that isn't on the square the pawn lands on.
            words = "\(name) takes the \(taken.map(Self.name) ?? "pawn")"
            if spoken, let square { words += taken == nil ? " in passing, to \(square)" : " on \(square)" }
        } else {
            words = square.map { "\(name) to \($0)" } ?? name
        }
        if let promotion = Self.promotion(in: san) {
            words += ", becomes a \(Self.name(promotion))"
        }
        return words + ending
    }

    static func phrase(for hint: MoveHint, in game: GameModel) -> String {
        phrase(san: hint.san, mover: game.piece(at: hint.from)?.kind, taken: game.piece(at: hint.to)?.kind)
    }

    /// A move just played, for someone who can't see the board.
    static func phrase(for played: PlayedMove) -> String {
        phrase(san: played.san, mover: played.mover, taken: played.taken, spoken: true)
    }

    static func name(_ kind: Piece.Kind) -> String {
        switch kind {
        case .pawn: return "pawn"
        case .knight: return "knight"
        case .bishop: return "bishop"
        case .rook: return "rook"
        case .queen: return "queen"
        case .king: return "king"
        }
    }

    /// Where the piece comes from, when its notation has to say: " from the B file" in "Nbd7",
    /// " from rank 1" in "R1a3", " from h4" in "Qh4e1", " from the E file" in "exd5". On the board
    /// you see which one moved; by ear you don't.
    private static func origin(in san: String) -> String {
        let move = Array(san.prefix { $0 != "=" && $0 != "+" && $0 != "#" })
        let from = move.dropLast(2).filter { $0 != "x" && !$0.isUppercase }
        guard from.count == 1, let one = from.first else { return from.isEmpty ? "" : " from \(String(from))" }
        return one.isNumber ? " from rank \(one)" : " from the \(one.uppercased()) file"
    }

    /// The landing square in standard notation, like "e4" in "Nxe4+".
    private static func destination(in san: String) -> String? {
        let letters = Array(san)
        for index in stride(from: letters.count - 2, through: 0, by: -1) {
            let file = letters[index], rank = letters[index + 1]
            if ("a"..."h").contains(file), ("1"..."8").contains(rank) {
                return String([file, rank])
            }
        }
        return nil
    }

    private static func promotion(in san: String) -> Piece.Kind? {
        guard let equals = san.firstIndex(of: "=") else { return nil }
        let letter = san[san.index(after: equals)...].first
        switch letter {
        case "Q": return .queen
        case "R": return .rook
        case "B": return .bishop
        case "N": return .knight
        default: return nil
        }
    }
}

/// A lit square's light. The piece's square glows softly; the square it should go to has a
/// bright ring that breathes.
struct SpotlightMark: View {
    let size: CGFloat
    let isTarget: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false

    var body: some View {
        let gold = HintSpotlight.gold
        ZStack {
            RadialGradient(colors: [gold.opacity(isTarget ? 0.42 : 0.34), gold.opacity(0)],
                           center: .center, startRadius: 0, endRadius: size * 0.62)
            if isTarget {
                let line = size * 0.055
                RoundedRectangle(cornerRadius: size * 0.1, style: .continuous)
                    .strokeBorder(gold, lineWidth: line)
                    .padding(size * 0.04)
                    .shadow(color: gold.opacity(0.9), radius: size * 0.08)
                    .opacity(breathing ? 0.55 : 1)
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard isTarget, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: HintSpotlight.beat).repeatForever(autoreverses: true)) {
                breathing = true
            }
        }
    }
}
