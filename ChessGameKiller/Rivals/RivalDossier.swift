import SwiftUI

// The rivals over the top (Alex picked A "living gates" with C's danger meter and record,
// 2026-11-30, then took the good and bad tags back out): the road and the New game card show
// how dangerous each rival is, your record and crowns against him, his weather moving behind
// his face and his taunt.

/// Your record against one rival, from the games still saved.
struct RivalRecord: Equatable {
    let won: Int
    let lost: Int
    let drawn: Int

    /// Nil before a first finished game against him. Practice from a set-up position is no game of theirs.
    static func of(_ level: MatchController.Level, in games: [SavedGame]) -> RivalRecord? {
        let played = games.filter {
            $0.level == level.rawValue && !$0.isImported && !$0.isPractice && $0.result != .unfinished
        }
        guard !played.isEmpty else { return nil }
        let won = played.filter { $0.result == .win }.count
        let lost = played.filter { $0.result == .loss }.count
        return RivalRecord(won: won, lost: lost, drawn: played.count - won - lost)
    }

    /// "You 3 · Him 1", with the draws when there are some.
    var words: String {
        "You \(won) · Him \(lost)" + (drawn > 0 ? " · Drawn \(drawn)" : "")
    }

    var spoken: String {
        "You won \(won), he won \(lost)" + (drawn > 0 ? ", \(drawn) drawn" : "")
    }
}

/// How dangerous he is: five short red bars, as many lit as his strength.
struct RivalDangerMeter: View {
    let rival: Rival
    let dark: Bool
    var label = true

    var body: some View {
        let red = StoneInk.ruby.color(dark: dark)
        HStack(spacing: 3) {
            if label {
                Text("DANGER")
                    .font(.app(size: 9, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(dark ? Color.white.opacity(0.6) : Color.quiet)
                    // Always whole: squeezed in a full row it broke into "DANG" and "ER".
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.trailing, 2)
            }
            ForEach(0..<5, id: \.self) { index in
                Capsule()
                    .fill(index < rival.strength ? red : red.opacity(0.18))
                    .frame(width: 13, height: 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Danger \(rival.strength) of 5")
    }
}

/// A red wax seal pressed on a beaten rival's gate.
struct RivalWaxSeal: View {
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0xD4504A), Color(hex: 0x7B1B17)],
                                     center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.6))
            Circle().strokeBorder(Color(hex: 0xA8302B), lineWidth: size * 0.075).padding(size * 0.08)
            Text("WON")
                .font(.carved(fixed: size * 0.24))
                .foregroundStyle(Color(hex: 0xF7D9B0))
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
        .rotationEffect(.degrees(-12))
        .accessibilityLabel("Beaten")
    }
}

/// A slow shine that sweeps across the next gate every few seconds. Holds still with Reduce
/// Motion on, and in pictures.
struct GateShine: View {
    var still = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.weatherRests) private var rests

    /// One sweep in each stretch this long, in seconds.
    static let every: Double = 3.6

    var body: some View {
        let paused = still || rests || reduceMotion || scenePhase != .active
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let phase = paused ? 0.45 : (t.truncatingRemainder(dividingBy: Self.every)) / 1.6
            GeometryReader { geo in
                let band = geo.size.width * 0.35
                let left = -geo.size.width * 0.4 + CGFloat(min(phase, 1.2)) * geo.size.width * 1.4
                // Longer than the gate is tall: leaning, a band of the gate's own height showed its
                // cut corners as a hard slanted edge across the words.
                LinearGradient(stops: [.init(color: .clear, location: 0),
                                       .init(color: Color(hex: 0xF6DD9A).opacity(0.22), location: 0.5),
                                       .init(color: .clear, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: band, height: geo.size.height + band)
                    .rotationEffect(.degrees(18))
                    .position(x: left + band / 2, y: geo.size.height / 2)
                    .opacity(phase <= 1.2 ? 1 : 0)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Iron bars across a gate that is still locked.
struct GateChains: View {
    var body: some View {
        Canvas { context, size in
            var path = Path()
            var x: CGFloat = -size.height
            while x < size.width {
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 26
            }
            context.stroke(path, with: .color(.black.opacity(0.4)), lineWidth: 4)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One of his taunts, in his own letters (as on the game screen, RivalLetters): the Ashen King
/// in cold bone with a thin blood line, the rest in tarnished silver, with inks for a dark or a
/// light page. A different line each day.
struct RivalTauntLine: View {
    let level: MatchController.Level
    let dark: Bool
    var size: CGFloat = 17

    static func line(for level: MatchController.Level, on date: Date = .now) -> String {
        let lines = RivalTaunt.lines(for: level)
        guard !lines.isEmpty else { return "" }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        return lines[day % lines.count]
    }

    var body: some View {
        let voice = RivalLetters.Voice(level)
        let king = voice == .bone
        Text("\u{201C}\(Self.line(for: level))\u{201D}")
            .font(.custom("Cinzel-Bold", size: size - 1.5, relativeTo: .footnote))
            .tracking(0.5)
            .foregroundStyle(RivalLetters.ink(voice, dark: dark))
            .shadow(color: dark ? .black.opacity(0.9) : .clear, radius: 4)
            .lineLimit(2)
            .minimumScaleFactor(0.75)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, king ? 10 : 0)
            .overlay(alignment: .leading) {
                if king {
                    Capsule().fill(RivalLetters.blood(dark: dark)).frame(width: 3).padding(.vertical, 2)
                }
            }
    }
}

/// The rival's rank struck as a gold medal: his numeral over his rating.
struct RivalRankMedal: View {
    let numeral: String
    let elo: String
    var size: CGFloat = 58

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0xF6E2A6), Color(hex: 0xA8782F), Color(hex: 0x6E4A18)],
                                     center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.7))
            Circle().strokeBorder(Color(hex: 0xF3D99A), lineWidth: size * 0.05).padding(size * 0.04)
            VStack(spacing: 1) {
                Text(numeral).font(.carved(fixed: size * 0.31))
                // 9 points on the New game card: at 7 the King's "?" read as a comma.
                Text(elo == Rival.unknownElo ? "?" : elo.replacingOccurrences(of: "~", with: ""))
                    .font(.carved(fixed: size * (elo == Rival.unknownElo ? 0.21 : 0.155)))
                    .tracking(0.4)
            }
            .foregroundStyle(Color(hex: 0x3A2608))
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.3), radius: 5, y: 3)
        .accessibilityHidden(true)
    }
}
