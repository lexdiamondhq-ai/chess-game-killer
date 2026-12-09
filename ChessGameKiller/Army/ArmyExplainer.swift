import ChessKit
import SwiftUI

/// What the army is, in three still cards that Leo reads out (Alex, 2026-12-09: "it's difficult
/// to understand what they even are"; picked three free cards over a film). It shows once, the
/// first time a finished game hands the player something from the army, and the army page's menu
/// shows it again (How the army works).
enum ArmyExplainer {
    static let key = "armyExplainerSeen"

    struct Page: Equatable {
        let title: String
        /// What the card says, and what Leo reads. Keep in step with ARMY_LINES in
        /// scripts/training/make_narration.py, which records them.
        let line: String
    }

    static let pages = [
        Page(title: "Your army",
             line: "Your sixteen pieces are your army. Each one remembers every game it plays."),
        Page(title: "Piece of the Match",
             line: "Win with them and they earn XP. After each game, the piece that did the most is your Piece of the Match."),
        Page(title: "Recruit to Legend",
             line: "With enough XP, a piece earns a name. Then a battle scar. Then a gold name."),
    ]

    /// Once, the first time the army hands something over. Never in tests or CI's pictures.
    static func shouldShow(_ defaults: UserDefaults = .standard, underTest: Bool = Welcome.isUnderTest) -> Bool {
        guard !underTest, defaults.string(forKey: "showcase") == nil,
              defaults.string(forKey: "showcaseOpen") == nil else { return false }
        return !defaults.bool(forKey: key)
    }

    static func markSeen(_ defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: key)
    }
}

/// The three cards, one at a time: a picture, a carved title and one plain line, read by the coach.
struct ArmyExplainerView: View {
    let theme: BoardTheme
    let color: Piece.Color
    /// The card to start on; CI's pictures draw each one.
    var startPage = 0
    /// Leo reads each card. Off in CI's pictures.
    var speaks = true
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    private var gold: Color { ArmyRank.gold }
    private var isLast: Bool { page == ArmyExplainer.pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Skip") { finish() }
                    .font(.app(.subheadline, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .opacity(isLast ? 0 : 1)
                    .accessibilityHidden(isLast)
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)

            TabView(selection: $page) {
                ForEach(ArmyExplainer.pages.indices, id: \.self) { index in
                    card(index).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            dots.padding(.bottom, 18)
            Button {
                if isLast { finish() } else { withAnimation(.snappy) { page += 1 } }
            } label: {
                Text(isLast ? "Got it" : "Next")
                    .font(.app(.headline, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(gold, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 28)
            .padding(.bottom, 26)
        }
        .background {
            ZStack {
                Color(red: 0.07, green: 0.06, blue: 0.05)
                RadialGradient(colors: [gold.opacity(0.22), .clear], center: .init(x: 0.5, y: 0.34),
                               startRadius: 10, endRadius: 320)
            }
            .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
        .onAppear {
            page = startPage
            if speaks { CoachVoice.shared.beginLesson() }
        }
        .onDisappear {
            ArmyExplainer.markSeen()
            if speaks { CoachVoice.shared.endLesson() }
        }
        .task(id: page) {
            guard speaks else { return }
            await CoachVoice.shared.say(ArmyExplainer.pages[page].line)
        }
    }

    private func finish() {
        ArmyExplainer.markSeen()
        dismiss()
    }

    private func card(_ index: Int) -> some View {
        let item = ArmyExplainer.pages[index]
        return VStack(spacing: 22) {
            Spacer(minLength: 0)
            art(index)
                .frame(height: 210)
            Text(item.title.uppercased())
                .font(.carved(24, relativeTo: .title2))
                .tracking(1.5)
                .foregroundStyle(gold)
                .multilineTextAlignment(.center)
            Text(item.line)
                .font(.app(.title3, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 30)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func art(_ index: Int) -> some View {
        switch index {
        case 0:
            // The whole army: the back rank, and the pawns in front of it.
            VStack(spacing: -6) {
                pieces([.pawn, .pawn, .pawn, .pawn, .pawn, .pawn, .pawn, .pawn], size: 34)
                pieces([.rook, .knight, .bishop, .queen, .king, .bishop, .knight, .rook], size: 40)
            }
        case 1:
            // One piece steps out, with what the game earned it.
            VStack(spacing: 10) {
                PieceImage(piece: Piece(.knight, color: color, square: .a1), theme: theme, size: 120)
                    .shadow(color: gold.opacity(0.45), radius: 24)
                Text("+15 XP")
                    .font(.app(.subheadline, weight: .semibold).monospacedDigit())
                    .foregroundStyle(gold)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .overlay(Capsule().stroke(gold.opacity(0.6), lineWidth: 1))
            }
        default:
            // The same knight at each rank: plain, named, scarred, then named in gold.
            HStack(alignment: .bottom, spacing: 10) {
                rank("Recruit", name: nil, heirloom: nil, size: 52)
                rank("Veteran", name: "Halcyon", heirloom: nil, size: 60)
                rank("Elite", name: "Halcyon", heirloom: Heirloom(seams: 1, seed: 7), size: 68)
                rank("Legend", name: "Halcyon", heirloom: Heirloom(seams: 2, notches: 3, patina: 0.8, seed: 7),
                     size: 78, golden: true)
            }
        }
    }

    private func pieces(_ kinds: [Piece.Kind], size: CGFloat) -> some View {
        HStack(spacing: -4) {
            ForEach(kinds.indices, id: \.self) { index in
                PieceImage(piece: Piece(kinds[index], color: color, square: .a1), theme: theme, size: size)
            }
        }
        .shadow(color: gold.opacity(0.3), radius: 16)
    }

    private func rank(_ title: String, name: String?, heirloom: Heirloom?, size: CGFloat,
                      golden: Bool = false) -> some View {
        VStack(spacing: 6) {
            PieceImage(piece: Piece(.knight, color: color, square: .a1), theme: theme, size: size, heirloom: heirloom)
                .shadow(color: gold.opacity(golden ? 0.6 : 0.2), radius: golden ? 18 : 8)
            Text(name ?? " ")
                .font(.carved(11))
                .foregroundStyle(golden ? gold : .white.opacity(0.85))
            Text(title)
                .font(.app(.caption2, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(.white.opacity(0.55))
        }
        .frame(width: 74)
    }

    private var dots: some View {
        HStack(spacing: 8) {
            ForEach(ArmyExplainer.pages.indices, id: \.self) { index in
                Capsule()
                    .fill(index == page ? gold : .white.opacity(0.25))
                    .frame(width: index == page ? 18 : 7, height: 7)
            }
        }
        .animation(.snappy, value: page)
        .accessibilityHidden(true)
    }
}
