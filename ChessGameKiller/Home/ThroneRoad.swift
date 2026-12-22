import SwiftUI

/// The road to the throne (Alex picked A, 2026-11-29): tap your Rating on Home and the five
/// rivals stand as one road, the Apprentice at the foot and the Ashen King at the top. Each gate wears
/// the name of the rival's film, says whether he is beaten, waiting or locked, and you stand on
/// the road between the last rival you beat and the next. One gold button faces the next one.
/// Made only of what the app already has: the rivals' film stills, their coins, their films' names.
struct ThroneRoad {
    /// One rival on the road.
    struct Gate: Identifiable {
        enum Standing: Equatable { case beaten, next, open, locked(String) }
        let film: RivalFilm
        let state: Standing
        var id: Int { film.level.rawValue }
        var rival: Rival { film.rival }

        /// The line under the film's name.
        var status: String {
            switch state {
            case .beaten: return "Beaten"
            case .next: return "Your next gate"
            case .open: return "Open"
            case .locked(let words): return words
            }
        }
    }

    /// Strongest first, as the road is read from the top.
    let gates: [Gate]
    /// The rival the gold button faces: the first one open and not yet beaten, or the Ashen King
    /// again once every rival has fallen.
    let next: MatchController.Level
    /// Every rival beaten.
    let won: Bool

    init(ladder: RivalLadder) {
        let current = ladder.current
        // The Apprentice came after many had climbed past where he stands: he is no part of the throne.
        let won = MatchController.Level.allCases.allSatisfy { $0 == .novice || ladder.beaten($0.rival) }
        self.won = won
        self.next = won ? .grandmaster : current
        gates = MatchController.Level.allCases.reversed().map { level in
            let film = RivalFilm.of(level)
            let state: Gate.Standing
            if ladder.beaten(level.rival) {
                state = .beaten
            } else if !ladder.isOpen(level) {
                let before = film.previous?.name.lowercasedFirstWord ?? "the rival before"
                state = .locked(RivalLadder.lockWords(level, beat: before))
            } else {
                state = level == current ? .next : .open
            }
            return Gate(film: film, state: state)
        }
    }

    /// The words over the gold button.
    var callout: (title: String, detail: String) {
        let rival = next.rival
        if won { return ("The throne is yours.", "Every rival has fallen. The king will fight you again.") }
        if next == .novice { return ("\(rival.name) waits.", "Your first step. The Cub is next.") }
        guard let after = MatchController.Level(rawValue: next.rawValue + 1) else {
            return ("\(rival.name) waits.", "Beat him and the throne is yours.")
        }
        return ("\(rival.name) waits.", "Beat him and \(after.rival.name.lowercasedFirstWord.possessive) gate opens.")
    }

    /// The gold button's words.
    var buttonTitle: String { won ? "Face the king" : "Face him" }
}

/// The road's page, dark like the rivals' hall in either light.
struct ThroneRoadView: View {
    let road: ThroneRoad
    /// Your Home rating, nil before your first few games.
    let rating: Int?
    /// The saved games, for your record against each rival.
    var games: [SavedGame] = []
    /// Your crowns against each rival; tests pass their own.
    var marks: (MatchController.Level) -> Set<RivalMark> = { RivalMarks.earned($0) }
    /// A moment to hold the weather and the shine at, for pictures in tests.
    var still: Double? = nil
    let face: (MatchController.Level) -> Void
    let close: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    private let gold = Polish.goldBase(dark: true)
    private let ink = Color(hex: 0xF2EEE6)
    private let night = Color(hex: 0x0D0907)

    var body: some View {
        ZStack(alignment: .bottom) {
            night.ignoresSafeArea()
            ScrollViewReader { scroller in
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        climb
                            .padding(.top, 76)
                        ForEach(road.gates) { gate in
                            gateRow(gate)
                                .id(gate.id)
                            if gate.film.level == road.next && !road.won {
                                youMark.id("you")
                            }
                        }
                        Color.clear.frame(height: 150)
                    }
                }
                .onAppear {
                    // The road opens where you stand, the Ashen King above, the Cub below.
                    scroller.scrollTo("you", anchor: .center)
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.6)) { shown = true }
                }
            }
            callout
        }
        .overlay(alignment: .top) { header }
        // Dark in either light, so the clock and battery are light too, as on a rival's page.
        .preferredColorScheme(.dark)
    }

    /// The road's name and the way out, held at the top. The road opens at your next gate, often
    /// far below the first, so a name that scrolled away was never read; and the gates fade into
    /// the dark before they reach the X, which used to sit on their faces and danger bars.
    private var header: some View {
        HStack(spacing: 12) {
            Text("The road to the throne".uppercased())
                .font(.carved(15, relativeTo: .headline))
                .tracking(3)
                .foregroundStyle(gold)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("throne-road")
            Spacer(minLength: 0)
            closeButton
        }
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.top, 10)
        .padding(.bottom, 18)
        .background {
            LinearGradient(stops: [.init(color: night, location: 0.8),
                                   .init(color: night.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // MARK: Climb

    /// The climb to the throne (Alex picked "living gates", 2026-11-30): a gold bar from 800 to
    /// the Ashen King's 2500, a notch at each rival's rating, and you on it.
    static let climbFloor = 600
    static let climbTop = 2_500

    /// Where a rating sits on the climb, 0...1.
    static func climbShare(_ rating: Int) -> CGFloat {
        CGFloat(min(max(rating - climbFloor, 0), climbTop - climbFloor)) / CGFloat(climbTop - climbFloor)
    }

    private var climb: some View {
        let share = rating.map(Self.climbShare) ?? 0
        let notches: [Int] = MatchController.Level.allCases.map { $0 == .grandmaster ? Self.climbTop : $0.rating }
        return VStack(spacing: 8) {
            HStack {
                Text("YOUR CLIMB")
                Spacer()
                Text("THE THRONE")
            }
            .font(.carved(10))
            .tracking(2)
            .foregroundStyle(gold.opacity(0.85))
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08)).frame(height: 8)
                    Capsule()
                        .fill(LinearGradient(colors: [Color(hex: 0x9C6B2C), Color(hex: 0xF3D99A)],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(8, w * share), height: 8)
                    ForEach(notches, id: \.self) { notch in
                        Rectangle().fill(gold.opacity(0.45))
                            .frame(width: 2, height: 14)
                            .offset(x: w * Self.climbShare(notch) - 1)
                    }
                    Circle()
                        .fill(Color(hex: 0xF3D99A))
                        .overlay(Circle().strokeBorder(Color(hex: 0x0D0907), lineWidth: 2))
                        .frame(width: 20, height: 20)
                        .shadow(color: gold.opacity(0.9), radius: 8)
                        .offset(x: w * share - 10)
                        .opacity(rating == nil ? 0 : 1)
                }
                .frame(height: 20)
            }
            .frame(height: 20)
            HStack {
                Text("You · \(rating.map { $0.formatted(.number) } ?? "New")")
                Spacer()
                Text("Unknown")  // the Ashen King's rating stays a mystery
            }
            .font(.app(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(ink.opacity(0.65))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(LinearGradient(colors: [Color(hex: 0x1F1812), Color(hex: 0x140F0B)], startPoint: .top, endPoint: .bottom)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(gold.opacity(0.25), lineWidth: 1))
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your climb: \(rating.map { String($0) } ?? "no rating yet") on the road to the throne")
        .accessibilityIdentifier("throne-road-climb")
    }

    // MARK: Gates

    private let plate = Color(hex: 0x17110D)

    /// One living gate (Alex picked A "living gates" with C's danger meter and record, 2026-11-30;
    /// no good or bad tags): its own card, the words on a calm dark side and the rival's face on
    /// the right with his weather moving behind him. His rank and film, name, your crowns and
    /// record against him, and how dangerous he is. The next gate glows, a shine sweeps across it and he
    /// taunts you; a beaten gate wears a wax seal; a locked one is barred.
    private func gateRow(_ gate: ThroneRoad.Gate) -> some View {
        let locked: Bool = { if case .locked = gate.state { return true } else { return false } }()
        let isNext = gate.state == .next
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let record = RivalRecord.of(gate.film.level, in: games)
        return VStack(alignment: .leading, spacing: 0) {
            Text("\(gate.film.numeral) · \(gate.film.title.uppercased())")
                .font(.carved(9.5))
                .tracking(1.6)
                .foregroundStyle(gold.opacity(locked ? 0.55 : 0.88))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(gate.rival.name)
                .font(.display(size: 21, weight: .medium))
                .foregroundStyle(ink.opacity(locked ? 0.7 : 1))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 3)
            if locked {
                statusPill(gate, locked: true)
                    .padding(.top, 7)
            } else {
                HStack(spacing: 8) {
                    RivalMarkCrowns(earned: marks(gate.film.level), size: 11, dim: gold.opacity(0.28), gold: gold)
                    Text(record?.words ?? "No games yet")
                        .font(.app(size: 11.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(ink.opacity(0.66))
                        .lineLimit(1)
                }
                .padding(.top, 7)
            }
            if isNext {
                RivalTauntLine(level: gate.film.level, dark: true, size: 15)
                    .padding(.top, 8)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(alignment: .trailing) {
            GeometryReader { geo in
                // The next gate's face sits lower, clear of the gold tag in the corner above it.
                RivalFaceBand(film: gate.film, height: geo.size.height, weather: !locked, at: still,
                              drop: isNext ? 22 : 0)
                    .frame(width: geo.size.width * 0.5)
                    .saturation(locked ? 0.15 : 1)
                    .opacity(locked ? 0.5 : 1)
                    // The face fades into the dark side, so the words always stand on calm ground.
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0),
                                                 .init(color: .black, location: 0.45)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .overlay { if locked { GateChains().opacity(0.8) } }
        .overlay { if isNext { GateShine(still: still != nil) } }
        .overlay(alignment: .topTrailing) {
            if gate.state == .beaten {
                RivalWaxSeal(size: 40).padding(12)
            } else if isNext {
                statusPill(gate, locked: false).padding(12)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            RivalDangerMeter(rival: gate.rival, dark: true, label: false)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.black.opacity(0.55)))
                .padding(10)
        }
        .frame(height: isNext ? 150 : 112)
        .background(shape.fill(plate))
        .clipShape(shape)
        .overlay(shape.strokeBorder(isNext ? gold : gold.opacity(0.14), lineWidth: isNext ? 1.5 : 1))
        .shadow(color: isNext ? gold.opacity(0.3) : .clear, radius: 16)
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .opacity(shown ? 1 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(gate.rival.name), \(gate.film.title). \(gate.status). \(record?.spoken ?? "No games yet").")
    }

    /// Where the gate stands: gold for the next one, a check once beaten, a lock while shut.
    private func statusPill(_ gate: ThroneRoad.Gate, locked: Bool) -> some View {
        let isNext = gate.state == .next
        let symbol: String? = gate.state == .beaten ? "checkmark" : locked ? "lock.fill" : nil
        return HStack(spacing: 5) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 9, weight: .bold))
            }
            Text(gate.status)
                .lineLimit(locked ? 2 : 1)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.app(size: 12, weight: isNext ? .semibold : .medium))
        .foregroundStyle(isNext ? Polish.onMetal : gate.state == .beaten ? gold : ink.opacity(0.78))
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background {
            if isNext {
                PolishedFill(shape: Capsule()).environment(\.polishMetal, nil)
            } else {
                Capsule().fill(Color.black.opacity(0.35))
            }
        }
    }

    /// You, standing on the road just under your next gate.
    private var youMark: some View {
        HStack(spacing: 10) {
            Image(systemName: "crown.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(gold)
            Text("You · \(rating.map { $0.formatted(.number) } ?? "New")")
                .font(.app(size: 14, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Polish.onMetal)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background { PolishedFill(shape: Capsule()).environment(\.polishMetal, nil) }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("You, rating \(rating.map { String($0) } ?? "new")")
        .accessibilityIdentifier("throne-road-you")
    }

    // MARK: Bottom

    private var callout: some View {
        let words = road.callout
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(words.title)
                    .font(.display(size: 19, weight: .medium))
                    .foregroundStyle(ink)
                Text(words.detail)
                    .font(.app(size: 13))
                    .foregroundStyle(ink.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button { face(road.next) } label: {
                Label(road.buttonTitle, systemImage: "play.fill")
                    .font(.app(size: 16, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(Polish.onMetal)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 48)
                    .background {
                        PolishedFill(shape: Capsule()).environment(\.polishMetal, nil)
                    }
                    .contentShape(Capsule())
            }
            .buttonStyle(HomeStagePress())
            .accessibilityIdentifier("throne-road-face")
        }
        .padding(18)
        // Solid: at 96 % the rival names of the road behind showed inside its words.
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color(hex: 0x1C1714)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(gold.opacity(0.28), lineWidth: 1))
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
        // The road fades into the page's dark behind the card and under it.
        .background {
            LinearGradient(stops: [.init(color: night.opacity(0), location: 0),
                                   .init(color: night, location: 0.45)],
                           startPoint: .top, endPoint: .bottom)
                .padding(.top, -24)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
        }
        .accessibilityLabel("Close")
        .accessibilityIdentifier("throne-road-close")
    }
}
