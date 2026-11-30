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

    private func gateRow(_ gate: ThroneRoad.Gate) -> some View {
        let locked: Bool = { if case .locked = gate.state { return true } else { return false } }()
        return ZStack(alignment: .leading) {
            // The rival's film still, fading into the night from the left so the words stand clear.
            if let still = gate.film.cardImage {
                Image(uiImage: still)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 150)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .clipped()
                    .saturation(locked ? 0.2 : 1)
                    .opacity(locked ? 0.45 : 0.9)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0.05),
                                                 .init(color: .black, location: 0.55)],
                                         startPoint: .leading, endPoint: .trailing))
                    .accessibilityHidden(true)
            }
            HStack(alignment: .center, spacing: 14) {
                medallion(gate, locked: locked)
                VStack(alignment: .leading, spacing: 3) {
                    Text(gate.rival.name)
                        .font(.display(size: 21, weight: .medium))
                        .foregroundStyle(ink.opacity(locked ? 0.7 : 1))
                    Text(gate.film.title.uppercased())
                        .font(.carved(10))
                        .tracking(1.6)
                        .foregroundStyle(gold.opacity(locked ? 0.55 : 0.9))
                    Text(gate.status)
                        .font(.app(size: 13, weight: gate.state == .next ? .semibold : .regular))
                        .foregroundStyle(gate.state == .next ? gold : ink.opacity(0.72))
                        .lineLimit(2)
                        .padding(.top, 1)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 22)
        }
        .frame(height: 150)
        .background(alignment: .leading) { roadLine(solid: gate.state == .beaten || gate.state == .next) }
        .opacity(shown ? 1 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(gate.rival.name), \(gate.film.title). \(gate.status)")
    }

    /// The rival's coin on the road: a gold rim round the next gate, a seal once beaten, a lock while shut.
    private func medallion(_ gate: ThroneRoad.Gate, locked: Bool) -> some View {
        RivalCoin(rival: gate.rival, size: gate.state == .next ? 58 : 50)
            .saturation(locked ? 0 : 1)
            .opacity(locked ? 0.6 : 1)
            .overlay {
                if gate.state == .next {
                    Circle().strokeBorder(gold, lineWidth: 2).padding(-4)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if gate.state == .beaten {
                    seal("checkmark", fill: gold, ink: Polish.onMetal)
                } else if locked {
                    seal("lock.fill", fill: Color(hex: 0x2A2420), ink: ink.opacity(0.8))
                }
            }
            .frame(width: 62, height: 62)
    }

    private func seal(_ symbol: String, fill: Color, ink: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(ink)
            .frame(width: 19, height: 19)
            .background(Circle().fill(fill))
            .overlay(Circle().strokeBorder(Color.black.opacity(0.35), lineWidth: 1))
            .offset(x: 2, y: 2)
    }

    /// The road itself, behind the coins: gold where you have walked, a dotted thread ahead.
    private func roadLine(solid: Bool) -> some View {
        Group {
            if solid {
                Rectangle().fill(gold.opacity(0.75)).frame(width: 2)
            } else {
                RoadThread().stroke(gold.opacity(0.4), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 7]))
                    .frame(width: 2)
            }
        }
        .padding(.leading, 22 + 30)
        .accessibilityHidden(true)
    }

    /// You, standing on the road just under your next gate.
    private var youMark: some View {
        HStack(spacing: 12) {
            Image(systemName: "crown.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(gold)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color(hex: 0x1A1410)))
                .overlay(Circle().strokeBorder(gold, lineWidth: 1.5))
                .padding(.leading, 11)
            Text("You · \(rating.map { $0.formatted(.number) } ?? "New")")
                .font(.app(size: 14, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Polish.onMetal)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background { PolishedFill(shape: Capsule()).environment(\.polishMetal, nil) }
            Spacer()
        }
        .padding(.leading, 22)
        .frame(height: 56)
        .background(alignment: .leading) { roadLine(solid: true) }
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

/// A straight line down the middle of its frame.
private struct RoadThread: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return path
    }
}
