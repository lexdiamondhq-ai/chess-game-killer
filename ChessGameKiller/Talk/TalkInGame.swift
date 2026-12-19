import ChessKit
import SwiftUI

// Talk it through during a game: a row in the open coach, and a hold on the closed orb. The game
// waits under it like under any screen over the board (the clock holds, the rival's engine work
// stops and picks up after), an answer counts as help like Undo, Leo never names the best move, and
// Play makes the checked move as the player's own, graded like one made on the board.

extension MatchController {
    /// The player's turn in a game still on, with no pawn waiting to promote. Never against
    /// the Ashen King, who allows no help of any kind (`Level.allowsHelp`).
    var canTalkItThrough: Bool {
        setup.level.allowsHelp && !isOver && game.isHumanTurn && game.pendingPromotion == nil
    }

    /// A talk about the position on the board, for the side to move. Nil when it isn't their turn.
    func talkSession() -> TalkSession? {
        guard canTalkItThrough else { return nil }
        let last = game.lastPlayed?.uci ?? game.lastMove.map { $0.from.notation + $0.to.notation }
        let session = TalkSession(fen: game.fen, player: game.sideToMove, context: .game, reveal: false,
                                  lastMove: last)
        session.onSend = { [weak self] in self?.markAssisted() }
        return session
    }

    /// Talking it through would count as help: the game is under way and has had none yet.
    var talkCountsAsHelp: Bool { isUnderway && !wasAssisted }
}

/// The way into Talk it through from the open coach: Leo's microphone, and what it does.
struct TalkEntryRow: View {
    let theme: BoardTheme
    /// Say that a talk counts as help, like Undo.
    let countsAsHelp: Bool
    let open: () -> Void

    private var detail: String {
        countsAsHelp
            ? "Tell \(Coach.current.name) your plan. \(Coach.current.subjectCapitalized) checks every part. Counts as help, like Undo."
            : "Tell \(Coach.current.name) your plan. \(Coach.current.subjectCapitalized) checks every part."
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        Button(action: open) {
            HStack(spacing: 12) {
                TalkMic(theme: theme)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Talk it through")
                        .font(.app(.subheadline, weight: .semibold))
                        .foregroundStyle(Color.primary)
                    Text(detail)
                        .font(.app(.footnote))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.app(.footnote, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background {
                shape
                    .fill(Color.primary.opacity(theme.isDark ? 0.05 : 0.04))
                    .overlay { PolishedEdge(shape: shape, edge: .well, dark: theme.isDark) }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Talk it through")
        .accessibilityHint(detail)
    }
}

/// Leo's microphone: the talk button of the Talk screen, in small. It marks every way into
/// Talk it through, in the coach and on a training puzzle.
struct TalkMic: View {
    let theme: BoardTheme

    @ScaledMetric(relativeTo: .subheadline) private var scaled: CGFloat = 34
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let accent: Color = theme.accent ?? .accentColor
        let side: CGFloat = min(max(scaled, 30), 42)
        // On the gold pages the disc is cut from the main button's metal, not a flat accent.
        // A board with its own metal (Neon, Sculpted, a rival's) keeps its own lit disc: this mic
        // also sits in the coach on the game screen.
        let gilded: Bool = theme.screenTone != nil && theme.polishMetal == nil
        let glowing: Bool = theme.glows && !gilded
        let shade: Color = gilded ? Polish.cast(dark: scheme == .dark) : accent.opacity(theme.glows ? 0.55 : 0.25)
        ZStack {
            if gilded {
                PolishedFill(shape: Circle(), quiet: true)
            } else {
                Circle()
                    .fill(LinearGradient(colors: [accent, accent.opacity(0.8)], startPoint: .top, endPoint: .bottom))
                Circle()
                    .strokeBorder(Color.white.opacity(0.3), lineWidth: 0.75)
            }
            Image(systemName: "mic.fill")
                .font(.system(size: side * 0.42, weight: .semibold))
                .foregroundStyle(gilded ? Polish.onMetal : Color.black.opacity(0.85))
        }
        .frame(width: side, height: side)
        .shadow(color: shade, radius: glowing ? 8 : 3, y: glowing ? 0 : 1)
        .accessibilityHidden(true)
    }
}
