import Foundation

/// What Premium adds, as agreed in the Premium plan (Oct 24, 2026). The free app keeps the
/// whole game; Premium is getting better faster, plus the features that cost money each time.
///
/// Two kinds of feature:
/// - counted ones, which free players can use a few times a day or week (`free` is set);
/// - locked ones, which only Premium opens (`free` is nil and `isLocked` is true). A locked one
///   that costs money each time can still carry Premium's fair-use guard (`premium`).
enum PremiumFeature: String, CaseIterable, Identifiable, Codable {
    // Counted
    case talk
    case scan
    case ratedPuzzle
    case puzzleRush
    case fullRewind
    case openingDrill
    case endgameDrill
    case calculationDrill
    // Locked
    case lessons
    case puzzleCycles
    case puzzleReview
    case trainingRooms
    case allOpenings
    case masterGames
    case boardLooks
    case coachProfile
    case deepReview

    var id: String { rawValue }

    /// How many uses, and over how long.
    struct Allowance: Equatable {
        enum Period: String, Equatable {
            case day, week
        }

        let uses: Int
        let period: Period

        static func perDay(_ uses: Int) -> Allowance { Allowance(uses: uses, period: .day) }
        static func perWeek(_ uses: Int) -> Allowance { Allowance(uses: uses, period: .week) }

        /// "3 a day", "1 a week".
        var phrase: String { "\(uses) a \(period.rawValue)" }
    }

    /// The free allowance. Nil: only Premium opens it.
    var free: Allowance? {
        switch self {
        case .talk: return .perWeek(3)
        case .scan: return .perWeek(3)
        case .ratedPuzzle: return .perDay(15)
        case .puzzleRush: return .perDay(1)
        case .fullRewind: return .perDay(1)
        case .openingDrill, .endgameDrill, .calculationDrill: return .perDay(1)
        case .lessons, .puzzleCycles, .puzzleReview, .trainingRooms, .allOpenings, .masterGames, .boardLooks, .coachProfile,
             .deepReview:
            return nil
        }
    }

    /// Premium's allowance. Nil: unlimited. Premium is unlimited in practice: the features that
    /// cost money per use keep a fair-use guard far above normal play, only so a script or a
    /// shared account can't run up the bill. (Each talk or scan is roughly 1 to 4 cents, a deep
    /// review about 13. Hearing a game's review again is free: it is kept with the game.)
    var premium: Allowance? {
        switch self {
        case .talk: return .perDay(50)
        case .scan: return .perDay(30)
        case .deepReview: return .perDay(20)
        default: return nil
        }
    }

    var isLocked: Bool { free == nil }

    /// The feature's name, as the offer screen says it.
    var title: String {
        switch self {
        case .talk: return "Talk It Through"
        case .scan: return "Photo scans"
        case .ratedPuzzle: return "Rated puzzles"
        case .puzzleRush: return "Puzzle Rush"
        case .fullRewind: return "Full Rewind"
        case .openingDrill: return "Opening drills"
        case .endgameDrill: return "Endgame drills"
        case .calculationDrill: return "Calculation drills"
        case .lessons: return "Every lesson"
        case .puzzleCycles: return "Puzzle Cycles"
        case .puzzleReview: return "Puzzle Review"
        case .trainingRooms: return "Every training room"
        case .allOpenings: return "Every opening"
        case .masterGames: return "Master games"
        case .boardLooks: return "Every board look"
        case .coachProfile: return "Your style profile"
        case .deepReview: return "Deep reviews"
        }
    }

    /// One line on where the free part stops, for the offer screen and limit cards.
    var limitLine: String {
        switch self {
        case .talk: return "That's your 3 free talks this week. Premium gives you up to 50 talks a day."
        case .scan: return "That's your 3 free photo scans this week. Premium scans up to 30 a day. Setting up by hand is always free."
        case .ratedPuzzle: return "That's today's 15 free puzzles. More tomorrow, or unlimited with Premium."
        case .puzzleRush: return "That's today's free Puzzle Rush. Premium rushes as often as you like."
        case .fullRewind: return "Today's free full Rewind is used. The line and key moments stay free for every game."
        case .openingDrill: return "That's today's free opening drill. Premium drills all 3,865 openings."
        case .endgameDrill: return "That's today's free endgame. Premium opens all 22."
        case .calculationDrill: return "That's today's free See ahead. Premium has no limit."
        case .lessons: return "The first 5 lessons are free. Premium opens all 15, and every new pack."
        case .puzzleCycles: return "Cycles, the Woodpecker method, comes with Premium."
        case .puzzleReview: return "Your review queue of missed puzzles comes with Premium."
        case .trainingRooms: return "Candidate moves and Guess the Move come with Premium."
        case .allOpenings: return "The popular openings are free. Premium opens all 3,865 named lines and search."
        case .masterGames: return "Browsing master games, and how players at your level answer, come with Premium."
        // The rival boards (Spark to Singularity) left Settings on 2026-11-08, so they are no longer promised here.
        case .boardLooks: return "Gilded, Classic, Noir and Midnight are free. Premium opens every look."
        case .coachProfile: return "Your top weakness is free. Premium shows your whole style and a plan rebuilt after every game."
        case .deepReview: return "The line and key moments are free for every game. With Premium your coach talks you through the whole game, up to 20 games a day."
        }
    }
}

extension PremiumFeature {
    /// Where Premium's own cap stops, for a player who already has Premium. Nil: no cap.
    /// Never an offer: they've already bought it.
    var premiumLimitLine: String? {
        switch self {
        case .talk: return "That's a lot of talking for one day: \(Coach.current.name) needs a rest. \(Coach.current.subjectCapitalized)'s back tomorrow."
        case .scan: return "That's a lot of scans for one day. More tomorrow, and setting up by hand is always free."
        case .deepReview: return "That's a lot of reviews for one day: your coach needs a rest. More tomorrow, and the ones you've heard are yours to hear again."
        default: return nil
        }
    }
}

/// The plans on sale. The ids must match App Store Connect and Support/Premium.storekit.
enum PremiumPlan: String, CaseIterable, Identifiable {
    case yearly = "com.chessgamekiller.app.premium.yearly"
    case monthly = "com.chessgamekiller.app.premium.monthly"

    var id: String { rawValue }

    /// Shown before the App Store's own price arrives (and in screenshots).
    var fallbackPrice: String {
        switch self {
        case .yearly: return "$59.99"
        case .monthly: return "$9.99"
        }
    }

    var name: String {
        switch self {
        case .yearly: return "Yearly"
        case .monthly: return "Monthly"
        }
    }

    var per: String {
        switch self {
        case .yearly: return "a year"
        case .monthly: return "a month"
        }
    }

    /// What makes a year the better plan: what it comes to a month, and what that saves against
    /// paying monthly. No saving when there is none worth saying.
    struct YearlyDeal: Equatable {
        var aMonth: String
        var saving: String?

        /// For the planned prices, before the App Store's own arrive.
        static let planned = YearlyDeal(aMonth: "Just $5 a month", saving: "Save 50%")
    }

    /// The deal worked out from the App Store's own prices, so it is true in every country's money.
    static func yearlyDeal(yearly: Decimal, monthly: Decimal, style: Decimal.FormatStyle.Currency) -> YearlyDeal {
        let aMonth = "Just \((yearly / 12).formatted(style.precision(.fractionLength(0...2)))) a month"
        guard monthly > 0 else { return YearlyDeal(aMonth: aMonth) }
        let share = NSDecimalNumber(decimal: yearly / (monthly * 12)).doubleValue
        let saved = Int(((1 - share) * 100).rounded())
        return YearlyDeal(aMonth: aMonth, saving: saved >= 5 ? "Save \(saved)%" : nil)
    }
}

/// How long a plan's free trial lasts, in the words the Premium page uses. Read from the App
/// Store's own product once it has loaded (Premium.trialLength), so the page can never say "7-day"
/// while the store says "1 week"; before that, the planned one week.
struct TrialLength: Equatable, Sendable {
    enum Unit: String, Sendable {
        case day, week, month, year
    }

    var value: Int
    var unit: Unit

    /// The trial as planned (Support/Premium.storekit: P1W).
    static let oneWeek = TrialLength(value: 1, unit: .week)

    /// Whole weeks given in days read as weeks: the App Store can report one week as 7 days.
    init(value: Int, unit: Unit) {
        let count = max(1, value)
        if unit == .day, count % 7 == 0 {
            self.value = count / 7
            self.unit = .week
        } else {
            self.value = count
            self.unit = unit
        }
    }

    /// "1-week", "3-day": before "free trial".
    var adjective: String { "\(value)-\(unit.rawValue)" }

    /// "1 week", "3 days".
    var span: String { "\(value) \(unit.rawValue)\(value == 1 ? "" : "s")" }
}
