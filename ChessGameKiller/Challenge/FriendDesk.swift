import SwiftUI
import UIKit

// The Writing Desk under a game against a person (Alex's pick L2 "Seals and Gold", 2026-12-03):
// a calm page above for looking, and a dark leather desk below for touching. A game with no
// clock feels like letters, so the friend's chat arrives as a small letter with a wax seal, a
// gold quill sits beside whoever has to move, and a thin stream of gold runs along the desk's
// edge toward them.

// MARK: - The desk

/// The leather desk: deep espresso with a soft top light, a gilded top edge and the gold stream.
struct FriendDeskPanel: View {
    /// Whose move it is, seen from the desk: the friend's (the light runs up, toward the board),
    /// yours (it pools on the desk), or nobody's (between games).
    let turn: FriendDeskTurn

    private static let radius: CGFloat = 30

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: Self.radius, topTrailingRadius: Self.radius,
                                           style: .continuous)
        shape
            .fill(LinearGradient(colors: [Color(hex: 0x33251A), Color(hex: 0x21170F), Color(hex: 0x150E08)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay {
                // A faint grain of leather, light from the top left.
                shape.fill(RadialGradient(colors: [Color.white.opacity(0.07), .clear],
                                          center: UnitPoint(x: 0.2, y: 0), startRadius: 0, endRadius: 420))
            }
            .overlay(alignment: .top) {
                // Your move: the gold pools on the desk.
                LinearGradient(colors: [Polish.goldBase(dark: true).opacity(turn == .mine ? 0.22 : 0), .clear],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 70)
                    .clipShape(shape)
                    .animation(.easeInOut(duration: 0.6), value: turn)
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [Polish.goldCatch(dark: true).opacity(0.9),
                                                           Polish.goldDeep(dark: true).opacity(0.5),
                                                           Color.clear],
                                                  startPoint: .top, endPoint: .bottom),
                                   lineWidth: 1.2)
            }
            .overlay(alignment: .top) {
                FriendGoldStream(turn: turn)
                    .padding(.horizontal, Self.radius * 0.8)
                    .offset(y: -0.5)
            }
            .shadow(color: .black.opacity(0.28), radius: 18, y: -4)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

enum FriendDeskTurn: Equatable {
    case theirs, mine, none
}

/// A thin line of molten gold along the top of the desk. On the friend's move it shines up toward
/// the board, on yours a bright bead of light runs along it; still when Reduce Motion is on.
struct FriendGoldStream: View {
    let turn: FriendDeskTurn

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let gold = LinearGradient(colors: [.clear, Polish.goldBase(dark: true), Polish.goldCatch(dark: true),
                                           Polish.goldBase(dark: true), .clear],
                                  startPoint: .leading, endPoint: .trailing)
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || turn == .none)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let phase = reduceMotion ? 0.5 : (t.truncatingRemainder(dividingBy: 2.8)) / 2.8
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(gold)
                        .frame(height: 1.6)
                        .opacity(turn == .none ? 0.45 : 1)
                    if turn != .none {
                        // The bead of light, running toward the side to move.
                        let x = turn == .mine ? phase : 1 - phase
                        Capsule()
                            .fill(RadialGradient(colors: [Color.white.opacity(0.95), Polish.goldCatch(dark: true).opacity(0.6), .clear],
                                                 center: .center, startRadius: 0, endRadius: 30))
                            .frame(width: 60, height: 5)
                            .offset(x: geo.size.width * CGFloat(x) - 30)
                    }
                }
                .frame(height: geo.size.height)
            }
            .frame(height: 6)
        }
        // The friend's move: the stream glows up, toward the board.
        .shadow(color: Polish.goldCatch(dark: true).opacity(turn == .theirs ? 0.85 : 0.25),
                radius: turn == .theirs ? 7 : 3, y: turn == .theirs ? -3 : 0)
        .animation(.easeInOut(duration: 0.6), value: turn)
    }
}

// MARK: - The quill

/// A gold feather pen, laid beside whoever has to move.
struct FriendQuill: View {
    var size: CGFloat = 26
    @State private var writing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        QuillShape()
            .fill(LinearGradient(colors: [Polish.goldCatch(dark: true), Polish.goldBase(dark: true), Polish.goldDeep(dark: true)],
                                 startPoint: .topTrailing, endPoint: .bottomLeading))
            .overlay {
                QuillShaft()
                    .stroke(Color(hex: 0x6E4A1C).opacity(0.75), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
            }
            .frame(width: size, height: size)
            .shadow(color: Polish.goldBase(dark: true).opacity(0.55), radius: 4)
            .rotationEffect(.degrees(writing ? -4 : 3), anchor: .bottomLeading)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { writing = true }
            }
            .accessibilityHidden(true)
    }
}

/// The feather's vane: a long leaf from the nib at the bottom left to the tip at the top right.
private struct QuillShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + w * 0.08, y: rect.minY + h * 0.95))
        p.addCurve(to: CGPoint(x: rect.minX + w * 0.96, y: rect.minY + h * 0.04),
                   control1: CGPoint(x: rect.minX + w * 0.18, y: rect.minY + h * 0.45),
                   control2: CGPoint(x: rect.minX + w * 0.55, y: rect.minY + h * 0.05))
        p.addCurve(to: CGPoint(x: rect.minX + w * 0.22, y: rect.minY + h * 0.78),
                   control1: CGPoint(x: rect.minX + w * 0.9, y: rect.minY + h * 0.42),
                   control2: CGPoint(x: rect.minX + w * 0.55, y: rect.minY + h * 0.7))
        p.closeSubpath()
        return p
    }
}

private struct QuillShaft: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + w * 0.04, y: rect.minY + h * 0.99))
        p.addQuadCurve(to: CGPoint(x: rect.minX + w * 0.9, y: rect.minY + h * 0.1),
                       control: CGPoint(x: rect.minX + w * 0.42, y: rect.minY + h * 0.4))
        return p
    }
}

// MARK: - The letter

/// The friend's newest chat message as a small letter on the desk. New ones come sealed with red
/// wax: a tap cracks the seal and opens it, with three quick answers ready to send. With no
/// letters yet it offers a first note; after yours it shows what you sent.
struct FriendLetter: View {
    let game: OnlineGame
    let theme: BoardTheme
    let openChat: () -> Void

    @AppStorage("haptics") private var hapticsOn = true
    @State private var sending: String?
    @State private var cracks = 0

    private enum Kind {
        case sealed(FriendGameState.ChatLine)
        case fromFriend(FriendGameState.ChatLine)
        case mine(FriendGameState.ChatLine)
        case blank
    }

    private var kind: Kind {
        guard let last = game.chatLines.last else { return .blank }
        if last.seat == game.opponentSeat {
            return game.unreadChat > 0 ? .sealed(last) : .fromFriend(last)
        }
        return .mine(last)
    }

    private static let ink = Color(hex: 0x2E2216)
    private static let quietInk = Color(hex: 0x6F5B43)
    private static let goldInk = Color(hex: 0x8A5F1E)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background {
                shape.fill(LinearGradient(colors: [Color(hex: 0xFBF4E2), Color(hex: 0xEEDFBE)],
                                          startPoint: .top, endPoint: .bottom))
                    .overlay {
                        // Old paper: a warm shade toward the edges.
                        shape.fill(RadialGradient(colors: [.clear, Color(hex: 0xC9A35A).opacity(0.18)],
                                                  center: .center, startRadius: 60, endRadius: 260))
                    }
            }
            .overlay { shape.strokeBorder(Polish.goldBase(dark: false).opacity(0.7), lineWidth: 0.8) }
            .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
            .rotationEffect(.degrees(-0.6))
            .environment(\.colorScheme, .light)
            .sensoryFeedback(.impact(weight: .medium), trigger: cracks) { _, _ in hapticsOn }
            .animation(.spring(response: 0.38, dampingFraction: 0.8), value: game.chatLines.count)
            .animation(.spring(response: 0.38, dampingFraction: 0.8), value: game.unreadChat)
    }

    @ViewBuilder
    private var content: some View {
        switch kind {
        case .sealed(let line):
            Button {
                cracks += 1
                game.markChatRead()
            } label: {
                HStack(spacing: 12) {
                    FriendWaxSeal(initial: initial, broken: false)
                    VStack(alignment: .leading, spacing: 3) {
                        heading("A letter from \(game.opponentName)")
                        Text("Tap the seal to open it")
                            .font(.custom("CormorantGaramond-MediumItalic", size: 17))
                            .foregroundStyle(Self.quietInk)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(ChallengePressStyle())
            .accessibilityLabel("A letter from \(game.opponentName)")
            .accessibilityHint("Opens it")
            .accessibilityValue(line.text)
            .transition(.opacity)
        case .fromFriend(let line):
            letter(header: "A letter from \(game.opponentName)", text: line.text, seal: true,
                   replies: ["Good move", "Hmm…", "Good game"], action: "Reply")
        case .mine(let line):
            letter(header: "Your letter", text: line.text, seal: false,
                   replies: [], action: "Write again")
        case .blank:
            letter(header: "Write to \(game.opponentName)", text: nil, seal: false,
                   replies: ["Good luck", "Have fun"], action: "Write")
        }
    }

    private var initial: String {
        String(game.opponentName.first.map { String($0) } ?? "?").uppercased()
    }

    private func heading(_ words: String) -> some View {
        Text(words.uppercased())
            .font(.custom("Cinzel-Bold", size: 10))
            .tracking(1.6)
            .foregroundStyle(Self.goldInk)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    private func letter(header: String, text: String?, seal: Bool, replies: [String], action: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if seal {
                FriendWaxSeal(initial: initial, broken: true)
                    .scaleEffect(0.78)
                    .frame(width: 32, height: 32)
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    heading(header)
                    Spacer(minLength: 4)
                    Button(action: openChat) {
                        HStack(spacing: 2) {
                            Text(action)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .font(theme.challengeFont(12.5, .semibold))
                        .foregroundStyle(Self.goldInk)
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(ChallengePressStyle())
                }
                if let text {
                    Text(text)
                        .font(.custom("CormorantGaramond-MediumItalic", size: 17))
                        .foregroundStyle(Self.ink)
                        .lineLimit(replies.isEmpty ? 2 : 1)
                        .minimumScaleFactor(0.85)
                } else {
                    Text("Send a note with your move.")
                        .font(.custom("CormorantGaramond-MediumItalic", size: 17))
                        .foregroundStyle(Self.quietInk)
                        .lineLimit(1)
                }
                if !replies.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(replies, id: \.self) { words in
                            chip(words)
                        }
                    }
                }
            }
        }
    }

    private func chip(_ words: String) -> some View {
        Button {
            guard sending == nil else { return }
            sending = words
            Task {
                await game.sendChat(words)
                sending = nil
            }
        } label: {
            Text(words)
                .font(theme.challengeFont(12, .medium))
                .foregroundStyle(Self.ink)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.white.opacity(sending == words ? 0.4 : 0.75)))
                .overlay { Capsule().strokeBorder(Polish.goldBase(dark: false).opacity(0.65), lineWidth: 0.8) }
                .contentShape(Capsule())
        }
        .buttonStyle(ChallengePressStyle())
        .disabled(sending != nil || !game.canChat)
        .accessibilityLabel("Send: \(words)")
    }
}

/// A red wax seal with the sender's initial pressed into it; broken, a crack runs through it.
struct FriendWaxSeal: View {
    let initial: String
    let broken: Bool

    private static let size: CGFloat = 40

    var body: some View {
        ZStack {
            WaxBlob()
                .fill(RadialGradient(colors: [Color(hex: 0xD14A3A), Color(hex: 0x9E2418), Color(hex: 0x6A140C)],
                                     center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: Self.size * 0.7))
            Circle()
                .strokeBorder(Color(hex: 0x5A0F08).opacity(0.55), lineWidth: 1.2)
                .padding(Self.size * 0.17)
            Text(initial)
                .font(.custom("Cinzel-Bold", size: Self.size * 0.36))
                .foregroundStyle(Color(hex: 0xF4CDBF).opacity(0.92))
                .shadow(color: Color(hex: 0x4A0A05).opacity(0.7), radius: 0.5, y: 0.8)
            if broken {
                Path { p in
                    p.move(to: CGPoint(x: Self.size * 0.52, y: 0))
                    p.addLine(to: CGPoint(x: Self.size * 0.44, y: Self.size * 0.35))
                    p.addLine(to: CGPoint(x: Self.size * 0.58, y: Self.size * 0.55))
                    p.addLine(to: CGPoint(x: Self.size * 0.46, y: Self.size))
                }
                .stroke(Color(hex: 0xF8EBD3), lineWidth: 1.6)
            }
        }
        .frame(width: Self.size, height: Self.size)
        .shadow(color: Color(hex: 0x6A140C).opacity(0.45), radius: broken ? 2 : 5, y: 2)
        .accessibilityHidden(true)
    }
}

/// The wax: a circle with a softly wavy edge, as pressed wax spreads.
private struct WaxBlob: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        var p = Path()
        let steps = 48
        for i in 0...steps {
            let a = Double(i) / Double(steps) * 2 * .pi
            let wobble = CGFloat(1 + 0.045 * sin(a * 7) + 0.025 * cos(a * 3))
            let point = CGPoint(x: c.x + CGFloat(cos(a)) * r * wobble * 0.95,
                                y: c.y + CGFloat(sin(a)) * r * wobble * 0.95)
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        p.closeSubpath()
        return p
    }
}

// MARK: - Small desk pieces

/// The Last move button on the desk: plays the last move again, with its sound.
struct FriendLastMoveButton: View {
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 11, weight: .bold))
                Text("Last move")
                    .font(.app(.caption, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(Polish.goldBase(dark: true))
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(Capsule().fill(Color.white.opacity(0.05)))
            .overlay { Capsule().strokeBorder(Polish.goldBase(dark: true).opacity(0.5), lineWidth: 0.8) }
            .contentShape(Capsule())
        }
        .buttonStyle(ChallengePressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .fixedSize()
        .accessibilityLabel("Replay the last move")
    }
}

/// A key on the desk: its icon over its name on a dark tile with a fine gold edge. Lit, the tile
/// fills with gold.
struct FriendDeskKey: View {
    let title: String
    let symbol: String
    var lit = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(lit ? Color(hex: 0x2A1C08) : Polish.goldBase(dark: true))
                // One height for every icon, so the names under them line up.
                .frame(height: 22)
            Text(title)
                .font(.app(.caption, weight: .medium))
                .foregroundStyle(lit ? Color(hex: 0x2A1C08) : Color(hex: 0xEFE3CB))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, minHeight: 58)
        .background {
            if lit {
                shape.fill(LinearGradient(colors: [Color(hex: 0xEDCB82), Color(hex: 0xC49543)],
                                          startPoint: .top, endPoint: .bottom))
            } else {
                shape.fill(LinearGradient(colors: [Color.white.opacity(0.07), Color.white.opacity(0.02)],
                                          startPoint: .top, endPoint: .bottom))
            }
        }
        .overlay { shape.strokeBorder(Polish.goldBase(dark: true).opacity(lit ? 0.9 : 0.42), lineWidth: 0.9) }
        .animation(.snappy(duration: 0.25), value: lit)
    }
}

// MARK: - The top

/// Where the desk's letter begins, so the leather can be drawn from there to the screen's foot.
struct FriendDeskTop: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// The top of a game against a person: Close, the pace engraved in small capitals ("NO CLOCK"),
/// and one more button. No bar behind it: the friend's name sits on the marble below.
struct FriendTopBar<Trailing: View>: View {
    /// "No clock", "10+0", "2 days a move".
    let pace: String
    /// "vs Sam · No clock", read out by VoiceOver.
    let title: String
    var detail: String? = nil
    let close: () -> Void
    @ViewBuilder var trailing: Trailing

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            VStack(spacing: 2) {
                HStack(spacing: 8) {
                    Image(systemName: "diamond.fill")
                        .font(.system(size: 4))
                    Text(pace.uppercased())
                        .font(.custom("Cinzel-Bold", size: 13, relativeTo: .subheadline))
                        .tracking(3)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Image(systemName: "diamond.fill")
                        .font(.system(size: 4))
                }
                .foregroundStyle(Polish.goldInk(dark: scheme == .dark))
                if let detail {
                    Text(detail)
                        .font(.app(.caption2, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 52)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(detail.map { "\(title), \($0)" } ?? title)
            .accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                ChallengeBarButton(symbol: "xmark", label: "Close", action: close)
                Spacer(minLength: 0)
                trailing
                    .frame(width: 36, height: 36)
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 44)
        .animation(.snappy(duration: 0.25), value: detail)
    }
}
