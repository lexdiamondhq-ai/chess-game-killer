import ChessKit
import Foundation

/// Who a rival is at the board: how he likes to play (his style, which his search follows), and
/// the same in the words and dials of his page (Alex picked "Rivals with souls", 2026-11-28).
///
/// The dials and the three habits say what the style does, never more: a dial that reads "Wild"
/// is a rival whose style likes checks and pawn storms, and "Endgames: Weak" is a search that
/// looks less far once the heavy pieces are gone. `scripts/rival-bench` plays each style against
/// the same rival without one, to see that it shows on the board and leaves him his strength.
struct RivalCharacter: Equatable {
    /// One needle on his page: "Aggression", "Wild", most of the way along.
    struct Dial: Equatable, Identifiable {
        let name: String
        /// One word for where the needle sits.
        let word: String
        /// 0 to 1.
        let amount: Double

        var id: String { name }
    }

    /// Aggression, Risk, Patience, Endgames, in that order on every page.
    let dials: [Dial]
    /// Three things he does on the board, in plain words.
    let habits: [String]
    /// How he chooses among the moves his search weighs. Nil for the Ashen King: he plays the
    /// best move he finds, every time.
    let style: RivalStyle?

    private static func dials(_ aggression: (String, Double), _ risk: (String, Double),
                              _ patience: (String, Double), _ endgames: (String, Double)) -> [Dial] {
        [Dial(name: "Aggression", word: aggression.0, amount: aggression.1),
         Dial(name: "Risk", word: risk.0, amount: risk.1),
         Dial(name: "Patience", word: patience.0, amount: patience.1),
         Dial(name: "Endgames", word: endgames.0, amount: endgames.1)]
    }

    static func of(_ level: MatchController.Level) -> RivalCharacter {
        switch level {
        case .novice:
            // Shy, the youngest of the herd (Alex picked the fawn hood, then the name the Apprentice, 2026-12-06). He runs from a
            // fight: he pulls his pieces back home and stays clear of your king, and he never
            // castles. His search looks a single move ahead, and he will play a move that scores
            // well below its pick when it takes him away from trouble, so a piece is often left
            // where it can be taken for free.
            return RivalCharacter(
                dials: dials(("Shy", 0.1), ("Careless", 0.82), ("Short", 0.14), ("Lost", 0.06)),
                habits: ["Pulls his pieces back home",
                         "Runs from a fight",
                         "Never thinks to hide his king"],
                style: RivalStyle(likes: [.retreat: 2.5, .approach: -1, .nearKing: -1, .check: -1, .castle: -2],
                                  down: 250, up: 25, edge: 0.3,
                                  skill: [.opening: 0, .middle: 0, .end: 0]))
        case .beginner:
            // Still learning the hunt: he takes, he checks, his queen is out before his knights,
            // and nobody told him about castling. An endgame is beyond him.
            return RivalCharacter(
                dials: dials(("Eager", 0.62), ("Careless", 0.7), ("Short", 0.22), ("Lost", 0.12)),
                habits: ["Takes anything he can reach",
                         "Brings his queen out too early",
                         "Forgets to hide his king"],
                // Gentler since 2026-12-06 (Alex: "even the cub is a little bit hard"): a
                // shallower search (`Level.depth`), less skill, and more room to grab a piece
                // that turns out to be bait.
                style: RivalStyle(likes: [.capture: 2.5, .check: 2.5, .queen: 1, .queenEarly: 1.5, .castle: -1],
                                  down: 50, up: 25, leeway: [.capture: 90], edge: 0.5,
                                  skill: [.opening: 2, .middle: 2, .end: 1]))
        case .casual:
            // Knows the trail, then loses the scent: knights out, king tucked away, no wild
            // pawn charges, and a long endgame is where he goes astray.
            return RivalCharacter(
                dials: dials(("Steady", 0.45), ("Careful", 0.28), ("Long", 0.66), ("Shaky", 0.36)),
                habits: ["Hunts with his knights",
                         "Hides his king early, then waits",
                         "Loses the trail in a long endgame"],
                style: RivalStyle(likes: [.knight: 2, .develops: 1, .castle: 2, .retreat: 0.5, .storm: -1.5,
                                          .sacrifice: -2, .check: 0.5, .capture: 0.5, .approach: 0.5],
                                  down: 25, up: 25, edge: 0.5,
                                  skill: [.opening: 7, .middle: 7, .end: 4]))
        case .club:
            // Charges in, then slips when it counts: checks, pawns thrown at the king, a piece
            // given to break in. Sharper than his rating while the pieces are on, and softer
            // once they are gone.
            return RivalCharacter(
                dials: dials(("Wild", 0.94), ("Reckless", 0.86), ("None", 0.1), ("Weak", 0.24)),
                habits: ["Throws his pawns at your king",
                         "Gives up a piece to break in",
                         "Falls apart if you survive to the endgame"],
                style: RivalStyle(likes: [.check: 3, .storm: 2.5, .sacrifice: 3, .nearKing: 1.5, .approach: 1,
                                          .capture: 1, .retreat: -2, .castle: -0.5],
                                  likesAdvance: 0.3, down: 25, up: 25, leeway: [.sacrifice: 60], edge: 0.5,
                                  skill: [.opening: 12, .middle: 12, .end: 9]))
        case .expert:
            // Rules by the hammer, and never yields a square: the middle first, his king shut
            // away, no piece given for nothing, and trades that leave him the better endgame.
            return RivalCharacter(
                dials: dials(("Measured", 0.5), ("Low", 0.14), ("Deep", 0.88), ("Strong", 0.84)),
                habits: ["Takes the middle and keeps it",
                         "Never gives a piece away",
                         "Trades down, then squeezes you in the endgame"],
                style: RivalStyle(likes: [.castle: 3, .develops: 1.5, .centerPawn: 2, .sacrifice: -4,
                                          .loosensKing: -2.5, .queenEarly: -1.5, .trade: 1.5, .retreat: -1.5,
                                          .storm: -1, .check: 0.2],
                                  likesAdvance: 0.2, down: 25, up: 25, edge: 0.5,
                                  skill: [.opening: 13, .middle: 13, .end: 16]))
        case .grandmaster:
            // The masters' moves, then the machine's. He has no habits to learn: only the best
            // move, every time.
            return RivalCharacter(
                dials: dials(("Exact", 0.78), ("None", 0.04), ("Endless", 0.97), ("Perfect", 0.99)),
                habits: ["Knows every opening the masters played",
                         "Never gives you a second chance",
                         "Plays the endgame like a machine"],
                style: nil)
        }
    }
}

extension MatchController.Level {
    var character: RivalCharacter { RivalCharacter.of(self) }

    /// How this rival chooses among the moves his search weighs. Nil for the Ashen King.
    var style: RivalStyle? { character.style }

    /// His skill and how far he looks ahead in one stage of a game: his level's own, unless his
    /// style changes them there (the Berserker is sharper with the pieces on, and softer once
    /// they are gone).
    func search(in stage: GameStage) -> (skill: Int, depth: Int?) {
        guard let style else { return (skill, depth) }
        return (style.skill[stage] ?? skill, style.depth[stage] ?? depth)
    }

    /// The search for the position `fen` describes.
    func search(at fen: String) -> (skill: Int, depth: Int?) {
        search(in: GameStage.of(fen: fen) ?? .middle)
    }
}

/// One of a rival's own kind of moves, just played: what he says about it, and what it was in
/// plain words, shown on his card while the person answers it ("His way").
struct RivalWay: Equatable {
    /// His own words: "I do not need that bishop."
    let line: String
    /// The same from outside, after "His way": "He gives up a bishop to break in."
    let note: String
    /// Rare enough to be pointed out every time it happens.
    var always = false
}

extension MatchController.Level {
    /// What `traits` is when it is one of this rival's own kind of moves, the most telling
    /// first. Nil for any other move, and for the Ashen King, who has no habits.
    func way(of traits: MoveTraits) -> RivalWay? {
        switch self {
        case .novice:
            if traits.has(.retreat) {
                return RivalWay(line: "I'll just go back home now.", note: "He pulls his pieces back when it gets close.")
            }
        case .beginner:
            if traits.has(.queenEarly) {
                return RivalWay(line: "Look! My queen is out already!", note: "His queen comes out too early.")
            }
            if traits.has(.check) {
                return RivalWay(line: "Check! I like saying check.", note: "He gives check whenever he can.")
            }
            if traits.has(.capture) {
                return RivalWay(line: "Mine! I take everything.", note: "He takes anything he can reach.")
            }
        case .casual:
            if traits.has(.castle) {
                return RivalWay(line: "Into the den. Now I wait.", note: "He hides his king, then waits.", always: true)
            }
            if traits.has(.knight), traits.has(.approach) {
                return RivalWay(line: "The pack circles closer.", note: "He hunts with his knights.")
            }
        case .club:
            if traits.has(.sacrifice) {
                let piece = traits.piece.word
                return RivalWay(line: "I do not need that \(piece).", note: "He gives up a \(piece) to break in.",
                                always: true)
            }
            // Pointed out once the pawn is over the middle: on its fourth rank it is only on its way.
            if traits.has(.storm), traits.rank >= 4 {
                return RivalWay(line: "Down comes your wall.", note: "He throws his pawns at your king.")
            }
            if traits.has(.check) {
                return RivalWay(line: "Bleed, little king.", note: "He gives check whenever he can.")
            }
        case .expert:
            if traits.has(.castle) {
                return RivalWay(line: "My walls are shut.", note: "He locks his king away first.", always: true)
            }
            if traits.has(.trade) {
                return RivalWay(line: "Fewer men. Same ending.", note: "He trades down, then squeezes.")
            }
            if traits.has(.centerPawn) {
                return RivalWay(line: "The middle is mine.", note: "He takes the middle and keeps it.")
            }
        case .grandmaster:
            break
        }
        return nil
    }
}
