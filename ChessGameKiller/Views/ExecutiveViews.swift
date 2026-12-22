import ChessKit
import SwiftUI

// The game screen's chrome, the same on every look: one player above the board and one below,
// each on its own glass, a labeled row of controls around the coach orb, and plain type.
// Neon keeps its colors and glows on the same glass.

/// One player's line above or below the board, on glass: avatar, name, a status that says only
/// what the name and the picture don't (whose move it is, check, the result), what they have
/// captured, and their clock.
struct ExecutivePlate: View {
    let match: MatchController
    let theme: BoardTheme
    let color: Piece.Color
    /// In the game's dock, left of the orb: no glass, picture or name, only the status (in bold
    /// green, Alex 2026-11-07), the captures and the clock.
    var inDock = false

    @ObservedObject private var portraits = PortraitStore.shared
    @ScaledMetric(relativeTo: .footnote) private var scaledStatusHeight: CGFloat = 16
    /// The status row's height. It stops growing where the line's type does.
    private var statusHeight: CGFloat { min(scaledStatusHeight, 21) * lineScale }
    /// A rival speaks in its own letters: cold bone for the Ashen King,
    /// tarnished silver for the rest (Alex, 2026-12-10; `RivalLetters`).
    private var speaksInBlood: Bool { isComputer && !inDock }
    private var voice: RivalLetters.Voice { .init(match.setup.level) }
    /// The rival's card shows its film and weather behind it on the dark looks; the light looks
    /// keep plain glass, where the rival's dark letters read.
    private var showsWeather: Bool { speaksInBlood && theme.isDark }
    /// How the fight is going for the rival: its card and its words follow it (Alex, 2026-11-14).
    private var mood: RivalMood {
        guard speaksInBlood, !match.isOver else { return .even }
        return match.rivalMood
    }
    /// The line under the rival's name (its taunt, remarks and captures) is half again as large
    /// as the rest (Alex, 2026-11-08).
    private var lineScale: CGFloat { isComputer && !inDock ? 1.5 : 1 }
    /// The player's army, so a selected named piece shows its name here.
    @Environment(ArmyStore.self) private var army: ArmyStore?
    /// Settings › Rival banter. Off, the rival keeps his taunts to himself too, not only his
    /// remarks: his line shows who he is, plainly.
    @AppStorage("rivalBanter") private var banterOn = true

    /// The move count whose check has touched down (see `checkShows`).
    @State private var checkLandedAfter: Int?

    private var isComputer: Bool { match.setup.opponent == .computer && !match.game.humanColors.contains(color) }
    private var isActive: Bool { !match.isOver && match.game.activeColor == color }
    private var accent: Color { theme.accent ?? .accentColor }
    /// On Neon the line of the side to move lights up in that side's color.
    private var glow: Color? { theme.glows && isActive ? theme.sideColor(color) : nil }

    var body: some View {
        Group {
            if inDock { dockLine } else { card }
        }
        // The CHECK tag waits for the checking piece to touch down, as the callout over the
        // king does: on the 3D board a move is news once it has landed.
        .task(id: checkedAfter) {
            guard let move = checkedAfter, checkLanding > 0.05 else { return }
            try? await Task.sleep(for: .seconds(checkLanding))
            guard !Task.isCancelled else { return }
            checkLandedAfter = move
        }
        .onChange(of: match.game.plyCount) { _, _ in announceRivalMove() }
    }

    /// The move count of the check this side is in, for as long as it is in it.
    private var checkedAfter: Int? { inCheck ? match.game.moveCount : nil }
    /// Seconds from the checking move being played until its piece is down.
    private var checkLanding: TimeInterval { match.game.lastPlayed.map { match.landingDelay($0) } ?? 0 }
    /// The CHECK tag is up: this side is in check and the checking piece has landed.
    private var checkShows: Bool {
        inCheck && (checkLanding <= 0.05 || checkLandedAfter == match.game.moveCount)
    }

    /// A deep, quiet emerald rather than a signal green: brighter on dark looks, deeper on light.
    private var green: Color { theme.isDark ? Color(hex: 0x5CCB94) : Color(hex: 0x1C7A4E) }

    /// The dock's status: green while the game is on (Alex, 2026-11-07). The result is not a
    /// "go": a win is gold, a loss or a draw plain ink.
    private var dockInk: Color {
        if match.isOver { return match.winner == color ? theme.accentInk(on: theme.isDark ? .dark : .light) : Color.secondary }
        return isActive ? green : green.opacity(0.6)
    }

    private var dockLine: some View {
        HStack(spacing: 0) {
            if let clock = match.clock {
                timedDockStatus(clock)
            } else {
                dockStatus
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(spokenLabel)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .animation(.snappy(duration: 0.3), value: isActive)
        .animation(.snappy(duration: 0.3), value: checkShows)
    }

    /// In a timed game the words keep the line's whole width and your clock sits under them,
    /// with what you have taken beside it. Side by side, the clock left the words room for a
    /// few letters: "Your move" read "You…" and a grade "Mis…".
    private func timedDockStatus(_ clock: ChessClock) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            dockWords
                .accessibilityElement(children: .combine)
                .accessibilityLabel(spokenLabel)
            HStack(spacing: 8) {
                // The clock is its own element, so VoiceOver reads its time as it stands.
                ExecutiveClock(clock: clock, color: color, owner: clockOwner, theme: theme, slim: true)
                    .fixedSize()
                    .layoutPriority(2)
                if hasCaptures {
                    CapturedPieces(match: match, by: color)
                        .transition(.opacity)
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: selectedArmyPiece?.name)
        .animation(.snappy(duration: 0.3), value: hasCaptures)
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return HStack(spacing: 10) {
            HStack(spacing: 12) {
                avatar
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(name)
                            .font(.app(.headline))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        // A rival's taken pieces sit by its name, where there is room for all of
                        // them; beside the taunt they shrank to a bare "+1" (Alex, 2026-11-11).
                        if speaksInBlood {
                            CapturedPieces(match: match, by: color, showsLead: false)
                        }
                    }
                    statusRow
                        // The row keeps its height when it has nothing to say, so the name never jumps.
                        // The rival's may grow to a second line, so its whole taunt shows (the card
                        // above the board has room for it; Alex, 2026-11-08).
                        .frame(minHeight: statusHeight, maxHeight: speaksInBlood ? nil : statusHeight, alignment: .leading)
                        .animation(.snappy(duration: 0.3), value: status)
                }
            }
            // The clock is its own element, so VoiceOver reads its time as it stands.
            .accessibilityElement(children: .combine)
            .accessibilityLabel(spokenLabel)
            Spacer(minLength: 8)
            if let clock = match.clock {
                ExecutiveClock(clock: clock, color: color, owner: clockOwner, theme: theme)
                    .fixedSize()
                    .layoutPriority(2)
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            // The rival's film and its weather behind its words, on the dark looks (Alex, 2026-11-11).
            ZStack {
                if showsWeather {
                    RivalCardBackdrop(rival: match.setup.rival)
                }
                // The fight on the glass, under the words: fire when the rival is ahead, frost
                // and a crack when you are, dark near its end (Alex, 2026-11-14).
                if speaksInBlood {
                    RivalMoodLayer(mood: mood, theme: theme)
                }
            }
            .clipShape(shape)
        }
        .glassPane(shape)
        .overlay {
            // Whose move it is. Every pane has a gilded edge, so the side to move wears the
            // bright one.
            if glow == nil, isActive {
                PolishedEdge(shape: shape, edge: .lit)
                    .transition(.opacity)
            }
        }
        .overlay {
            if let glow {
                shape.strokeBorder(
                    LinearGradient(colors: [glow.opacity(0.95), glow.opacity(0.3), glow.opacity(0.25), glow.opacity(0.8)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1.2
                )
                .transition(.opacity)
            }
        }
        .background {
            if let glow {
                // Behind the glass, so the glass carries the color and the glow spills past its edge.
                shape.stroke(glow.opacity(0.55), lineWidth: 3)
                    .blur(radius: 9)
                    .transition(.opacity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .animation(.snappy(duration: 0.3), value: isActive)
        .animation(.snappy(duration: 0.3), value: checkShows)
        .animation(.easeInOut(duration: 0.9), value: mood)
    }

    /// The CHECK tag, the turn dot and the status (or the selected army piece's name and rank),
    /// and the captured pieces. For a few seconds the rival's remark, or the coach's grade of
    /// your move, takes the place of the dot and the status; CHECK and the captures stay.
    private var statusRow: some View {
        HStack(spacing: 6) {
            if checkShows {
                CheckTag(color: theme.check)
                    .transition(.scale.combined(with: .opacity))
            }
            PlateRemark(match: match, theme: theme, isRival: isComputer, scale: lineScale, voice: speaksInBlood ? voice : nil) {
                statusWords
            }
            .layoutPriority(1)
            if !speaksInBlood {
                CapturedPieces(match: match, by: color, scale: lineScale)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: selectedArmyPiece?.name)
    }

    /// The dock's status: the grade (or "Your move") on top, the pieces you have taken and your
    /// lead on their own line under it, as on the rival's card above (Alex, 2026-11-08).
    private var dockStatus: some View {
        VStack(alignment: .leading, spacing: 3) {
            dockWords
            if hasCaptures {
                CapturedPieces(match: match, by: color)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: selectedArmyPiece?.name)
        .animation(.snappy(duration: 0.3), value: hasCaptures)
    }

    /// CHECK and the status, or for a few seconds the coach's grade over its advice.
    private var dockWords: some View {
        HStack(spacing: 6) {
            if checkShows {
                CheckTag(color: theme.check)
                    .transition(.scale.combined(with: .opacity))
            }
            PlateRemark(match: match, theme: theme, isRival: isComputer, stacked: true) {
                statusWords
            }
        }
    }

    private var hasCaptures: Bool {
        !match.game.captured(by: color).isEmpty || match.game.materialLead(for: color) > 0
    }

    /// The turn dot and the status, or the selected army piece's name and rank.
    private var statusWords: some View {
        HStack(spacing: 6) {
            if isActive, !inCheck, !inDock {
                Circle()
                    .fill(glow ?? accent)
                    .frame(width: 6, height: 6)
                    .transition(.scale.combined(with: .opacity))
            }
            if hintWords == nil, let piece = selectedArmyPiece {
                HStack(spacing: 4) {
                    Image(systemName: piece.rank == .legend ? "crown.fill" : "shield.lefthalf.filled")
                        .font(.app(.caption2, weight: .bold))
                        .foregroundStyle(piece.color)
                    Text("\(piece.name) · \(piece.rank.title)")
                        .font(.app(.footnote, weight: .medium))
                        .foregroundStyle(Color.primary.opacity(0.86))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .layoutPriority(1)
                .transition(.opacity)
            } else if let hintWords, let hintPhrase {
                // The spotlit move in words, in the spotlight's gold. A long one ("Knight takes
                // the queen, check") drops the word Hint rather than ending in dots.
                ViewThatFits(in: .horizontal) {
                    Text(hintWords)
                        .lineLimit(1)
                    Text(hintPhrase)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .font(.app(.footnote, weight: .semibold))
                .foregroundStyle(theme.isDark ? HintSpotlight.gold : Color(red: 0.6, green: 0.43, blue: 0.06))
                .accessibilityLabel(hintWords)
                .transition(.opacity)
            } else if !status.isEmpty, isTaunt {
                Text(status)
                    .rivalLetters(voice, theme: theme)
                    .rivalMood(mood)
                    .transition(.opacity)
            } else if !status.isEmpty {
                Text(status)
                    .font(inDock ? .app(.subheadline, weight: .bold)
                          // Who he is, "Thinking…" and the result stay at footnote size, under his
                          // name; only his taunt, remarks and captures take `lineScale`.
                          : .app(.footnote, weight: isActive ? .medium : .regular))
                    .foregroundStyle(inDock ? dockInk
                                     : (isActive ? Color.primary.opacity(0.86) : Color.secondary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .transition(.opacity)
            }
        }
    }

    /// While the player has one of their named army pieces selected: its name and rank, in the
    /// rank's color. It is shown here rather than over the board, where it hid the move dots.
    private var selectedArmyPiece: (name: String, rank: ArmyRank, color: Color)? {
        guard !isComputer, let army, let square = match.game.selected,
              let placed = match.game.pieces.first(where: { $0.square == square }),
              placed.piece.color == color,
              let slot = army.slot(of: placed, in: match),
              let name = army.record(for: slot).name else { return nil }
        let rank = army.record(for: slot).rank
        // Black's own color is near black on every look but Neon, and would vanish on the glass.
        let readable = rank == .legend || placed.piece.color == .white || theme.glows
        return (name, rank, readable ? rank.color(for: placed.piece, theme: theme) : Color.secondary)
    }

    /// This side's king is in check right now.
    private var inCheck: Bool {
        guard !match.isOver, let king = match.game.checkedKing else { return false }
        return match.game.piece(at: king)?.color == color
    }

    /// Name, status and captures. The captured pieces are hidden from VoiceOver, so they are
    /// spelled out here; the clock speaks for itself.
    private var spokenLabel: String {
        var parts = [name]
        if inCheck { parts.append("in check") }
        if let piece = selectedArmyPiece {
            parts.append("\(piece.name), \(piece.rank.title)")
        } else if !status.isEmpty {
            parts.append(status)
        }
        let taken = match.game.captured(by: color)
        if !taken.isEmpty {
            parts.append(CapturedPieces.spoken(taken, lead: match.game.materialLead(for: color)))
        }
        return parts.joined(separator: ", ")
    }

    private var clockOwner: String {
        Self.spokenClockOwner(of: color, in: match, theme: theme)
    }

    /// How a line names a side: the rival's name or "You"; in a game between two people, the side's color.
    static func displayName(of color: Piece.Color, in match: MatchController, theme: BoardTheme) -> String {
        guard match.setup.opponent == .computer else { return theme.name(of: color) }
        return match.game.humanColors.contains(color) ? "You" : match.setup.rival.name
    }

    /// For VoiceOver: "Your clock", or "Pulse's clock".
    static func spokenClockOwner(of color: Piece.Color, in match: MatchController, theme: BoardTheme) -> String {
        if match.setup.opponent == .computer, match.game.humanColors.contains(color) { return "Your clock" }
        return "\(displayName(of: color, in: match, theme: theme))'s clock"
    }

    @ViewBuilder
    private var avatar: some View {
        if speaksInBlood {
            LivingRivalCoin(rival: match.setup.rival, size: 40,
                            captures: match.game.captured(by: color).reduce(0) { $0 + $1.count },
                            losing: match.game.materialLead(for: color) <= -3)
        } else if isComputer {
            RivalPortrait(rival: match.setup.rival, size: 40, glows: theme.glows)
        } else if match.setup.opponent == .computer, let portrait = portraits.image {
            // Your portrait against a rival, the size of the rival's coin.
            PortraitCoin(image: portrait, size: 40)
        } else {
            let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            PieceImage(piece: Piece(.king, color: color, square: .e1), theme: theme, size: 32)
                .frame(width: 40, height: 40)
                .background(Color.primary.opacity(0.06), in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        }
    }

    private var name: String {
        Self.displayName(of: color, in: match, theme: theme)
    }

    /// With hints on, your turn's best move in words: "Hint · Knight takes the queen".
    private var hintWords: String? {
        hintPhrase.map { "Hint · " + $0 }
    }

    /// The hinted move in words alone: "Knight takes the queen, check".
    private var hintPhrase: String? {
        guard !isComputer, isActive, !match.isOver, let best = match.bestHint else { return nil }
        return HintWords.phrase(for: best, in: match.game)
    }

    /// VoiceOver hears the rival's move as it is played: "The Hunter: Knight takes the pawn, check".
    private func announceRivalMove() {
        guard !inDock, isComputer, UIAccessibility.isVoiceOverRunning,
              let played = match.game.lastPlayed, played.color == color,
              let squares = Notation.squares(of: played.uci) else { return }
        let mover: Piece.Kind? = played.uci.count == 5 ? .pawn : match.game.piece(at: squares.to)?.kind
        let taken: Piece.Kind? = played.isCapture ? match.game.captureEvents.last?.piece.kind : nil
        let words = HintWords.phrase(san: played.san, mover: mover, taken: taken)
        AccessibilityNotification.Announcement("\(match.setup.rival.name): \(words)").post()
    }

    /// The status is the rival's taunt, waiting for your move.
    private var isTaunt: Bool { speaksInBlood && banterOn && !match.isOver && !isActive }

    /// The rival's taunt while it waits (`RivalTaunt`), "Thinking…"
    /// on its turn; "Your move" on yours, and nothing while you wait (your captures say enough).
    /// The result once the game is over.
    private var status: String {
        if match.isOver {
            if match.winner == color { return "Won" }
            return match.winner == nil ? "Draw" : "Lost"
        }
        if isComputer {
            // Engine trouble is the coach's news (its panel says so), never the rival's own line.
            if isActive { return "Thinking…" }
            // With Rival banter off he says nothing at all: his level and rating stand there instead.
            guard banterOn else { return "\(match.setup.level.name) · Elo \(match.setup.rival.elo)" }
            return RivalTaunt.line(for: match.setup.level, game: match.gameID, ply: match.game.plyCount, mood: mood)
        }
        return isActive ? "Your move" : ""
    }
}

/// The pieces a side has taken, as small crisp silhouettes: they are the other side's, so their
/// color goes without saying. They overlap within a kind, with the material lead after them.
/// When the line runs short of room, one of each kind with a count; then only the lead.
private struct CapturedPieces: View {
    let match: MatchController
    /// The side that did the capturing.
    let by: Piece.Color
    /// Larger on the rival's line.
    var scale: CGFloat = 1
    /// The "+3" after the pieces. A rival's card shows only the pieces (Alex, 2026-11-11).
    var showsLead = true

    @ScaledMetric(relativeTo: .footnote) private var baseSize: CGFloat = 17
    private var size: CGFloat { baseSize * scale }

    var body: some View {
        let taken = match.game.captured(by: by)
        let lead = match.game.materialLead(for: by)
        ViewThatFits(in: .horizontal) {
            strip(taken, lead: lead, stacked: true)
            strip(taken, lead: lead, stacked: false)
            leadLabel(lead)
        }
        .foregroundStyle(.secondary)
        .animation(.snappy(duration: 0.3), value: taken)
        .accessibilityHidden(true)
    }

    private func strip(_ taken: [CapturedCount], lead: Int, stacked: Bool) -> some View {
        HStack(spacing: 3) {
            ForEach(taken) { entry in
                if stacked {
                    HStack(spacing: -size * 0.43) {
                        ForEach(0..<entry.count, id: \.self) { _ in
                            silhouette(of: entry.kind)
                        }
                    }
                } else {
                    HStack(spacing: 1) {
                        silhouette(of: entry.kind)
                        if entry.count > 1 {
                            Text("\(entry.count)")
                                .font(.app(.caption2, weight: .semibold, scale: scale).monospacedDigit())
                        }
                    }
                }
            }
            leadLabel(lead)
        }
    }

    @ViewBuilder
    private func leadLabel(_ lead: Int) -> some View {
        if showsLead, lead > 0 {
            // Always one piece: next to a long taunt there was no room, and "+3" broke into a
            // "+" over a "3" at the card's edge (Alex, 2026-11-11). The taunt wraps instead.
            Text("+\(lead)")
                .font(.app(.footnote, weight: .semibold, scale: scale).monospacedDigit())
                .lineLimit(1)
                .fixedSize()
        }
    }

    /// The flat vector set, drawn as a one-color shape so it stays sharp at this size on any glass.
    private func silhouette(of kind: Piece.Kind) -> some View {
        Image(Piece(kind, color: .white, square: .a1).assetName)
            .renderingMode(.template)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
    }

    /// For VoiceOver: "captured 1 knight and 2 pawns, up 2".
    static func spoken(_ taken: [CapturedCount], lead: Int) -> String {
        let pieces = taken.map { "\($0.count) \(String(describing: $0.kind))\($0.count == 1 ? "" : "s")" }
        var text = "captured " + (ListFormatter.localizedString(byJoining: pieces))
        if lead > 0 { text += ", up \(lead)" }
        return text
    }
}

/// A side's time in a quiet box that turns solid while its clock runs.
private struct ExecutiveClock: View {
    let clock: ChessClock
    let color: Piece.Color
    /// "Your clock" or "Pulse's clock", for VoiceOver.
    let owner: String
    let theme: BoardTheme
    /// In the game's dock, under your words: a little less air above and below the time.
    var slim = false

    private var isRunning: Bool { clock.running == color }

    var body: some View {
        TimelineView(.periodic(from: .now, by: isRunning ? 0.1 : 60)) { _ in
            let remaining = clock.remaining(for: color)
            let urgent = isRunning && remaining < .seconds(10)
            let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            // As wide as its widest reading, so "0:10" turning into "0:09.9" doesn't nudge
            // the taken pieces beside it.
            ZStack {
                Text("0:00.0").hidden()
                Text(remaining.clockLabel)
            }
                .font(.app(.title3, weight: .medium).monospacedDigit())
                .foregroundStyle(isRunning ? Color.black.opacity(0.88) : Color.secondary)
                .lineLimit(1)
                .padding(.horizontal, 11)
                .padding(.vertical, slim ? 2 : 4)
                .background {
                    if isRunning {
                        shape.fill(urgent ? Color(hex: 0xFF4D6D) : Color.white.opacity(0.92))
                    } else {
                        shape.fill(Color.primary.opacity(0.05))
                            .overlay(shape.strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
                    }
                }
                // Inside the timeline, so VoiceOver reads the time as it stands now.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(owner)
                .accessibilityValue(remaining.formatted(.units(allowed: [.minutes, .seconds], width: .wide)))
        }
        .animation(.snappy(duration: 0.25), value: isRunning)
    }
}

/// The middle of the top bar: the time control in small capitals over the game's progress.
/// An untimed game shows the progress alone. The players are named on their own lines below.
struct ExecutiveMatchTitle: View {
    let match: MatchController

    @ScaledMetric(relativeTo: .caption2) private var scaledKickerSize: CGFloat = 10
    /// It stops growing where the headline's type does, so both fit the bar.
    private var kickerSize: CGFloat { min(scaledKickerSize, 13.5) }

    var body: some View {
        VStack(spacing: 1) {
            if let kicker {
                Text(kicker)
                    .font(.app(size: kickerSize, weight: .medium))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(headline)
                .font(.app(.subheadline, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
        }
        .minimumScaleFactor(0.85)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// "RAPID · 15+10".
    private var kicker: String? {
        let control = match.setup.timeControl
        guard control.isTimed, let kind = control.kind else { return nil }
        return "\(kind) · \(control.rawValue)".uppercased()
    }

    private var headline: String {
        if match.isOver { return "Game over" }
        let moves = match.game.moves.count
        // A game set up from a position counts on from there, and has a move number at once.
        if moves == 0, !match.isFromSetUp { return "New game" }
        return "Move \((TrainingChess.pliesBefore(match.startPosition.fen) + moves) / 2 + 1)"
    }
}

/// A plain icon with its name under it, for the row around the orb.
struct DockButton: View {
    let title: String
    let symbol: String
    /// Set for a toggle: it lights in the accent while on, and VoiceOver says which way it is.
    var isOn: Bool? = nil
    let theme: BoardTheme
    let action: () -> Void

    /// Counts taps: each one is answered with a light tick, as the orb and the board answer theirs.
    @State private var taps = 0
    @AppStorage("haptics") private var hapticsOn = true

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            DockLabel(title: title, symbol: symbol, lit: isOn == true, theme: theme)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: taps) { _, _ in hapticsOn }
        .accessibilityLabel(title)
        .accessibilityValue(isOn.map { $0 ? "On" : "Off" } ?? "")
        .accessibilityAddTraits(isOn == nil ? [] : .isToggle)
        // The dock's type stops growing at large sizes; a long press shows the name big instead.
        .accessibilityShowsLargeContentViewer()
    }
}

/// What a dock control looks like: its icon with its name under it, in the accent while lit.
struct DockLabel: View {
    let title: String
    let symbol: String
    var lit = false
    let theme: BoardTheme

    @Environment(\.isEnabled) private var isEnabled

    private var accent: Color { theme.accent ?? .accentColor }

    var body: some View {
        VStack(spacing: 4) {
            Glyph(name: symbol, size: Glyph.isGlyph(symbol) ? 23 : 21, weight: .light)
                .frame(height: 23)
                .contentTransition(.symbolEffect(.replace))
                .shadow(color: theme.glows && lit ? accent.opacity(0.7) : .clear, radius: 6)
            Text(title)
                .font(.app(.caption2, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                // While on, a small gold dot under the name, as under the home's picked tab.
                // An overlay, so lighting it never moves the dock.
                .overlay(alignment: .bottom) {
                    Circle()
                        .fill(accent)
                        .frame(width: 4, height: 4)
                        .offset(y: 7)
                        .opacity(lit ? 1 : 0)
                        .scaleEffect(lit ? 1 : 0.2)
                        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: lit)
                }
        }
        .foregroundStyle(lit ? accent : Color.primary.opacity(0.78))
        .opacity(isEnabled ? 1 : 0.5)
        .frame(maxWidth: .infinity, minHeight: 48)
        .contentShape(Rectangle())
    }
}

/// A small red "Check" tag at the front of the player's line while their king is in check.
struct CheckTag: View {
    let color: Color

    @ScaledMetric(relativeTo: .caption2) private var size: CGFloat = 9.5

    var body: some View {
        Text("CHECK")
            .font(.app(size: size, weight: .heavy))
            .tracking(0.6)
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(color))
            .fixedSize()
    }
}
