import ChessKit
import SwiftUI
import UIKit

/// The jewel in the middle of the dock: a gold knight.
struct HomeJewel: View {
    enum Face: Equatable {
        case rest, folded, open
    }

    let tone: HomeTone
    let upNext: HomeUpNext
    let face: Face
    /// How wide the gold bar is once folded.
    var foldedWidth: CGFloat = HomeJewel.size
    let tap: () -> Void
    /// Holding it opens the shortcuts (nil once they're open).
    var hold: (() -> Void)? = nil

    @State private var pressed = false
    /// Counts the taps at rest: each one sends a glint across the gold before the game opens.
    @State private var vaults = 0
    /// Mid-glint: a second tap waits for the first.
    @State private var vaulting = false
    @AppStorage("haptics") private var hapticsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The round jewel's width.
    static let size: CGFloat = 62
    /// The gold bar's height once folded, inside the dock's.
    static let foldedHeight: CGFloat = 46

    var body: some View {
        let folded = face == .folded
        let width: CGFloat = folded ? foldedWidth : Self.size
        let height: CGFloat = folded ? Self.foldedHeight : Self.size
        content
            .foregroundStyle(tone.onIvory)
            .frame(width: width, height: height)
            .background {
                HomeJewelGold(tone: tone, round: !folded, lit: face == .open)
                    .overlay {
                        if face == .rest {
                            JewelSheen(trigger: vaults)
                        }
                    }
            }
            .background {
                if face == .rest {
                    JewelLandingRing(color: tone.metal, trigger: vaults)
                }
            }
            .scaleEffect(pressed ? 0.93 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: pressed)
            .contentShape(Capsule())
            // The hold comes first, so a tap waits only until the finger lifts.
            .onLongPressGesture(minimumDuration: 0.35, perform: held, onPressingChanged: { pressing in
                pressed = pressing
            })
            .onTapGesture(perform: tapped)
            .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.75), trigger: vaults) { _, _ in hapticsOn }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(spokenLabel)
            .accessibilityValue(face == .open ? "" : subtitle)
            .accessibilityHint(hold == nil ? "" : "Hold for shortcuts")
            .accessibilityAction(.default, tap)
            .accessibilityActions {
                if let hold {
                    Button("Shortcuts", action: hold)
                }
            }
            .accessibilityInputLabels(inputLabels)
            .accessibilityShowsLargeContentViewer {
                Glyph(name: Glyphs.train, size: 32)
                Text(face == .open ? "Close" : title)
            }
    }

    private func held() {
        hold?()
    }

    /// At rest the jewel catches the light first and the game opens as it fades; otherwise straight away.
    private func tapped() {
        guard face == .rest, !reduceMotion else {
            tap()
            return
        }
        guard !vaulting else { return }
        vaulting = true
        vaults += 1
        Task { @MainActor in
            try? await Task.sleep(for: Self.vaultLanding)
            vaulting = false
            tap()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch face {
        case .open:
            Image(systemName: "xmark")
                .font(.system(size: 20, weight: .semibold))
        case .rest:
            Glyph(name: Glyphs.train, size: 32)
                .offset(y: -1)
                .modifier(KnightVaultEffect(trigger: vaults))
        case .folded:
            // The longest words that fit the bar, down to the knight alone.
            ViewThatFits(in: .horizontal) {
                row(title, subtitle)
                row(title, shortSubtitle)
                row(title, nil)
                row(shortTitle, nil)
                Glyph(name: Glyphs.train, size: 24)
            }
            .padding(.horizontal, 14)
        }
    }

    private func row(_ title: String, _ subtitle: String?) -> some View {
        HStack(spacing: 8) {
            Glyph(name: Glyphs.train, size: 22)
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.app(.subheadline, weight: .semibold))
                if let subtitle {
                    Text(subtitle)
                        .font(.app(.caption).monospacedDigit())
                        .opacity(0.68)
                }
            }
            .lineLimit(1)
            .fixedSize()
        }
    }

    private var title: String { upNext.inProgress ? "Resume" : "Play \(upNext.rival.name.midSentence)" }
    private var shortTitle: String { upNext.inProgress ? "Resume" : "Play" }

    private var side: String {
        upNext.randomSide ? "Either side" : (upNext.playerColor == .white ? "White" : "Black")
    }

    /// The game in a few words: "White · No clock", "Your move · 4:12".
    private var subtitle: String {
        if upNext.inProgress {
            if let time = upNext.yourTime { return "\(shortSubtitle) · \(time.clockLabel)" }
            return shortSubtitle
        }
        return "\(side) · \(upNext.timeControl.name)"
    }

    /// Fewer words for a narrow bar: whose move it is, or your side.
    private var shortSubtitle: String {
        upNext.inProgress ? (upNext.yourMove ? "Your move" : "Their move") : side
    }

    private var spokenLabel: String {
        if face == .open { return "Close shortcuts" }
        return upNext.inProgress ? "Resume your game against \(upNext.rival.name)" : "Play \(upNext.rival.name)"
    }

    private var inputLabels: [String] {
        if face == .open { return ["Close"] }
        return upNext.inProgress ? ["Resume"] : ["Play", "Play \(upNext.rival.name)"]
    }
}

/// The jewel's gold: the pieces' metal lit from the top left like the board's pieces, with a
/// bright edge, a sheen across its top and a warm glow on the glass around it. Round, it sits
/// in a dark setting ringed with a fine line of gold.
struct HomeJewelGold: View {
    let tone: HomeTone
    let round: Bool
    var lit = false

    var body: some View {
        let gold = EllipticalGradient(colors: [tone.jewelLight, tone.metal, tone.jewelDeep],
                                      center: UnitPoint(x: 0.35, y: 0.28),
                                      startRadiusFraction: 0, endRadiusFraction: 0.9)
        let edge = LinearGradient(colors: [Color.white.opacity(0.75), tone.metal.opacity(0.35), tone.jewelDeep],
                                  startPoint: .top, endPoint: .bottom)
        let sheen = LinearGradient(colors: [Color.white.opacity(0.3), Color.white.opacity(0)],
                                   startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.55))
        let setting: Double = round ? 1 : 0
        ZStack {
            Capsule()
                .fill(tone.canvas.opacity(0.92))
                .padding(-3.5)
                .opacity(setting)
            Capsule()
                .strokeBorder(tone.metal.opacity(0.42), lineWidth: 0.75)
                .padding(-5.5)
                .opacity(setting)
            Capsule()
                .fill(gold)
                .shadow(color: tone.metal.opacity(lit ? 0.55 : 0.3), radius: lit ? 18 : 12)
                .shadow(color: Color.black.opacity(0.4), radius: 5, y: 3)
            Capsule()
                .fill(sheen)
                .padding(2.5)
            Capsule()
                .strokeBorder(edge, lineWidth: 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Rooms, from the bar or a hold on the gold knight: only the ways to a game that the Today
/// page doesn't already hold (Alex, 2026-11-08: "Lets go with all"). A person online, a friend,
/// a new game on your own side and clock, and your games. Today's Move, Puzzles, Analyze and
/// the coach live on Today, so they are not repeated here. The rivals' hall joins them, the
/// fifth room, as the review proposed once the hall landed. Your Grudge is gone from the app
/// (Alex, 2026-11-11). The castle's rooms (Trophy Hall, Famous Games, the Dungeon) join New game
/// on the Aurora home (Alex, 2026-11-14).
enum HomeShortcutKind: String, CaseIterable, Identifiable {
    case online, friend, newGame, rivals, games, trophies, famous, dungeon

    var id: String { rawValue }

    /// The older homes' shortcuts, before the castle's rooms.
    static let classic: [HomeShortcutKind] = [.online, .friend, .newGame, .rivals, .games]

    /// What Rooms offers: Online and A friend only when the app can reach other players.
    static func list(online: Bool) -> [HomeShortcutKind] {
        online ? classic : classic.filter { !$0.needsOnline }
    }

    var needsOnline: Bool { self == .online || self == .friend }

    /// Rooms on the Aurora home: New game, the one door to every game (a rival, a friend or
    /// someone online), and the castle's three rooms (Alex, 2026-11-14). Your games left Rooms
    /// then; it lives in the You panel, and games under way show on Home.
    static let rooms: [HomeShortcutKind] = [.newGame, .trophies, .famous, .dungeon]

    /// The castle room behind a shortcut, if it is one.
    var castleRoom: CastleRoom? {
        switch self {
        case .trophies: return .trophies
        case .famous: return .famous
        case .dungeon: return .dungeon
        default: return nil
        }
    }

    var title: String {
        switch self {
        case .online: return "Online"
        case .friend: return "A friend"
        case .newGame: return "New game"
        case .rivals: return "Rivals"
        case .games: return "Your games"
        case .trophies: return "Trophy Hall"
        case .famous: return "Famous Games"
        case .dungeon: return "The Dungeon"
        }
    }

    var glyph: String {
        switch self {
        case .online: return Glyphs.online
        case .friend: return Glyphs.challenge
        case .newGame: return Glyphs.play
        // The shield the hall's own door wore on Home.
        case .rivals: return "shield.lefthalf.filled"
        case .games: return Glyphs.games
        case .trophies: return "trophy"
        case .famous: return "book"
        case .dungeon: return "lock"
        }
    }

    /// A room's door in the Rooms panel: its drawing, solid, to be cut in gold on its stone.
    var roomGlyph: String {
        switch self {
        case .trophies: return "trophy.fill"
        case .famous: return "book.fill"
        case .dungeon: return "lock.fill"
        default: return glyph
        }
    }

    /// A room's own stone in the Rooms panel.
    var stone: HomeAuroraJewel.Stone {
        switch self {
        case .online: return .jade
        case .friend: return .sapphire
        case .newGame: return .emerald
        case .rivals: return .violet
        case .games: return .jade
        case .trophies: return .amber
        case .famous: return .sapphire
        case .dungeon: return .ruby
        }
    }

    /// Bundled architectural portal artwork for Rooms doors (`portal-*.jpg` in `Rooms/Films`).
    var portalResource: String? {
        switch self {
        case .newGame: return "portal-new-game"
        case .trophies: return "portal-trophy-hall"
        case .famous: return "portal-famous-games"
        case .dungeon: return "portal-dungeon"
        default: return nil
        }
    }

    var portalImage: UIImage? {
        guard let name = portalResource else { return nil }
        return Bundle.main.path(forResource: name, ofType: "jpg").flatMap(UIImage.init(contentsOfFile:))
    }

    var hint: String {
        switch self {
        case .online: return "Play someone at your level now"
        case .friend: return "Send a friend a game by link"
        case .newGame: return "Pick your side, clock and rival"
        case .rivals: return "The six rivals, and the one to beat next"
        case .games: return "Look back at the games you've played"
        case .trophies: return "Every rival you beat, your best wins and records"
        case .famous: return "Watch the great games while \(Coach.current.name) tells the story"
        case .dungeon: return "Save a losing game to escape. A new cell each day"
        }
    }
}

/// One of the jewel's shortcuts.
struct HomeShortcut: Identifiable {
    let kind: HomeShortcutKind
    /// Something is happening there now (players waiting online): a small green dot.
    var live = false
    let action: () -> Void

    var id: HomeShortcutKind { kind }
    var title: String { kind.title }
    var glyph: String { kind.glyph }
    var hint: String { kind.hint }
}

/// What the jewel holds, rising out of it on a long press: the five rivals, to play one at
/// once, and under them the shortcuts in rows of four (see `HomeShortcutKind`). A pick closes
/// it and goes; so does a tap anywhere around it, or on the jewel.
struct HomeShortcutsPanel: View {
    /// Four to a row under the five rivals.
    static let perRow = 4

    /// Rooms sit in one row when there are four or five; six sit in two even rows of three.
    /// Elsewhere, four to a row.
    private var columns: [GridItem] {
        let rooms: Int = shortcuts.count > 5 ? 3 : max(shortcuts.count, 1)
        let count: Int = asRooms ? rooms : Self.perRow
        return Array(repeating: GridItem(.flexible(), spacing: asRooms ? 8 : 0, alignment: .top), count: count)
    }

    let tone: HomeTone
    /// The rival the board window offers: lit among the five.
    let next: MatchController.Level
    /// A game is under way: a rival opens the New Game sheet, which asks before ending it.
    let underWay: Bool
    let shortcuts: [HomeShortcut]
    let playRival: (MatchController.Level) -> Void
    let close: () -> Void
    /// Rooms on the Aurora home: no rivals here (they have their own row on the page, Alex
    /// 2026-11-07), and a grabber in place of the jewel's cross; a drag down closes it.
    var asRooms = false
    /// Your army under the rooms' doors (Alex, 2026-11-24: "Remove your army from the homepage
    /// and place it in the room section"; picked A, the same card under the four doors). Its
    /// open and play close the panel first.
    var army: HomeAuroraArmy? = nil
    /// How long the army has been together, beside its title.
    var armyNote: String? = nil

    @AccessibilityFocusState private var titleFocused: Bool
    @State private var dragOffset: CGFloat = 0
    @ScaledMetric(relativeTo: .caption2) private var orb: CGFloat = 46

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if asRooms {
                Capsule()
                    .fill(tone.ink.opacity(0.25))
                    .frame(width: 38, height: 4)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 2)
                    .accessibilityHidden(true)
                HStack(alignment: .center) {
                    Text("Rooms")
                        .font(HomeType.section)
                        .foregroundStyle(tone.ink)
                        .padding(.leading, 6)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($titleFocused)
                    Spacer(minLength: 0)
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.app(.body, weight: .semibold))
                            .foregroundStyle(tone.ink2)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(HomePressStyle())
                    .accessibilityLabel("Close")
                    .padding(.trailing, -6)
                }
                .padding(.bottom, 2)
            } else {
                Text("Face a rival")
                    .font(.app(.footnote, weight: .semibold))
                    .foregroundStyle(tone.ink2)
                    .padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Rival.all) { rival in
                        rivalButton(rival)
                    }
                }
                HomeHairline(tone: tone)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
            }
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(shortcuts) { shortcut in
                    if asRooms, let portal = shortcut.kind.portalImage {
                        roomPortalButton(shortcut, image: portal)
                    } else {
                        shortcutButton(shortcut)
                    }
                }
            }
            if asRooms, let army {
                armyRow(army)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .homePane(RoundedRectangle(cornerRadius: HomeMetrics.cardRadius, style: .continuous), tone: tone)
        .offset(y: dragOffset)
        .gesture(DragGesture(minimumDistance: 8)
            .onChanged { value in
                if asRooms { dragOffset = max(0, value.translation.height) }
            }
            .onEnded { value in
                guard asRooms else { return }
                if value.translation.height > 70 || value.predictedEndTranslation.height > 160 {
                    close()
                } else {
                    withAnimation(Motion.drawer) { dragOffset = 0 }
                }
            })
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
        .onAppear { titleFocused = true }
    }

    /// Each rival's coin a little bigger than the one before, so the row climbs toward the
    /// Ashen King.
    private func coinSize(_ rival: Rival) -> CGFloat {
        min(orb, 56) * (0.8 + 0.07 * CGFloat(rival.level.rawValue))
    }

    private func rivalButton(_ rival: Rival) -> some View {
        let isNext = rival.level == next
        let size = coinSize(rival)
        return Button { pick { playRival(rival.level) } } label: {
            VStack(spacing: 3) {
                RivalCoin(rival: rival, size: size)
                    .padding(2)
                    .overlay {
                        // The rival up next wears a gold ring.
                        if isNext {
                            Circle()
                                .strokeBorder(tone.metal, lineWidth: 1.5)
                                .shadow(color: tone.metal.opacity(0.5), radius: 6)
                        }
                    }
                    // The coins sit on one line however big they grow.
                    .frame(height: coinSize(Rival.all[Rival.all.count - 1]) + 4, alignment: .bottom)
                Text(rival.shortName)
                    .font(.app(.caption2, weight: .semibold))
                    .foregroundStyle(tone.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(rival.eloLabel)
                    .font(.app(.caption2).monospacedDigit())
                    .foregroundStyle(tone.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomePressStyle())
        .accessibilityLabel(underWay ? "New game against \(rival.name)" : "Play \(rival.name)")
        .accessibilityValue(rival.spokenElo)
        .accessibilityHint(isNext ? "Up next" : "")
    }

    /// Your army's title in small gold capitals, the games together at the right, and the
    /// champion's card under it.
    private func armyRow(_ card: HomeAuroraArmy) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "Your army", note: armyNote)
                .padding(.horizontal, 6)
            card
        }
        .padding(.top, 8)
    }

    /// Tall vertical architectural portal door for Rooms (matching our Dark Obsidian blueprint).
    private func roomPortalButton(_ shortcut: HomeShortcut, image: UIImage) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let isFeatured = shortcut.kind == .trophies
        return Button { pick(shortcut.action) } label: {
            ZStack(alignment: .bottomLeading) {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 144)
                    .clipped()
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.45),
                        .init(color: Color.black.opacity(0.62), location: 0.8),
                        .init(color: Color.black.opacity(0.88), location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                Text(shortcut.title)
                    .font(.app(.caption, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xF5F0E6))
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 9)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 144)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: isFeatured
                            ? [Polish.goldBase(dark: true).opacity(0.55), Color.white.opacity(0.14)]
                            : [Color.white.opacity(0.24), Color.white.opacity(0.08)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: isFeatured ? 0.9 : 0.75
                )
            }
            .shadow(color: Color.black.opacity(0.35), radius: 10, y: 5)
            .contentShape(shape)
        }
        .buttonStyle(HomePressStyle())
        .accessibilityLabel(shortcut.title)
        .accessibilityHint(shortcut.hint)
    }

    private func shortcutButton(_ shortcut: HomeShortcut) -> some View {
        Button { pick(shortcut.action) } label: {
            VStack(spacing: asRooms ? 8 : 6) {
                shortcutFace(shortcut)
                    .overlay(alignment: .topTrailing) {
                        if shortcut.live {
                            Circle()
                                .fill(tone.live)
                                .frame(width: 8, height: 8)
                                .overlay { Circle().stroke(tone.canvas, lineWidth: 1.5) }
                                .offset(x: -3, y: 3)
                        }
                    }
                Text(shortcut.title)
                    .font(asRooms ? Font.app(.caption, weight: .semibold) : Font.app(.caption2, weight: .medium))
                    .foregroundStyle(tone.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomePressStyle())
        .accessibilityLabel(shortcut.title)
        .accessibilityHint(shortcut.hint)
    }

    /// A room's door is its drawing in gold on its own stone; elsewhere a quiet ink coin.
    @ViewBuilder
    private func shortcutFace(_ shortcut: HomeShortcut) -> some View {
        if asRooms {
            JewelIcon(symbol: shortcut.kind.roomGlyph, stone: shortcut.kind.stone, size: 54)
        } else {
            Glyph(name: shortcut.glyph, size: 24)
                .foregroundStyle(tone.ink)
                .frame(width: 48, height: 48)
                .background {
                    Circle()
                        .fill(tone.ink.opacity(0.08))
                        .overlay { Circle().strokeBorder(tone.ink.opacity(0.16), lineWidth: 0.75) }
                }
        }
    }

    /// Closes the panel, then opens what was picked.
    private func pick(_ action: @escaping () -> Void) {
        close()
        action()
    }
}

/// Once, after a first game: a small note above the jewel that it holds shortcuts. A tap
/// puts it away; it goes by itself after a few seconds.
struct HomeJewelTip: View {
    let tone: HomeTone
    let close: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: close) {
            HStack(spacing: 9) {
                Image(systemName: AppTip.jewelShortcuts.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tone.metal)
                Text(AppTip.jewelShortcuts.text)
                    .font(.app(.footnote, weight: .semibold))
                    .foregroundStyle(tone.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .homePane(shape, tone: tone, weight: .bar)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tip. \(AppTip.jewelShortcuts.text)")
        .accessibilityHint("Dismisses the tip")
    }
}

/// Your own things in one glass panel: friends, your games and Settings (Your army and your
/// portrait moved out, Alex 2026-12-13) (and Premium, once there is one).
/// It opens from the dock's You, or by pulling the board down, and comes from where it was
/// asked for. Everything else has its own door, so nothing here is found twice.
struct HomeYouPanel: View {
    let tone: HomeTone
    let piecesLine: String
    let gamesLine: String
    let actions: HomeActions
    let fromTop: Bool
    let close: () -> Void
    /// Opens Play a friend, where the player's people are. Nil where friend games are off.
    var friends: (() -> Void)? = nil
    var friendsLine = ""
    /// Which painting the panel sits over: over the silver morning its glass is pale, with dark ink.
    var mood: YouCastleMood = .dark

    @AccessibilityFocusState private var titleFocused: Bool
    @State private var dragOffset: CGFloat = 0
    /// The rows float in one after another as the panel opens (Alex's clip, 2026-12-13).
    @State private var rowsShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Risen from the bar, the panel sits over the gargoyle's night and takes its look (Alex, 2027-01-01).
    private var night: Bool { !fromTop }
    private var silver: Bool { night && mood == .light }
    /// The title, the X and the grabber follow the glass they sit on, not the page behind it.
    private var paneInk: Color { night ? (silver ? YouNight.ink : YouNight.ivory) : tone.ink }

    @ViewBuilder
    private func door(glyph: String, stone: HomeAuroraJewel.Stone, title: String, detail: String,
                      action: @escaping () -> Void) -> some View {
        if night {
            YouNightRow(glyph: glyph, title: title, detail: detail, silver: silver, action: action)
        } else {
            HomeLinkRow(glyph: glyph, stone: stone, title: title, detail: detail, tone: tone, action: action)
        }
    }

    @ViewBuilder
    private var hairline: some View {
        if night { YouNightHairline(silver: silver) } else { HomeHairline(tone: tone, inset: 54) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !fromTop {
                Capsule()
                    .fill(paneInk.opacity(0.25))
                    .frame(width: 38, height: 4)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                    .padding(.bottom, 2)
                    .accessibilityHidden(true)
            }
            HStack(alignment: .center) {
                Text("You")
                    .font(night ? YouNight.title : HomeType.section)
                    .foregroundStyle(paneInk)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
                Spacer(minLength: 0)
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.app(.body, weight: .semibold))
                        .foregroundStyle(paneInk.opacity(0.8))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(HomePressStyle())
                .accessibilityLabel("Close")
                // The cross sits in the corner the card's inset leaves, its glyph in line with the rows' chevrons.
                .padding(.trailing, -14)
            }
            .modifier(YouRowIn(shown: rowsShown, index: 0, still: reduceMotion))
            VStack(spacing: 0) {
                if let friends {
                    Group {
                        door(glyph: Glyphs.challenge, stone: .sapphire, title: "Friends", detail: friendsLine) { go(friends) }
                        hairline
                    }
                    .modifier(YouRowIn(shown: rowsShown, index: 2, still: reduceMotion))
                }
                door(glyph: Glyphs.games, stone: .jade, title: "Your games", detail: gamesLine) { go(actions.rewind) }
                    .modifier(YouRowIn(shown: rowsShown, index: 4, still: reduceMotion))
                hairline
                    .modifier(YouRowIn(shown: rowsShown, index: 4, still: reduceMotion))
                door(glyph: Glyphs.settings, stone: .slate, title: "Settings", detail: "Board look, sound, hints") { go(actions.settings) }
                    .modifier(YouRowIn(shown: rowsShown, index: 5, still: reduceMotion))
                if let premium = actions.premium {
                    Group {
                        hairline
                        door(glyph: "crown.fill", stone: .amber, title: "Premium", detail: Premium.shared.youLine) { go(premium) }
                    }
                    .modifier(YouRowIn(shown: rowsShown, index: 6, still: reduceMotion))
                }
            }
        }
        .padding(.horizontal, HomeMetrics.inset)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .modifier(YouPanelPane(night: night, silver: silver, fromTop: fromTop, tone: tone))
        .offset(y: fromTop ? min(dragOffset, 0) : max(dragOffset, 0))
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    dragOffset = fromTop ? min(value.translation.height, 0) : max(value.translation.height, 0)
                }
                .onEnded { value in
                    let away = fromTop ? value.predictedEndTranslation.height < -60 : value.predictedEndTranslation.height > 60
                    if away {
                        close()
                    } else {
                        withAnimation(Motion.drawer) { dragOffset = 0 }
                    }
                }
        )
        // As the Rooms panel: the panel hangs from the bottom and cannot scroll, so past the
        // largest standard size it grew off the top of a small phone and took its X with it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
        .onAppear {
            titleFocused = true
            rowsShown = true
        }
    }

    /// Closes the panel, then opens what was picked.
    private func go(_ action: @escaping () -> Void) {
        close()
        action()
    }
}

/// The You panel's glass: over the gargoyle's night, dark glass with a fine gold edge; pulled down
/// from the top, the Home card with the gold light behind it, warmest at the edge it came from.
struct YouPanelPane: ViewModifier {
    let night: Bool
    var silver = false
    let fromTop: Bool
    let tone: HomeTone

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: HomeMetrics.cardRadius, style: .continuous)
        if silver {
            // Over the silver morning: pale frosted glass, a deeper gold edge.
            content
                .background {
                    ZStack {
                        shape.fill(.regularMaterial)
                        shape.fill(YouNight.pearl.opacity(0.55))
                    }
                    .environment(\.colorScheme, .light)
                }
                .overlay(shape.strokeBorder(YouNight.deepGold.opacity(0.35), lineWidth: 1).allowsHitTesting(false))
                .shadow(color: .black.opacity(0.18), radius: 22, y: 8)
        } else if night {
            content
                .background {
                    ZStack {
                        shape.fill(.ultraThinMaterial)
                        shape.fill(Color(red: 0.04, green: 0.035, blue: 0.03).opacity(0.62))
                    }
                    .environment(\.colorScheme, .dark)
                }
                .overlay(shape.strokeBorder(YouNight.gold.opacity(0.25), lineWidth: 1).allowsHitTesting(false))
                .shadow(color: .black.opacity(0.5), radius: 24, y: 10)
        } else {
            content
                .background {
                    LinearGradient(colors: [YouBloom.gold.opacity(0), YouBloom.gold.opacity(0.2)],
                                   startPoint: fromTop ? .bottom : .top, endPoint: fromTop ? .top : .bottom)
                        .clipShape(shape)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .homePane(shape, tone: tone)
        }
    }
}

// MARK: - The You panel's pop-up (Alex's clip, 2026-12-13)

/// The soft gold light that blooms up behind the You panel from the edge it rose from (Alex
/// picked Royal Gold, 2026-12-13). It breathes a little while the panel is open.
struct YouBloom: View {
    let fromTop: Bool

    static let gold = Color(red: 0.91, green: 0.71, blue: 0.33)
    private static let amber = Color(red: 0.59, green: 0.35, blue: 0.11)
    private static let ember = Color(red: 0.24, green: 0.13, blue: 0.04)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let side = h * 1.6
            RadialGradient(stops: [
                .init(color: Self.gold.opacity(0.85), location: 0),
                .init(color: Self.amber.opacity(0.48), location: 0.45),
                .init(color: Self.ember.opacity(0), location: 1),
            ], center: .center, startRadius: 0, endRadius: side / 2)
            .frame(width: side, height: side)
            .scaleEffect(x: w * 1.5 / side, y: 1)
            // Centered under the You button (or the board's edge, when pulled down from the top).
            .position(x: w * (fromTop ? 0.5 : 0.62), y: fromTop ? 0 : h)
            .opacity(breathe ? 1 : 0.88)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) { breathe = true }
        }
    }
}

/// The castle behind the You panel when it rises from the bar: the gargoyle's watch (Alex picked
/// it, 2027-01-01). A painted night: a stone gargoyle pours rain into the gorge, the lake castle
/// burns its torches below, a dragon hovers in the storm. The storm and the dragon are live over
/// the painting (YouCastleStorm.swift). It fades in and drifts slowly closer while the panel rises.
struct YouCastleWall: View {
    /// The black the painting fades into, so wider screens fill with the same color (Alex: black,
    /// not gold, 2026-12-14). The silver morning fades into its own pale mist instead.
    static let base = Color.black

    /// Which painting and film: the player's Light / Middle / Dark (Alex, 2027-01-01).
    var mood: YouCastleMood = .dark

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = false

    var body: some View {
        GeometryReader { geo in
            let map = YouCastleMap(size: geo.size)
            ZStack(alignment: .topLeading) {
                mood.base
                // The painting and its film lie on the same spot, so the film's first picture
                // is the painting and nothing jumps when it starts. With Reduce Motion the
                // painting stays still.
                Image(mood.painting)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: map.width, height: map.height)
                    .offset(x: map.left)
                if !reduceMotion, let url = mood.filmURL {
                    YouCastleFilm(url: url)
                        .frame(width: map.width, height: map.height)
                        .offset(x: map.left)
                        .id(mood)
                }
                YouCastleStorm(mood: mood)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
            .scaleEffect(settled || reduceMotion ? 1 : 1.07, anchor: .top)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.6)) { settled = true }
        }
    }
}

/// The panel's way in and out: it rises from below, grows to its size and comes into focus.
struct YouRise: ViewModifier {
    let shown: Bool
    let fromTop: Bool

    func body(content: Content) -> some View {
        content
            .scaleEffect(shown ? 1 : 0.9, anchor: fromTop ? .top : .bottom)
            .offset(y: shown ? 0 : (fromTop ? -90 : 90))
            .blur(radius: shown ? 0 : 10)
            .opacity(shown ? 1 : 0)
    }
}

/// Each row of the You panel floats up into place a beat after the one above it.
struct YouRowIn: ViewModifier {
    let shown: Bool
    let index: Int
    /// With Reduce Motion on, the rows are simply there.
    let still: Bool

    func body(content: Content) -> some View {
        content
            .opacity(shown || still ? 1 : 0)
            .offset(y: shown || still ? 0 : 18)
            .blur(radius: shown || still ? 0 : 4)
            .animation(still ? nil : .spring(response: 0.42, dampingFraction: 0.86).delay(0.12 + 0.06 * Double(index)), value: shown)
    }
}
