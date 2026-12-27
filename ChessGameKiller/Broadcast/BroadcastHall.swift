import SwiftUI

/// The rivals whose game turns into a living painting when the phone goes sideways
/// (`Broadcast/Puppet`), and what differs between their scenes for the board that floats before them.
/// The stage and the view are shared.
///
/// - The Ashen King's hall: his stone table in the rain, dragons over the ruins (2026-11-10).
/// - The Cub's forest: a tree stump in an autumn birch wood, owls and a fox in the trees, his
///   horse at its hay (Alex, 2026-11-14 to 2026-11-19).
/// - The four between them (Alex, 2026-12-10): the Apprentice writing in a castle basement by his
///   stove, the Hunter at a stone table in the snowy pines with his black horse, the Berserker on a
///   muddy battlefield in a thunderstorm with his long-horned bull, and the Lionheart in a ruined royal
///   hall with rain through the roof and torches on the pillars.
///
/// In all of them, your challenger is the Wolf Knight on the left and the rival sits on the right. They
/// were films first; since 2026-12-27 (Alex: "Only the new scenes") every piece is moved by hand.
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

    /// The scene's still: both players at rest, shown until the living painting is ready.
    var plate: String {
        switch self {
        case .ashenKing: return "broadcast-plate"
        default: return "broadcast-\(rawValue)-plate"
        }
    }

    /// The lowest the board's foot may come, as a height in the scene, the widest the board may
    /// be, and where its middle hangs, all in the scene's pixels: clear of both faces and above
    /// the pieces on the table. A leaning head may pass behind it for a moment.
    func boardLimits(flat: Bool) -> (floor: CGFloat, widest: CGFloat, middle: CGFloat) {
        switch self {
        case .ashenKing: return flat ? (733, 686, 960) : (690, 813, 960)
        // The knight sits farther back than the rival's hood or mane, so the board hangs a
        // little left of the middle, where the gap between the two heads is; in the middle it
        // would cover the rival's face. The Apprentice's lantern, the Hunter's fire and the far
        // battle's flames show below it.
        default: return flat ? (660, 611, 905) : (550, 637, 905)
        }
    }

    /// The words under the board when the game is over. A win with help, or from a set-up position,
    /// beats nobody (`MatchController.winBeatsRival`), and the summary says why.
    func result(playerWon: Bool?, beatsRival: Bool = true) -> String {
        guard let playerWon else { return "Drawn" }
        if playerWon, !beatsRival { return "You win" }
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
