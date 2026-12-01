import SwiftUI

/// The road to the throne (Alex picked A, 2026-11-29): tap your Rating on Home and the five
/// rivals stand as one road, the Cub at the foot and the Ashen King at the top. Each gate wears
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
        let won = MatchController.Level.allCases.allSatisfy { ladder.beaten($0.rival) }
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
    let face: (MatchController.Level) -> Void
    let close: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    private let gold = Color(hex: 0xF0C76E)
    private let ink = Color(hex: 0xF2EEE6)

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(hex: 0x0D0907).ignoresSafeArea()
            ScrollViewReader { scroller in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        Text("The road to the throne".uppercased())
                            .font(.carved(15, relativeTo: .headline))
                            .tracking(3)
                            .foregroundStyle(gold)
                            .padding(.top, 70)
                            .padding(.bottom, 18)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("throne-road")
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
        .overlay(alignment: .topTrailing) { closeButton }
    }

    // MARK: Gates

    private let plate = Color(hex: 0x17110D)

    /// One framed gate (Alex picked A, 2026-11-30): its own card with room around it, the words
    /// on a calm dark side and the rival's face on the right, so no word sits on busy art.
    private func gateRow(_ gate: ThroneRoad.Gate) -> some View {
        let locked: Bool = { if case .locked = gate.state { return true } else { return false } }()
        let isNext = gate.state == .next
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            Text(gate.rival.name)
                .font(.display(size: 22, weight: .medium))
                .foregroundStyle(ink.opacity(locked ? 0.7 : 1))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(gate.film.title.uppercased())
                .font(.carved(9.5))
                .tracking(1.6)
                .foregroundStyle(gold.opacity(locked ? 0.55 : 0.88))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 5)
            statusPill(gate, locked: locked)
                .padding(.top, 10)
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(alignment: .trailing) {
            GeometryReader { geo in
                RivalFaceBand(film: gate.film, height: geo.size.height)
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
        .frame(height: 112)
        .background(shape.fill(plate))
        .clipShape(shape)
        .overlay(shape.strokeBorder(isNext ? gold : gold.opacity(0.14), lineWidth: isNext ? 1.5 : 1))
        .shadow(color: isNext ? gold.opacity(0.25) : .clear, radius: 14)
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .opacity(shown ? 1 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(gate.rival.name), \(gate.film.title). \(gate.status)")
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
                Capsule().fill(Color.white.opacity(0.08))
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
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color(hex: 0x1C1714).opacity(0.96)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(gold.opacity(0.28), lineWidth: 1))
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
        }
        .padding(.trailing, 16)
        .padding(.top, 10)
        .accessibilityLabel("Close")
        .accessibilityIdentifier("throne-road-close")
    }
}
