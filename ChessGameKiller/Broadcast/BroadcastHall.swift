import SwiftUI

/// The rivals whose game turns into a filmed scene when the phone goes sideways, and what
/// differs between their scenes. The script, the stage and the view are shared; this says whose
/// films to play and where the board may float.
///
/// - The Ashen King's hall: his stone table in the rain, dragons over the ruins (2026-11-10).
/// - The Cub's forest: a tree stump in an autumn birch wood, owls and a fox in the trees, his
///   horse at its hay (Alex, 2026-11-14 to 2026-11-19).
///
/// - The four between them (Alex, 2026-12-10): the Apprentice writing in a castle basement by his
///   stove, the Hunter at a stone table in the snowy pines with his black horse, the Berserker on a
///   muddy battlefield in a thunderstorm with his long-horned bull, and the Lionheart in a ruined royal
///   hall with rain through the roof and torches on the pillars. Made the same way as the forest.
///
/// In all of them, your challenger is the Wolf Knight on the left and the rival sits on the right.
enum BroadcastHall: String, CaseIterable {
    case ashenKing
    case cub
    case apprentice
    case hunter
    case berserker
    case lionheart

    /// The scene for a rival, if it has one.
    init?(_ level: MatchController.Level) {
        switch level {
        case .grandmaster: self = .ashenKing
        case .beginner: self = .cub
        case .novice: self = .apprentice
        case .casual: self = .hunter
        case .club: self = .berserker
        case .expert: self = .lionheart
        }
    }

    /// The figure's part of a film's name: `broadcast-<stem>-<name>.mp4`.
    func stem(_ figure: BroadcastClip.Figure) -> String {
        switch (self, figure) {
        case (.ashenKing, .king): return "king"
        case (.ashenKing, .knight): return "knight"
        case (_, .king): return rawValue
        case (_, .knight): return "\(rawValue)-knight"
        }
    }

    /// The still both figures start from, shown until the films play.
    var plate: String {
        switch self {
        case .ashenKing: return "broadcast-plate"
        default: return "broadcast-\(rawValue)-plate"
        }
    }

    /// The challenger's shape, then the strips of table that can be added to it. In the forest
    /// his shape is simply the left of the board's middle: every film there was made with the
    /// other player holding still, so the two halves never meet.
    var masks: [String] {
        switch self {
        case .ashenKing: return ["broadcast-knight-mask", "broadcast-knight-strip", "broadcast-knight-strip-wide"]
        default: return ["broadcast-\(rawValue)-knight-mask"]
        }
    }

    /// The dragons' wing beats over the sky: only the King's hall has them.
    var hasSky: Bool { self == .ashenKing }

    /// In the painted scenes the rival's endings show the whole table, the knight's answer to
    /// them included, so the knight's own film stands aside for them.
    var rivalEndingsShowBoth: Bool { self != .ashenKing }

    /// What the rival's film is when he loses a piece, taken in turn. The Cub and the Apprentice
    /// are simply upset; the Hunter's horse tosses its head or stamps one hoof or both, and the
    /// Berserker's bull stamps, with the rival's upset face after (Alex, 2026-12-10). In the
    /// Lionheart's hall, now and then lightning comes through the hole in the roof or the torches
    /// flare, and between them he is upset ("it can be sporadic").
    var answers: [String] {
        switch self {
        case .ashenKing: return []
        case .cub, .apprentice: return ["upset"]
        case .hunter: return ["horse-shake", "horse-stamp", "horse-stomp"]
        case .berserker: return ["bull"]
        case .lionheart: return ["lightning", "upset", "flames", "upset"]
        }
    }

    /// The answers that light the whole scene, the challenger's side too: his half of the same
    /// film plays with the rival's, both at once.
    var answersOnBothSides: Set<String> { self == .lionheart ? ["lightning"] : [] }

    /// The idle films, in a set order: never the same one twice running.
    var idles: (king: [String], knight: [String]) {
        switch self {
        case .ashenKing:
            // The challenger has the most to do (Alex, 2026-11-10: "the challenger needs to
            // have more movements"): he rubs his brow, folds his arms, looks up at the storm,
            // clasps his fists, with the quiet thinking film as a breath between.
            return (["lean", "nod", "lean", "lean", "nod"],
                    ["brow", "think", "arms", "nod", "upward", "lean", "fists", "think"])
        default:
            // "think" is the whole scene breathing for ten seconds: in the forest fog, leaves,
            // the owls, the horse at its hay (Alex, 2026-11-14: the animals should move); the
            // stove's smoke, the snow and the horse's breath, the storm, the rain and torches.
            return (["think", "lean", "think", "nod"], ["think", "nod", "think", "lean"])
        }
    }

    /// The highest the board's foot may come, as a height in the film, and the widest it may be,
    /// in the film's pixels: clear of both heads and of the pieces on the table.
    func boardLimits(flat: Bool) -> (floor: CGFloat, widest: CGFloat) {
        switch self {
        case .ashenKing: return flat ? (575, 560) : (545, 640)
        // Between the knight's beard and the Cub's fox hood, which sit higher and closer than
        // the King's head; the lantern and the birds stay outside it. Below the heads there is
        // only mist down to the stump, so a flat board may reach lower: on the smallest phones
        // that keeps its squares big enough for a finger.
        case .cub: return flat ? (520, 470) : (440, 490)
        // The same width as the forest's (squares a finger can find on the smallest phones),
        // between the knight's head and the rival's hood or mane, and above the pieces on each
        // table: the Apprentice's lantern, the Hunter's fire and the far battle's flames show
        // below it.
        case .apprentice: return flat ? (540, 470) : (480, 490)
        case .hunter: return flat ? (560, 470) : (500, 490)
        case .berserker: return flat ? (600, 470) : (540, 490)
        case .lionheart: return flat ? (580, 470) : (520, 490)
        }
    }

    /// The words under the board when the game is over.
    func result(playerWon: Bool?) -> String {
        guard let playerWon else { return "Drawn" }
        switch self {
        case .ashenKing: return playerWon ? "The King has fallen" : "The King stands"
        case .cub: return playerWon ? "The Cub is beaten" : "The Cub wins"
        case .apprentice: return playerWon ? "The Apprentice is beaten" : "The Apprentice wins"
        case .hunter: return playerWon ? "The Hunter is beaten" : "The Hunter wins"
        case .berserker: return playerWon ? "The Berserker is beaten" : "The Berserker wins"
        case .lionheart: return playerWon ? "The Lionheart is beaten" : "The Lionheart wins"
        }
    }
}
