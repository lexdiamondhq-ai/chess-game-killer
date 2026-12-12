import ChessKit
import SwiftUI

/// Coach Leo's line in the coach bar during a game: the pattern behind the
/// last move, with ways to try again or watch the lesson that teaches it.
struct GameCoachRow: View {
    let coach: GameCoach
    let store: TrainingStore
    let match: MatchController
    let theme: BoardTheme

    /// True when the row has something to show: a tip, a second try, or saved mistakes after the game.
    static func hasContent(coach: GameCoach, match: MatchController) -> Bool {
        coach.retrying != nil || coach.moment != nil || (match.isOver && coach.savedThisGame > 0)
    }

    var body: some View {
        Group {
            if let retry = coach.retrying {
                line(title: "Your turn again", detail: "Find something better than \(sanOf(retry)).",
                     tint: TrainingColor.yellow.boardColor(on: theme)) { EmptyView() }
            } else if match.isOver, coach.savedThisGame > 0 {
                // At the end of a game the way into practice comes first: it's what the game was for.
                practicePill
            } else if let moment = coach.moment {
                momentView(moment)
            }
        }
        .animation(.snappy(duration: 0.3), value: coach.moment)
        .animation(.snappy(duration: 0.3), value: coach.retrying)
    }

    /// The end of a game's one slim pink pill: the count, and Practice at its end
    /// (Alex's pick A for the game-over card, 2026-11-24). The whole pill is the button.
    private var practicePill: some View {
        // The game screen is always dark, whatever the home's tone: the bright set, as on a board.
        let pink = TrainingColor.pink.boardColor(on: theme)
        let accent = theme.homeMetalAccent
        let count = coach.savedThisGame
        return Button {
            coach.practiceMistakes(store: store)
        } label: {
            HStack(spacing: 12) {
                CoachAvatar(theme: theme, size: 32, tint: pink)
                VStack(alignment: .leading, spacing: 1) {
                    Text(count == 1 ? "1 position to practice" : "\(count) positions to practice")
                        .font(.app(.subheadline, weight: .bold))
                        .foregroundStyle(pink)
                    Text("Saved for a second try")
                        .font(.app(.caption))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                HStack(spacing: 3) {
                    Text("Practice")
                    Image(systemName: "chevron.right").font(.app(.caption2, weight: .bold))
                }
                .font(.app(.subheadline, weight: .bold))
                .foregroundStyle(accent)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(pink.opacity(theme.screenIsDark ? 0.10 : 0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(pink.opacity(0.3), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(count == 1 ? "1 position to practice" : "\(count) positions to practice")
        .accessibilityHint("Practice the moments that cost you")
    }

    private func momentView(_ moment: CoachMoment) -> some View {
        let tint = moment.isPraise ? TrainingColor.green.boardColor(on: theme) : TrainingColor.orange.boardColor(on: theme)
        let lesson = coach.lesson(for: moment, in: store.library)
        return line(title: moment.title, detail: moment.detail, tint: tint) {
            if !moment.isPraise, match.canUndo {
                smallButton("Try again", symbol: "arrow.uturn.backward") {
                    withAnimation(.snappy(duration: 0.22)) { coach.tryAgain(in: match) }
                }
            }
            if let lesson, !moment.isPraise || !store.isDone(lesson.id) {
                smallButton("Watch lesson", symbol: "play.rectangle.fill") {
                    coach.watchLesson(for: moment, store: store)
                }
            }
        }
        .id(moment.id)
        .transition(.push(from: .bottom))
    }

    private func line<Buttons: View>(title: String, detail: String, tint: Color,
                                     @ViewBuilder buttons: () -> Buttons) -> some View {
        HStack(alignment: .top, spacing: 12) {
            CoachAvatar(theme: theme, size: 38, tint: tint)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.app(.subheadline, weight: .bold))
                    .foregroundStyle(tint)
                Text(detail)
                    .font(.app(.footnote))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    buttons()
                }
                .padding(.top, 3)
            }
            Spacer(minLength: 0)
            if coach.moment != nil {
                Button {
                    withAnimation(.snappy) { coach.dismiss() }
                } label: {
                    Image(systemName: "xmark")
                        .font(.app(.caption2, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Color.secondary.opacity(0.14), in: Circle())
                        // A full 44 pt to tap, without moving anything around it.
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .padding(-10)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss")
            }
        }
        .padding(.top, 10)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.secondary.opacity(theme.screenIsDark ? 0.25 : 0.15))
                .frame(height: 0.5)
        }
        .accessibilityElement(children: .contain)
    }

    private func smallButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        let accent = theme.homeMetalAccent
        return Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.app(.caption, weight: .bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .foregroundStyle(accent)
                .background(accent.opacity(theme.screenIsDark ? 0.16 : 0.12), in: Capsule())
                .overlay {
                    if theme.screenIsDark {
                        Capsule().strokeBorder(accent.opacity(0.4), lineWidth: 1)
                    }
                }
                // A full 44 pt to tap, without making the row taller.
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .padding(.vertical, -8)
        }
        .buttonStyle(.plain)
    }

    private func sanOf(_ moment: CoachMoment) -> String {
        Notation.san(of: moment.played, fen: moment.fen) ?? "your last move"
    }
}

/// "Think" in the coach orb's row of round buttons: the Traffic Light, for the
/// position on the board. Drawn like the orb's other buttons, with the three lights as its icon.
struct ThinkActionButton: View {
    let match: MatchController
    let theme: BoardTheme
    @State private var showing = false
    @Environment(\.isEnabled) private var isEnabled

    private var canThink: Bool { !match.isOver && match.game.isHumanTurn }

    var body: some View {
        Button {
            showing = true
        } label: {
            VStack(spacing: 5) {
                TrafficLightDots(theme: theme, size: 7, bright: true)
                    .frame(width: 44, height: 44)
                    .background(Color.primary.opacity(theme.screenIsDark ? 0.07 : 0.05), in: Circle())
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.11), lineWidth: 1))
                Text("Think")
                    .font(.app(.caption2, weight: .semibold))
                // Beside Talk it through, which counts as help: this one never does
                // (Alex's pick 12A, screen review 2026-11-19).
                Text("Free")
                    .font(.app(.caption2))
                    .foregroundStyle(.secondary)
                    .padding(.top, -4)
            }
            .foregroundStyle(Color.primary.opacity(0.85))
            .frame(maxWidth: .infinity)
            .opacity(isEnabled && canThink ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .disabled(!canThink)
        .accessibilityLabel("Think with me")
        .accessibilityHint("Walks through the three questions to ask before you move. Free: it doesn't count as help.")
        .sheet(isPresented: $showing) {
            ThinkWithMeSheet(fen: match.game.fen, lastMove: match.game.lastMove, theme: theme)
                .keepsPhoneUpright("think")
        }
    }
}

/// Little Leo on the closed coach orb: he has a tip about the last move. Open the orb to read it.
struct CoachOrbBadge: View {
    let moment: CoachMoment
    let theme: BoardTheme

    var body: some View {
        let tint = moment.isPraise ? TrainingColor.green.boardColor(on: theme) : TrainingColor.orange.boardColor(on: theme)
        CoachAvatar(theme: theme, size: 26, tint: tint)
            .accessibilityElement()
            .accessibilityLabel(moment.isPraise ? "\(Coach.current.title) liked that move" : "\(Coach.current.title) has a tip")
    }
}

/// The Traffic Light, worked through for the position on the board.
struct ThinkWithMeSheet: View {
    let fen: String
    let lastMove: LastMove?
    let theme: BoardTheme
    @Environment(TrainingStore.self) private var store: TrainingStore?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let scan = TrafficLightScan(fen: fen, lastMove: lastMove)
        let habit = store?.library?.course.habit ?? []
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        CoachAvatar(theme: theme, size: 48)
                        Text("Before you move, ask three questions. Here's what I see.")
                            .font(.app(.subheadline, weight: .medium))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let scan {
                        light(.red, title: habit.first?.question ?? "What are they threatening?", lines: scan.red)
                        light(.yellow, title: habit.dropFirst().first?.question ?? "Any checks, captures or attacks?", lines: scan.yellow)
                        light(.green, title: habit.dropFirst(2).first?.question ?? "Is my move safe?", lines: scan.green)
                    }
                }
                .padding(20)
            }
            .navigationTitle("Think with me")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Got it") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground {
            TrainingBackdrop(theme: theme)
        }
        .tint(theme.trainingAccent)
        .screenScheme(theme)
    }

    /// Red breathes first, then yellow, then green: the order the questions are asked in.
    private func breathDelay(_ color: TrainingColor) -> Double {
        switch color {
        case .red: return 0.3
        case .yellow: return 0.72
        default: return 1.14
        }
    }

    private func light(_ color: TrainingColor, title: String, lines: [String]) -> some View {
        let tint = color.color(on: theme)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                FiberJewel(color: tint, size: 14, breath: theme.glows ? breathDelay(color) : nil)
                Text(title)
                    .font(.app(.headline))
            }
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .font(.app(.subheadline))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 24)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .trainingCard(theme, tint: tint, cornerRadius: 18)
    }
}
