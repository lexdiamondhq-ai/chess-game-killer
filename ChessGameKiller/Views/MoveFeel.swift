import ChessKit
import SwiftUI

/// How a move feels in the hand, as its piece lands. Most moves are one tap: soft for a quiet
/// move, firmer for a capture, a heavy thud on the 3D board as a rook or queen falls, a sharp
/// knock for a check against the player. The big moves have a feel of their own: castling is
/// two taps, king then rook, in step with its two tocks; a promotion is a soft tap and then a
/// firm one as the new piece stands; and checkmate, given or taken, lands with the heaviest tap
/// there is, before the board acts the ending out (`EndFeel`).
enum MoveFeel: Equatable {
    case quiet, capture, bigCapture, check, castle, promotion, mate

    /// The move just played in `game`. The bigger news wins: mate over everything, then a check
    /// against the player (as its sound wins), then a promotion over the capture it may make.
    init(of game: GameModel) {
        let move = game.lastPlayed
        if game.isCheckmate {
            self = .mate
        } else if game.personInCheck != nil {
            self = .check
        } else if move?.isPromotion == true {
            self = .promotion
        } else if move?.isCapture == true {
            let taken = game.captureEvents.last?.piece.kind
            self = taken == .queen || taken == .rook ? .bigCapture : .capture
        } else if move?.isCastle == true {
            self = .castle
        } else {
            self = .quiet
        }
    }

    /// Castling's second tap, the rook, comes this long after the king's: the gap between the
    /// two tocks of castle.mp3, so the hand and the ear get the same two knocks.
    static let castleGap: TimeInterval = 0.13
    /// A promotion's firm tap comes this long after its soft one: the time the new piece takes
    /// to stand on the 3D board (`SculptedBoardScene.riseTime`).
    static let riseGap: TimeInterval = 0.15

    /// The move's taps on a board where its piece lands `landing` seconds after it is played.
    /// `heavy` on the 3D board, where a big capture shakes the board; flat, it is like any
    /// capture. `risen` when the move lands as its new piece stands rather than as its pawn
    /// arrives (the 3D board, promoting from the picker): the soft tap then comes as the piece
    /// starts to rise, so the firm one still lands with it and with its sound.
    func taps(landing: TimeInterval = 0, heavy: Bool, risen: Bool = false) -> [MoveTap] {
        switch self {
        case .quiet:
            return [MoveTap(at: landing, feedback: .impact(weight: .light))]
        case .capture:
            return [MoveTap(at: landing, feedback: .impact(weight: .medium))]
        case .bigCapture:
            return [MoveTap(at: landing, feedback: heavy ? .impact(weight: .heavy) : .impact(weight: .medium))]
        case .check:
            return [MoveTap(at: landing, feedback: .impact(flexibility: .rigid, intensity: 0.8))]
        case .mate:
            return [MoveTap(at: landing, feedback: .impact(weight: .heavy))]
        case .castle:
            // The king, then the rook a touch softer, as its tock is.
            return [
                MoveTap(at: landing, feedback: .impact(weight: .light)),
                MoveTap(at: landing + Self.castleGap, feedback: .impact(weight: .light, intensity: 0.8)),
            ]
        case .promotion:
            let start = risen ? max(0, landing - Self.riseGap) : landing
            return [
                MoveTap(at: start, feedback: .impact(flexibility: .soft, intensity: 0.7)),
                MoveTap(at: start + Self.riseGap, feedback: .impact(flexibility: .rigid, intensity: 1)),
            ]
        }
    }
}

/// One tap of a move: what is felt, and how long after the move is played.
struct MoveTap: Equatable {
    let at: TimeInterval
    let feedback: SensoryFeedback
}

/// Every move on a board, felt in the hand as its piece lands there (`MoveFeel`): the game's
/// boards and the lessons' and rooms', flat and 3D alike.
struct MoveTaps: ViewModifier {
    let game: GameModel
    /// The 3D board: a big capture shakes it, and a piece promoted from the picker rises in place.
    var threeD = false
    /// Seconds from a move being played until its piece has landed on this board.
    var landing: (PlayedMove, GameModel) -> TimeInterval = { _, _ in 0 }

    @AppStorage("haptics") private var hapticsOn = true
    /// The tap to feel now. Each is its own, so the same tap twice is felt twice.
    @State private var pulse: Pulse?
    /// How many moves this board has seen, and the latest of them to be felt.
    @State private var moves = 0
    @State private var latest = 0

    private struct Pulse: Equatable {
        let number: Int
        let feedback: SensoryFeedback
    }

    func body(content: Content) -> some View {
        content
            .sensoryFeedback(trigger: pulse) { _, new in
                guard hapticsOn, let new else { return nil }
                return new.feedback
            }
            .onChange(of: game.moveCount) { _, _ in
                guard let move = game.lastPlayed else { return }
                let taps = MoveFeel(of: game).taps(
                    landing: landing(move, game), heavy: threeD, risen: threeD && game.promotedInPlace
                )
                moves += 1
                let number = moves
                // What is due now is felt now, under the finger; the rest as it lands.
                let due = taps.prefix(while: { $0.at <= 0 })
                for tap in due { feel(tap.feedback, of: number) }
                let later = taps.dropFirst(due.count)
                guard !later.isEmpty else { return }
                // Kept to the clock from the moment of the move, like its sound, so two taps
                // stay in step with two tocks.
                let clock = ContinuousClock()
                let played = clock.now
                Task { @MainActor in
                    for tap in later {
                        try? await Task.sleep(until: played.advanced(by: .seconds(tap.at)), tolerance: Duration.milliseconds(4), clock: clock)
                        feel(tap.feedback, of: number)
                    }
                }
            }
    }

    private func feel(_ feedback: SensoryFeedback, of number: Int) {
        // A later move that has already been felt is the news now: this one stays quiet.
        guard number >= latest else { return }
        latest = number
        pulse = Pulse(number: (pulse?.number ?? 0) + 1, feedback: feedback)
    }
}
