import Foundation

/// The first run: a short welcome that asks how much chess the player has played, lets them
/// pick a board, tells them the three rules that cost something, and starts their first game.
/// It shows once. Settings can bring it back.
enum Welcome {
    static let key = "welcomeSeen"

    /// Whether the welcome should open now. Never for CI's game pictures, which pass `-showcase`.
    static func shouldShow(_ defaults: UserDefaults = .standard) -> Bool {
        if defaults.string(forKey: "showcaseWelcome") != nil { return true }
        if defaults.string(forKey: "showcase") != nil { return false }
        return !defaults.bool(forKey: key)
    }

    /// The unit tests run inside the app: their pictures of the game and the home never show the welcome or tips.
    static let isUnderTest = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    /// Set while the welcome is open again from Settings, until it is closed.
    static let replayKey = "welcomeReplay"

    static func markSeen(_ defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: key)
        defaults.removeObject(forKey: replayKey)
    }

    /// Settings › How it works › Replay the welcome: it opens again straight away.
    static func reset(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
        defaults.set(true, forKey: replayKey)
    }

    /// The welcome is being watched again, by a player who has settings of their own: it starts
    /// from what is saved and changes only what they change (`WelcomeChoice.apply(_:replaying:)`).
    static func isReplay(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: replayKey)
    }

    /// The looks offered on the welcome: the ones every player has. Gilded, the default, first.
    static let looks: [BoardTheme.ID] = [.gilded, .noir, .midnight]

    /// The page CI asks for with `-showcaseWelcome 2`, counted from 0.
    static func showcasePage(_ defaults: UserDefaults = .standard) -> Int {
        Int(defaults.string(forKey: "showcaseWelcome") ?? "") ?? 0
    }
}

/// How much chess the player has played, asked on the welcome. It picks the first rival
/// and whether the coach shows its best move.
enum Experience: String, CaseIterable, Identifiable {
    case new, casual, regular, club

    var id: String { rawValue }

    var title: String {
        switch self {
        case .new: return "I'm learning the moves"
        case .casual: return "I play now and then"
        case .regular: return "I play most weeks"
        case .club: return "I play in a club or online"
        }
    }

    /// The rival the first game is against.
    var level: MatchController.Level {
        switch self {
        case .new: return .novice
        case .casual: return .casual
        case .regular: return .club
        case .club: return .expert
        }
    }

    /// New players see the coach's best move lit on the board; everyone else plays on their own.
    var showsHints: Bool { self == .new }

    /// About where a player who answered this is rated: where the Home rating starts counting,
    /// so a club player's first number isn't a beginner's (audit, 2026-11-09).
    var startingRating: Int {
        switch self {
        case .new: return 800
        case .casual: return 1200
        case .regular: return 1500
        case .club: return 1800
        }
    }

    /// The line under the title: who they'll meet first.
    var detail: String {
        let rival = level.rival
        return showsHints
            ? "First rival: \(rival.name). Hints on to show you good moves."
            : "First rival: \(rival.name)" + (rival.eloIsHidden ? "." : ", \(rival.elo).")
    }
}

/// What the player picked on the welcome, saved as the settings the rest of the app reads.
struct WelcomeChoice: Equatable {
    var experience: Experience = .new
    var look: BoardTheme.ID = .gilded

    func apply(_ defaults: UserDefaults = .standard) {
        defaults.set(experience.level.rawValue, forKey: "setup.level")
        // The pick opens every rival up to it, so it stays the next game after the first one
        // too, instead of the ladder sending the player back to the Cub.
        RivalLadder.noteStart(experience.level, defaults)
        // The Home rating counts from about where the answer puts the player.
        defaults.set(experience.startingRating, forKey: HomeLadder.startKey)
        defaults.set(look.rawValue, forKey: "boardTheme")
        defaults.set(experience.showsHints, forKey: "showBestMoves")
    }

    /// The choice as it is saved now, for a replay: the answer the rating counts from and the
    /// board in use (any board, not only the three the welcome offers).
    static func saved(_ defaults: UserDefaults = .standard) -> WelcomeChoice {
        var choice = WelcomeChoice()
        let start = defaults.integer(forKey: HomeLadder.startKey)
        if let was = Experience.allCases.first(where: { $0.startingRating == start }) { choice.experience = was }
        if let raw = defaults.string(forKey: "boardTheme"), let id = BoardTheme.ID(rawValue: raw) { choice.look = id }
        return choice
    }

    /// A replay saves only the picks that changed from `old`, the choice it started from.
    /// Skipping it, or reading it through without touching a picker, changes nothing: the
    /// rating keeps counting from where it did, the next rival, the board and the hints stay
    /// (a replay with Skip once sent a club player's rating back to a beginner's).
    func apply(_ defaults: UserDefaults = .standard, replaying old: WelcomeChoice) {
        if experience != old.experience {
            defaults.set(experience.level.rawValue, forKey: "setup.level")
            RivalLadder.noteStart(experience.level, defaults)
            defaults.set(experience.startingRating, forKey: HomeLadder.startKey)
            defaults.set(experience.showsHints, forKey: "showBestMoves")
        }
        if look != old.look { defaults.set(look.rawValue, forKey: "boardTheme") }
    }

    /// The first game: against the rival picked, on last time's side and clock.
    @MainActor
    func setup(_ defaults: UserDefaults = .standard) -> MatchController.Setup {
        var setup = NewGameSheet.savedSetup(defaults)
        setup.level = experience.level
        return setup
    }
}

/// The rules worth knowing before they cost something, said the same way on the welcome
/// and in Settings' "How it works".
enum HouseRule: String, CaseIterable, Identifiable {
    case help, leaving, grudges, stakes

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .help: return "hand.raised"
        case .leaving: return "flag"
        case .grudges: return "flame"
        case .stakes: return "lock"
        }
    }

    var title: String {
        switch self {
        case .help: return "Help halves the reward"
        case .leaving: return "Quitting a game is a loss"
        case .grudges: return "Rivals hold grudges"
        case .stakes: return "A piece on the line can be taken"
        }
    }

    var text: String {
        switch self {
        case .help:
            return "Undo, played hints and talking it through are always there. A game with any of them earns your pieces half the XP."
        case .leaving:
            return "Starting a new game mid-game counts as a loss, like resigning. Going home or closing the app only pauses it."
        case .grudges:
            return "A rival that takes the same piece three times holds a grudge. Win with that piece making a capture for bonus XP."
        case .stakes:
            return "Before a game you can stake a named piece. Win for double XP and a trophy; lose and the rival keeps it until you beat them."
        }
    }

    /// The welcome tells the first three; staking only matters once a piece has a name.
    static let onWelcome: [HouseRule] = [.help, .leaving, .grudges]
}
