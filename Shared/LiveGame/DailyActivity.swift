import ActivityKit
import SwiftUI

// Today's Move on the Lock Screen and in the Dynamic Island, until it's solved: one of the rivals
// dares you to find it (a different one each day), with the puzzle, your streak, the time until a
// new one, and the way in. The app starts it while today's
// move is still open and no game is on the Lock Screen, and ends it once the move is done
// (DailyActivityKeeper). Compiled into both the app and the widget extension.

/// What stays the same all day: the puzzle.
struct DailyActivityAttributes: ActivityAttributes, Equatable {
    /// Counted from 1 on October 1, 2026.
    var number: Int
    /// The position the solver sees.
    var fen: String
    var solverIsWhite: Bool
    /// "Mate in 2", "Find the win".
    var title: String
    /// "White to play".
    var side: String
    /// The next midnight, when a new move arrives.
    var resets: Date

    struct ContentState: Codable, Hashable {
        /// Days in a row, counting today once it's done.
        var streak: Int
    }

    /// Opens Today's Move.
    static let link = URL(string: "chessgamekiller://daily")!
}

extension DailyActivityAttributes {
    init(puzzle: DailyPuzzle, resets: Date) {
        let words = ["zero", "one", "two", "three", "four", "five"]
        let title: String
        if let mate = puzzle.mateIn {
            title = mate == 1 ? "Mate in one" : "Mate in \(words[mate])"
        } else {
            title = "Find the win"
        }
        self.init(number: puzzle.number, fen: puzzle.shownFEN, solverIsWhite: puzzle.solverIsWhite,
                  title: title, side: puzzle.solverIsWhite ? "White to play" : "Black to play", resets: resets)
    }
}

/// The streak's flame and count, in gold.
struct DailyActivityStreak: View {
    let streak: Int
    var size: CGFloat = 12

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "flame.fill")
                .font(.system(size: size, weight: .semibold))
            Text("\(streak)")
                .font(.app(size: size + 1, weight: .semibold).monospacedDigit())
        }
        .foregroundStyle(LiveGamePalette.gold)
    }
}

/// Who dares you to solve today's move: one of the six rivals, a different one each day
/// (Alex, 2027-01-01: "The Dare", with "additional rivals in there, not just the Ashen King. It
/// can rotate"). Each brings his face, his light and a line in his own voice. The widget can't
/// see the app's `Rival`, so the little it needs lives here, weakest first.
struct DailyDare: Equatable {
    /// "THE ASHEN KING".
    let name: String
    /// His face as Home shows it (the still from his welcome film, cut square, HomeRivalFrame),
    /// small in DareFaces.xcassets beside this file, so the Lock Screen draws it.
    let face: String
    /// Said in his voice; each fits two lines.
    let lines: [String]
    /// What the button says.
    let button: String
    /// The light round his face, and the sparks in the air.
    let glow: UInt32
    let spark: UInt32

    static let all: [DailyDare] = [
        DailyDare(name: "THE APPRENTICE", face: "dare-face-600s",
                  lines: ["I couldn't solve this one. Can you?", "I've been stuck on it all night.",
                          "I hid the answer. Sort of.", "Is there a trick? I can't see it."],
                  button: "HELP HIM", glow: 0x4A2E12, spark: 0xFFC27A),
        DailyDare(name: "THE CUB", face: "dare-face-1000s",
                  lines: ["Small teeth found it first.", "The answer is in the dark. Hungry?",
                          "Mother solved it. You won't.", "I smell a win. Do you?"],
                  button: "PROVE HIM WRONG", glow: 0x4A2A0E, spark: 0xFFA94D),
        DailyDare(name: "THE HUNTER", face: "dare-face-1200s",
                  lines: ["The trail is there. You'll miss it.", "I found it by moonlight.",
                          "One move. I'm watching you look.", "You walked right past it."],
                  button: "PROVE HIM WRONG", glow: 0x16331F, spark: 0xB8E07A),
        DailyDare(name: "THE BERSERKER", face: "dare-face-1600s",
                  lines: ["Break it, or I break you.", "One blow wins. Swing, coward.",
                          "Even I found it. Can you?", "Stop thinking. Strike."],
                  button: "PROVE HIM WRONG", glow: 0x4F0E0C, spark: 0xFF6A3D),
        DailyDare(name: "THE LIONHEART", face: "dare-face-2000s",
                  lines: ["Kings solve this. Peasants stare.", "Kneel, or find the move.",
                          "The crown sees it. Do you?", "I solved it before breakfast."],
                  button: "PROVE HIM WRONG", glow: 0x47300C, spark: 0xFFD37A),
        DailyDare(name: "THE ASHEN KING", face: "dare-face-masters",
                  lines: ["You will not find it.", "I solved this before you were born.",
                          "Stare all day. It won't help.", "Go on. Disappoint me."],
                  button: "PROVE HIM WRONG", glow: 0x4A1410, spark: 0xFF9A4D),
    ]

    /// Today's rival and his line, from the puzzle's number: the six take turns day by day,
    /// and each says a new line every time his turn comes round.
    static func of(number: Int) -> (dare: DailyDare, line: String) {
        let day = max(number, 0)
        let dare = all[day % all.count]
        return (dare, dare.lines[(day / all.count) % dare.lines.count])
    }
}

/// The rival's face in Home's gold frame (HomeRivalFrame): the still cut square on his face.
struct DailyDareFace: View {
    let dare: DailyDare
    let side: CGFloat

    var body: some View {
        let pad = side * 0.055
        Image(dare.face)
            .resizable()
            .interpolation(.high)
            .frame(width: side - 2 * pad, height: side - 2 * pad)
            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            .padding(pad)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(LinearGradient(stops: [.init(color: LiveGamePalette.color(0xF3D99A), location: 0),
                                                 .init(color: LiveGamePalette.color(0x9C6B2C), location: 0.45),
                                                 .init(color: LiveGamePalette.color(0xE9C47C), location: 0.7),
                                                 .init(color: LiveGamePalette.color(0x7E5520), location: 1)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .accessibilityHidden(true)
    }
}

/// The Lock Screen card: the rival's dare (Alex picked "I. The Dare", 2027-01-01). His face in
/// his own light with sparks in the air, his name carved, his line in Cormorant's italic, the
/// puzzle small in the corner, and a button that dares you back. At most 160 points tall, as
/// iOS allows.
struct DailyActivityLockView: View {
    let puzzle: DailyActivityAttributes
    let state: DailyActivityAttributes.ContentState

    /// The sparks, where they hang over the card (fractions of its size) and how big.
    private static let sparks: [(x: CGFloat, y: CGFloat, size: CGFloat)] = [
        (0.22, 0.80, 2.4), (0.31, 0.64, 1.8), (0.17, 0.30, 1.5), (0.38, 0.88, 2.0),
        (0.08, 0.60, 1.5), (0.27, 0.14, 1.8), (0.34, 0.40, 1.2), (0.05, 0.85, 1.2),
    ]

    var body: some View {
        let today = DailyDare.of(number: puzzle.number)
        let dare = today.dare
        let line = today.line
        let spark = LiveGamePalette.color(dare.spark)
        HStack(alignment: .center, spacing: 12) {
            DailyDareFace(dare: dare, side: 112)
                .shadow(color: .black.opacity(0.85), radius: 8, y: 5)
                .shadow(color: spark.opacity(0.3), radius: 12)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(dare.name)
                            .font(.custom("Cinzel-Bold", fixedSize: 9.5))
                            .tracking(2.2)
                            .foregroundStyle(Self.bone)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text("\u{201C}\(line)\u{201D}")
                            .font(.custom("CormorantGaramond-MediumItalic", fixedSize: 23))
                            .foregroundStyle(Self.bone)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    LiveGameBoard(fen: puzzle.fen, flipped: !puzzle.solverIsWhite, corner: 4)
                        .frame(width: 52, height: 52)
                        .shadow(color: .black.opacity(0.8), radius: 6, y: 3)
                }
                Text("\(puzzle.side) · \(puzzle.title.lowercased())")
                    .font(.app(size: 11))
                    .foregroundStyle(Self.bone.opacity(0.78))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.top, 5)
                Spacer(minLength: 4)
                HStack(alignment: .bottom, spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        if state.streak > 0 {
                            DailyActivityStreak(streak: state.streak, size: 11)
                        }
                        Text(timerInterval: Date.now...max(puzzle.resets, Date.now), countsDown: true)
                            .font(.app(size: 10.5).monospacedDigit())
                            .foregroundStyle(Self.bone.opacity(0.5))
                            .frame(maxWidth: 56, alignment: .leading)
                    }
                    Spacer(minLength: 0)
                    button(dare)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(height: 128)
        .padding(.vertical, 14)
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .background { backdrop(dare) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(dare.name.capitalized) dares you: \(line) Today's move, \(puzzle.side), \(puzzle.title).")
    }

    /// A hex color made darker (under 1) or lighter (over 1). Color.mix waits for iOS 18.
    static func shade(_ hex: UInt32, _ factor: Double) -> Color {
        func part(_ shift: UInt32) -> Double { min(1, Double((hex >> shift) & 0xFF) / 255 * factor) }
        return Color(red: part(16), green: part(8), blue: part(0))
    }

    /// Cold bone, the rivals' letters (RivalLetters).
    static let bone = Color(red: 0.937, green: 0.918, blue: 0.878)

    /// His light behind his face, fading to night, with the sparks over it.
    private func backdrop(_ dare: DailyDare) -> some View {
        let glow = LiveGamePalette.color(dare.glow)
        let spark = LiveGamePalette.color(dare.spark)
        return GeometryReader { geo in
            ZStack {
                RadialGradient(colors: [glow, Self.shade(dare.glow, 0.38), Color(red: 0.043, green: 0.031, blue: 0.031)],
                               center: UnitPoint(x: 0.14, y: 0.5), startRadius: 0, endRadius: geo.size.width * 0.72)
                ForEach(0..<Self.sparks.count, id: \.self) { index in
                    let dot = Self.sparks[index]
                    Circle()
                        .fill(spark)
                        .frame(width: dot.size, height: dot.size)
                        .shadow(color: spark, radius: 2)
                        .position(x: geo.size.width * dot.x, y: geo.size.height * dot.y)
                }
            }
        }
    }

    /// The button that dares you back, in carved gold on his dark light.
    private func button(_ dare: DailyDare) -> some View {
        return Link(destination: DailyActivityAttributes.link) {
            Text(dare.button)
                .font(.custom("Cinzel-Bold", fixedSize: 9.5))
                .tracking(1.5)
                .foregroundStyle(Color(red: 0.957, green: 0.875, blue: 0.667))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background {
                    Capsule().fill(LinearGradient(colors: [Self.shade(dare.glow, 1.12), Self.shade(dare.glow, 0.55)],
                                                  startPoint: .top, endPoint: .bottom))
                }
                .overlay { Capsule().strokeBorder(LiveGamePalette.gold, lineWidth: 1) }
                .shadow(color: LiveGamePalette.color(dare.spark).opacity(0.35), radius: 7)
        }
    }
}

/// The Dynamic Island.
enum DailyActivityIsland {
    struct Leading: View {
        let puzzle: DailyActivityAttributes

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Text("Today's Move")
                    .font(.app(.subheadline, weight: .semibold))
                    .foregroundStyle(LiveGamePalette.gold)
                Text(puzzle.side)
                    .font(.app(.caption))
                    .foregroundStyle(LiveGamePalette.ink2)
            }
            .lineLimit(1)
            .padding(.leading, 4)
        }
    }

    struct Trailing: View {
        let state: DailyActivityAttributes.ContentState

        var body: some View {
            DailyActivityStreak(streak: state.streak, size: 17)
                .padding(.trailing, 4)
        }
    }

    /// Opened out: the day's rival and his dare, the puzzle, and Solve.
    struct Bottom: View {
        let puzzle: DailyActivityAttributes

        var body: some View {
            let today = DailyDare.of(number: puzzle.number)
            let dare = today.dare
            let line = today.line
            HStack(spacing: 10) {
                DailyDareFace(dare: dare, side: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(dare.name)
                        .font(.custom("Cinzel-Bold", fixedSize: 8.5))
                        .tracking(1.8)
                        .foregroundStyle(DailyActivityLockView.bone.opacity(0.8))
                    Text("\u{201C}\(line)\u{201D}")
                        .font(.custom("CormorantGaramond-MediumItalic", fixedSize: 18))
                        .foregroundStyle(DailyActivityLockView.bone)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                LiveGameBoard(fen: puzzle.fen, flipped: !puzzle.solverIsWhite, corner: 4)
                    .frame(width: 44, height: 44)
                LiveGameButton(title: "Solve", url: DailyActivityAttributes.link, fill: LiveGamePalette.gold, inset: 12)
            }
            .padding(.top, 6)
        }
    }

    /// Folded up, left of the camera: the flame.
    struct CompactLeading: View {
        var body: some View {
            Image(systemName: "flame.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(LiveGamePalette.gold)
        }
    }

    /// Folded up, right of the camera: the streak.
    struct CompactTrailing: View {
        let state: DailyActivityAttributes.ContentState

        var body: some View {
            Text("\(state.streak)")
                .font(.app(size: 14, weight: .semibold).monospacedDigit())
                .foregroundStyle(LiveGamePalette.gold)
        }
    }
}
