import Foundation

/// One of the three marks to earn against each rival (Alex picked "Rivals with souls",
/// 2026-11-28): fifteen in all, so there is a reason to come back to a rival already beaten.
enum RivalMark: String, CaseIterable, Codable, Identifiable {
    /// Beat him.
    case beat
    /// Beat him with no help: no hints on the board, no move taken back, none from the coach.
    case alone
    /// Beat him with one of your named pieces on the line.
    case staked

    var id: String { rawValue }

    /// What to do, as his page says it.
    var task: String {
        switch self {
        case .beat: return "Beat him"
        case .alone: return "Beat him with no help"
        case .staked: return "Beat him with a piece on the line"
        }
    }

    /// The same once it is done, for the row that hands the mark over.
    var done: String {
        switch self {
        case .beat: return "Beaten"
        case .alone: return "Beaten with no help"
        case .staked: return "Beaten with a piece on the line"
        }
    }
}

/// The marks earned so far, remembered on this device.
enum RivalMarks {
    /// Each rival's marks, by his slug: ["1600s": ["alone", "staked"]].
    static let key = "rivals.marks"

    /// The marks a win earns. `helped`: hints, Undo, a move from the coach or the engine's lines
    /// (`MatchController.hadHelp`). `staked`: a named piece was on the line. `fromTheStart`: the
    /// game began from the standard position (one set up in Analyze earns only the first mark).
    static func marks(helped: Bool, staked: Bool, fromTheStart: Bool) -> Set<RivalMark> {
        var marks: Set<RivalMark> = [.beat]
        guard fromTheStart else { return marks }
        if !helped { marks.insert(.alone) }
        if staked { marks.insert(.staked) }
        return marks
    }

    /// The marks earned against `level`. Beating him is read off the rivals beaten
    /// (`RivalLadder`), so a win from before the marks existed has its first mark already, and
    /// no mark stands on a rival who was never beaten (a win with the coach's moves beats nobody).
    static func earned(_ level: MatchController.Level, defaults: UserDefaults = .standard,
                       ladder: RivalLadder? = nil) -> Set<RivalMark> {
        guard (ladder ?? RivalLadder(defaults: defaults)).beaten(level.rival) else { return [] }
        return Set(saved(defaults)[level.rival.slug, default: []].compactMap(RivalMark.init(rawValue:))).union([.beat])
    }

    /// Every mark earned, all rivals together: up to fifteen.
    static func total(defaults: UserDefaults = .standard) -> Int {
        let ladder = RivalLadder(defaults: defaults)
        return MatchController.Level.allCases.reduce(0) { $0 + earned($1, defaults: defaults, ladder: ladder).count }
    }

    /// Keeps `marks` against `level`, and returns the ones that are new, in their order.
    @discardableResult
    static func note(_ marks: Set<RivalMark>, for level: MatchController.Level,
                     defaults: UserDefaults = .standard) -> [RivalMark] {
        var all = saved(defaults)
        let before = Set(all[level.rival.slug, default: []].compactMap(RivalMark.init(rawValue:)))
        let new = RivalMark.allCases.filter { marks.contains($0) && !before.contains($0) }
        guard !new.isEmpty else { return [] }
        all[level.rival.slug] = RivalMark.allCases.filter { before.contains($0) || marks.contains($0) }.map(\.rawValue)
        defaults.set(all, forKey: key)
        return new
    }

    private static func saved(_ defaults: UserDefaults) -> [String: [String]] {
        defaults.dictionary(forKey: key) as? [String: [String]] ?? [:]
    }
}

/// A mark just earned, as one of the finished game's prizes (`Prize`).
struct RivalMarkWon: Equatable {
    let level: MatchController.Level
    let mark: RivalMark
    /// How many of his three marks are earned now, this one among them.
    let earned: Int

    /// The line under the headline: "2 of 3 marks against the Berserker".
    var note: String {
        let all = RivalMark.allCases.count
        let rival = level.rival.name.lowercasedFirstWord
        return earned >= all ? "All \(all) marks against \(rival)" : "\(earned) of \(all) marks against \(rival)"
    }
}

@MainActor
extension RivalMarks {
    /// The marks the newest finished game earned, kept in memory for its summary.
    private static var newest: (game: UUID, marks: [RivalMarkWon])?

    static func won(in game: UUID) -> [RivalMarkWon] {
        guard let newest, newest.game == game else { return [] }
        return newest.marks
    }

    /// Counts a win over `level` in game `game`, once: keeps its marks, and remembers the new
    /// ones for the summary. Call it before the game is saved, while the rivals beaten are
    /// still the ones beaten before it. `keep` is false for a game that is not saved on the
    /// device (`GameVault.isOnDevice`: the tests, CI's pictures): its summary still hands the
    /// marks over, and nothing is written.
    static func count(win marks: Set<RivalMark>, over level: MatchController.Level, in game: UUID,
                      keep: Bool = true, defaults: UserDefaults = .standard) {
        guard newest?.game != game else { return }
        let before = earned(level, defaults: defaults)
        if keep { note(marks, for: level, defaults: defaults) }
        var count = before.union([.beat]).count
        var rows: [RivalMarkWon] = []
        // The first mark is told by his coin when the win is the first (`RivalCoinWon`), so
        // only the other two get a row, each with the count as it arrives.
        for mark in RivalMark.allCases where mark != .beat && marks.contains(mark) && !before.contains(mark) {
            count += 1
            rows.append(RivalMarkWon(level: level, mark: mark, earned: count))
        }
        newest = (game: game, marks: rows)
    }
}
